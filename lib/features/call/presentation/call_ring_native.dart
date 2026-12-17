import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../domain/call_push_logic.dart';

/// Cầu nối tới plugin nội bộ `ep_call_ring` (Android, `packages/ep_call_ring`): thông báo cuộc gọi đến kiểu điện thoại
/// (`Notification.CallStyle` trên Android 12+, nhạc chuông hệ thống lặp + rung, toàn màn hình khi máy khoá) và chuông/rung khi
/// app đang mở. Dùng được ở cả isolate nền FCM. Ngoài Android hoặc plugin lỗi: trả `false` để bên gọi dùng đường cũ.
class CallRingNative {
  CallRingNative._();

  static const MethodChannel _channel = MethodChannel('ep_call/ring');

  static bool get supported => !kIsWeb && Platform.isAndroid;

  /// Hiện thông báo cuộc gọi đến. [payload]: chuỗi `CallNotificationPayload` (đọc lại khi người dùng bấm).
  static Future<bool> showIncoming({
    required String payload,
    required String title,
    required String body,
    required String caller,
    required bool video,
    required Duration ringFor,
  }) async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('showIncoming', {
            'payload': payload,
            'title': title,
            'body': body,
            'caller': caller,
            'video': video,
            'timeoutMs': ringFor.inMilliseconds,
            'showActionId': kCallActionShow,
            'acceptActionId': kCallActionAccept,
            'declineActionId': kCallActionDecline,
          }) ??
          false;
    } catch (e) {
      debugPrint('[CallRingNative] showIncoming failed: $e');
      return false;
    }
  }

  static Future<void> cancelIncoming() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('cancelIncoming');
    } catch (_) {}
  }

  /// Chuông (nhạc chuông của máy, luồng chuông) + rung lặp, theo chế độ chuông của máy. `false` nếu không làm được.
  static Future<bool> startRinging() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('startRinging') ?? false;
    } catch (e) {
      debugPrint('[CallRingNative] startRinging failed: $e');
      return false;
    }
  }

  static Future<void> stopRinging() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('stopRinging');
    } catch (_) {}
  }

  /// Tình trạng thông báo của máy: `sdk`, `manufacturer`, `notificationsEnabled`, `channelImportance` (-1 = kênh chưa tạo),
  /// `canUseFullScreenIntent`. `null` nếu không đọc được.
  static Future<Map<String, Object?>?> status() async {
    if (!supported) return null;
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>('status');
      return raw?.map((key, value) => MapEntry(key.toString(), value));
    } catch (e) {
      debugPrint('[CallRingNative] status failed: $e');
      return null;
    }
  }
}
