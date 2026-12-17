import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_card_logic.dart';
import 'package:power_quality_analysis/features/call/presentation/widgets/call_message_card.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/presentation/chat_call_hooks.dart';

Map<String, dynamic> raw({String initiator = 'u-bob', String mine = 'missed'}) => {
      'callId': 'c1',
      'media': 'video',
      'mode': 'pair',
      'initiatorId': initiator,
      'endReason': 'timeout',
      'participants': [
        {'userId': 'u-bob', 'status': 'joined'},
        {'userId': 'u-me', 'status': mine},
      ],
    };

void main() {
  testWidgets('thẻ cuộc gọi nhỡ dựng được, có nút GỌI LẠI khoá khi chưa đăng nhập', (tester) async {
    final conv = ChatConversation(id: 'conv', kind: 'direct', createdAt: '2026-12-05T10:00:00Z');
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: CallMessageCard(
          info: CallCardInfo.tryParse(raw())!,
          conversation: conv,
          myUserId: 'u-me',
          isMe: false,
          time: '10:02',
        ),
      ),
    ));
    // Bộ dịch chưa nạp trong test: hiện khoá.
    expect(find.text('call.card.title.missed'), findsOneWidget);
    expect(find.text('call.card.call_back'), findsOneWidget);
    expect(find.text('10:02'), findsOneWidget);
    final button = tester.widget<TextButton>(find.byType(TextButton));
    expect(button.onPressed, isNull);
  });

  testWidgets('móc chat: tin có khối call hợp lệ ra thẻ, khối hỏng ra null', (tester) async {
    installCallChatHooks();
    final conv = ChatConversation(id: 'conv', kind: 'direct', createdAt: '2026-12-05T10:00:00Z');
    ChatMessage msg(Object? call) => ChatMessage(
          id: 'm', conversationId: 'conv', senderId: 'u-bob', kind: 'call', body: 'Cuộc gọi nhỡ', createdAt: '', updatedAt: '',
          call: call is Map<String, dynamic> ? call : null,
        );
    late BuildContext ctx;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    final ok = ChatCallHooks.cardBuilder!(ctx, msg(raw()), conv, isMe: false, myUserId: 'u-me', time: '10:02');
    expect(ok, isA<CallMessageCard>());
    expect(ChatCallHooks.cardBuilder!(ctx, msg({'media': 'video'}), conv, isMe: false, myUserId: 'u-me', time: ''), isNull);
    final preview = ChatCallHooks.previewText!(
        ChatMessagePreview(id: 'm', senderId: 'u-bob', kind: 'call', excerpt: 'x', call: raw(), createdAt: ''), conv, 'u-me');
    expect(preview, 'call.card.title.missed');
  });
}
