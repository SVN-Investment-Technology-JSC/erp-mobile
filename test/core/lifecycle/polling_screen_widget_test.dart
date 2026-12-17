import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/lifecycle/polling_controller.dart';

/// Màn đại diện cho mẫu dùng trong app: tải định kỳ, tắt khi app ở nền hoặc khi bị route khác che.
class _PollingScreen extends StatefulWidget {
  const _PollingScreen({required this.onPoll, required this.clock});
  final VoidCallback onPoll;
  final DateTime Function() clock;

  @override
  State<_PollingScreen> createState() => _PollingScreenState();
}

class _PollingScreenState extends State<_PollingScreen> {
  late final PollingController _poll;

  @override
  void initState() {
    super.initState();
    _poll = PollingController(name: 'screen', interval: const Duration(seconds: 15), onTick: widget.onPoll, clock: widget.clock)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncPollingVisibility(_poll, context);
  }

  @override
  void dispose() {
    _poll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('màn hình'));
}

void main() {
  testWidgets('màn hình: nền thì dừng, bị route đè thì dừng, rời màn thì huỷ hẳn', (tester) async {
    var n = 0;
    final navKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(navigatorKey: navKey, home: _PollingScreen(onPoll: () => n++, clock: () => tester.binding.clock.now())));

    await tester.pump(const Duration(seconds: 16));
    expect(n, 1, reason: 'đang mở thì vẫn cập nhật đúng chu kỳ');

    // Ra nền: không có lượt nào dù qua rất lâu.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    await tester.pump(const Duration(minutes: 5));
    expect(n, 1);
    // Quay lại: tải bù đúng một lần.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump(const Duration(milliseconds: 10));
    expect(n, 2);

    // Route khác đè lên: màn bên dưới không polling.
    navKey.currentState!.push(MaterialPageRoute<void>(builder: (_) => const Scaffold(body: Text('trên'))));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(minutes: 2));
    expect(n, 2);
    // Quay lại màn: chạy bù một lần.
    navKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(n, 3);

    // Gỡ màn: không còn Timer nào.
    await tester.pumpWidget(const MaterialApp(home: SizedBox()));
    await tester.pump(const Duration(minutes: 2));
    expect(n, 3);
  });
}
