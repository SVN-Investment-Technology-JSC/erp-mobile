import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_controller.dart' show CallPhase;
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/call_chat_sheet.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';

import 'call_controller_test.dart' show Harness, bob;

/// Chat trong cuộc gọi: tin mới tự xuống cuối khi đang ở cuối; đang cuộn lên thì hiện "Tin mới" (không giật xuống); bàn phím mở vẫn thấy tin cuối;
/// chat chạm trần lưu giữ (300 tin, số tin đứng yên) vẫn xuống cuối khi có tin mới.
int _seq = 0;

void _receive(Harness h, {String text = 'Tin trong cuộc gọi, nội dung đủ dài để chiếm một dòng'}) {
  final i = _seq++;
  h.room!.handlers.onChat(CallChatMessage(id: 'cm$i', from: bob, text: '$text #$i', at: DateTime.utc(2026, 12, 29, 9).add(Duration(seconds: i)).toIso8601String()));
}

Future<Harness> _open(WidgetTester tester, {int count = 45, double width = 390, double scale = 1.0}) async {
  tester.view.physicalSize = Size(width, 760);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final h = Harness();
  await h.acceptIncoming();
  expect(h.controller.phase, CallPhase.inCall);
  for (var i = 0; i < count; i++) {
    _receive(h);
  }
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: CallChatPanel(controller: h.controller))));
  await _settle(tester);
  return h;
}

/// Đóng khung + huỷ bộ điều khiển (không để hẹn giờ của cuộc gọi treo sau test).
Future<void> _close(WidgetTester tester, Harness h) async {
  await tester.pumpWidget(const SizedBox());
  h.controller.dispose();
  await tester.pump(const Duration(seconds: 1));
}

Future<void> _settle(WidgetTester tester, {int frames = 10}) async {
  for (var i = 0; i < frames; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

ScrollPosition _pos(WidgetTester tester) => tester.state<ScrollableState>(find.descendant(of: find.byType(CallChatPanel), matching: find.byType(Scrollable)).first).position;

void _expectAtBottom(WidgetTester tester, String why) {
  final p = _pos(tester);
  expect(p.maxScrollExtent - p.pixels, lessThan(1.0), reason: why);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await ChatEmojiCatalog.load();
  });

  for (final width in [320.0, 480.0]) {
    testWidgets('đang ở cuối, tin mới tới → xuống cuối; bàn phím mở → vẫn thấy tin cuối (rộng $width, chữ x1.5)', (tester) async {
      final h = await _open(tester, width: width, scale: 1.5);
      _expectAtBottom(tester, 'mở khung chat: ở cuối');
      _receive(h);
      await _settle(tester);
      _expectAtBottom(tester, 'tin mới hiện đủ');
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await _settle(tester);
      _expectAtBottom(tester, 'bàn phím mở: tin cuối vẫn hiện');
      expect(tester.takeException(), isNull);
      await _close(tester, h);
    });
  }

  testWidgets('đang cuộn lên đọc tin cũ → không giật xuống, hiện "Tin mới"; bấm thì xuống cuối', (tester) async {
    final h = await _open(tester);
    _pos(tester).jumpTo(_pos(tester).maxScrollExtent - 800);
    await _settle(tester, frames: 4);
    final before = _pos(tester).pixels;
    _receive(h);
    await _settle(tester);
    expect(_pos(tester).pixels, closeTo(before, 1.0));
    expect(find.byKey(const Key('chatJumpLatest')), findsOneWidget);
    expect(find.text('Tin mới'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chatJumpLatest')));
    await _settle(tester);
    _expectAtBottom(tester, 'bấm "Tin mới" thì xuống cuối');
    expect(find.byKey(const Key('chatJumpLatest')), findsNothing);
    await _close(tester, h);
  });

  testWidgets('chat chạm trần 300 tin (số tin không đổi) vẫn xuống cuối khi có tin mới', (tester) async {
    final h = await _open(tester, count: 300);
    expect(h.controller.chat.length, 300);
    _expectAtBottom(tester, 'mở khung');
    _receive(h, text: 'Tin vượt trần');
    await _settle(tester);
    expect(h.controller.chat.length, 300, reason: 'số tin đứng yên');
    expect(find.textContaining('Tin vượt trần'), findsOneWidget);
    _expectAtBottom(tester, 'vẫn xuống cuối dù số tin không đổi');
    await _close(tester, h);
  });
}
