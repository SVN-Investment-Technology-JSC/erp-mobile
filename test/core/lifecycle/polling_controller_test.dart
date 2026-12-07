import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/lifecycle/polling_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  // Đồng hồ giả bám theo thời gian của `tester.pump` (FakeAsync) nên dùng clock của binding.
  testWidgets('chạy theo chu kỳ khi ở foreground', (tester) async {
    var n = 0;
    final p = PollingController(name: 't1', interval: const Duration(seconds: 10), onTick: () => n++, clock: () => tester.binding.clock.now());
    p.start();
    await tester.pump(const Duration(seconds: 9));
    expect(n, 0);
    await tester.pump(const Duration(seconds: 2));
    expect(n, 1);
    await tester.pump(const Duration(seconds: 10));
    expect(n, 2);
    p.dispose();
  });

  testWidgets('ở nền không có Timer; quay lại chạy bù đúng MỘT lần', (tester) async {
    var n = 0;
    final p = PollingController(name: 't2', interval: const Duration(seconds: 10), onTick: () => n++, clock: () => tester.binding.clock.now());
    p.start();
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    expect(p.isRunning, isFalse);
    await tester.pump(const Duration(minutes: 10));
    expect(n, 0);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 1));
    expect(n, 1, reason: 'chạy bù một lần, không dồn 60 lượt');
    await tester.pump(const Duration(seconds: 10));
    expect(n, 2);
    p.dispose();
  });

  testWidgets('inactive thoáng qua không gây chạy thừa', (tester) async {
    var n = 0;
    final p = PollingController(name: 't3', interval: const Duration(seconds: 10), onTick: () => n++, clock: () => tester.binding.clock.now());
    p.start();
    await tester.pump(const Duration(seconds: 4));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(seconds: 1));
    expect(n, 0);
    await tester.pump(const Duration(seconds: 6));
    expect(n, 1);
    p.dispose();
  });

  testWidgets('ẩn màn hình thì tạm dừng, hiện lại thì chạy bù', (tester) async {
    var n = 0;
    final p = PollingController(name: 't4', interval: const Duration(seconds: 10), onTick: () => n++, clock: () => tester.binding.clock.now());
    p.start();
    p.visible = false;
    expect(p.isRunning, isFalse);
    await tester.pump(const Duration(seconds: 60));
    expect(n, 0);
    p.visible = true;
    await tester.pump(const Duration(milliseconds: 1));
    expect(n, 1);
    p.dispose();
  });

  testWidgets('lỗi liên tiếp thì giãn chu kỳ (backoff) và thành công thì trở lại', (tester) async {
    var n = 0;
    var fail = true;
    final p = PollingController(
      name: 't5',
      interval: const Duration(seconds: 10),
      maxBackoffFactor: 4,
      clock: () => tester.binding.clock.now(),
      onTick: () {
        n++;
        if (fail) throw Exception('mạng lỗi');
      },
    );
    p.start();
    await tester.pump(const Duration(seconds: 10));
    expect(n, 1);
    expect(p.effectiveInterval, const Duration(seconds: 20));
    await tester.pump(const Duration(seconds: 19));
    expect(n, 1);
    await tester.pump(const Duration(seconds: 2));
    expect(n, 2);
    expect(p.effectiveInterval, const Duration(seconds: 40));
    await tester.pump(const Duration(seconds: 40));
    expect(n, 3);
    expect(p.effectiveInterval, const Duration(seconds: 40), reason: 'chặn trần 4x');
    fail = false;
    await tester.pump(const Duration(seconds: 40));
    expect(n, 4);
    expect(p.consecutiveFailures, 0);
    expect(p.effectiveInterval, const Duration(seconds: 10));
    p.dispose();
  });

  testWidgets('chu kỳ đổi theo điều kiện (realtime nối/mất) áp dụng ngay khi reschedule', (tester) async {
    var n = 0;
    final connected = ValueNotifier<bool>(true);
    final p = PollingController(
      name: 't6',
      interval: const Duration(seconds: 20),
      intervalResolver: () => connected.value ? const Duration(seconds: 80) : const Duration(seconds: 20),
      rescheduleOn: connected,
      clock: () => tester.binding.clock.now(),
      onTick: () => n++,
    );
    p.start();
    await tester.pump(const Duration(seconds: 30));
    expect(n, 0);
    connected.value = false; // socket mất -> rút ngắn, đã quá 20 giây nên chạy ngay
    await tester.pump(const Duration(milliseconds: 1));
    expect(n, 1);
    p.dispose();
  });

  testWidgets('stop/dispose huỷ hẳn Timer và bỏ observer', (tester) async {
    var n = 0;
    final p = PollingController(name: 't7', interval: const Duration(seconds: 5), onTick: () => n++, clock: () => tester.binding.clock.now());
    p.start();
    p.dispose();
    expect(p.isRunning, isFalse);
    await tester.pump(const Duration(minutes: 1));
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(minutes: 1));
    expect(n, 0);
  });

  testWidgets('không chạy chồng khi lần trước chưa xong', (tester) async {
    var n = 0;
    final p = PollingController(
      name: 't8',
      interval: const Duration(seconds: 5),
      clock: () => tester.binding.clock.now(),
      onTick: () async {
        n++;
        await Future<void>.delayed(const Duration(seconds: 12));
      },
    );
    p.start();
    await tester.pump(const Duration(seconds: 5));
    expect(n, 1);
    await tester.pump(const Duration(seconds: 11));
    expect(n, 1);
    await tester.pump(const Duration(seconds: 6));
    expect(n, 2);
    p.dispose();
    await tester.pump(const Duration(seconds: 13)); // để lần chạy dở kết thúc
  });

  testWidgets('bộ đếm gỡ lỗi PollingStats ghi số lần mỗi phút', (tester) async {
    PollingStats.reset();
    final p = PollingController(name: 'dem', interval: const Duration(seconds: 10), onTick: () {}, clock: () => tester.binding.clock.now());
    p.start();
    await tester.pump(const Duration(seconds: 31));
    expect(PollingStats.perMinute('dem', now: tester.binding.clock.now()), 3);
    p.dispose();
  });
}
