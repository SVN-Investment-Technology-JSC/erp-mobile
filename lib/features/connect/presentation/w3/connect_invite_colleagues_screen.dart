import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_w3_look.dart';

/// Chia sẻ chữ mời (Zalo / Email / Messenger / SMS qua bảng chia sẻ của hệ điều hành). Thay được khi test.
typedef ConnectW3Share = Future<void> Function(String text, String subject);

Future<void> connectW3DefaultShare(String text, String subject) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

const ConnectW3Side _side = ConnectW3Side.customer;

/// Mở màn 5 "Mời đồng nghiệp" (KHÁCH).
Future<void> showConnectInviteColleagues(BuildContext context, {required ConnectCustomerW3Api api, ConnectW3Share? share}) =>
    pushW3Screen<void>(context, ConnectInviteColleaguesScreen(api: api, share: share));

/// Màn 5 "Mời đồng nghiệp" (KHÁCH): QR + link mời người cùng công ty vào kênh, "🔗 Sao chép link", "📤 Chia sẻ Zalo / Email", quyền người được mời
/// (chỉ tích được quyền mình có), "Hết hạn: 24 giờ ▾", "Duyệt trước khi vào: Bật", danh sách "Chờ duyệt" [Duyệt] [Từ chối]. Đổi tuỳ chọn → "Tạo mã mới" (mã cũ thu hồi).
/// Mã gốc chỉ có lúc tạo (máy chủ chỉ giữ băm) nên mỗi lần mở màn tạo mã mới.
class ConnectInviteColleaguesScreen extends StatefulWidget {
  const ConnectInviteColleaguesScreen({super.key, required this.api, this.share});

  final ConnectCustomerW3Api api;
  final ConnectW3Share? share;

  @override
  State<ConnectInviteColleaguesScreen> createState() => _ConnectInviteColleaguesScreenState();
}

class _ConnectInviteColleaguesScreenState extends State<ConnectInviteColleaguesScreen> {
  ColleagueInviteOptions? _options;
  List<String> _permissions = const ['chat'];
  int _hours = 24;
  bool _approval = true;
  CreateColleagueInviteResponse? _invite;
  bool _dirty = false;
  bool _busy = false;
  List<ColleagueRequestView> _requests = const [];
  ({String text, bool error})? _message;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final o = await widget.api.colleagueOptions();
      if (!mounted) return;
      setState(() {
        _options = o;
        _hours = o.defaultHours;
        _approval = o.approvalRequired || o.approvalDefault;
      });
      if (o.allowed) await _create();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không mở được màn mời.'), error: true));
    }
    await _loadRequests();
  }

  Future<void> _loadRequests() async {
    try {
      final list = await widget.api.colleagueRequests();
      if (mounted) setState(() => _requests = list.where((r) => r.pending).toList());
    } catch (_) {}
  }

  Future<void> _create({String? previous}) async {
    setState(() => _busy = true);
    try {
      if (previous != null) {
        try {
          await widget.api.revokeColleagueInvite(previous);
        } catch (_) {}
      }
      final r = await widget.api.createColleagueInvite(permissions: _permissions, expiresInHours: _hours, requireApproval: _approval);
      if (!mounted) return;
      setState(() {
        _invite = r;
        _dirty = false;
        _message = null;
      });
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không tạo được link mời.'), error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _toggle(String permission, bool on) {
    setState(() {
      final next = on ? [..._permissions, permission] : _permissions.where((p) => p != permission && !(permission == 'orders.view' && p == 'documents.approve'));
      _permissions = normalizePortalPermissions(next);
      _dirty = true;
    });
  }

  Future<void> _decide(ColleagueRequestView r, bool approve) async {
    try {
      await widget.api.decideColleague(r.id, approve: approve);
      if (!mounted) return;
      setState(() => _message = (text: approve ? 'Đã duyệt ${r.displayName}.' : 'Đã từ chối ${r.displayName}.', error: false));
      await _loadRequests();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không xử lý được yêu cầu.'), error: true));
    }
  }

  String get _url => _invite == null ? '' : widget.api.portalUrl(_invite!.path);

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final o = _options;
    final invite = _invite;
    return W3Scaffold(
      side: _side,
      title: 'Mời đồng nghiệp',
      children: [
        if (o == null && _message == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang tải…', style: l.mutedStyle))),
        if (o != null && !o.allowed) W3Notice(side: _side, child: Text(o.reason ?? 'Chưa mời được đồng nghiệp.', key: const Key('colleagueNotAllowed'))),
        if (o != null && o.allowed) ...[
          Text.rich(
            TextSpan(children: [
              const TextSpan(text: 'Mời người của '),
              TextSpan(text: o.companyName ?? 'công ty bạn', style: const TextStyle(fontWeight: FontWeight.w700)),
              const TextSpan(text: ' vào kênh'),
            ]),
            textAlign: TextAlign.center,
            style: l.bodyStyle,
          ),
          W3QrFrame(loading: _busy, child: invite == null ? null : QrImageView(key: const Key('colleagueQr'), data: widget.api.portalUrl(invite.path, qr: true), size: 166, padding: EdgeInsets.zero, backgroundColor: Colors.white)),
          Text(_url.isEmpty ? 'Đang tạo link…' : _url.replaceFirst(RegExp(r'^https?://'), ''), key: const Key('colleagueLink'), textAlign: TextAlign.center, style: l.mutedStyle),
          if ((invite?.invite.shortCode ?? '').isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text.rich(TextSpan(children: [const TextSpan(text: 'Mã mời: '), TextSpan(text: invite!.invite.shortCode, style: const TextStyle(fontWeight: FontWeight.w700))]), textAlign: TextAlign.center, style: l.mutedStyle),
            ),
          const SizedBox(height: 6),
          W3Button(
            key: const Key('colleagueCopy'),
            side: _side,
            label: '🔗 Sao chép link',
            onPressed: _url.isEmpty || _busy
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _url));
                    if (mounted) setState(() => _message = (text: 'Đã sao chép link mời.', error: false));
                  },
          ),
          W3Button(
            key: const Key('colleagueShare'),
            side: _side,
            outline: true,
            label: '📤 Chia sẻ Zalo / Email',
            onPressed: _url.isEmpty || _busy ? null : () => (widget.share ?? connectW3DefaultShare)('${invite!.shareText}\n$_url'.trim(), 'Mời vào kênh ${o.tenantName}'),
          ),
          const SizedBox(height: 8),
          Text('Quyền người được mời:', style: l.bodyStyle.copyWith(fontSize: 13)),
          for (final p in connectPortalPermissions)
            W3Check(
              key: Key('colleaguePerm_$p'),
              side: _side,
              checked: _permissions.contains(p),
              onChanged: p == 'chat' || !o.myPermissions.contains(p) ? null : (on) => _toggle(p, on),
              child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: connectPortalPermissionLabels[p]),
                  if (!o.myPermissions.contains(p)) TextSpan(text: ' (bạn chưa có quyền này)', style: l.mutedStyle),
                ]),
                style: l.bodyStyle.copyWith(fontSize: 13),
              ),
            ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Hết hạn: ', style: l.bodyStyle.copyWith(fontSize: 13)),
              W3Select<int>(
                key: const Key('colleagueExpiry'),
                side: _side,
                value: _hours,
                options: [for (final e in o.expiryOptions) e.hours],
                labelOf: (h) => o.expiryOptions.where((e) => e.hours == h).map((e) => e.label).firstOrNull ?? '$h giờ',
                onChanged: (h) => setState(() {
                  _hours = h;
                  _dirty = true;
                }),
              ),
              Text(' · Duyệt trước khi vào: ', style: l.bodyStyle.copyWith(fontSize: 13)),
              if (o.approvalRequired)
                const Text('Bật', key: Key('colleagueApproval'), style: TextStyle(fontWeight: FontWeight.w700))
              else
                W3TextButton(
                  key: const Key('colleagueApproval'),
                  side: _side,
                  label: _approval ? 'Bật' : 'Tắt',
                  onPressed: () => setState(() {
                    _approval = !_approval;
                    _dirty = true;
                  }),
                ),
            ],
          ),
          if (_dirty)
            W3Button(key: const Key('colleagueRecreate'), side: _side, small: true, busy: _busy, label: 'Tạo mã mới với tuỳ chọn này', onPressed: () => _create(previous: invite?.invite.id)),
          if (invite != null)
            Text('Link dùng được ${invite.invite.maxUses ?? 'nhiều'} lần · đến ${connectDayMonthTime(invite.invite.expiresAt)}', key: const Key('colleagueValidity'), style: l.mutedStyle),
        ],
        if (_message != null) W3Message(side: _side, text: _message!.text, error: _message!.error),
        if (_requests.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Chờ duyệt (${_requests.length})', style: l.sectionStyle),
          for (final r in _requests)
            W3Row(
              key: Key('colleagueRequest_${r.id}'),
              side: _side,
              pending: true,
              leading: W3Avatar(seed: r.accountId, name: r.displayName),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Chờ duyệt: ${r.displayName}'),
                  Text('${connectViaLabel(r.via)} · ${connectDayMonth(r.createdAt)} · Mời bởi ${connectShortName(r.invitedBy.name)}', style: l.mutedStyle),
                  Wrap(children: [
                    W3TextButton(key: Key('colleagueApprove_${r.id}'), side: _side, label: '[Duyệt]', onPressed: () => _decide(r, true)),
                    W3TextButton(key: Key('colleagueReject_${r.id}'), side: _side, label: '[Từ chối]', onPressed: () => _decide(r, false)),
                  ]),
                ],
              ),
            ),
        ],
      ],
    );
  }
}
