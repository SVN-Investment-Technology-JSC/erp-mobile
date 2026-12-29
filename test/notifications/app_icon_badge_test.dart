import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/notifications/data/services/app_icon_badge.dart';
import 'package:power_quality_analysis/features/notifications/data/services/native_notification_bridge.dart';

/// Số trên icon app (iPhone: máy chủ gửi `badge: 1` cố định nên app tự đặt lại) và nhịp tải bù khi socket của khách nối lại.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('AppIconBadge', () {
    late List<int> applied;

    setUp(() {
      AppIconBadge.debugReset();
      applied = [];
      AppIconBadge.apply = (n) async => applied.add(n);
      AppIconBadge.debounce = const Duration(milliseconds: 5);
    });

    tearDown(() {
      AppIconBadge.debugReset();
      AppIconBadge.apply = NativeNotificationBridge.setBadge;
    });

    Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('cộng chat nội bộ + tin khách (phía nhân viên) + app khách; gom nhịp, chỉ đặt khi số đổi', () async {
      AppIconBadge.bind();
      await tick();
      expect(applied, [0]);
      AppIconBadge.internal.value = 3;
      AppIconBadge.customers.value = 2;
      await tick();
      expect(applied, [0, 5], reason: 'hai lần đổi liền nhau: một lần đặt');
      AppIconBadge.customers.value = 2;
      await tick();
      expect(applied, [0, 5], reason: 'không đổi: không gọi lại');
      AppIconBadge.internal.value = 0;
      AppIconBadge.customers.value = 0;
      await tick();
      expect(applied.last, 0, reason: 'đọc hết (ở máy này hay web): icon về 0');
    });

    test('quay lại app: đặt lại kể cả khi số không đổi (gói APNs ở nền đã đặt "1")', () async {
      AppIconBadge.bind();
      AppIconBadge.customerApp.value = 4;
      await tick();
      expect(applied.last, 4);
      final before = applied.length;
      AppIconBadge.refresh();
      await tick();
      expect(applied.length, before + 1);
      expect(applied.last, 4);
    });

    test('đăng xuất: về 0', () async {
      AppIconBadge.bind();
      AppIconBadge.internal.value = 7;
      await tick();
      AppIconBadge.reset();
      await tick();
      expect(applied.last, 0);
    });
  });

  group('NativeNotificationBridge', () {
    test('ngoài iPhone (và khi chưa có kênh native) không gọi gì, không lỗi', () async {
      NativeNotificationBridge.supported = () => false;
      await NativeNotificationBridge.removeDelivered(['ep-chat-c:a']);
      await NativeNotificationBridge.setBadge(3);
      NativeNotificationBridge.supported = () => true;
      // Kênh chưa đăng ký trong test: lỗi được nuốt.
      await NativeNotificationBridge.removeDelivered(['ep-chat-c:a']);
      await NativeNotificationBridge.setBadge(-1);
      NativeNotificationBridge.supported = () => false;
    });
  });

  group('socket của khách nối lại', () {
    test('lần nối đầu không tải bù; mỗi lần nối lại thì có', () {
      final gate = ConnectReconnectGate();
      expect(gate.connected(), isFalse);
      expect(gate.connected(), isTrue);
      expect(gate.connected(), isTrue);
    });

    test('nhịp tải bù là sự kiện "hội thoại đổi" không mã: danh sách và khung chat đang mở tải lại', () {
      final e = connectResyncEvent(tenantCode: 'demo');
      expect(e.kind, ConnectEventKind.conversation);
      expect(e.conversationId, isEmpty);
      expect(e.tenantCode, 'demo');
    });
  });
}
