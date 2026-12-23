import 'dart:async';

import 'package:flutter/foundation.dart';

/// Pha của luồng "nhấn giữ 🎤 để ghi âm" một tin nhắn thoại.
enum VoiceRecordPhase {
  /// Chưa ghi.
  idle,

  /// Đang xin quyền micro (chưa ghi).
  requesting,

  /// Đang ghi âm.
  recording,

  /// Đang dừng / huỷ (chờ plugin trả tệp).
  finishing,
}

/// Một đoạn ghi âm đã xong (đường dẫn tệp m4a/aac trên máy + độ dài).
class VoiceRecording {
  const VoiceRecording({required this.path, required this.duration});
  final String path;
  final Duration duration;
}

/// Thiết bị ghi âm — bọc gói `record` để [VoiceRecorderController] (máy trạng thái) test được mà không cần plugin.
/// Thiết bị TỰ chọn đường dẫn tệp tạm; [stop] trả đường dẫn tệp đã ghi.
abstract class VoiceRecorderDevice {
  /// Có quyền micro không (xin nếu chưa). Lỗi/từ chối → false.
  Future<bool> hasPermission();

  /// Bắt đầu ghi (m4a/aac) vào tệp tạm do thiết bị tự chọn.
  Future<void> start();

  /// Dừng ghi; trả đường dẫn tệp đã ghi (null nếu lỗi).
  Future<String?> stop();

  /// Huỷ ghi và bỏ tệp.
  Future<void> cancel();

  Future<void> dispose();
}

/// Máy trạng thái "nhấn giữ để ghi âm": xin quyền → ghi → (thả) dừng & trả đoạn ghi, hoặc (vuốt) huỷ.
///
/// Thuần logic (không phụ thuộc plugin/giao diện): nhận [VoiceRecorderDevice] và một đồng hồ [clock] (test tiêm được).
/// Giao diện nghe [phase]/[elapsed] để vẽ đồng hồ đếm giây và nút huỷ.
class VoiceRecorderController extends ChangeNotifier {
  VoiceRecorderController({
    required VoiceRecorderDevice device,
    DateTime Function()? clock,
    this.minDuration = const Duration(milliseconds: 700),
    this.maxDuration = const Duration(minutes: 5),
    this.onPermissionDenied,
  })  : _device = device,
        _now = clock ?? DateTime.now;

  final VoiceRecorderDevice _device;
  final DateTime Function() _now;

  /// Ghi ngắn hơn mức này coi như lỡ tay (không gửi).
  final Duration minDuration;

  /// Trần độ dài một tin thoại.
  final Duration maxDuration;

  /// Gọi khi người dùng từ chối quyền micro (giao diện báo nhẹ, không chặn).
  final VoidCallback? onPermissionDenied;

  VoiceRecordPhase _phase = VoiceRecordPhase.idle;
  VoiceRecordPhase get phase => _phase;

  bool get isActive => _phase == VoiceRecordPhase.recording || _phase == VoiceRecordPhase.requesting;
  bool get isRecording => _phase == VoiceRecordPhase.recording;

  DateTime? _startedAt;

  /// Người dùng thả tay/huỷ ngay trong lúc còn đang xin quyền: khi quyền về thì không ghi nữa.
  bool _abortRequested = false;
  bool _disposed = false;

  /// Thời lượng đã ghi (0 khi chưa ghi), chặn tại [maxDuration].
  Duration get elapsed {
    final s = _startedAt;
    if (s == null) return Duration.zero;
    final e = _now().difference(s);
    if (e.isNegative) return Duration.zero;
    return e > maxDuration ? maxDuration : e;
  }

  /// Đã chạm trần độ dài (giao diện nên tự dừng và gửi).
  bool get reachedLimit => _startedAt != null && _now().difference(_startedAt!) >= maxDuration;

  /// Nhấn giữ: xin quyền rồi ghi. Từ chối quyền → [onPermissionDenied], về idle, trả false.
  /// Trả true khi đã vào pha ghi.
  Future<bool> start() async {
    if (_phase != VoiceRecordPhase.idle) return false;
    _abortRequested = false;
    _set(VoiceRecordPhase.requesting);

    bool granted;
    try {
      granted = await _device.hasPermission();
    } catch (_) {
      granted = false;
    }
    if (_disposed) return false;
    if (!granted) {
      _set(VoiceRecordPhase.idle);
      onPermissionDenied?.call();
      return false;
    }
    // Người dùng đã thả/huỷ trong lúc xin quyền: không ghi nữa.
    if (_abortRequested) {
      _abortRequested = false;
      _set(VoiceRecordPhase.idle);
      return false;
    }
    try {
      await _device.start();
    } catch (_) {
      if (!_disposed) _set(VoiceRecordPhase.idle);
      return false;
    }
    if (_disposed) {
      unawaited(_device.cancel());
      return false;
    }
    _startedAt = _now();
    _set(VoiceRecordPhase.recording);
    return true;
  }

  /// Thả tay: dừng ghi và trả đoạn ghi. Trả null khi quá ngắn (< [minDuration]), lỗi, đã huỷ, hoặc chưa kịp ghi.
  Future<VoiceRecording?> stop() async {
    if (_phase == VoiceRecordPhase.requesting) {
      _abortRequested = true;
      return null;
    }
    if (_phase != VoiceRecordPhase.recording) return null;
    final duration = elapsed;
    _set(VoiceRecordPhase.finishing);
    String? path;
    try {
      path = await _device.stop();
    } catch (_) {
      path = null;
    }
    _startedAt = null;
    if (!_disposed) _set(VoiceRecordPhase.idle);
    if (path == null || path.isEmpty || duration < minDuration) {
      // Lỡ tay (quá ngắn) hoặc lỗi: bỏ tệp để khỏi rác.
      if (path != null && path.isNotEmpty) unawaited(_device.cancel());
      return null;
    }
    return VoiceRecording(path: path, duration: duration);
  }

  /// Vuốt để huỷ: dừng ghi và bỏ tệp.
  Future<void> cancelRecording() async {
    if (_phase == VoiceRecordPhase.requesting) {
      _abortRequested = true;
      return;
    }
    if (_phase != VoiceRecordPhase.recording) {
      if (_phase != VoiceRecordPhase.idle && !_disposed) _set(VoiceRecordPhase.idle);
      return;
    }
    _set(VoiceRecordPhase.finishing);
    try {
      await _device.cancel();
    } catch (_) {
      // bỏ qua
    }
    _startedAt = null;
    if (!_disposed) _set(VoiceRecordPhase.idle);
  }

  void _set(VoiceRecordPhase p) {
    if (_phase == p) return;
    _phase = p;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_device.dispose());
    super.dispose();
  }
}
