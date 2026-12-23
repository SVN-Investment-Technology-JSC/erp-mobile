import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_voice_bubble.dart';

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: Center(child: child)));

void main() {
  group('VoiceBubbleView (bong bóng tin nhắn thoại)', () {
    testWidgets('chưa phát: nút Phát + thời lượng', (tester) async {
      await tester.pumpWidget(_wrap(const VoiceBubbleView(
        isMe: false,
        playing: false,
        position: Duration.zero,
        duration: Duration(seconds: 12),
        onToggle: _noop,
      )));
      expect(find.byKey(const Key('voiceBubble')), findsOneWidget);
      expect(find.byKey(const Key('voiceBubbleToggle')), findsOneWidget);
      expect(find.text('Tin nhắn thoại'), findsOneWidget);
      // Chưa phát: hiện tổng thời lượng 0:12.
      expect(find.text('0:12'), findsOneWidget);
    });

    testWidgets('đang phát: hiện vị trí / tổng', (tester) async {
      await tester.pumpWidget(_wrap(const VoiceBubbleView(
        isMe: true,
        playing: true,
        position: Duration(seconds: 5),
        duration: Duration(seconds: 12),
        onToggle: _noop,
      )));
      expect(find.text('0:05 / 0:12'), findsOneWidget);
    });

    testWidgets('bấm nút gọi onToggle', (tester) async {
      var toggles = 0;
      await tester.pumpWidget(_wrap(VoiceBubbleView(
        isMe: false,
        playing: false,
        position: Duration.zero,
        duration: const Duration(seconds: 3),
        onToggle: () => toggles++,
      )));
      await tester.tap(find.byKey(const Key('voiceBubbleToggle')));
      expect(toggles, 1);
    });

    testWidgets('lỗi phát: hiện "Không phát được", bấm không gọi onToggle', (tester) async {
      var toggles = 0;
      await tester.pumpWidget(_wrap(VoiceBubbleView(
        isMe: false,
        playing: false,
        position: Duration.zero,
        duration: Duration.zero,
        error: true,
        onToggle: () => toggles++,
      )));
      expect(find.text('Không phát được'), findsOneWidget);
      await tester.tap(find.byKey(const Key('voiceBubbleToggle')));
      expect(toggles, 0);
    });
  });
}

void _noop() {}
