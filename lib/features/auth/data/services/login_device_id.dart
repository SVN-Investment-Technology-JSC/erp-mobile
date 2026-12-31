import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Mã máy khi đăng nhập (header `x-ep-device` của `POST /api/auth/v1/login`): trình duyệt dùng cookie `ep_did`, app gửi mã cài đặt này.
/// Máy chủ chỉ lưu dấu băm ngắn vào nhật ký để nối lần đăng nhập sai với người từng đăng nhập ĐÚNG trên cùng máy.
/// Khoá riêng, không dùng chung mã của push (`push_device_id`, `connect_push_device_id`) và không bị xoá khi đăng xuất.
class LoginDeviceId {
  LoginDeviceId._();

  static const String header = 'x-ep-device';
  static const String prefsKey = 'login_device_id';

  /// Khớp `LOGIN_DEVICE_ID_PATTERN` của máy chủ.
  static final RegExp pattern = RegExp(r'^[A-Za-z0-9_-]{16,64}$');

  static String? _cached;

  /// Mã của máy (tạo một lần rồi giữ). Không bao giờ ném lỗi: không đọc/ghi được kho thì vẫn dùng một mã trong phiên để không chặn đăng nhập.
  static Future<String> get() async {
    final cached = _cached;
    if (cached != null) return cached;
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(prefsKey);
      if (saved != null && pattern.hasMatch(saved)) return _cached = saved;
      final id = _generate();
      await prefs.setString(prefsKey, id);
      return _cached = id;
    } catch (e) {
      debugPrint('[LoginDeviceId] $e');
      return _cached = _generate();
    }
  }

  /// 16 byte ngẫu nhiên → base64url không đệm (22 ký tự), như mã máy chủ cấp cho trình duyệt.
  static String _generate() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    return base64Url.encode(bytes).replaceAll('=', '');
  }

  @visibleForTesting
  static void resetForTest() => _cached = null;
}
