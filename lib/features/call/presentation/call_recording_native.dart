import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Ghi được những gì trên nền tảng này.
enum CallRecordingCapability {
  /// Không ghi được (nền tảng khác, hoặc thư viện gọi không cho móc vào luồng âm thanh).
  none,

  /// Chỉ ghi được mic của mình.
  micOnly,

  /// Ghi được mic của mình + tiếng mọi người khác, trộn thành một tệp.
  both,
}

/// Kết quả khi dừng ghi.
class CallRecordingFile {
  const CallRecordingFile({required this.path, required this.bytes, required this.duration});

  final String path;
  final int bytes;
  final Duration duration;
}

/// Kênh native `ep_call/recording` (Android: `CallRecording.kt`, iOS: `AppDelegate.swift` lớp `EpCallRecorder`). Móc vào
/// đường âm thanh của WebRTC (mẫu PCM mic + mẫu đang phát ra loa = tiếng mọi người khác đã trộn), trộn, mã hoá AAC vào `.m4a`.
/// Không cần quyền mới ngoài micro (đã có cho cuộc gọi), không dùng chiếu màn hình.
class CallRecordingNative {
  CallRecordingNative._();

  static const MethodChannel _channel = MethodChannel('ep_call/recording');

  static bool get _mobile => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  static Future<CallRecordingCapability> capability() async {
    if (!_mobile) return CallRecordingCapability.none;
    try {
      final mode = await _channel.invokeMethod<String>('capability');
      switch (mode) {
        case 'both':
          return CallRecordingCapability.both;
        case 'mic':
          return CallRecordingCapability.micOnly;
        default:
          return CallRecordingCapability.none;
      }
    } catch (e) {
      debugPrint('[CallRecording] capability: $e');
      return CallRecordingCapability.none;
    }
  }

  /// Bắt đầu ghi vào [path] (`.m4a`). Ném lỗi (`PlatformException`) nếu không mở được bộ ghi.
  static Future<void> start({required String path, required bool micOn}) =>
      _channel.invokeMethod<void>('start', {'path': path, 'micOn': micOn});

  /// Mic của mình đang bật hay tắt: tắt thì bản ghi không lấy tiếng mic (tôn trọng nút tắt micro).
  static Future<void> setMic(bool on) async {
    try {
      await _channel.invokeMethod<void>('setMic', {'on': on});
    } catch (e) {
      debugPrint('[CallRecording] setMic: $e');
    }
  }

  /// Dừng, đóng tệp. `null` nếu không có gì được ghi.
  static Future<CallRecordingFile?> stop() async {
    final raw = await _channel.invokeMapMethod<String, Object?>('stop');
    final path = raw?['path'] as String?;
    if (raw == null || path == null || path.isEmpty) return null;
    return CallRecordingFile(
      path: path,
      bytes: (raw['bytes'] as num?)?.toInt() ?? 0,
      duration: Duration(milliseconds: (raw['durationMs'] as num?)?.toInt() ?? 0),
    );
  }

  /// Android: hộp "Lưu dưới dạng" của hệ thống (SAF `ACTION_CREATE_DOCUMENT`), chép tệp [path] vào nơi người dùng chọn.
  /// Trả `saved` / `cancelled`; lỗi thì ném.
  static Future<String> saveAs({required String path, required String name, String mime = 'audio/mp4'}) async {
    final result = await _channel.invokeMethod<String>('saveAs', {'path': path, 'name': name, 'mime': mime});
    return result ?? 'cancelled';
  }
}
