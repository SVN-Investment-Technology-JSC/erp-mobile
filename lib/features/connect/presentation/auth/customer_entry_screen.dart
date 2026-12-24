import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_links.dart';
import '../connect_style.dart';
import 'connect_qr_scanner.dart';
import 'customer_login_screen.dart';
import 'device_login_screen.dart';
import 'invite_code_sheet.dart';
import 'invite_start_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Màn "Kết nối doanh nghiệp" của KHÁCH: quét QR bằng camera ngay trên màn (quyền camera chỉ xin khi màn này mở) hoặc dán link mời,
/// rồi "Tiếp tục". Có link trong bộ nhớ tạm thì HỎI trước ("Dán link đã sao chép?"), chỉ đọc khi khách bấm.
///
/// [returnLink] = true: dùng để THÊM doanh nghiệp khi đã là khách; màn trả [ConnectLink] cho nơi gọi thay vì tự mở màn bắt đầu.
class CustomerEntryScreen extends StatefulWidget {
  const CustomerEntryScreen({super.key, this.returnLink = false});

  final bool returnLink;

  /// Nút "Đăng nhập bằng số điện thoại" (OTP Zalo). Tắt từ 23/12: khách đã có mật khẩu đăng nhập ở màn đăng nhập chung, màn này chỉ
  /// còn là lối nhận lời mời. Giữ mã (OTP dùng lại khi mua gói Zalo OA); bật lại bằng cờ này.
  static bool phoneOtpEntry = false;

  @override
  State<CustomerEntryScreen> createState() => _CustomerEntryScreenState();
}

class _CustomerEntryScreenState extends State<CustomerEntryScreen> {
  final _linkCtl = TextEditingController();
  bool _phoneLogin = false;
  bool _clipboardHint = false;
  bool _cameraActive = true;
  bool _navigating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (!widget.returnLink && CustomerEntryScreen.phoneOtpEntry) _loadOptions();
    _checkClipboard();
  }

  @override
  void dispose() {
    _linkCtl.dispose();
    super.dispose();
  }

  Future<void> _loadOptions() async {
    try {
      final o = await (ConnectServices.instance..ensureReady()).auth.loginOptions();
      if (mounted) setState(() => _phoneLogin = o.phoneVerificationAvailable);
    } catch (_) {}
  }

  /// Chỉ hỏi hệ điều hành "có chữ trong bộ nhớ tạm không" (không đọc nội dung, không bật thông báo dán của iOS).
  Future<void> _checkClipboard() async {
    try {
      final has = await Clipboard.hasStrings();
      if (mounted && has) setState(() => _clipboardHint = true);
    } catch (_) {}
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (!mounted) return;
    setState(() {
      _clipboardHint = false;
      if (text.isNotEmpty) _linkCtl.text = text;
    });
    if (text.isEmpty) return;
    if (connectLinkFromScan(text)?.isInvite == true) {
      await _continue();
    } else {
      setState(() => _error = 'connect.entry.bad_link'.tr());
    }
  }

  Future<void> _onScanned(String raw) async {
    if (_navigating) return;
    final link = connectLinkFromScan(raw);
    if (link == null || !link.isInvite) {
      if (mounted) setState(() => _error = 'connect.entry.bad_link'.tr());
      return;
    }
    await _open(link);
  }

  Future<void> _continue() async {
    final link = connectLinkFromScan(_linkCtl.text);
    if (link == null || !link.isInvite) {
      setState(() => _error = 'connect.entry.bad_link'.tr());
      return;
    }
    await _open(link);
  }

  Future<void> _open(ConnectLink link) async {
    if (_navigating) return;
    FocusScope.of(context).unfocus();
    if (widget.returnLink) {
      _navigating = true;
      Navigator.of(context).pop(link);
      return;
    }
    setState(() {
      _error = null;
      _navigating = true;
      _cameraActive = false;
    });
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => InviteStartScreen(tenantCode: link.tenantCode, inviteCode: link.inviteCode, via: link.via)));
    if (mounted) setState(() { _navigating = false; _cameraActive = true; });
  }

  Future<void> _enterCode() async {
    setState(() => _cameraActive = false);
    final link = await showInviteCodeSheet(context);
    if (!mounted) return;
    setState(() => _cameraActive = true);
    if (link != null) await _open(link);
  }

  Future<void> _push(Widget screen) async {
    setState(() => _cameraActive = false);
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => screen));
    if (mounted) setState(() => _cameraActive = true);
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final hasText = _linkCtl.text.trim().isNotEmpty;
    return Scaffold(
      backgroundColor: p.bg,
      appBar: AppBar(
        backgroundColor: p.bg,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: Icon(LucideIcons.chevronLeft, size: 18, color: p.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('connect.entry.title'.tr(), style: TextStyle(color: p.ink, fontSize: 17, fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, c) {
            // Ô camera vuông: chiếm bề ngang (tối đa 340), nhưng nhường chỗ khi bàn phím mở hoặc màn thấp.
            final keyboard = MediaQuery.viewInsetsOf(context).bottom > 0;
            final side = (c.maxWidth - 40).clamp(160.0, 340.0);
            final cam = keyboard ? 0.0 : side.clamp(160.0, (c.maxHeight * 0.48).clamp(160.0, 340.0));
            return SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: ConnectMaxWidth(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (cam > 0) ...[
                      Center(
                        child: ClipRRect(
                          key: const Key('entryScan'),
                          borderRadius: BorderRadius.circular(24),
                          child: SizedBox(
                            width: cam,
                            height: cam,
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                ConnectScanners.cameraBuilder(context, onCode: _onScanned, active: _cameraActive),
                                IgnorePointer(child: CustomPaint(painter: _FramePainter(color: Colors.white))),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text('connect.entry.scan'.tr(), textAlign: TextAlign.center, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink)),
                      const SizedBox(height: 20),
                    ],
                    if (_clipboardHint && !hasText) ...[
                      Material(
                        color: p.brandSoft,
                        borderRadius: BorderRadius.circular(14),
                        child: InkWell(
                          key: const Key('entryClipboard'),
                          borderRadius: BorderRadius.circular(14),
                          onTap: _pasteFromClipboard,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(minHeight: 52),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              child: Row(
                                children: [
                                  BrandSlotIcon.lucide(MobileIconSlots.connectEntryPasteLink, LucideIcons.clipboardPaste, color: p.brand, size: 22),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text('connect.entry.clipboard'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: p.ink))),
                                  Text('connect.scan.paste'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: p.brand)),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    TextField(
                      key: const Key('entryLink'),
                      controller: _linkCtl,
                      autocorrect: false,
                      keyboardType: TextInputType.url,
                      textInputAction: TextInputAction.go,
                      style: TextStyle(color: p.ink, fontSize: 15),
                      decoration: p.input(
                        'connect.entry.scan_hint'.tr(),
                        prefix: Icon(LucideIcons.link2, color: p.muted),
                        suffix: IconButton(
                          key: const Key('entryPaste'),
                          tooltip: 'connect.scan.paste'.tr(),
                          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                          icon: BrandSlotIcon.lucide(MobileIconSlots.connectEntryPasteLink, LucideIcons.clipboardPaste, color: p.brand),
                          onPressed: _pasteFromClipboard,
                        ),
                      ),
                      onChanged: (_) => setState(() => _error = null),
                      onSubmitted: (_) => _continue(),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!, key: const Key('entryError'), style: TextStyle(color: p.danger, fontSize: 14)),
                    ],
                    const SizedBox(height: 14),
                    FilledButton(
                      key: const Key('entryContinue'),
                      style: p.primary(),
                      onPressed: hasText && !_navigating ? _continue : null,
                      child: Text('connect.common.continue'.tr()),
                    ),
                    const SizedBox(height: 10),
                    // Mã mời gõ tay (mẫu màn 1 "Nhập mã mời: ABC-7K2Q").
                    OutlinedButton.icon(
                      key: const Key('entryInviteCode'),
                      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand, side: BorderSide(color: p.brand)),
                      onPressed: _navigating ? null : _enterCode,
                      icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalEntryInviteCode, LucideIcons.ticket, size: 18),
                      label: Text('connect.entry.code'.tr()),
                    ),
                    if (!widget.returnLink && CustomerEntryScreen.phoneOtpEntry && _phoneLogin) ...[
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const Key('entryPhone'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48), foregroundColor: p.brand, side: BorderSide(color: p.line)),
                        onPressed: () => _push(const CustomerLoginScreen()),
                        icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalEntryPhone, LucideIcons.phone, size: 18),
                        label: Text('connect.entry.phone'.tr()),
                      ),
                    ],
                    if (!widget.returnLink) ...[
                      const SizedBox(height: 18),
                      Text('connect.entry.reopen'.tr(), key: const Key('entryReopen'), textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: p.muted)),
                      const SizedBox(height: 4),
                      Wrap(
                        alignment: WrapAlignment.center,
                        children: [
                          TextButton(
                            key: const Key('entryDevice'),
                            style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: p.brand),
                            onPressed: () => _push(const DeviceLoginScreen()),
                            child: Text('connect.entry.device'.tr()),
                          ),
                        ],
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

/// Bốn góc khung ngắm trên ô camera.
class _FramePainter extends CustomPainter {
  _FramePainter({required this.color});
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 4
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    final inset = size.width * 0.14;
    final len = size.width * 0.12;
    final r = Rect.fromLTWH(inset, inset, size.width - inset * 2, size.height - inset * 2);
    for (final (x, y, dx, dy) in [(r.left, r.top, 1, 1), (r.right, r.top, -1, 1), (r.left, r.bottom, 1, -1), (r.right, r.bottom, -1, -1)]) {
      canvas.drawLine(Offset(x, y), Offset(x + len * dx, y), paint);
      canvas.drawLine(Offset(x, y), Offset(x, y + len * dy), paint);
    }
  }

  @override
  bool shouldRepaint(_FramePainter oldDelegate) => oldDelegate.color != color;
}

/// Thêm doanh nghiệp khi đã là khách: mở màn quét/dán, trả link mời hợp lệ (null nếu huỷ).
Future<ConnectLink?> scanConnectInvite(BuildContext context) =>
    Navigator.of(context).push<ConnectLink>(MaterialPageRoute(builder: (_) => const CustomerEntryScreen(returnLink: true)));

/// Đặt link vào hộp thư link (vỏ khách tự mở màn bắt đầu / doanh nghiệp đã có).
void deliverConnectLink(ConnectLink link) => unawaited(Future<void>.microtask(() => ConnectLinkInbox.pending.value = link));
