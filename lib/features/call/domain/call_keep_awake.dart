import 'call_controller.dart';

/// Có cần giữ màn hình sáng không: đang đổ chuông nhận, xem trước, đang vào, đang trong cuộc gọi/họp.
/// Hết cuộc (`ended`) hoặc rảnh (`idle`) thì không giữ nữa.
bool callNeedsScreenOn(CallPhase phase, {bool hasIncoming = false}) {
  if (hasIncoming) return true;
  return phase == CallPhase.preview || phase == CallPhase.joining || phase == CallPhase.inCall;
}

/// Giữ sáng theo đếm tham chiếu: nhiều nơi cùng `acquire`, chỉ tắt khi mọi nơi đã `release`.
/// `apply` chỉ được gọi khi trạng thái thật sự đổi (0 -> 1 hoặc 1 -> 0); lỗi của `apply` bị nuốt.
class ScreenAwakeHolder {
  ScreenAwakeHolder(this.apply);

  final Future<void> Function(bool on) apply;
  final Set<Object> _holders = <Object>{};
  bool _applied = false;

  bool get held => _holders.isNotEmpty;
  int get count => _holders.length;

  void acquire(Object owner) {
    _holders.add(owner);
    _sync();
  }

  void release(Object owner) {
    _holders.remove(owner);
    _sync();
  }

  void releaseAll() {
    _holders.clear();
    _sync();
  }

  void _sync() {
    final want = _holders.isNotEmpty;
    if (want == _applied) return;
    _applied = want;
    try {
      apply(want).catchError((Object _) {});
    } catch (_) {}
  }
}
