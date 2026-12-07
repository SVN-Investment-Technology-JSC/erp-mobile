import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Bộ đếm gỡ lỗi (chỉ hoạt động ở chế độ debug): số lần polling mỗi phút theo tên, để kiểm tra tiết kiệm pin.
/// Mỗi phút in một dòng tổng hợp ra log (`[Polling] ...`); test đọc qua [perMinute].
class PollingStats {
  PollingStats._();

  static final Map<String, List<DateTime>> _ticks = {};
  static DateTime? _lastReport;

  /// Ghi nhận một lần chạy của bộ [name]. Không làm gì ngoài debug.
  static void record(String name, {DateTime? now}) {
    if (!kDebugMode) return;
    final t = now ?? DateTime.now();
    final list = _ticks.putIfAbsent(name, () => <DateTime>[]);
    list.add(t);
    list.removeWhere((e) => t.difference(e) > const Duration(minutes: 1));
    final last = _lastReport;
    if (last == null) {
      _lastReport = t;
    } else if (t.difference(last) >= const Duration(minutes: 1)) {
      _lastReport = t;
      debugPrint('[Polling] ${summary(now: t)}');
    }
  }

  /// Số lần chạy của [name] trong 60 giây gần nhất.
  static int perMinute(String name, {DateTime? now}) {
    final t = now ?? DateTime.now();
    return _ticks[name]?.where((e) => t.difference(e) <= const Duration(minutes: 1)).length ?? 0;
  }

  static String summary({DateTime? now}) {
    final names = _ticks.keys.toList()..sort();
    return names.map((n) => '$n=${perMinute(n, now: now)}/phút').join(', ');
  }

  @visibleForTesting
  static void reset() {
    _ticks.clear();
    _lastReport = null;
  }
}

/// Hẹn giờ lặp biết vòng đời app — thay cho mọi `Timer.periodic` gọi mạng/làm mới dữ liệu.
///
/// - Chỉ chạy khi app ở foreground (`resumed`) và [visible] (màn hình không bị che). Ở nền / màn hình tắt: KHÔNG có
///   Timer nào đang chạy (không đánh thức CPU/radio). Realtime + FCM lo phần còn lại.
/// - Quay lại foreground/hiện lại: nếu đã quá hạn thì chạy bù MỘT lần ngay (không dồn lượt), chưa tới hạn thì chờ phần còn lại.
/// - Lần chạy lỗi (ném ngoại lệ) liên tiếp thì giãn dần: chu kỳ x2, x4... tối đa [maxBackoffFactor]; một lần thành công trả về chu kỳ gốc.
/// - Chu kỳ có thể thay đổi theo thời gian qua [intervalResolver] (vd. dài hơn khi realtime đang nối tốt);
///   gọi [reschedule] (hoặc truyền [rescheduleOn]) khi điều kiện đổi để áp dụng ngay.
/// - Không bao giờ chạy chồng: lần trước chưa xong thì bỏ qua.
class PollingController with WidgetsBindingObserver {
  PollingController({
    required this.name,
    required Duration interval,
    required this.onTick,
    Duration Function()? intervalResolver,
    this.maxBackoffFactor = 8,
    Listenable? rescheduleOn,
    AppLifecycleState? Function()? lifecycleStateProvider,
    DateTime Function()? clock,
  })  : _interval = interval,
        _intervalResolver = intervalResolver,
        _rescheduleOn = rescheduleOn,
        _lifecycleStateProvider = lifecycleStateProvider ?? _defaultState,
        _clock = clock ?? DateTime.now;

  /// Tên dùng cho bộ đếm gỡ lỗi.
  final String name;
  final FutureOr<void> Function() onTick;
  final int maxBackoffFactor;

  final Duration _interval;
  final Duration Function()? _intervalResolver;
  final Listenable? _rescheduleOn;
  final AppLifecycleState? Function() _lifecycleStateProvider;
  final DateTime Function() _clock;

  Timer? _timer;
  bool _started = false;
  bool _visible = true;
  bool _foreground = true;
  bool _observing = false;
  bool _inFlight = false;
  bool _disposed = false;
  int _failures = 0;
  DateTime? _lastTickAt;

  static AppLifecycleState? _defaultState() {
    try {
      return WidgetsBinding.instance.lifecycleState;
    } catch (_) {
      return null;
    }
  }

  bool get isStarted => _started;
  bool get isRunning => _timer != null;
  int get consecutiveFailures => _failures;

  /// Chu kỳ hiệu lực hiện tại (đã tính giãn khi lỗi).
  Duration get effectiveInterval {
    final base = _intervalResolver?.call() ?? _interval;
    if (_failures == 0) return base;
    final factor = math.min(math.pow(2, _failures).toInt(), maxBackoffFactor);
    return base * factor;
  }

  /// Màn hình có đang hiển thị không (đặt từ `TickerMode.valuesOf(context).enabled` hoặc `RouteAware`). Ẩn thì tạm dừng, hiện lại thì chạy bù.
  bool get visible => _visible;
  set visible(bool value) {
    if (_visible == value) return;
    _visible = value;
    _sync();
  }

  /// Bắt đầu. [immediate] = chạy một lần ngay (mặc định không: nơi gọi thường đã tự tải lần đầu).
  void start({bool immediate = false}) {
    if (_disposed || _started) return;
    _started = true;
    _foreground = _isForeground();
    if (!_observing) {
      _observing = true;
      WidgetsBinding.instance.addObserver(this);
      _rescheduleOn?.addListener(reschedule);
    }
    // Coi như vừa tải xong lúc bắt đầu để không chạy bù thừa.
    _lastTickAt = immediate ? null : _clock();
    _sync();
  }

  void stop() {
    _started = false;
    _failures = 0;
    _cancelTimer();
    if (_observing) {
      _observing = false;
      WidgetsBinding.instance.removeObserver(this);
      _rescheduleOn?.removeListener(reschedule);
    }
  }

  void dispose() {
    stop();
    _disposed = true;
  }

  /// Chu kỳ đã đổi (vd. realtime nối/mất): tính lại mốc chạy kế tiếp.
  void reschedule() {
    if (_disposed || !_started) return;
    if (_timer != null) {
      _cancelTimer();
      _sync(forceSchedule: true);
    }
  }

  /// Gọi khi vừa tải dữ liệu bằng đường khác (kéo để làm mới, tín hiệu realtime...) để khỏi chạy thừa ngay sau đó.
  void markFresh() {
    _lastTickAt = _clock();
    if (_timer != null) reschedule();
  }

  bool _isForeground() {
    final s = _lifecycleStateProvider();
    return s == null || s == AppLifecycleState.resumed;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final fg = state == AppLifecycleState.resumed;
    if (fg == _foreground) return;
    _foreground = fg;
    _sync();
  }

  void _cancelTimer() {
    _timer?.cancel();
    _timer = null;
  }

  void _sync({bool forceSchedule = false}) {
    if (_disposed) return;
    final canRun = _started && _visible && _foreground;
    if (!canRun) {
      _cancelTimer();
      return;
    }
    if (_timer != null && !forceSchedule) return;
    _scheduleNext();
  }

  /// Chờ phần còn lại của chu kỳ tính từ lần chạy gần nhất; đã quá hạn thì chạy bù ngay (một lần).
  void _scheduleNext() {
    _cancelTimer();
    final last = _lastTickAt;
    final interval = effectiveInterval;
    var wait = interval;
    if (last == null) {
      wait = Duration.zero;
    } else {
      final elapsed = _clock().difference(last);
      wait = elapsed >= interval ? Duration.zero : interval - elapsed;
    }
    _timer = Timer(wait, _fire);
  }

  Future<void> _fire() async {
    _timer = null;
    if (_disposed || !_started || !_visible || !_foreground) return;
    if (_inFlight) {
      _scheduleNext();
      return;
    }
    _inFlight = true;
    _lastTickAt = _clock();
    PollingStats.record(name, now: _lastTickAt);
    try {
      await onTick();
      _failures = 0;
    } catch (e) {
      _failures = math.min(_failures + 1, 10);
      if (kDebugMode) debugPrint('[Polling] $name lỗi (lần $_failures): $e');
    } finally {
      _inFlight = false;
    }
    if (_disposed || !_started) return;
    _lastTickAt = _clock();
    if (_visible && _foreground && _timer == null) _scheduleNext();
  }
}

/// Gắn [PollingController.visible] theo `TickerMode` của cây widget (route bị che / tab ẩn thì `TickerMode` tắt).
/// Gọi trong `didChangeDependencies()` của State.
void syncPollingVisibility(PollingController controller, BuildContext context) {
  controller.visible = TickerMode.valuesOf(context).enabled;
}
