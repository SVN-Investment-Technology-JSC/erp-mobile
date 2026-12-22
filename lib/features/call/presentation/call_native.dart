import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Cầu nối Android nhỏ cho cuộc gọi đến khi app tắt/ở nền (xem `MainActivity.kt`): quyền thông báo toàn màn hình (Android
/// 14+), tối ưu pin, và trả quyền "hiện trên màn hình khoá" khi hết cuộc gọi. Ngoài Android hoặc khi chưa có kênh
/// (thử nghiệm) mọi hàm trả giá trị an toàn, không ném lỗi.
class CallNative {
  CallNative._();

  static const MethodChannel _channel = MethodChannel('ep_call/native');

  static bool get _android => !kIsWeb && Platform.isAndroid;

  /// Giữ màn hình sáng (Android `FLAG_KEEP_SCREEN_ON`, iOS `isIdleTimerDisabled`) trong cuộc gọi/họp.
  static Future<void> setKeepScreenOn(bool on) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _channel.invokeMethod<void>('setKeepScreenOn', {'on': on});
    } catch (e) {
      debugPrint('[CallNative] setKeepScreenOn failed: $e');
    }
  }

  /// Tắt màn hình khi áp tai (cảm biến tiệm cận) trong cuộc gọi thoại nghe bằng loa trong. Android: khoá đánh thức
  /// `PROXIMITY_SCREEN_OFF_WAKE_LOCK`; iOS: `isProximityMonitoringEnabled`.
  static Future<void> setProximity(bool on) async {
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      await _channel.invokeMethod<void>('setProximity', {'on': on});
    } catch (e) {
      debugPrint('[CallNative] setProximity failed: $e');
    }
  }

  /// Android: đã có quyền micro chưa (để bật dịch vụ nền loại micro ngay lúc đang nối — sai quyền thì Android 14 dừng app).
  /// Không rõ / không phải Android: `false`.
  static Future<bool> hasMicPermission() async => await _invoke<bool>('hasMicPermission') ?? false;

  static Future<T?> _invoke<T>(String method) async {
    if (!_android) return null;
    try {
      return await _channel.invokeMethod<T>(method);
    } catch (e) {
      debugPrint('[CallNative] $method failed: $e');
      return null;
    }
  }

  /// Được dùng thông báo toàn màn hình không? (Android 14+ có thể bị thu hồi; trước đó luôn được.) `true` nếu không rõ.
  static Future<bool> canUseFullScreenIntent() async => await _invoke<bool>('canUseFullScreenIntent') ?? true;

  /// Mở trang cài đặt "Thông báo toàn màn hình" của app (Android 14+).
  static Future<void> openFullScreenIntentSettings() => _invoke<void>('openFullScreenIntentSettings');

  /// Đã cấp "Hiển thị trên ứng dụng khác" chưa (để tự mở màn cuộc gọi đến khi đang dùng app khác)? `true` nếu không rõ.
  static Future<bool> canDrawOverlays() async => await _invoke<bool>('canDrawOverlays') ?? true;

  /// Mở trang cài đặt "Hiển thị trên ứng dụng khác" của app.
  static Future<void> openOverlaySettings() => _invoke<void>('openOverlaySettings');

  /// App đã được miễn tối ưu pin chưa? `true` nếu không rõ (không nhắc oan).
  static Future<bool> isIgnoringBatteryOptimizations() async => await _invoke<bool>('isIgnoringBatteryOptimizations') ?? true;

  /// Mở danh sách "Tối ưu hoá pin" của hệ thống để người dùng chọn Không tối ưu cho app.
  static Future<void> openBatterySettings() => _invoke<void>('openBatterySettings');

  /// Mở trang cài đặt thông báo của app.
  static Future<void> openAppNotificationSettings() => _invoke<void>('openAppNotificationSettings');

  /// Mở trang quyền riêng của hãng máy (Xiaomi/Oppo/Vivo/Huawei...: màn hình khoá, cửa sổ bật lên, tự khởi động).
  static Future<void> openOemCallSettings() => _invoke<void>('openOemCallSettings');

  /// Mở trang "Thông tin ứng dụng" của hệ thống (pin, quyền, tự khởi động tuỳ máy).
  static Future<void> openAppDetails() => _invoke<void>('openAppDetails');

  /// Hết cuộc gọi: bỏ cờ "hiện trên màn hình khoá / bật màn hình" của Activity.
  static Future<void> releaseLockScreen() => _invoke<void>('releaseLockScreen');

  /// Đang trong / đang vào cuộc gọi (Android): Activity GIỮ cờ hiện trên màn hình khoá cả khi màn hình tắt giữa cuộc (áp tai,
  /// bấm nút nguồn) — bật lại thì thấy ngay màn cuộc gọi như Zalo, không bị màn hình khoá che và bắt mở khoá.
  static Future<void> setCallActive(bool on) async {
    if (!_android) return;
    try {
      await _channel.invokeMethod<void>('setCallActive', {'on': on});
    } catch (e) {
      debugPrint('[CallNative] setCallActive failed: $e');
    }
  }
}
