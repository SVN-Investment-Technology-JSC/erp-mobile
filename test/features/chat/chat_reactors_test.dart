import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_parts.dart';

ChatMessage _msg() => ChatMessage(
      id: 'm',
      conversationId: 'c',
      senderId: 'u1',
      body: 'x',
      createdAt: '2026-12-14T08:00:00Z',
      updatedAt: '2026-12-14T08:00:00Z',
      reactions: [
        ChatReactionSummary(reaction: 'like', userIds: const ['u2']),
        ChatReactionSummary(reaction: 'love', userIds: const ['me', 'u2', 'u3']),
        ChatReactionSummary(reaction: 'haha', userIds: const []),
      ],
    );

final _people = [
  ChatPerson(id: 'u2', fullName: 'Nguyễn Văn Bình', email: 'b@x.vn'),
  ChatPerson(id: 'u3', fullName: 'Trần Thị Chi', email: 'c@x.vn'),
];

void main() {
  test('nhóm cảm xúc: nhóm đang nhấn lên đầu, bỏ nhóm rỗng, giữ thứ tự còn lại', () {
    expect(chatReactorGroups(_msg(), 'love').map((g) => g.reaction), ['love', 'like']);
    expect(chatReactorGroups(_msg(), 'like').map((g) => g.reaction), ['like', 'love']);
    expect(chatReactorGroups(_msg(), 'haha').map((g) => g.reaction), ['like', 'love'], reason: 'nhóm rỗng không hiện');
  });

  test('tên người thả: chính mình là "Bạn", người khác theo danh bạ', () {
    expect(chatReactorName('me', 'ME', _people), 'Bạn');
    expect(chatReactorName('u2', 'me', _people), 'Nguyễn Văn Bình');
  });

  testWidgets('nhấn giữ biểu tượng tim: hiện danh sách người thả tim (kèm Bạn), nhấn thường vẫn bật/tắt', (tester) async {
    final toggled = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ChatReactionsDisplay(msg: _msg(), isMe: false, myUserId: 'me', people: _people, onToggle: toggled.add),
        ),
      ),
    );
    await tester.tap(find.text('3'));
    expect(toggled, ['love']);

    await tester.longPress(find.text('3'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatReactorsSheet')), findsOneWidget);
    expect(find.text('3 người'), findsOneWidget);
    expect(find.text('Bạn'), findsOneWidget);
    expect(find.text('Nguyễn Văn Bình'), findsNWidgets(2), reason: 'Bình thả cả tim và thích');
    expect(find.text('Trần Thị Chi'), findsOneWidget);
    expect(find.byKey(const Key('reactor-love-u3')), findsOneWidget);
    expect(find.byKey(const Key('reactor-like-u2')), findsOneWidget);
    expect(toggled, ['love'], reason: 'nhấn giữ không bật/tắt cảm xúc');
    expect(tester.takeException(), isNull);
  });
}
