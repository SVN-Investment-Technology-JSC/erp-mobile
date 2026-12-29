import 'dart:io' show Platform;
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:livekit_client/livekit_client.dart';

import '../domain/call_audio_logic.dart';

/// Theo dõi tai nghe có dây/Bluetooth (danh sách thiết bị phát của WebRTC) để nút Loa ngoài hiển thị đúng đường âm thanh.
/// Có tai nghe thì LiveKit ưu tiên tai nghe (không ép loa ngoài), nút hiện "tai nghe".
class CallHeadsetWatcher {
  CallHeadsetWatcher._();

  static final ValueNotifier<CallHeadsetKind> headset = ValueNotifier(CallHeadsetKind.none);
  static StreamSubscription<List<MediaDevice>>? _sub;
  static DateTime? _lastRefresh;
  static final bool _underTest = !kIsWeb && Platform.environment.containsKey('FLUTTER_TEST');

  /// Bắt đầu theo dõi (gọi nhiều lần không sao, kể cả trong build), đọc lại danh sách tối đa mỗi 3 giây một lần.
  static void ensureStarted() {
    // Chạy test (không có plugin WebRTC): không đọc thiết bị, giữ "không có tai nghe".
    if (kIsWeb || _underTest) return;
    try {
      _sub ??= Hardware.instance.onDeviceChange.stream.listen(_update);
    } catch (e) {
      debugPrint('[CallHeadset] listen failed: $e');
    }
    final now = DateTime.now();
    if (_lastRefresh != null && now.difference(_lastRefresh!) < const Duration(seconds: 3)) return;
    _lastRefresh = now;
    unawaited(refresh());
  }

  /// Ngừng theo dõi khi hết cuộc gọi (bộ nghe thiết bị không cần sống khi không gọi); lần sau [ensureStarted] mở lại.
  static void stop() {
    final sub = _sub;
    _sub = null;
    _lastRefresh = null;
    if (sub != null) unawaited(sub.cancel());
  }

  static Future<void> refresh() async {
    try {
      _update(await Hardware.instance.audioOutputs());
    } catch (e) {
      debugPrint('[CallHeadset] enumerate failed: $e');
    }
  }

  static void _update(List<MediaDevice> devices) {
    headset.value = connectedHeadset(devices
        .where((d) => d.kind == 'audiooutput')
        .map((d) => CallAudioOutput(deviceId: d.deviceId, groupId: d.groupId ?? '', label: d.label)));
  }
}
