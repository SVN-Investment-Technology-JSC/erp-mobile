import 'dart:async';

import 'package:flutter/widgets.dart';

import 'native_notification_bridge.dart';

/// Số trên icon app = tin chưa đọc thật (cùng số với bong bóng chat): chat nội bộ + chat với khách phía nhân viên, hoặc tổng tin chưa đọc của
/// app khách. App đặt lại mỗi khi số đổi (đọc ở máy này, đọc ở web/trợ lý, tin mới tới khi app mở, mở lại app). Máy chủ mới gửi số thật trong
/// gói đẩy (`aps.badge` / `data.badge`, cả gói im lặng `chat.badge`): khi app ở nền iPhone tự đặt số đó ([notePushed] ghi nhận), app mở thì số
/// của app là chuẩn. Đọc ở nơi khác lúc app ở nền (gói `chat.read`): [resync] tải lại số rồi đặt. Android: launcher tự đếm thông báo đang hiện
/// (đã gỡ khi đọc).
class AppIconBadge {
  AppIconBadge._();

  /// Tổng chưa đọc chat nội bộ (`GET /chat/unread`, [ChatProvider.unreadTotal]).
  static final ValueNotifier<int> internal = ValueNotifier<int>(0);

  /// Tin chưa đọc của khách cộng vào chat (phía nhân viên, [ConnectChatListController.unread]).
  static final ValueNotifier<int> customers = ValueNotifier<int>(0);

  /// Phiên khách (app khách): tổng tin chưa đọc mọi doanh nghiệp trong ví.
  static final ValueNotifier<int> customerApp = ValueNotifier<int>(0);

  /// Thay được khi test.
  @visibleForTesting
  static Future<void> Function(int count) apply = NativeNotificationBridge.setBadge;

  /// Gom các lần đổi liền nhau thành một lần gọi native.
  @visibleForTesting
  static Duration debounce = const Duration(milliseconds: 300);

  static bool _bound = false;
  static Timer? _timer;
  static int? _applied;
  static AppLifecycleListener? _lifecycle;

  static int get total => internal.value + customers.value + customerApp.value;

  /// Nơi tải lại số chưa đọc từ máy chủ (chat nội bộ, khách...), dùng ở [resync]. Mỗi nơi tự đăng ký / gỡ.
  static final List<Future<void> Function()> _reloaders = [];

  static void addReloader(Future<void> Function() reload) {
    if (!_reloaders.contains(reload)) _reloaders.add(reload);
  }

  static void removeReloader(Future<void> Function() reload) => _reloaders.remove(reload);

  /// Thay được khi test: app đang ở trước mặt người dùng (mặc định theo vòng đời của Flutter; chưa biết thì coi như đang mở).
  @visibleForTesting
  static bool Function() foreground = () {
    try {
      final state = WidgetsBinding.instance.lifecycleState;
      return state == null || state == AppLifecycleState.resumed;
    } catch (_) {
      return true;
    }
  };

  /// Gắn một lần lúc khởi động app.
  static void bind() {
    if (_bound) return;
    _bound = true;
    internal.addListener(_schedule);
    customers.addListener(_schedule);
    customerApp.addListener(_schedule);
    // Ở nền, iPhone đặt số theo gói APNs: quay lại app thì tải lại số thật rồi đặt (kể cả khi số không đổi).
    try {
      _lifecycle = AppLifecycleListener(onResume: () => unawaited(resync()));
    } catch (_) {}
    // iPhone đánh thức app ở nền (gói đẩy, VoIP): chưa có số thật, không xoá số máy chủ vừa đặt.
    if (foreground()) _schedule();
  }

  /// Gói đẩy mang số trên icon [badge] (`data.badge`). App đang mở: số của app là chuẩn (tín hiệu realtime giữ đúng), đặt lại theo số của app
  /// (iPhone vừa tự đặt theo gói). App ở nền: iPhone đã tự đặt số của máy chủ, chỉ ghi nhận để lần đổi sau so đúng.
  static void notePushed(int? badge, {bool? inForeground}) {
    if (badge == null) return;
    if (inForeground ?? foreground()) {
      refresh();
      return;
    }
    _timer?.cancel();
    _applied = badge;
  }

  /// Đọc ở nơi khác / quay lại app: tải lại số từ máy chủ ([addReloader]) rồi đặt NGAY (không chờ gom nhịp: ở nền iPhone chỉ cho chạy ít giây).
  /// Không có nơi tải lại thì đặt theo số đang có. Mọi nơi tải lại đều lỗi / quá [timeout]: giữ số đang hiện (có thể là số thật máy chủ vừa đặt,
  /// không đè bằng số cũ của app).
  static Future<void> resync({Duration timeout = const Duration(seconds: 8)}) async {
    final reloaders = List.of(_reloaders);
    if (reloaders.isNotEmpty) {
      var ok = 0;
      try {
        await Future.wait([
          for (final r in reloaders)
            r().then((_) => ok++, onError: (Object _) {}),
        ]).timeout(timeout);
      } catch (_) {}
      if (ok == 0) return;
    }
    _timer?.cancel();
    final n = total;
    _applied = n;
    await apply(n);
  }

  /// Đặt lại số trên icon theo số hiện có, kể cả khi bằng lần đặt trước.
  static void refresh() {
    _applied = null;
    _schedule();
  }

  /// Đăng xuất: về 0 ngay.
  static void reset() {
    internal.value = 0;
    customers.value = 0;
    customerApp.value = 0;
  }

  static void _schedule() {
    _timer?.cancel();
    _timer = Timer(debounce, () {
      final n = total;
      if (n == _applied) return;
      _applied = n;
      unawaited(apply(n));
    });
  }

  @visibleForTesting
  static void debugReset() {
    _timer?.cancel();
    _timer = null;
    _applied = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    if (_bound) {
      internal.removeListener(_schedule);
      customers.removeListener(_schedule);
      customerApp.removeListener(_schedule);
    }
    _bound = false;
    _reloaders.clear();
    internal.value = 0;
    customers.value = 0;
    customerApp.value = 0;
  }
}
