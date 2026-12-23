import 'dart:async';
import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../connect_style.dart';
import '../shell/customer_shell.dart';
import 'customer_password_screen.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// THIẾT BỊ MỚI: "Đăng nhập bằng QR từ thiết bị khác" (kiểu Zalo Web). Hiện QR + mã ngắn; thiết bị đã đăng nhập quét/nhập để duyệt;
/// được duyệt thì các thẻ doanh nghiệp vào ví của máy này và vào thẳng vỏ khách. Tự làm mới khi hết hạn.
class DeviceLoginScreen extends StatefulWidget {
  const DeviceLoginScreen({super.key, this.pollInterval = const Duration(seconds: 2), this.deviceName});

  final Duration pollInterval;
  final String? deviceName;

  @override
  State<DeviceLoginScreen> createState() => _DeviceLoginScreenState();
}

class _DeviceLoginScreenState extends State<DeviceLoginScreen> {
  ConnectDeviceLoginRequest? _request;
  PollingController? _poll;
  bool _error = false;
  bool _denied = false;
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.dispose();
    super.dispose();
  }

  String get _deviceName {
    if (widget.deviceName != null) return widget.deviceName!;
    try {
      return Platform.isIOS ? 'iPhone' : 'Android';
    } catch (_) {
      return 'Thiết bị';
    }
  }

  Future<void> _start() async {
    _poll?.dispose();
    setState(() { _error = false; _denied = false; _request = null; });
    try {
      final r = await (ConnectServices.instance..ensureReady()).auth.startDeviceLogin(deviceName: _deviceName);
      if (!mounted) return;
      setState(() => _request = r);
      _poll = PollingController(name: 'connect_device_login', interval: widget.pollInterval, onTick: _check)..start();
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _check() async {
    final r = _request;
    if (r == null || _finishing) return;
    try {
      final st = await ConnectServices.instance.auth.pollDeviceLogin(r.id);
      if (!mounted) return;
      switch (st.state) {
        case ConnectDeviceLoginState.pending:
          if (DateTime.now().isAfter(r.expiresAt)) await _start();
        case ConnectDeviceLoginState.expired:
          await _start();
        case ConnectDeviceLoginState.denied:
          _poll?.dispose();
          setState(() => _denied = true);
        case ConnectDeviceLoginState.approved:
          _poll?.dispose();
          await _adopt(st.sessions);
      }
    } catch (_) {}
  }

  Future<void> _adopt(List<CustomerSession> sessions) async {
    if (_finishing || sessions.isEmpty) return;
    _finishing = true;
    final auth = context.read<AuthProvider>();
    final navigator = Navigator.of(context);
    for (var i = 0; i < sessions.length; i++) {
      await auth.addWalletSession(sessions[i], activate: sessions.length == 1 && i == 0);
    }
    if (!mounted) return;
    await ConnectPasswordPrompt.maybeShow(context, sessions);
    if (!mounted) return;
    navigator.pushAndRemoveUntil(MaterialPageRoute<void>(builder: (_) => const CustomerShell()), (r) => false);
  }

  @override
  Widget build(BuildContext context) {
    final r = _request;
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: ConnectStyle.surface,
        elevation: 0,
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: ConnectStyle.ink),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text('connect.device.title'.tr(), style: const TextStyle(color: ConnectStyle.ink, fontSize: 16, fontWeight: FontWeight.w700)),
        actions: const [ConnectHelpButton('connect.device.hint')],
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
                  Text('connect.device.heading'.tr(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                  const SizedBox(height: 20),
                  if (_error)
                    Column(children: [
                      Text('connect.login.error.unavailable'.tr(), style: const TextStyle(color: ConnectStyle.danger)),
                      TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _start, child: Text('connect.common.retry'.tr())),
                    ])
                  else if (_denied)
                    Column(children: [
                      Text('connect.device.denied'.tr(), key: const Key('deviceDenied'), style: const TextStyle(color: ConnectStyle.danger)),
                      TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: _start, child: Text('connect.common.retry'.tr())),
                    ])
                  else if (r == null)
                    const Center(child: CircularProgressIndicator(color: ConnectStyle.brand))
                  else
                    LayoutBuilder(
                      builder: (context, c) {
                        final size = c.maxWidth.clamp(160.0, 240.0);
                        return Column(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: ConnectStyle.line)),
                              child: QrImageView(key: const Key('deviceQr'), data: r.link, size: size - 24, backgroundColor: Colors.white),
                            ),
                            const SizedBox(height: 14),
                            Text('connect.device.code'.tr(), style: const TextStyle(fontSize: 12, color: ConnectStyle.muted)),
                            SelectableText(r.shortCode, key: const Key('deviceCode'), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, letterSpacing: 2, color: ConnectStyle.ink)),
                          ],
                        );
                      },
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
