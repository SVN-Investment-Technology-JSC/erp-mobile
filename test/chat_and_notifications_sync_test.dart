import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_chat_inbox_api.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/notifications/data/models/notification_models.dart';

void main() {
  group('Màn 5 — Notification models & labels', () {
    test('NotificationModule parses chat module instead of falling back to hrm', () {
      expect(NotificationModule.fromString('chat'), NotificationModule.chat);
      expect(NotificationModule.chat.displayName, 'Trò chuyện');
    });

    test('formatCategoryLabel matches Web CATEGORY_LABELS 1:1', () {
      expect(NotificationRecord.formatCategoryLabel('chat-reminder'), 'Nhắc hẹn trong chat');
      expect(NotificationRecord.formatCategoryLabel('core.chat.reminder.due'), 'Nhắc hẹn trong chat');
      expect(NotificationRecord.formatCategoryLabel('announcement'), 'Thông báo và bài cần đọc');
      expect(NotificationRecord.formatCategoryLabel('request-comment'), 'Trao đổi đơn từ');
      expect(NotificationRecord.formatCategoryLabel('request-status'), 'Trạng thái yêu cầu');
      expect(NotificationRecord.formatCategoryLabel('voucher-status'), 'Trạng thái phiếu');
      expect(NotificationRecord.formatCategoryLabel('finance.voucher.unposted'), 'Huỷ ghi sổ phiếu tài chính');
      expect(NotificationRecord.formatCategoryLabel('procedure.instance.reopened'), 'Mở lại hồ sơ quy trình');
      expect(NotificationRecord.formatCategoryLabel('procedure.comment.deleted'), 'Xoá trao đổi quy trình');
    });

    test('NotificationGroup parses module and category from server response', () {
      final g = NotificationGroup.fromJson({'module': 'chat', 'category': 'chat-reminder'});
      expect(g.module, NotificationModule.chat);
      expect(g.category, 'chat-reminder');
    });
  });

  group('Màn 6 — ChatConversation new preference fields', () {
    test('parses pinnedAt, mutedUntil, muted, markedUnread', () {
      final conv = ChatConversation.fromJson({
        'id': 'c1',
        'kind': 'direct',
        'peerUserId': 'u2',
        'muted': true,
        'mutedUntil': '2026-12-10T00:00:00.000Z',
        'pinnedAt': '2026-12-02T10:00:00.000Z',
        'markedUnread': true,
        'unreadCount': 0,
        'createdAt': '2026-12-01T00:00:00.000Z',
      });
      expect(conv.isPinned, isTrue);
      expect(conv.pinnedAt, '2026-12-02T10:00:00.000Z');
      expect(conv.muted, isTrue);
      expect(conv.mutedUntil, '2026-12-10T00:00:00.000Z');
      expect(conv.markedUnread, isTrue);
    });

    test('defaults pinned/muted/markedUnread to false when absent', () {
      final conv = ChatConversation.fromJson({
        'id': 'c2',
        'kind': 'group',
        'title': 'Team',
        'createdAt': '2026-12-01T00:00:00.000Z',
      });
      expect(conv.isPinned, isFalse);
      expect(conv.muted, isFalse);
      expect(conv.mutedUntil, isNull);
      expect(conv.markedUnread, isFalse);
    });
  });

  group('Màn 7 — Core Chat Pins & Reminders models', () {
    test('ChatPinnedMessage parses message, pinnedBy, pinnedAt', () {
      final pin = ChatPinnedMessage.fromJson({
        'pinnedBy': 'u1',
        'pinnedAt': '2026-12-02T12:00:00.000Z',
        'message': {
          'id': 'm1',
          'conversationId': 'c1',
          'senderId': 'u2',
          'body': 'Nhớ nộp báo cáo trước 17h',
          'createdAt': '2026-12-02T11:00:00.000Z',
        },
      });
      expect(pin.pinnedBy, 'u1');
      expect(pin.message.id, 'm1');
      expect(pin.message.body, 'Nhớ nộp báo cáo trước 17h');
    });

    test('ChatReminder parses repeat, audience, done, canManage & labels', () {
      final r = ChatReminder.fromJson({
        'id': 'rem1',
        'conversationId': 'c1',
        'messageId': 'm1',
        'title': 'Họp giao ban',
        'remindAt': '2026-12-05T01:00:00.000Z',
        'repeat': 'WEEKLY',
        'audience': 'ALL',
        'createdBy': 'u1',
        'createdByName': 'Nguyễn Văn A',
        'done': false,
        'fired': false,
        'canManage': true,
      });
      expect(r.id, 'rem1');
      expect(r.repeat, 'WEEKLY');
      expect(r.audience, 'ALL');
      expect(r.canManage, isTrue);
      expect(ChatReminder.repeatLabel('NONE'), 'Không lặp lại');
      expect(ChatReminder.repeatLabel('DAILY'), 'Hằng ngày');
      expect(ChatReminder.repeatLabel('WEEKLY'), 'Hằng tuần');
      expect(ChatReminder.repeatLabel('MONTHLY'), 'Hằng tháng');
    });
  });

  group('Màn 8 — Workspace Chat Inbox models', () {
    test('WorkspaceChatInboxItem parses alias, pinnedAt, muted, markedUnread, unread', () {
      final item = WorkspaceChatInboxItem.fromJson({
        'channelId': 'ch1',
        'workItemId': 'w1',
        'workItemCode': 'CV004',
        'workItemTitle': 'Chi phí lắp đặt',
        'projectId': 'p1',
        'projectCode': 'DA-IMP-222',
        'projectName': 'Sửa chữa MBA',
        'lastMessage': {
          'id': 'm9',
          'senderId': 'u1',
          'body': 'Đã gửi file nghiệm thu',
          'isDeleted': false,
          'hasAttachment': true,
          'createdAt': '2026-12-02T14:00:00.000Z',
        },
        'lastMessageAt': '2026-12-02T14:00:00.000Z',
        'unread': 3,
        'unreadMentions': 1,
        'muted': false,
        'mutedUntil': null,
        'pinnedAt': '2026-12-02T12:00:00.000Z',
        'markedUnread': false,
        'alias': 'Việc gấp MBA',
      });
      expect(item.isPinned, isTrue);
      expect(item.hasUnread, isTrue);
      expect(item.displayTitle, 'Việc gấp MBA');
      expect(item.lastMessageHasAttachment, isTrue);
    });

    test('WorkspaceChatInboxUnread parses total, mentions, channels', () {
      final u = WorkspaceChatInboxUnread.fromJson({'total': 7, 'mentions': 2, 'channels': 3});
      expect(u.total, 7);
      expect(u.mentions, 2);
      expect(u.channels, 3);
    });
  });
}
