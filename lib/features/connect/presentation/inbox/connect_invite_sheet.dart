import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_crm_services.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_account.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_phone.dart';
import '../../domain/connect_repositories.dart';
import '../connect_style.dart';
import '../crm/connect_erp_profile_section.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Chia sẻ link mời qua bảng chia sẻ của hệ thống (thay được khi test).
typedef ConnectShareFn = Future<void> Function(String text, String subject);

Future<void> defaultConnectShare(String text, String subject) => SharePlus.instance.share(ShareParams(text: text, subject: subject));

/// Tên doanh nghiệp hiện cho khách khi nhân viên chỉ có mã (slug) công ty.
String connectTenantLabel(String slugOrName) {
  final t = slugOrName.trim();
  return t.isNotEmpty && !t.contains(' ') && t.length <= 16 ? t.toUpperCase() : t;
}

/// "Mời khách" của NHÂN VIÊN (quyền `connect.invite.manage`): ngăn trượt nhập SĐT (tên không bắt buộc) -> "Mời" -> màn QR lớn với
/// "Sao chép link", "Tải mã QR", "Mở trò chuyện"; công ty đã cấu hình kênh gửi thì máy chủ TỰ GỬI lời mời tới số của khách và màn báo một dòng. SĐT của khách đã vào: không cần link, mở luôn trò chuyện ([onOpenConversation]).
/// Khách mở link (hoặc đăng ký đúng số) là hiện ngay trong danh sách chat Nội bộ của người mời. Mở từ tab Nội bộ và tab Khách hàng.
Future<void> showConnectInviteSheet(
  BuildContext context, {
  ConnectInviteRepository? repository,
  ConnectQrSaveFn? saveQr,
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
        saveQr: saveQr,
        expiresAt: quick?.expiresAt,
        inviteCode: result.org?.shortCode ?? quick?.shortCode,
        onRotate: result.org?.canRotate == true
            ? () async {
                final next = await repo.rotateOrgInvite();
                return (link: next.link ?? '', code: next.shortCode);
              }
            : null,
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
  const _InviteResult({required this.link, this.quick, this.crmLabel, this.org});
  final String link;

  /// QR công ty (mã gõ tay, được "Đổi mã" không).
  final ConnectOrgInvite? org;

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
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCompanyQr, LucideIcons.qrCode, size: 20),
                  label: Text('connect.invite.sheet.org_show'.tr()),
                  onPressed: () => Navigator.of(context).pop(_InviteResult(link: org.link!, org: org)),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Lưu ảnh PNG mã QR vào máy (thay được khi test; mặc định thư viện ảnh qua `gal`, album "SVN ERP"). Trả `false` khi người dùng không cho phép.
typedef ConnectQrSaveFn = Future<bool> Function(Uint8List png, String name);

Future<bool> defaultConnectQrSave(Uint8List png, String name) async {
  if (!await Gal.hasPermission(toAlbum: true) && !await Gal.requestPermission(toAlbum: true)) return false;
  await Gal.putImageBytes(png, album: 'SVN ERP', name: name);
  return true;
}

/// Ảnh PNG mã QR nền trắng có lề (để in / gửi lại), cạnh [size] px.
Future<Uint8List> connectQrPng(String data, {double size = 720}) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  final margin = size * 0.08;
  canvas.drawRect(Rect.fromLTWH(0, 0, size, size), Paint()..color = Colors.white);
  canvas.translate(margin, margin);
  QrPainter(
    data: data,
    version: QrVersions.auto,
    gapless: true,
    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: Colors.black),
    dataModuleStyle: const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: Colors.black),
  ).paint(canvas, Size.square(size - margin * 2));
  final image = await recorder.endRecording().toImage(size.round(), size.round());
  try {
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    return bytes!.buffer.asUint8List();
  } finally {
    image.dispose();
  }
}

/// Mã mời gõ tay (ABC-7K2Q) nếu link mang mã đó ở cuối đường dẫn; không thì null (không hiện dòng "Mã mời").
String? connectInviteCodeOf(String link) {
  final segments = Uri.tryParse(link)?.pathSegments ?? const <String>[];
  if (segments.isEmpty) return null;
  final last = segments.last.toUpperCase();
  return kConnectInviteShortCodePattern.hasMatch(last) ? last : null;
}

/// Màn QR lớn để khách quét tại chỗ: tiêu đề + hạn dùng ngắn, QR, "Sao chép link" (nút chính), "Tải mã QR" (lưu ảnh vào máy), link và mã
/// mời (sao chép được). Máy chủ tự gửi lời mời tới số của khách thì báo một dòng.
class ConnectInviteQrScreen extends StatefulWidget {
  const ConnectInviteQrScreen({
    super.key,
    required this.link,
    this.saveQr,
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
    this.inviteCode,
    this.onRotate,
  });

  final String link;

  /// Mã mời gõ tay do máy chủ trả (QR công ty); vắng thì lấy từ link nếu link mang mã gõ tay.
  final String? inviteCode;

  /// "Đổi mã" QR công ty (chỉ quản trị, vắng = ẩn): link cũ hết dùng được, màn đổi sang link / mã mới.
  final Future<({String link, String? code})> Function()? onRotate;

  /// Lời mời gắn sẵn khách hàng CRM ("KH0123 – Cty Minh Phát"): hiện một dòng nhỏ dưới tiêu đề.
  final String? crmLabel;
  final String? inviteeName;
  final DateTime? expiresAt;

  /// QR chung của công ty (ai quét cũng vào hộp thư chung).
  final bool shared;

  /// Tên doanh nghiệp (đặt tên tệp ảnh QR).
  final String tenantName;

  /// Lưu ảnh QR (vắng = thư viện ảnh của máy).
  final ConnectQrSaveFn? saveQr;

  /// SĐT đã được mời trước đó: link mới, link cũ hết hiệu lực.
  final bool relinked;

  /// Khách cũ mất phiên/link: link vào lại đúng tài khoản cũ (giữ lịch sử chat).
  final bool reentry;

  /// Máy chủ đã tự gửi lời mời tới số của khách chưa (báo một dòng trên QR).
  final ConnectZaloSend zalo;
  final String? phone;

  /// "Mở trò chuyện" với khách vừa mời (vắng = ẩn nút).
  final VoidCallback? onOpenChat;

  /// "Gửi link tới số của khách" (Cấp lại link vào; công ty đã cấu hình kênh gửi và biết số): máy chủ cấp link MỚI rồi gửi, màn đổi sang link đó.
  final Future<({String link, ConnectZaloSend zalo})> Function()? onSendZalo;

  @override
  State<ConnectInviteQrScreen> createState() => _ConnectInviteQrScreenState();
}

class _ConnectInviteQrScreenState extends State<ConnectInviteQrScreen> {
  bool _copied = false;
  late String _link = widget.link;
  late ConnectZaloSend _zalo = widget.zalo;
  bool _sending = false;
  bool _saving = false;
  bool _rotating = false;
  late String? _code = widget.inviteCode ?? connectInviteCodeOf(widget.link);

  Future<void> _rotate() async {
    final rotate = widget.onRotate;
    if (rotate == null || _rotating) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('connect.invite.qr.rotate_title'.tr()),
        content: Text('connect.invite.qr.rotate_body'.tr()),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
          TextButton(key: const Key('inviteRotateConfirm'), onPressed: () => Navigator.pop(ctx, true), child: Text('connect.invite.qr.rotate'.tr())),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _rotating = true);
    try {
      final r = await rotate();
      if (!mounted) return;
      setState(() {
        if (r.link.isNotEmpty) _link = r.link;
        _code = r.code ?? connectInviteCodeOf(_link);
        _copied = false;
      });
      _snack('connect.invite.qr.rotated'.tr());
    } catch (_) {
      if (mounted) _snack('connect.invite.qr.rotate_failed'.tr());
    } finally {
      if (mounted) setState(() => _rotating = false);
    }
  }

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

  /// "Hết hạn sau 7 ngày" / "… 5 giờ"; null khi không hết hạn (không có hạn hoặc hạn ≥ 10 năm, như web `inviteExpiryText`).
  String? get _expiryText {
    final parts = inviteExpiryParts(widget.expiresAt, null);
    if (parts.days != null) return 'connect.invite.qr.expires_days'.tr(args: {'d': parts.days!});
    if (parts.hours != null) return 'connect.invite.qr.expires_hours'.tr(args: {'h': parts.hours!});
    return null;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _link));
    if (mounted) setState(() => _copied = true);
  }

  void _snack(String text) => ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  String get _fileName {
    final who = [widget.tenantName, widget.inviteeName ?? ''].map((x) => x.trim()).where((x) => x.isNotEmpty).join('-');
    return 'QR-${who.isEmpty ? 'moi' : who}'.replaceAll(RegExp(r'[\\/:*?"<>|\s]+'), '-');
  }

  Future<void> _download() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      final png = await connectQrPng(_link);
      final ok = await (widget.saveQr ?? defaultConnectQrSave)(png, _fileName);
      if (mounted) _snack((ok ? 'connect.invite.qr.saved' : 'connect.invite.qr.save_failed').tr());
    } catch (_) {
      if (mounted) _snack('connect.invite.qr.save_failed'.tr());
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final name = (widget.inviteeName ?? '').trim();
    final title = widget.shared ? 'connect.invite.qr.shared_title'.tr() : (name.isEmpty ? 'connect.invite.sheet.title'.tr() : 'connect.invite.qr.title'.tr(args: {'name': name}));
    // Phụ đề ngắn: link vào lại "dùng 1 lần", link mới; hạn chỉ khi có (mặc định không hết hạn thì bỏ dòng hạn).
    final expiry = widget.shared ? null : _expiryText;
    final lead = widget.reentry ? 'connect.invite.qr.reentry'.tr() : widget.relinked ? 'connect.invite.qr.relinked'.tr() : null;
    final String? sub = lead == null ? expiry : (expiry == null ? lead : '$lead · ${expiry.substring(0, 1).toLowerCase()}${expiry.substring(1)}');
    final sentText = switch (_zalo) {
      ConnectZaloSend.sent => 'connect.invite.qr.zalo_sent'.tr(args: {'phone': connectPhoneLabel(widget.phone ?? '')}),
      ConnectZaloSend.failed => 'connect.invite.qr.zalo_failed'.tr(),
      ConnectZaloSend.off => null,
    };
    final code = _code;
    final subStyle = TextStyle(fontSize: 13.5, color: p.muted);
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
            final qr = (c.maxWidth - 72).clamp(160.0, 300.0);
            return SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: ConnectMaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title, key: const Key('inviteQrTitle'), textAlign: TextAlign.center, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: p.ink)),
                    if (sub != null) ...[
                      const SizedBox(height: 4),
                      Text(sub, key: const Key('inviteQrSub'), textAlign: TextAlign.center, style: subStyle),
                    ],
                    if (sentText != null) ...[
                      const SizedBox(height: 6),
                      Text(
                        sentText,
                        key: const Key('inviteZaloStatus'),
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: _zalo == ConnectZaloSend.sent ? p.ok : p.danger),
                      ),
                    ],
                    if ((widget.crmLabel ?? '').isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('CRM: ${widget.crmLabel}', key: const Key('inviteCrmLabel'), textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: subStyle),
                    ],
                    const SizedBox(height: 18),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(20), border: Border.all(color: p.line)),
                        child: QrImageView(key: const Key('inviteQr'), data: _link, size: qr, backgroundColor: Colors.white),
                      ),
                    ),
                    const SizedBox(height: 18),
                    FilledButton.icon(
                      key: const Key('inviteCopy'),
                      style: p.primary(height: 52),
                      icon: _copied ? const Icon(LucideIcons.check) : BrandSlotIcon.lucide(MobileIconSlots.connectActionCopyLink, LucideIcons.copy, size: 18),
                      label: Text((_copied ? 'connect.invite.sheet.copied' : 'connect.invite.sheet.copy').tr(), maxLines: 1, overflow: TextOverflow.ellipsis),
                      onPressed: _copy,
                    ),
                    const SizedBox(height: 10),
                    OutlinedButton.icon(
                      key: const Key('inviteQrDownload'),
                      style: p.secondary(height: 52),
                      icon: _saving ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.brand)) : BrandSlotIcon.lucide(MobileIconSlots.connectActionQrDownload, LucideIcons.download, size: 18),
                      label: Text('connect.invite.qr.download'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis),
                      onPressed: _saving ? null : _download,
                    ),
                    const SizedBox(height: 12),
                    SelectableText(_link, key: const Key('inviteLink'), textAlign: TextAlign.center, maxLines: 2, style: TextStyle(fontSize: 12.5, color: p.muted)),
                    if (code != null)
                      Row(
                        key: const Key('inviteCodeRow'),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text.rich(
                              TextSpan(children: [
                                TextSpan(text: '${'connect.invite.qr.code'.tr()}: '),
                                TextSpan(text: code, style: TextStyle(fontWeight: FontWeight.w700, color: p.ink, letterSpacing: 1)),
                              ]),
                              key: const Key('inviteCode'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13.5, color: p.muted),
                            ),
                          ),
                          IconButton(
                            key: const Key('inviteCodeCopy'),
                            tooltip: 'connect.invite.qr.code_copy'.tr(),
                            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                            icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionCopyCode, LucideIcons.copy, size: 17, color: p.muted),
                            onPressed: () async {
                              await Clipboard.setData(ClipboardData(text: code));
                              if (mounted) _snack('connect.inbox.info.copied'.tr());
                            },
                          ),
                        ],
                      ),
                    if (widget.onRotate != null) ...[
                      const SizedBox(height: 4),
                      TextButton.icon(
                        key: const Key('inviteRotate'),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.danger),
                        icon: _rotating ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.danger)) : BrandSlotIcon.lucide(MobileIconSlots.connectActionRotateQr, LucideIcons.refreshCw, size: 18),
                        label: Text('connect.invite.qr.rotate'.tr()),
                        onPressed: _rotating ? null : _rotate,
                      ),
                    ],
                    if (widget.onSendZalo != null) ...[
                      const SizedBox(height: 4),
                      TextButton.icon(
                        key: const Key('inviteSendZaloOa'),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand),
                        icon: _sending ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: p.brand)) : BrandSlotIcon.lucide(MobileIconSlots.connectActionSendZalo, LucideIcons.send),
                        label: Text('connect.actions.send_zalo_oa'.tr(), textAlign: TextAlign.center),
                        onPressed: _sending ? null : _sendZalo,
                      ),
                    ],
                    if (widget.onOpenChat != null) ...[
                      const SizedBox(height: 4),
                      TextButton.icon(
                        key: const Key('inviteOpenChat'),
                        style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.connectActionMessage, LucideIcons.messageCircle),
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
