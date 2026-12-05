import 'call_push_logic.dart';

/// Hộp thư giữa nơi nhận sự kiện bấm thông báo cuộc gọi (khởi động app, `flutter_local_notifications`, FCM) và
/// `CallService` (chỉ có bộ điều khiển sau khi đăng nhập): giữ ý định mới nhất tới khi có người nhận.
class CallLaunchInbox {
  CallLaunchInbox._();

  static CallLaunchIntent? _pending;
  static void Function(CallLaunchIntent intent)? _listener;

  /// Gửi một ý định; đã có người nghe thì giao ngay, chưa thì giữ lại.
  static void put(CallLaunchIntent intent) {
    final listener = _listener;
    if (listener != null) {
      listener(intent);
    } else {
      _pending = intent;
    }
  }

  /// Đăng ký người nghe (đặt `null` để bỏ).
  static void listen(void Function(CallLaunchIntent intent)? listener) => _listener = listener;

  /// Lấy và xoá ý định đang giữ.
  static CallLaunchIntent? take() {
    final p = _pending;
    _pending = null;
    return p;
  }

  static CallLaunchIntent? get pending => _pending;
}
