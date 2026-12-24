import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';
import 'connect_invite_colleagues_screen.dart' show ConnectW3Share, connectW3DefaultShare;
import 'connect_w3_look.dart';

/// Mở màn 20 "Mời vào nhóm" (hai phía).
Future<void> showConnectGroupInviteLink(BuildContext context, {required ConnectGroupW3Api api, required String conversationId, required String groupTitle, required String meName, ConnectW3Share? share}) =>
    pushW3Screen<void>(context, ConnectGroupInviteLinkScreen(api: api, conversationId: conversationId, groupTitle: groupTitle, meName: meName, share: share));

/// Màn 20 "Mời vào “(nhóm)”" (hai phía): QR + link có TRUY VẾT ("Mã này do X tạo. Mọi người vào bằng mã này sẽ ghi nhận “Mời bởi X”"), sao chép, chia sẻ
/// (Zalo / Messenger / SMS), "Hết hạn: 7 ngày ▾ · Số lượt: 50 ▾", "Admin duyệt trước khi vào", "Thu hồi / tạo mã mới bất kỳ lúc nào", các mã khác còn hiệu lực.
/// Mã đầy đủ chỉ có lúc tạo (máy chủ chỉ giữ băm), nên mỗi lần mở màn tạo mã mới (thu hồi mã cũ của chính mình).
class ConnectGroupInviteLinkScreen extends StatefulWidget {
  const ConnectGroupInviteLinkScreen({super.key, required this.api, required this.conversationId, required this.groupTitle, required this.meName, this.share});

  final ConnectGroupW3Api api;
  final String conversationId;
  final String groupTitle;
  final String meName;
  final ConnectW3Share? share;

  @override
  State<ConnectGroupInviteLinkScreen> createState() => _ConnectGroupInviteLinkScreenState();
}

class _ConnectGroupInviteLinkScreenState extends State<ConnectGroupInviteLinkScreen> {
  ConnectGroupMeta? _meta;
  List<GroupInviteLinkView> _links = const [];
  CreateGroupInviteLinkResponse? _created;
  int _hours = 168;
  int _uses = 50;
  bool _approval = true;
  bool _busy = false;
  ({String text, bool error})? _message;

  ConnectW3Side get _side => widget.api.side;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final m = await widget.api.meta(widget.conversationId);
      if (!mounted) return;
      setState(() => _meta = m);
      // Thành viên thường luôn phải được duyệt; mặc định bật cho mọi người.
      if (m.canInvite) await _create();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không mở được màn mời.'), error: true));
    }
  }

  Future<void> _loadLinks() async {
    try {
      final list = await widget.api.links(widget.conversationId);
      if (mounted) setState(() => _links = list);
    } catch (_) {}
  }

  bool get _forcedApproval => !(_meta?.canManage ?? false);

  Future<void> _create() async {
    setState(() => _busy = true);
    try {
      final r = await widget.api.createLink(widget.conversationId, expiresInHours: _hours, maxUses: _uses, requireApproval: _approval || _forcedApproval, replaceMine: true);
      if (!mounted) return;
      setState(() {
        _created = r;
        _message = null;
      });
      await _loadLinks();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không tạo được mã mời.'), error: true));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _revoke(String linkId, {bool current = false}) async {
    try {
      await widget.api.revokeLink(widget.conversationId, linkId);
      if (!mounted) return;
      setState(() {
        if (current) _created = null;
        _message = (text: 'Đã thu hồi mã.', error: false);
      });
      await _loadLinks();
    } catch (e) {
      if (mounted) setState(() => _message = (text: connectW3ErrorText(e, 'Không thu hồi được.'), error: true));
    }
  }

  String get _url => _created == null ? '' : widget.api.portalUrl(_created!.path);

  static String _expiryLabel(int hours) =>
      connectInviteExpiryOptions.where((o) => o.hours == hours).map((o) => o.label).firstOrNull ?? '${(hours / 24).round()} ngày';

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, _side);
    final meta = _meta;
    final created = _created;
    final by = created?.link.createdBy.name ?? widget.meName;
    final others = _links.where((x) => x.active && x.id != created?.link.id).toList();
    final small = l.bodyStyle.copyWith(fontSize: 13);
    return W3Scaffold(
      side: _side,
      title: 'Mời vào “${widget.groupTitle}”',
      children: [
        if (meta == null && _message == null) Center(child: Padding(padding: const EdgeInsets.all(24), child: Text('Đang tải…', style: l.mutedStyle))),
        if (meta != null && !meta.canInvite)
          W3Notice(side: _side, child: Text(meta.archivedAt != null ? 'Nhóm đã lưu trữ.' : 'Chỉ trưởng nhóm hoặc phó nhóm được tạo mã mời.', key: const Key('groupLinkNotAllowed'))),
        if (meta != null && meta.canInvite) ...[
          W3QrFrame(loading: _busy, child: created == null ? null : QrImageView(key: const Key('groupLinkQr'), data: widget.api.portalUrl(created.path, qr: true), size: 166, padding: EdgeInsets.zero, backgroundColor: Colors.white)),
          Text(_url.isEmpty ? 'Đang tạo mã…' : _url.replaceFirst(RegExp(r'^https?://'), ''), key: const Key('groupLinkUrl'), textAlign: TextAlign.center, style: l.mutedStyle),
          if ((created?.link.shortCode ?? '').isNotEmpty)
            Text.rich(TextSpan(children: [const TextSpan(text: 'Mã: '), TextSpan(text: created!.link.shortCode, style: const TextStyle(fontWeight: FontWeight.w700))]), textAlign: TextAlign.center, style: l.mutedStyle),
          const SizedBox(height: 6),
          W3Button(
            key: const Key('groupLinkCopy'),
            side: _side,
            label: '🔗 Sao chép link',
            onPressed: _url.isEmpty || _busy
                ? null
                : () async {
                    await Clipboard.setData(ClipboardData(text: _url));
                    if (mounted) setState(() => _message = (text: 'Đã sao chép link.', error: false));
                  },
          ),
          W3Button(
            key: const Key('groupLinkShare'),
            side: _side,
            outline: true,
            label: '📤 Chia sẻ Zalo / Messenger / SMS',
            onPressed: _url.isEmpty || _busy ? null : () => (widget.share ?? connectW3DefaultShare)('${created!.shareText}\n$_url'.trim(), 'Mời vào nhóm ${widget.groupTitle}'),
          ),
          W3Card(
            side: _side,
            child: Column(
              key: const Key('groupLinkTrace'),
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🔎 Truy vết người mời', style: TextStyle(fontWeight: FontWeight.w700)),
                Text.rich(TextSpan(children: [const TextSpan(text: 'Mã này do '), TextSpan(text: by, style: const TextStyle(fontWeight: FontWeight.w700)), const TextSpan(text: ' tạo.')])),
                Text('Mọi người vào bằng mã này sẽ ghi nhận “Mời bởi ${connectShortName(by)}”.'),
              ],
            ),
          ),
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('Hết hạn: ', style: small),
              W3Select<int>(
                key: const Key('groupLinkExpiry'),
                side: _side,
                value: _hours,
                options: [for (final o in connectInviteExpiryOptions) o.hours],
                labelOf: _expiryLabel,
                onChanged: (h) => setState(() => _hours = h),
              ),
              Text(' · Số lượt: ', style: small),
              W3Select<int>(key: const Key('groupLinkUses'), side: _side, value: _uses, options: connectInviteUsesOptions, labelOf: (n) => '$n', onChanged: (n) => setState(() => _uses = n)),
            ],
          ),
          W3Check(
            key: const Key('groupLinkApproval'),
            side: _side,
            checked: _approval || _forcedApproval,
            label: 'Admin duyệt trước khi vào',
            onChanged: _forcedApproval ? null : (v) => setState(() => _approval = v),
          ),
          W3Check(side: _side, checked: true, label: 'Thu hồi / tạo mã mới bất kỳ lúc nào'),
          Wrap(
            spacing: 8,
            children: [
              W3Button(key: const Key('groupLinkRecreate'), side: _side, small: true, busy: _busy, label: 'Tạo mã mới', onPressed: _create),
              if (created != null) W3Button(key: const Key('groupLinkRevoke'), side: _side, small: true, danger: true, label: 'Thu hồi', onPressed: _busy ? null : () => _revoke(created.link.id, current: true)),
            ],
          ),
          if (created != null)
            Text(
              'Mã hiện tại: ${_expiryLabel(_hoursOf(created.link))} (đến ${connectDayMonth(created.link.expiresAt)}) · ${created.link.maxUses ?? '∞'} lượt${created.link.requireApproval ? ' · cần duyệt' : ''}',
              key: const Key('groupLinkCurrent'),
              style: l.mutedStyle,
            ),
        ],
        if (_message != null) W3Message(side: _side, text: _message!.text, error: _message!.error),
        if (others.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text('Mã khác còn hiệu lực', style: l.sectionStyle),
          for (final x in others)
            W3Row(
              key: Key('groupLinkOther_${x.id}'),
              side: _side,
              trailing: W3TextButton(side: _side, label: 'Thu hồi', onPressed: () => _revoke(x.id)),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('…${x.codeHint} · do ${x.createdBy.name} tạo'),
                  Text('${x.usedCount}/${x.maxUses ?? '∞'} lượt · đến ${connectDayMonth(x.expiresAt)}${x.requireApproval ? ' · cần duyệt' : ''}', style: l.mutedStyle),
                ],
              ),
            ),
        ],
      ],
    );
  }

  static int _hoursOf(GroupInviteLinkView link) {
    final a = link.createdAt;
    final b = link.expiresAt;
    if (a == null || b == null) return 168;
    final h = (b.difference(a).inMinutes / 60).round();
    return h < 1 ? 1 : h;
  }
}
