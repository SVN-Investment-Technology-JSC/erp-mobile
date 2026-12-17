import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';

/// Chia sẻ link mời (thay được khi test; mặc định bảng chia sẻ của hệ thống: Zalo, Messenger, SMS cá nhân...).
typedef ConnectShareFn = Future<void> Function(String text, String subject);

Future<void> defaultConnectShare(String text, String subject) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

/// Hộp "Mời khách" của NHÂN VIÊN (tab Khách hàng, quyền `connect.invite.manage`): nhập tên + số điện thoại (tuỳ chọn) -> QR to để khách quét tại chỗ,
/// Sao chép link, Chia sẻ (bảng chia sẻ của điện thoại), "Gửi qua Zalo tự động" (khoá khi OA chưa cấu hình / thiếu số), và QR/link CHUNG của
/// doanh nghiệp (khi tenant bật). KHÔNG có gửi email.
Future<void> showConnectInviteSheet(BuildContext context, {ConnectInviteRepository? repository, ConnectShareFn? share, String tenantName = ''}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
    builder: (_) => ConnectInviteSheet(repository: repository ?? (ConnectServices.instance..ensureReady()).invite, share: share ?? defaultConnectShare, tenantName: tenantName),
  );
}

class ConnectInviteSheet extends StatefulWidget {
  const ConnectInviteSheet({super.key, required this.repository, required this.share, this.tenantName = ''});
  final ConnectInviteRepository repository;
  final ConnectShareFn share;
  final String tenantName;

  @override
  State<ConnectInviteSheet> createState() => _ConnectInviteSheetState();
}

class _ConnectInviteSheetState extends State<ConnectInviteSheet> {
  final _nameCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  ConnectInvite? _invite;
  ConnectOrgInvite? _org;
  bool _zaloOk = false;
  bool _busy = false;
  bool _showOrg = false;
  String? _message;
  bool _messageError = false;

  @override
  void initState() {
    super.initState();
    _loadMeta();
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    _phoneCtl.dispose();
    super.dispose();
  }

  Future<void> _loadMeta() async {
    try {
      final r = await Future.wait([widget.repository.isZaloAutoAvailable(), widget.repository.orgInvite()]);
      if (mounted) setState(() { _zaloOk = r[0] as bool; _org = r[1] as ConnectOrgInvite; });
    } catch (_) {}
  }

  void _say(String text, {bool error = false}) => setState(() { _message = text; _messageError = error; });

  Future<void> _create() async {
    if (_busy) return;
    if (_nameCtl.text.trim().isEmpty) {
      _say('connect.invite.sheet.need_name'.tr(), error: true);
      return;
    }
    setState(() { _busy = true; _message = null; });
    try {
      final inv = await widget.repository.createInvite(name: _nameCtl.text, phone: _phoneCtl.text);
      if (mounted) setState(() { _invite = inv; _showOrg = false; });
    } catch (_) {
      if (mounted) _say('connect.inbox.error'.tr(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String get _link => _showOrg ? (_org?.link ?? '') : (_invite?.link ?? '');

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link));
    if (mounted) _say('connect.invite.sheet.copied'.tr());
  }

  /// Tin chia sẻ soạn sẵn: tên doanh nghiệp + link + cách mở (trình duyệt hoặc app, kèm liên kết cửa hàng).
  String get shareText => 'connect.invite.sheet.share_text'.tr(args: {
    'tenant': widget.tenantName.isEmpty ? 'connect.invite.sheet.us'.tr() : widget.tenantName,
    'link': _link,
    'ios': AppEnvironment.appStoreUrl,
    'android': AppEnvironment.playStoreUrl,
  });

  Future<void> _share() => widget.share(shareText, 'connect.invite.sheet.share_subject'.tr());

  Future<void> _zalo() async {
    final inv = _invite;
    if (inv == null || _busy) return;
    setState(() => _busy = true);
    try {
      await widget.repository.sendInviteViaZalo(inv.id);
      if (mounted) _say('connect.invite.sheet.zalo_sent'.tr());
    } catch (_) {
      if (mounted) _say('connect.inbox.error'.tr(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final inv = _invite;
    final hasQr = _link.isNotEmpty;
    final org = _org;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          Text('connect.invite.sheet.title'.tr(), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
          const SizedBox(height: 12),
          TextField(
            key: const Key('inviteName'),
            controller: _nameCtl,
            textCapitalization: TextCapitalization.words,
            decoration: ConnectStyle.field('connect.invite.sheet.name'.tr()),
          ),
          const SizedBox(height: 10),
          TextField(
            key: const Key('invitePhone'),
            controller: _phoneCtl,
            keyboardType: TextInputType.phone,
            decoration: ConnectStyle.field('connect.invite.sheet.phone'.tr()),
          ),
          const SizedBox(height: 12),
          FilledButton(key: const Key('inviteCreate'), style: ConnectStyle.primaryButton(), onPressed: _busy ? null : _create, child: Text('connect.invite.sheet.create'.tr())),
          if (_message != null) ...[
            const SizedBox(height: 10),
            Text(_message!, key: const Key('inviteMessage'), style: TextStyle(color: _messageError ? ConnectStyle.danger : ConnectStyle.brandDark, fontSize: 13)),
          ],
          if (hasQr) ...[
            const SizedBox(height: 16),
            Center(
              child: LayoutBuilder(
                builder: (context, c) {
                  final size = c.maxWidth.clamp(180.0, 260.0);
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: ConnectStyle.line)),
                    child: QrImageView(key: const Key('inviteQr'), data: _link, size: size - 24, backgroundColor: Colors.white),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Text('connect.invite.sheet.qr_caption'.tr(), key: const Key('inviteQrCaption'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: ConnectStyle.ink, fontWeight: FontWeight.w600)),
            const SizedBox(height: 4),
            SelectableText(_link, key: const Key('inviteLink'), textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 12.5, color: ConnectStyle.muted)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                OutlinedButton.icon(key: const Key('inviteCopy'), style: _btn, icon: const Icon(Icons.copy_rounded, size: 18), label: Text('connect.invite.sheet.copy'.tr()), onPressed: _copy),
                OutlinedButton.icon(key: const Key('inviteShare'), style: _btn, icon: const Icon(Icons.ios_share_rounded, size: 18), label: Text('connect.invite.sheet.share'.tr()), onPressed: _share),
                if (!_showOrg)
                  OutlinedButton.icon(
                    key: const Key('inviteZalo'),
                    style: _btn,
                    icon: const Icon(Icons.chat_rounded, size: 18),
                    label: Text('connect.invite.sheet.zalo'.tr()),
                    // Khoá khi OA chưa cấu hình hoặc lời mời không có số điện thoại.
                    onPressed: (_zaloOk && (inv?.phone ?? '').isNotEmpty && !_busy) ? _zalo : null,
                  ),
              ],
            ),
            if (!_showOrg && !_zaloOk)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text('connect.invite.sheet.zalo_off'.tr(), key: const Key('zaloOff'), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: ConnectStyle.muted))),
          ],
          if (org != null && org.enabled && (org.link ?? '').isNotEmpty) ...[
            const Divider(height: 28),
            Row(children: [Expanded(child: Text('connect.invite.sheet.org_title'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, color: ConnectStyle.ink))), const ConnectHelpButton('connect.invite.sheet.org_hint')]),
            OutlinedButton(key: const Key('inviteOrg'), style: _btn, onPressed: () => setState(() { _showOrg = true; _message = null; }), child: Text('connect.invite.sheet.org_show'.tr())),
          ],
        ],
      ),
    );
  }

  static final ButtonStyle _btn = OutlinedButton.styleFrom(minimumSize: const Size(48, 48), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)));
}
