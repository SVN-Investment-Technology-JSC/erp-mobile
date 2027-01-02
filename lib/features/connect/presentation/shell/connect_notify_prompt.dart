import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../notifications/data/services/push_notification_service.dart';
import '../../data/connect_push_registrar.dart';
import '../connect_style.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Quyền thông báo của hệ điều hành (thay được khi test).
abstract class ConnectNotifyPermission {
  Future<bool> isGranted();

  /// Xin quyền (chỉ gọi khi khách BẤM "Bật").
  Future<bool> request();
}

class FirebaseConnectNotifyPermission implements ConnectNotifyPermission {
  const FirebaseConnectNotifyPermission();

  @override
  Future<bool> isGranted() async {
    try {
      final s = await FirebaseMessaging.instance.getNotificationSettings();
      return s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) {
      return true; // không xác định được thì đừng làm phiền
    }
  }

  @override
  Future<bool> request() async {
    try {
      final s = await FirebaseMessaging.instance.requestPermission(alert: true, badge: true, sound: true);
      final ok = s.authorizationStatus == AuthorizationStatus.authorized || s.authorizationStatus == AuthorizationStatus.provisional;
      if (ok) {
        final token = PushNotificationService.instance.fcmToken ?? await FirebaseMessaging.instance.getToken();
        if (token != null && token.isNotEmpty) await ConnectPushRegistrar.instance.register(token);
      }
      return ok;
    } catch (_) {
      return false;
    }
  }
}

class ConnectNotifyPrompt {
  ConnectNotifyPrompt._();
  static ConnectNotifyPermission permission = const FirebaseConnectNotifyPermission();
  static const String dismissedKey = 'connect_notify_prompt_dismissed';
}

/// Mời bật thông báo, CHỈ hỏi quyền hệ điều hành khi khách bấm "Bật" (không hỏi lúc mở app). Một dòng + hai nút; tắt được và nhớ.
class ConnectNotifyBanner extends StatefulWidget {
  const ConnectNotifyBanner({super.key});

  @override
  State<ConnectNotifyBanner> createState() => _ConnectNotifyBannerState();
}

class _ConnectNotifyBannerState extends State<ConnectNotifyBanner> {
  bool _show = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(ConnectNotifyPrompt.dismissedKey) == true) return;
      final granted = await ConnectNotifyPrompt.permission.isGranted();
      if (mounted && !granted) setState(() => _show = true);
    } catch (_) {}
  }

  Future<void> _dismiss() async {
    setState(() => _show = false);
    try {
      (await SharedPreferences.getInstance()).setBool(ConnectNotifyPrompt.dismissedKey, true);
    } catch (_) {}
  }

  Future<void> _enable() async {
    final ok = await ConnectNotifyPrompt.permission.request();
    if (!mounted) return;
    if (ok) {
      setState(() => _show = false);
    } else {
      await _dismiss(); // từ chối thì không hỏi lại
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_show) return const SizedBox.shrink();
    return Container(
      key: const Key('notifyBanner'),
      color: WebPalette.neutral100Xf0fdfa,
      padding: const EdgeInsets.fromLTRB(16, 4, 4, 4),
      child: Row(
        children: [
          BrandSlotIcon.lucide(MobileIconSlots.connectPortalNotifyPrompt, LucideIcons.bellRing, size: 20, color: ConnectStyle.brandDark),
          const SizedBox(width: 10),
          Expanded(child: Text('connect.notify.prompt'.tr(), style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: ConnectStyle.ink))),
          TextButton(key: const Key('notifyEnable'), style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: ConnectStyle.brandDark), onPressed: _enable, child: Text('connect.notify.enable'.tr())),
          IconButton(key: const Key('notifyDismiss'), tooltip: 'connect.common.cancel'.tr(), constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalCommonClose, LucideIcons.x, size: 18), onPressed: _dismiss),
        ],
      ),
    );
  }
}
