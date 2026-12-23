import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_buttons.dart';

import '../connect_test_support.dart';

void main() {
  connectTestSetUpAll();

  Widget host(Widget action) => MaterialApp(home: Scaffold(appBar: AppBar(actions: [action]), body: const SizedBox.expand()));

  testWidgets('nút gọi vùng cá nhân hiện khi máy chủ bật gọi (phía khách)', (tester) async {
    attachFakeCalls(me: 'acc-1', customer: true, enabled: true);
    await tester.pumpWidget(host(personalConnectCallActions(conversationId: 'c1', title: 'Bạn Lan', isGroup: false, expectMe: 'acc-1').first));
    await tester.pump();
    expect(find.byKey(const Key('connectCallAudio')), findsOneWidget);
    expect(find.byKey(const Key('connectCallVideo')), findsOneWidget);
  });

  testWidgets('ẩn nút gọi khi máy chủ tắt gọi (calls/config.enabled = false)', (tester) async {
    attachFakeCalls(me: 'acc-1', customer: true, enabled: false);
    await tester.pumpWidget(host(personalConnectCallActions(conversationId: 'c1', title: 'Bạn Lan', isGroup: false, expectMe: 'acc-1').first));
    await tester.pump();
    expect(find.byKey(const Key('connectCallAudio')), findsNothing);
    expect(find.byKey(const Key('connectCallVideo')), findsNothing);
  });
}
