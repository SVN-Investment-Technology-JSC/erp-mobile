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

  group('thẻ theo cuộc khớp máy chủ (gỡ được khi mở / đọc)', () {
    test('thẻ chat nội bộ đúng chatConversationNoticeTag của máy chủ: ep-chat-c:<id>', () {
      expect(chatConversationTag('ABC-1'), 'ep-chat-c:abc-1');
      // Gói thật của máy chủ (fcm-dispatcher handleChatMessage) mang data.tag = ep-chat-c:<id>: mở cuộc phải gỡ đúng thẻ đó.
      final server = {'type': 'chat.message', 'conversationId': 'ABC-1', 'tag': 'ep-chat-c:abc-1'};
      expect(chatActiveConversationTags('abc-1'), contains(chatPushTag(server)));
      expect(chatActiveConversationTags('abc-1'), contains('ep-chat-conv:abc-1'), reason: 'thẻ cũ của app còn treo sau khi cập nhật');
      expect(chatReadCancelTag({'type': 'chat.read', 'conversationId': 'ABC-1'}), 'ep-chat-c:abc-1');
    });

    test('đọc mã cuộc từ thẻ: nội bộ, thẻ cũ, tin khách phía nhân viên, phía khách / cầu nối; thẻ theo tin thì không', () {
      expect(chatNoticeConversationOf('ep-chat-c:c1'), 'c1');
      expect(chatNoticeConversationOf('ep-chat-conv:C2'), 'c2');
      expect(chatNoticeConversationOf('ep-chat-x:connect:c3'), 'c3');
      expect(chatNoticeConversationOf('connect:cong-ty-b:c4'), 'c4');
      expect(chatNoticeConversationOf('ep-chat:msg-1'), isNull, reason: 'chat công việc gắn thẻ theo tin');
      expect(chatNoticeConversationOf('ep-proc-comment:x'), isNull);
      expect(chatNoticeConversationOf(null), isNull);
      expect(chatNoticeConversationOf('connect:c5'), isNull, reason: 'thiếu mã doanh nghiệp: không đoán');
    });

    test('thông báo app tự hiện (thẻ theo tin): lấy mã cuộc trong payload', () {
      const n = ShownChatNotice(id: 7, key: 'ep-chat:msg-9', payload: '{"type":"chat.message","module":"workspace","conversationId":"T-1","messageId":"msg-9"}');
      expect(n.conversationId, 't-1');
      // Thông báo cuộc gọi / chuông nghiệp vụ cũng mang conversationId: không bị gỡ khi mở cuộc chat.
      const call = ShownChatNotice(id: 8, key: 'call:abc', payload: '{"type":"call.incoming","conversationId":"T-1","callId":"abc"}');
      expect(call.conversationId, isNull);
      const broken = ShownChatNotice(id: 9, payload: '{"conversationId": bad json');
      expect(broken.conversationId, isNull);
    });

    test('gỡ mọi thông báo của một cuộc, kể cả thẻ cầu nối có mã doanh nghiệp', () {
      const shown = [
        ShownChatNotice(id: 0, key: 'connect:cong-ty-b:c1'),
        ShownChatNotice(id: 0, key: 'ep-chat-c:c2'),
        ShownChatNotice(key: 'ep-chat-x:connect:c1'),
      ];
      expect(chatNoticesOfConversation(shown, 'C1').map((n) => n.key), ['connect:cong-ty-b:c1', 'ep-chat-x:connect:c1']);
      expect(chatNoticesOfConversation(shown, ''), isEmpty);
    });
  });

  group('dọn thông báo của cuộc đã đọc ở nơi khác', () {
    const shown = [
      ShownChatNotice(id: 0, key: 'ep-chat-c:read'),
      ShownChatNotice(id: 0, key: 'ep-chat-c:unread'),
      ShownChatNotice(id: 0, key: 'ep-chat-x:connect:unknown'),
      ShownChatNotice(id: 0, key: 'ep-chat-c:fresh'),
    ];
    final fetchedAt = DateTime(2026, 12, 29, 10);

    test('chỉ gỡ cuộc có trong danh sách với số chưa đọc = 0; cuộc chưa biết giữ nguyên', () {
      final stale = staleChatNotices(shown, {'READ': 0, 'unread': 2}, fetchedAt: fetchedAt);
      expect(stale.map((n) => n.key), ['ep-chat-c:read']);
    });

    test('tin mới tới SAU lúc bắt đầu tải danh sách: không gỡ (danh sách có thể chưa có tin đó)', () {
      final stale = staleChatNotices(shown, {'fresh': 0, 'read': 0}, fetchedAt: fetchedAt, lastNoticeAt: {
        'fresh': fetchedAt.add(const Duration(milliseconds: 200)),
        'read': fetchedAt.subtract(const Duration(minutes: 1)),
      });
      expect(stale.map((n) => n.key), ['ep-chat-c:read']);
    });
  });

  group('không lộ bản mã khi lưu', () {
    test('chữ có enc:v1: thì thay bằng chữ trung tính', () {
      expect(chatSafeNoticeText('enc:v1:k1:abcd'), 'Tin nhắn mới');
      expect(chatSafeNoticeText('An: enc:v1:k1:abcd', fallback: 'SVN ERP'), 'SVN ERP');
      expect(chatSafeNoticeText('Chào anh'), 'Chào anh');
    });
  });

  group('ChatNotices: cầu nối tới dịch vụ đẩy', () {
    tearDown(() {
      ChatNotices.onDismiss = null;
      ChatNotices.onSweep = null;
    });

    test('dismiss chuẩn hoá mã, bỏ mã rỗng; sweep bỏ danh sách rỗng; chưa gắn thì không lỗi', () {
      ChatNotices.dismiss('X');
      ChatNotices.sweep({'a': 0}, DateTime.now());
      final dismissed = <String>[];
      final swept = <Map<String, int>>[];
      ChatNotices.onDismiss = dismissed.add;
      ChatNotices.onSweep = (m, _) => swept.add(m);
      ChatNotices.dismiss(' AbC ');
      ChatNotices.dismiss('');
      ChatNotices.dismiss(null);
      ChatNotices.sweep(const {}, DateTime.now());
      ChatNotices.sweep({'a': 0}, DateTime.now());
      expect(dismissed, ['abc']);
      expect(swept, [{'a': 0}]);
    });
  });
}
