import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';

void main() {
  group('cảm xúc thả vào tin', () {
    testWidgets('cảm xúc thả vào tin: chữ emoji 17, thanh chọn 30; hẹp 320 chữ 2x không tràn', (tester) async {
      final msg = ChatMessage(
        id: 'm',
        conversationId: 'c',
        senderId: 'u',
        body: 'x',
        createdAt: '2026-12-10T08:00:00Z',
        updatedAt: '2026-12-10T08:00:00Z',
        reactions: [
          for (final r in ['love', 'haha', 'wow', 'sad', 'angry', 'like']) ChatReactionSummary(reaction: r, userIds: const ['a', 'b', 'c']),
        ],
      );
      tester.view.physicalSize = const Size(320, 700);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 700), textScaler: TextScaler.linear(2)),
            child: Scaffold(body: Align(alignment: Alignment.bottomCenter, child: ChatReactionsDisplay(msg: msg, isMe: true, myUserId: 'a', onToggle: (_) {}))),
          ),
        ),
      );
      final chip = tester.widget<Text>(find.text('\u2764\uFE0F').first);
      expect(chip.style!.fontSize, 17);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(320, 700), textScaler: TextScaler.linear(2)),
            child: Scaffold(
              body: Builder(
                builder: (ctx) => TextButton(
                  onPressed: () => showChatMessageActionSheet(
                    ctx,
                    msg: msg,
                    isMe: true,
                    myUserId: 'me',
                    people: const [],
                    canEdit: false,
                    isPinned: false,
                    hasMessageReminder: true,
                    tombstoneOnRecall: true,
                    onReact: (_) {},
                    onReply: () {},
                    onCopy: () {},
                    onTogglePin: () {},
                    onForward: () {},
                    onShareOut: (_) {},
                    onRemind: () {},
                    onEdit: () {},
                    onRecall: () {},
                  ),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('mở'));
      await tester.pumpAndSettle();
      final pick = tester.widget<Text>(find.text('\u{1F606}').last);
      expect(pick.style!.fontSize, 30);
      expect(tester.takeException(), isNull);
    });

  });
}
