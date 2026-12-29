import 'dart:async';

import 'package:flutter/widgets.dart';

import 'native_notification_bridge.dart';

/// Số trên icon app = tin chưa đọc thật (cùng số với bong bóng chat): chat nội bộ + chat với khách phía nhân viên, hoặc tổng tin chưa đọc của
/// app khách. Máy chủ gửi `badge: 1` cố định trong gói APNs nên iPhone chỉ hiện "1" và không bao giờ tự về 0: app đặt lại mỗi khi số đổi
/// (đọc ở máy này, đọc ở web/trợ lý, tin mới tới khi app mở, mở lại app). Android: launcher tự đếm thông báo đang hiện (đã gỡ khi đọc).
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

  /// Gắn một lần lúc khởi động app.
  static void bind() {
    if (_bound) return;
    _bound = true;
    internal.addListener(_schedule);
    customers.addListener(_schedule);
    customerApp.addListener(_schedule);
    // Ở nền, gói APNs đặt số "1": quay lại app thì đặt lại theo số thật (kể cả khi số không đổi).
    try {
      _lifecycle = AppLifecycleListener(onResume: refresh);
    } catch (_) {}
    _schedule();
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
    internal.value = 0;
    customers.value = 0;
    customerApp.value = 0;
  }
}
