import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_crm_services.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_phone.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import '../crm/connect_erp_profile_section.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chia sẻ link mời (thay được khi test; mặc định bảng chia sẻ của hệ thống: Zalo, Messenger, SMS cá nhân...).
typedef ConnectShareFn = Future<void> Function(String text, String subject);

Future<void> defaultConnectShare(String text, String subject) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

/// Tên doanh nghiệp hiện cho khách khi nhân viên chỉ có mã (slug) công ty.
String connectTenantLabel(String slugOrName) {
  final t = slugOrName.trim();
  return t.isNotEmpty && !t.contains(' ') && t.length <= 16 ? t.toUpperCase() : t;
}

/// "Mời khách" của NHÂN VIÊN (quyền `connect.invite.manage`), gọn như Zalo: ngăn trượt nhập SĐT (tên không bắt buộc) -> "Mời" -> màn QR lớn với
/// "Gửi qua Zalo" (bảng chia sẻ, câu mời soạn sẵn), "Sao chép link", "Mở trò chuyện"; Zalo OA đã cấu hình thì máy chủ TỰ GỬI lời mời và màn báo
/// "Đã gửi qua Zalo" (cùng một giao diện). SĐT của khách đã vào: không cần link, mở luôn trò chuyện ([onOpenConversation]).
/// Khách mở link (hoặc đăng ký đúng số) là hiện ngay trong danh sách chat Nội bộ của người mời. Mở từ tab Nội bộ và tab Khách hàng.
Future<void> showConnectInviteSheet(
  BuildContext context, {
  ConnectInviteRepository? repository,
  ConnectShareFn? share,
  String tenantName = '',
  Future<void> Function(String conversationId)? onOpenConversation,
}) async {
  final repo = repository ?? (ConnectServices.instance..ensureReady()).invite;
  final p = ConnectPalette.of(context);
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final result = await showModalBottomSheet<_InviteResult>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: p.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(22))),
    builder: (_) => ConnectInviteSheet(repository: repo),
  );
  if (result == null) return;
  final quick = result.quick;
  if (quick != null && quick.link == null) {
    // Khách đã vào kênh chat: mở luôn trò chuyện.
    messenger?.showSnackBar(SnackBar(content: Text('connect.invite.existing'.tr()), behavior: SnackBarBehavior.floating));
    await onOpenConversation?.call(quick.conversationId);
    return;
  }
  var openChat = false;
  await navigator.push<void>(
    MaterialPageRoute(
      fullscreenDialog: true,
      builder: (ctx) => ConnectInviteQrScreen(
        link: result.link,
        inviteeName: quick?.title,
        shared: quick == null,
        relinked: quick?.outcome == ConnectQuickInviteOutcome.relinked,
        reentry: quick?.outcome == ConnectQuickInviteOutcome.reentry,
        zalo: quick?.zalo ?? ConnectZaloSend.off,
        phone: quick?.phone,
        crmLabel: result.crmLabel,
        tenantName: connectTenantLabel(tenantName),
        share: share ?? defaultConnectShare,
        onOpenChat: quick == null || onOpenConversation == null
            ? null
            : () {
                openChat = true;
                Navigator.of(ctx).maybePop();
              },
      ),
    ),
  );
  if (openChat && quick != null) await onOpenConversation?.call(quick.conversationId);
}

class _InviteResult {
  const _InviteResult({required this.link, this.quick, this.crmLabel});
  final String link;

  /// Lời mời gắn sẵn khách hàng CRM: "KH0123 – Cty Minh Phát".
  final String? crmLabel;

  /// null = QR chung của công ty.
  final ConnectQuickInvite? quick;
}

/// Ngăn trượt "Mời khách": SĐT trước (tên không bắt buộc); cần SĐT hoặc tên.
class ConnectInviteSheet extends StatefulWidget {
  const ConnectInviteSheet({super.key, required this.repository});
  final ConnectInviteRepository repository;

  @override
  State<ConnectInviteSheet> createState() => _ConnectInviteSheetState();
}

class _ConnectInviteSheetState extends State<ConnectInviteSheet> {
  final _nameCtl = TextEditingController();
  final _phoneCtl = TextEditingController();
  ConnectOrgInvite? _org;
  bool _busy = false;
  String? _error;

  // "+ Gắn khách hàng CRM" (mẫu màn 1 "Mã mời gắn sẵn với khách hàng trong ERP"): chỉ người có quyền `connect.crm.link`.
  bool _canLink = false;
  bool _crmOpen = false;
  CrmPick _crm = (customer: null, contactId: null);
  List<String> _perms = List.of(connectLinkedDefaultPermissions);

  @override
  void initState() {
    super.initState();
    _nameCtl.addListener(_clearError);
    _phoneCtl.addListener(_clearError);
    _loadOrg();
    ConnectCrmServices.instance.staff.capabilities().then((c) {
      if (mounted) setState(() => _canLink = c.crmAvailable && c.canLink);
    }).catchError((Object _) {});
  }

  void _clearError() {
    if (_error != null) setState(() => _error = null);
  }

  @override
  void dispose() {
    _nameCtl.dispose();
    _phoneCtl.dispose();
    super.dispose();
  }

  Future<void> _loadOrg() async {
    try {
      final o = await widget.repository.orgInvite();
      if (mounted) setState(() => _org = o);
    } catch (_) {}
  }

  Future<void> _create() async {
    if (_busy) return;
    final phone = _phoneCtl.text.trim();
    final name = _nameCtl.text.trim();
    if (phone.isEmpty && name.isEmpty) {
      setState(() => _error = 'connect.invite.sheet.need_phone_or_name'.tr());
      return;
    }
    if (phone.isNotEmpty && connectPhoneE164(phone) == null) {
      setState(() => _error = 'connect.invite.sheet.bad_phone'.tr());
      return;
    }
    setState(() { _busy = true; _error = null; });
    try {
      final c = _crm.customer;
      final crm = c == null ? null : ConnectCrmLinkInput(crmCustomerId: c.id, crmContactId: _crm.contactId, portalPermissions: _perms, label: c.label);
      final q = await widget.repository.quickInvite(phone: phone, name: name, crm: crm);
      if (mounted) Navigator.of(context).pop(_InviteResult(link: q.link ?? '', quick: q, crmLabel: crm?.label));
    } catch (e) {
      // Lỗi nghiệp vụ của máy chủ (vd. số của khách do đồng nghiệp khác phụ trách) hiện đúng câu của máy chủ.
      final message = e is ConnectApiException && !e.network && (e.status ?? 500) < 500 && (e.message ?? '').isNotEmpty ? e.message! : 'connect.inbox.error'.tr();
      if (mounted) setState(() { _busy = false; _error = message; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final org = _org;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: ConnectMaxWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(child: Text('connect.invite.sheet.title'.tr(), style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: p.ink))),
                  const ConnectHelpButton('connect.invite.sheet.hint'),
                ],
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('invitePhone'),
                controller: _phoneCtl,
                autofocus: true,
                keyboardType: TextInputType.phone,
                textInputAction: TextInputAction.next,
                style: TextStyle(color: p.ink, fontSize: 16),
                decoration: p.input('connect.invite.sheet.phone'.tr(), hint: '0912 345 678', errorText: _error),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('inviteName'),
                controller: _nameCtl,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                style: TextStyle(color: p.ink, fontSize: 16),
                decoration: p.input('connect.invite.sheet.name'.tr(), hint: 'connect.invite.sheet.optional'.tr()),
                onSubmitted: (_) => _create(),
              ),
              if (_canLink) ...[
                const SizedBox(height: 8),
                if (_crmOpen || _crm.customer != null) ...[
                  Text('Khách hàng CRM', style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                  CrmCustomerPicker(value: _crm, onChanged: (v) => setState(() => _crm = v)),
                  if (_crm.customer != null) ...[
                    const SizedBox(height: 6),
                    Text('Quyền người được mời', style: TextStyle(fontWeight: FontWeight.w700, color: p.ink)),
                    PortalPermissionChecks(value: _perms, onChanged: (v) => setState(() => _perms = v)),
                  ],
                ] else
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(key: const Key('inviteCrmOpen'), onPressed: () => setState(() => _crmOpen = true), child: const Text('+ Gắn khách hàng CRM')),
                  ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const Key('inviteCreate'),
                style: p.primary(height: 52),
                onPressed: _busy ? null : _create,
                child: _busy ? SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.4, color: p.onBrand)) : Text('connect.invite.sheet.invite'.tr()),
              ),
              if (org != null && org.enabled && (org.link ?? '').isNotEmpty) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  key: const Key('inviteOrg'),
                  style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand),
                  icon: const Icon(LucideIcons.qrCode),
                  label: Text('connect.invite.sheet.org_show'.tr()),
                  onPressed: () => Navigator.of(context).pop(_InviteResult(link: org.link!)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Màn QR lớn để khách quét tại chỗ (camera hoặc Zalo), "Gửi qua Zalo" (bảng chia sẻ của máy, câu mời soạn sẵn), "Sao chép link".
class ConnectInviteQrScreen extends StatefulWidget {
  const ConnectInviteQrScreen({
    super.key,
    required this.link,
    required this.share,
    this.inviteeName,
    this.expiresAt,
    this.shared = false,
    this.tenantName = '',
    this.relinked = false,
    this.reentry = false,
    this.zalo = ConnectZaloSend.off,
    this.phone,
    this.onOpenChat,
    this.onSendZalo,
    this.crmLabel,
  });

  final String link;

  /// Lời mời gắn sẵn khách hàng CRM ("KH0123 – Cty Minh Phát"): hiện "Mã mời gắn sẵn với khách hàng trong ERP (…)".
  final String? crmLabel;
  final String? inviteeName;
  final DateTime? expiresAt;

  /// QR chung của công ty (ai quét cũng vào hộp thư chung).
  final bool shared;
  final String tenantName;
  final ConnectShareFn share;

  /// SĐT đã được mời trước đó: link mới, link cũ hết hiệu lực.
  final bool relinked;

  /// Khách cũ mất phiên/link: link vào lại đúng tài khoản cũ (giữ lịch sử chat).
  final bool reentry;

  /// Zalo OA đã tự gửi lời mời chưa (báo một dòng trên QR).
  final ConnectZaloSend zalo;
  final String? phone;

  /// "Mở trò chuyện" với khách vừa mời (vắng = ẩn nút).
  final VoidCallback? onOpenChat;

  /// "Gửi bằng Zalo OA tới số của khách" (Cấp lại link vào; OA đã cấu hình và biết số): máy chủ cấp link MỚI rồi gửi, màn đổi sang link đó.
  final Future<({String link, ConnectZaloSend zalo})> Function()? onSendZalo;

  @override
  State<ConnectInviteQrScreen> createState() => _ConnectInviteQrScreenState();
}

class _ConnectInviteQrScreenState extends State<ConnectInviteQrScreen> {
  bool _copied = false;
  late String _link = widget.link;
  late ConnectZaloSend _zalo = widget.zalo;
  bool _sending = false;

  /// Câu mời soạn sẵn: doanh nghiệp + link + cài app.
  String get shareText => 'connect.invite.sheet.share_text'.tr(args: {
    'tenant': widget.tenantName.isEmpty ? 'connect.invite.sheet.us'.tr() : widget.tenantName,
    'link': _link,
    'ios': AppEnvironment.appStoreUrl,
    'android': AppEnvironment.playStoreUrl,
  });

  Future<void> _sendZalo() async {
    final send = widget.onSendZalo;
    if (send == null || _sending) return;
    setState(() => _sending = true);
    try {
      final r = await send();
      if (!mounted) return;
      setState(() {
        if (r.link.isNotEmpty) _link = r.link;
        _zalo = r.zalo == ConnectZaloSend.sent ? ConnectZaloSend.sent : ConnectZaloSend.failed;
        _copied = false;
      });
    } catch (_) {
      if (mounted) setState(() => _zalo = ConnectZaloSend.failed);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  int get _hours {
    final e = widget.expiresAt;
    if (e == null) return 48;
    final h = (e.difference(DateTime.now()).inMinutes / 60).ceil();
    return h <= 0 ? 1 : h;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final name = (widget.inviteeName ?? '').trim();
    final title = widget.shared ? 'connect.invite.qr.shared_title'.tr() : (name.isEmpty ? 'connect.invite.sheet.title'.tr() : 'connect.invite.qr.title'.tr(args: {'name': name}));
    final hours = _hours;
    final sub = widget.shared
        ? 'connect.invite.sheet.org_hint'.tr()
        : widget.reentry
        ? 'connect.invite.qr.reentry'.tr(args: {'d': (hours / 24).round().clamp(1, 365)})
        : widget.relinked
        ? 'connect.invite.qr.relinked'.tr(args: {'h': hours})
        : hours > 48
        ? 'connect.invite.qr.once_days'.tr(args: {'d': (hours / 24).round()})
        : 'connect.invite.qr.once'.tr(args: {'h': hours});
    final zaloText = switch (_zalo) {
      ConnectZaloSend.sent => 'connect.invite.qr.zalo_sent'.tr(args: {'phone': connectPhoneLabel(widget.phone ?? '')}),
      ConnectZaloSend.failed => 'connect.invite.qr.zalo_failed'.tr(),
      ConnectZaloSend.off => null,
    };
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          key: const Key('inviteQrClose'),
          tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(LucideIcons.x, color: p.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            final qr = (c.maxWidth - 72).clamp(180.0, 320.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: ConnectMaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, key: const Key('inviteQrTitle'), textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: p.ink)),
                    const SizedBox(height: 4),
                    Text(sub, textAlign: TextAlign.center, style: TextStyle(fontSize: 14, color: p.muted)),
                    if (zaloText != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        zaloText,
                        key: const Key('inviteZaloStatus'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: _zalo == ConnectZaloSend.sent ? p.ok : p.danger),
                      ),
                    ],
                    if ((widget.crmLabel ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text('Mã mời gắn sẵn với khách hàng trong ERP (${widget.crmLabel})', key: const Key('inviteCrmLabel'), textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: p.muted)),
                    ],
                    const SizedBox(height: 20),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
                        child: QrImageView(key: const Key('inviteQr'), data: _link, size: qr, backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text('connect.invite.sheet.qr_caption'.tr(), key: const Key('inviteQrCaption'), textAlign: TextAlign.center, style: TextStyle(fontSize: 15, color: p.ink, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 20),
                    FilledButton.icon(
                      key: const Key('inviteShare'),
                      style: p.primary(height: 52),
                      icon: const Icon(LucideIcons.send),
                      label: Text('connect.invite.sheet.share'.tr()),
                      onPressed: () => widget.share(shareText, 'connect.invite.sheet.share_subject'.tr()),
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('inviteCopy'),
                      style: p.secondary(height: 52),
                      icon: Icon(_copied ? LucideIcons.check : LucideIcons.copy),
                      label: Text((_copied ? 'connect.invite.sheet.copied' : 'connect.invite.sheet.copy').tr()),
                      onPressed: _copy,
                    ),
                    const SizedBox(height: 10),
                    SelectableText(_link, key: const Key('inviteLink'), textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 12.5, color: p.muted)),
                    if (widget.onSendZalo != null) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const Key('inviteSendZaloOa'),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand),
                        icon: _sending ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.brand)) : const Icon(LucideIcons.send),
                        label: Text('connect.actions.send_zalo_oa'.tr(), textAlign: TextAlign.center),
                        onPressed: _sending ? null : _sendZalo,
                      ),
                    ],
                    if (widget.onOpenChat != null) ...[
                      const SizedBox(height: 6),
                      TextButton.icon(
                        key: const Key('inviteOpenChat'),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand),
                        icon: const Icon(LucideIcons.messageCircle),
                        label: Text('connect.invite.qr.open_chat'.tr()),
                        onPressed: widget.onOpenChat,
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
