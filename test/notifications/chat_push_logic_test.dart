import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/notifications/domain/chat_push_logic.dart';

void main() {
  group('thẻ thông báo chat theo cuộc', () {
    test('có data.tag thì dùng đúng thẻ đó (backend theo cuộc)', () {
      expect(chatPushTag({'type': 'chat.message', 'conversationId': 'C1', 'tag': 'ep-chat:conv-x'}), 'ep-chat:conv-x');
    });

    test('tin chat không có tag (máy chủ cũ): dựng thẻ theo cuộc để tin sau thay tin trước', () {
      final a = chatPushTag({'type': 'chat.message', 'conversationId': 'ABC', 'messageId': 'm1'});
      final b = chatPushTag({'type': 'chat.message', 'conversationId': 'abc', 'messageId': 'm2'});
      expect(a, b);
      expect(a, chatConversationTag('abc'));
    });

    test('gói không phải tin chat và không có tag: không ép thẻ (chỗ gọi dùng thẻ theo tin/bình luận)', () {
      expect(chatPushTag({'module': 'workspace', 'messageId': 'w1'}), isNull);
      expect(chatPushTag({'type': 'procedure.comment', 'commentId': 'c1'}), isNull);
    });
  });

  group('gói "đã đọc ở máy khác"', () {
    test('nhận ra bằng type chat.read hoặc action cancel của chat', () {
      expect(isChatReadCancel({'type': 'chat.read', 'conversationId': 'c'}), isTrue);
      expect(isChatReadCancel({'action': 'cancel', 'module': 'chat'}), isTrue);
      expect(isChatReadCancel({'type': 'chat.message'}), isFalse);
      expect(isChatReadCancel({'type': 'chat.recalled', 'action': 'cancel', 'module': 'chat'}), isFalse);
    });

    test('thẻ cần gỡ: data.tag, không có thì theo cuộc, thiếu cả hai thì rỗng', () {
      expect(chatReadCancelTag({'tag': 'ep-chat:conv-x', 'conversationId': 'c'}), 'ep-chat:conv-x');
      expect(chatReadCancelTag({'conversationId': 'C9'}), chatConversationTag('c9'));
      expect(chatReadCancelTag({'type': 'chat.read'}), '');
    });
  });

  group('không báo khi đang ở trong cuộc chat', () {
    final data = {'type': 'chat.message', 'conversationId': 'AA', 'messageId': 'm1'};

    test('đúng cuộc đang mở: bỏ qua; cuộc khác hoặc không mở cuộc nào: vẫn báo', () {
      expect(shouldSuppressChatNotice(data, 'aa'), isTrue);
      expect(shouldSuppressChatNotice(data, 'bb'), isFalse);
      expect(shouldSuppressChatNotice(data, null), isFalse);
    });

    test('tin khách nhắn nhân viên (connect.inbox.message): đang mở đúng hội thoại khách thì không báo', () {
      final inbox = {'type': 'connect.inbox.message', 'conversationId': 'CC', 'messageId': 'm2'};
      expect(shouldSuppressChatNotice(inbox, 'cc'), isTrue);
      expect(shouldSuppressChatNotice(inbox, 'dd'), isFalse);
    });

    test('chỉ áp cho tin chat; cuộc gọi, chat công việc không bị nuốt', () {
      expect(shouldSuppressChatNotice({'type': 'call.missed', 'conversationId': 'aa'}, 'aa'), isFalse);
      expect(shouldSuppressChatNotice({'module': 'workspace', 'conversationId': 'aa', 'messageId': 'w'}, 'aa'), isFalse);
    });
  });

  group('ChatActiveConversation', () {
    test('mở/đóng, chỉ bỏ khi vẫn là cuộc đó, và báo cho người nghe', () {
      final seen = <String?>[];
      ChatActiveConversation.onChanged = seen.add;
      ChatActiveConversation.enter('X1');
      ChatActiveConversation.enter('X2');
      ChatActiveConversation.leave('x1'); // màn cũ đóng sau khi màn mới đã mở cuộc khác: giữ nguyên
      expect(ChatActiveConversation.current, 'x2');
      ChatActiveConversation.leave('x2');
      expect(ChatActiveConversation.current, isNull);
      expect(seen, ['x1', 'x2', null]);
      ChatActiveConversation.onChanged = null;
    });
  });
}
