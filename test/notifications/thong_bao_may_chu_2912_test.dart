import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/notifications/data/services/app_icon_badge.dart';
import 'package:power_quality_analysis/features/notifications/data/services/native_notification_bridge.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';
import 'package:power_quality_analysis/features/notifications/domain/chat_push_logic.dart';

/// Thông báo theo máy chủ 29/12: thẻ luồng chat công việc `ep-chat-w:`, gói `chat.badge` / `data.badge`, `chat.read` của tin khách, báo trong
/// app theo `alert`, liên kết `#chat/khach/<id>` và `?conversation=<id>`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('chat công việc: thẻ theo luồng ep-chat-w:<kênh>', () {
    setUp(WorkChatNoticeThreads.debugReset);

    const push = {
      'type': 'chat.message',
      'module': 'workspace',
      'targetId': 'WI-1',
      'workId': 'WI-1',
      'conversationId': 'TH-1',
      'messageId': 'm-9',
      'tag': 'ep-chat-w:th-1',
    };

    test('thẻ đúng như máy chủ; gom theo data.tag (một thông báo cho mỗi luồng)', () {
      expect(chatWorkNoticeTag('TH-1'), 'ep-chat-w:th-1');
      expect(chatPushTag(Map<String, dynamic>.from(push)), 'ep-chat-w:th-1');
      expect(chatNoticeConversationOf('ep-chat-w:th-1'), 'th-1');
    });

    test('mở luồng (mã công việc) gỡ thông báo hệ thống theo thẻ luồng đã biết kênh, thông báo app tự hiện theo payload, cả thẻ cũ theo tin', () {
      WorkChatNoticeThreads.rememberPush(Map<String, dynamic>.from(push));
      expect(WorkChatNoticeThreads.entityOf('th-1'), 'wi-1');
      expect(chatActiveConversationTags('WI-1'), contains('ep-chat-w:th-1'));
      final shown = [
        const ShownChatNotice(id: 0, key: 'ep-chat-w:th-1'),
        ShownChatNotice(id: 7, key: 'ep-chat:m-1', payload: jsonEncode({...push, 'tag': 'ep-chat:m-1'})),
        const ShownChatNotice(id: 0, key: 'ep-chat-w:th-2'),
      ];
      expect(chatNoticesOfConversation(shown, 'wi-1').map((n) => n.key), ['ep-chat-w:th-1', 'ep-chat:m-1']);
      expect(chatNoticesOfConversation(shown, 'th-2').map((n) => n.key), ['ep-chat-w:th-2'], reason: 'đọc ở nơi khác theo mã kênh');
    });

    test('hộp thư chat công việc ghi cặp kênh ↔ công việc; đang mở luồng thì không báo tin của luồng đó', () {
      WorkChatNoticeThreads.remember('TH-5', 'WI-5');
      expect(WorkChatNoticeThreads.threadsOf('wi-5'), ['th-5']);
      expect(shouldSuppressChatNotice(Map<String, dynamic>.from(push), 'wi-1'), isTrue);
      expect(shouldSuppressChatNotice(Map<String, dynamic>.from(push), 'th-1'), isTrue);
      expect(shouldSuppressChatNotice(Map<String, dynamic>.from(push), 'wi-2'), isFalse);
    });

    test('dọn theo danh sách: luồng đã đọc hết (mã kênh, số 0) thì gỡ', () {
      final stale = staleChatNotices(const [ShownChatNotice(id: 0, key: 'ep-chat-w:th-1')], {'TH-1': 0});
      expect(stale.length, 1);
    });
  });

  group('gói chỉ đổi số / số máy chủ gửi kèm', () {
    test('chat.badge là gói im lặng; đọc data.badge', () {
      expect(isChatBadgeOnly({'type': 'chat.badge', 'badge': '4'}), isTrue);
      expect(isChatBadgeOnly({'type': 'chat.message', 'badge': '4'}), isFalse);
      expect(isChatReadCancel({'type': 'chat.badge', 'module': 'chat', 'badge': '4'}), isFalse);
      expect(chatPushBadge({'badge': '12'}), 12);
      expect(chatPushBadge({'badge': 3}), 3);
      expect(chatPushBadge({'badge': '-2'}), 0);
      expect(chatPushBadge({}), isNull);
      expect(chatPushBadge({'badge': 'x'}), isNull);
    });

    test('chat.read của tin khách: gỡ đúng thẻ ep-chat-x:connect:<id> và cả cuộc', () {
      final data = {'type': 'chat.read', 'action': 'cancel', 'module': 'chat', 'conversationId': 'CV-1', 'tag': 'ep-chat-x:connect:cv-1'};
      expect(isChatReadCancel(data), isTrue);
      expect(chatReadCancelTag(data), 'ep-chat-x:connect:cv-1');
      expect(chatPushConversationId(data), 'cv-1');
    });

    test('cuộc gọi nhỡ của khách: đang mở đúng hội thoại thì không báo; mở / đọc hội thoại gỡ như tin', () {
      final call = {'type': 'connect.inbox.call-missed', 'module': 'connect', 'conversationId': 'CV-1', 'tag': 'ep-chat-x:connect:cv-1'};
      expect(shouldSuppressChatNotice(call, 'cv-1'), isTrue);
      expect(shouldSuppressChatNotice(call, 'cv-2'), isFalse);
      expect(chatNoticePayloadConversationOf(jsonEncode(call)), 'cv-1');
    });
  });

  group('AppIconBadge với số của máy chủ', () {
    late List<int> applied;

    setUp(() {
      AppIconBadge.debugReset();
      applied = [];
      AppIconBadge.apply = (n) async => applied.add(n);
      AppIconBadge.debounce = const Duration(milliseconds: 5);
      AppIconBadge.foreground = () => true;
    });

    tearDown(() {
      AppIconBadge.debugReset();
      AppIconBadge.apply = NativeNotificationBridge.setBadge;
      AppIconBadge.foreground = () => true;
    });

    Future<void> tick() => Future<void>.delayed(const Duration(milliseconds: 20));

    test('app ở nền: ghi nhận số máy chủ đặt (iPhone tự đặt), lần đổi sau so đúng; app đang mở: đặt lại theo số của app', () async {
      AppIconBadge.bind();
      AppIconBadge.internal.value = 2;
      await tick();
      expect(applied.last, 2);
      AppIconBadge.notePushed(5, inForeground: false);
      AppIconBadge.internal.value = 5;
      await tick();
      expect(applied.last, 2, reason: 'icon đã là 5 (máy chủ đặt): không gọi lại');
      AppIconBadge.notePushed(9, inForeground: true);
      await tick();
      expect(applied.last, 5, reason: 'đang mở: số của app là chuẩn');
      AppIconBadge.notePushed(null, inForeground: true);
    });

    test('khởi động ở nền (iPhone đánh thức app): không xoá số máy chủ vừa đặt', () async {
      AppIconBadge.foreground = () => false;
      AppIconBadge.bind();
      await tick();
      expect(applied, isEmpty);
    });

    test('resync: tải lại rồi đặt ngay; mọi nơi tải lại lỗi thì giữ số đang hiện', () async {
      AppIconBadge.bind();
      await tick();
      applied.clear();
      Future<void> ok() async => AppIconBadge.internal.value = 3;
      Future<void> fail() async => throw StateError('mất mạng');
      AppIconBadge.addReloader(fail);
      await AppIconBadge.resync();
      expect(applied, isEmpty, reason: 'không đè bằng số cũ');
      AppIconBadge.addReloader(ok);
      await AppIconBadge.resync();
      expect(applied.last, 3);
      AppIconBadge.removeReloader(ok);
      AppIconBadge.removeReloader(fail);
      AppIconBadge.internal.value = 1;
      await AppIconBadge.resync();
      expect(applied.last, 1, reason: 'không có nơi tải lại: đặt theo số đang có');
    });
  });

  group('báo trong app theo alert của tín hiệu', () {
    final at = DateTime.utc(2026, 12, 29, 10);
    final alert = ChatInAppAlert(conversationId: 'CV-1', title: 'Chị Lan · Khách hàng', body: 'Chào', messageId: 'm1', at: at);

    test('không báo khi đang mở đúng hội thoại hoặc thông báo đẩy của hội thoại đã tới', () {
      expect(chatInAppAlertStillNeeded(alert), isTrue);
      expect(chatInAppAlertStillNeeded(alert, activeConversationId: 'cv-1'), isFalse);
      expect(chatInAppAlertStillNeeded(alert, lastPushAt: at.add(const Duration(seconds: 1))), isFalse);
      expect(chatInAppAlertStillNeeded(alert, lastPushAt: at.subtract(const Duration(seconds: 3))), isFalse, reason: 'đẩy tới trước tín hiệu');
      expect(chatInAppAlertStillNeeded(alert, lastPushAt: at.subtract(const Duration(minutes: 5))), isTrue, reason: 'tin cũ hơn');
    });

    test('cùng thẻ với thông báo đẩy của máy chủ; payload mở đúng hội thoại khách', () {
      expect(alert.tag, 'ep-chat-x:connect:cv-1');
      final payload = alert.toPayload();
      expect(payload['type'], 'connect.inbox.message');
      expect(ChatInAppAlert(conversationId: 'cv-1', title: '', body: '', call: true, at: at).toPayload()['type'], 'connect.inbox.call-missed');
      expect(chatNoticePayloadConversationOf(jsonEncode(payload)), 'cv-1');
      final target = NotificationTargetResolver.resolve(payload);
      expect((target.kind, target.id), (NotificationTargetKind.connectCustomers, 'cv-1'));
    });

    test('cầu nối: chưa gắn thì bỏ qua', () {
      ChatInAppAlerts.onAlert = null;
      ChatInAppAlerts.announce(alert);
      final got = <ChatInAppAlert>[];
      ChatInAppAlerts.onAlert = got.add;
      ChatInAppAlerts.announce(alert);
      ChatInAppAlerts.onAlert = null;
      expect(got, [alert]);
    });
  });

  group('liên kết mở hội thoại khách', () {
    NotificationTarget resolve(String link) => NotificationTargetResolver.resolve({'deepLink': link});

    test('/dashboard#chat/khach/<id> (trợ lý): mở đúng hội thoại khách, không nhầm chat nội bộ "khach"', () {
      final t = resolve('/dashboard#chat/khach/2b1f0c4e-1111-4222-8333-444455556666');
      expect((t.kind, t.id), (NotificationTargetKind.connectCustomers, '2b1f0c4e-1111-4222-8333-444455556666'));
      expect(NotificationTargetResolver.extractCoreChatId('/dashboard#chat/khach/abc'), isNull);
      expect(NotificationTargetResolver.resolve({'webLink': '/dashboard#chat/khach/abc', 'module': 'chat'}).kind, NotificationTargetKind.connectCustomers);
    });

    test('#chat/khach: chỉ mở tab Khách hàng; mục phía khách p~<mã-dn>~<id> giữ nguyên mã', () {
      final tab = resolve('/dashboard#chat/khach');
      expect((tab.kind, tab.id), (NotificationTargetKind.connectCustomers, null));
      expect(resolve('/dashboard#chat/khach/p~cty-b~c1').id, 'p~cty-b~c1');
      expect(resolve('/dashboard#chat/abc').kind, NotificationTargetKind.coreChat, reason: 'chat nội bộ không đổi');
    });

    test('/dashboard?conversation=<id>: mở theo mã, không phải nội bộ thì hội thoại khách', () {
      final t = resolve('/dashboard?conversation=cv-9');
      expect((t.kind, t.id, t.view), (NotificationTargetKind.coreChat, 'cv-9', NotificationTarget.anyChatView));
      final customers = resolve('/customers?conversation=cv-9');
      expect((customers.kind, customers.id), (NotificationTargetKind.connectCustomers, 'cv-9'));
    });
  });
}
