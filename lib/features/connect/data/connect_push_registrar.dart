import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_services.dart';

/// Đăng ký / gỡ thiết bị nhận push của KÊNH KHÁCH (cùng Firebase hiện tại, endpoint riêng qua `ConnectPushRepository`).
/// Không đụng tới đăng ký push ERP: khi phiên là khách, `PushNotificationService.registerDeviceToken` bị chặn.
class ConnectPushRegistrar {
  ConnectPushRegistrar._();
  static final ConnectPushRegistrar instance = ConnectPushRegistrar._();

  static const String _deviceKey = 'connect_push_device_id';
  String? _lastToken;

  /// Đăng ký thêm cùng token (vùng Cá nhân bằng thẻ cá nhân: tin người quen, cuộc gọi cá nhân). Gắn ở `installConnectCustomerIntegration`.
  static Future<void> Function(String token)? afterRegister;

  /// Thay được khi test.
  @visibleForTesting
  String platformName = Platform.isIOS ? 'ios' : 'android';

  Future<String> _deviceId() async {
    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_deviceKey);
    if (id == null || id.isEmpty) {
      id = 'svnc-$platformName-${DateTime.now().millisecondsSinceEpoch}';
      await prefs.setString(_deviceKey, id);
    }
    return id;
  }

  /// Gọi khi có token FCM (lúc khởi động phiên khách và khi token đổi).
  Future<bool> register(String token) async {
    if (token.trim().isEmpty) return false;
    _lastToken = token.trim();
    try {
      final services = ConnectServices.instance..ensureReady();
      await services.push.registerDevice(token: _lastToken!, platform: platformName, deviceId: await _deviceId());
      await _extra(_lastToken!);
      return true;
    } catch (e) {
      debugPrint('[ConnectPush] register failed: $e');
      await _extra(_lastToken!);
      return false;
    }
  }

  Future<void> _extra(String token) async {
    final hook = afterRegister;
    if (hook == null) return;
    try {
      await hook(token);
    } catch (e) {
      debugPrint('[ConnectPush] extra register failed: $e');
    }
  }

  Future<void> unregister() async {
    final token = _lastToken;
    _lastToken = null;
    final services = ConnectServices.instance..ensureReady();
    await services.push.unregisterDevice(deviceId: await _deviceId(), token: token);
  }

  String? get lastToken => _lastToken;
}
