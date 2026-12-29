import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Phần native của thông báo mà plugin `flutter_local_notifications` không làm được (kênh `ep_notify/native`, iOS: `AppDelegate.swift`):
///  - gỡ thông báo do APNs/FCM tự hiện trên iPhone theo `apns-collapse-id` / `thread-id` (plugin chỉ gỡ được thông báo app tự hiện, theo mã số);
///  - đặt số trên icon app iPhone (máy chủ gửi `badge: 1` cố định nên app phải tự đặt lại theo số chưa đọc thật).
/// Android không cần (plugin gỡ được theo thẻ; số trên icon do launcher đếm thông báo đang hiện): mọi hàm là no-op. Lỗi / chưa có kênh: bỏ qua.
class NativeNotificationBridge {
  NativeNotificationBridge._();

  static const MethodChannel _channel = MethodChannel('ep_notify/native');

  /// Thay được khi test (mặc định: chỉ iOS).
  @visibleForTesting
  static bool Function() supported = () => !kIsWeb && Platform.isIOS;

  /// Gỡ thông báo đã hiện có `identifier` hoặc `thread-id` nằm trong [keys] (thẻ chat theo cuộc).
  static Future<void> removeDelivered(Iterable<String> keys) async {
    final list = [for (final k in keys) if (k.trim().isNotEmpty) k.trim()];
    if (list.isEmpty || !supported()) return;
    try {
      await _channel.invokeMethod<void>('removeDelivered', {'keys': list});
    } catch (e) {
      debugPrint('[NativeNotificationBridge] removeDelivered failed: $e');
    }
  }

  /// Đặt số trên icon app (0 = xoá số).
  static Future<void> setBadge(int count) async {
    if (!supported()) return;
    try {
      await _channel.invokeMethod<void>('setBadge', {'count': count < 0 ? 0 : count});
    } catch (e) {
      debugPrint('[NativeNotificationBridge] setBadge failed: $e');
    }
  }
}
