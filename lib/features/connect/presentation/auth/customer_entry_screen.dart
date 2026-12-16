import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/connect_services.dart';
import '../connect_style.dart';
import 'connect_qr_scanner.dart';
import 'customer_login_screen.dart';
import 'device_login_screen.dart';
import 'invite_start_screen.dart';

/// Cửa vào của KHÁCH khi mở app không kèm link: chỉ còn "Quét QR / dán link mời" và "Đăng nhập bằng QR từ thiết bị khác"
/// (+ "Đăng nhập bằng số điện thoại" nếu OA Zalo đã cấu hình). Cách vào chính là link/QR mời (không OTP). KHÔNG có email.
class CustomerEntryScreen extends StatefulWidget {
  const CustomerEntryScreen({super.key});

  @override
  State<CustomerEntryScreen> createState() => _CustomerEntryScreenState();
}

class _CustomerEntryScreenState extends State<CustomerEntryScreen> {
  bool _phoneLogin = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadOptions();
  }

  Future<void> _loadOptions() async {
    try {
      final o = await (ConnectServices.instance..ensureReady()).auth.loginOptions();
      if (mounted) setState(() => _phoneLogin = o.phoneVerificationAvailable);
    } catch (_) {}
  }

  Future<void> _scanInvite() async {
    final raw = await ConnectScanners.scanner.scan(context, title: 'connect.entry.scan_title'.tr(), hint: 'connect.entry.scan_hint'.tr());
    if (raw == null || !mounted) return;
    final link = connectLinkFromScan(raw);
    if (link == null || !link.isInvite) {
      setState(() => _error = 'connect.entry.bad_link'.tr());
      return;
    }
    setState(() => _error = null);
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => InviteStartScreen(tenantCode: link.tenantCode, inviteCode: link.inviteCode)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: ConnectStyle.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(Icons.arrow_back_ios_new, size: 18, color: ConnectStyle.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('connect.entry.title'.tr(), style: const TextStyle(color: ConnectStyle.ink, fontSize: 16, fontWeight: FontWeight.w700)),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: ConnectStyle.maxFormWidth),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('connect.entry.heading'.tr(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                  const SizedBox(height: 6),
                  Text('connect.entry.hint'.tr(), style: const TextStyle(fontSize: 14, color: ConnectStyle.muted, height: 1.4)),
                  const SizedBox(height: 20),
                  _Tile(key: const Key('entryScan'), icon: Icons.qr_code_scanner_rounded, title: 'connect.entry.scan'.tr(), subtitle: 'connect.entry.scan_sub'.tr(), onTap: _scanInvite),
                  const SizedBox(height: 10),
                  _Tile(
                    key: const Key('entryDevice'),
                    icon: Icons.devices_rounded,
                    title: 'connect.entry.device'.tr(),
                    subtitle: 'connect.entry.device_sub'.tr(),
                    onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const DeviceLoginScreen())),
                  ),
                  if (_phoneLogin) ...[
                    const SizedBox(height: 10),
                    _Tile(
                      key: const Key('entryPhone'),
                      icon: Icons.phone_iphone_rounded,
                      title: 'connect.entry.phone'.tr(),
                      subtitle: 'connect.entry.phone_sub'.tr(),
                      onTap: () => Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CustomerLoginScreen())),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 14),
                    Text(_error!, key: const Key('entryError'), style: const TextStyle(color: ConnectStyle.danger, fontSize: 13)),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({super.key, required this.icon, required this.title, required this.subtitle, required this.onTap});
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 72),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(borderRadius: BorderRadius.circular(14), border: Border.all(color: ConnectStyle.line)),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: const Color(0xFFCCFBF1), borderRadius: BorderRadius.circular(12)),
                child: Icon(icon, color: ConnectStyle.brandDark),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConnectStyle.ink)),
                    const SizedBox(height: 2),
                    Text(subtitle, style: const TextStyle(fontSize: 12.5, color: ConnectStyle.muted)),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded, color: ConnectStyle.muted),
            ],
          ),
        ),
      ),
    );
  }
}
