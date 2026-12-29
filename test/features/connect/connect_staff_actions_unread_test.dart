import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_thread_backend.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_detail_sheet.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_actions.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_target.dart';
import 'package:power_quality_analysis/features/notifications/domain/chat_push_logic.dart';

import 'connect_test_support.dart';

/// Nguồn chat khách giả: điều khiển được luồng sự kiện, đếm lần "đã đọc".
class _EventsRepo implements ConnectChatRepository {
  final ctl = StreamController<ConnectEvent>.broadcast();
  int reads = 0;

  @override
  Stream<ConnectEvent> events() => ctl.stream;

  @override
  Future<void> markRead(String conversationId, String lastMessageId) async => reads++;

  @override
  Future<void> markViewing(String conversationId) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Thao tác nhân viên với khách (phụ trách, giao trao đổi, tạo nhóm, cấp lại link) ở mọi chỗ, và luồng số chưa đọc / thông báo của tin khách.
void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;

  setUp(() async {
    backend = await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
    ConnectChatListController.unread.value = 0;
  });

  ConnectInboxItem item({String id = 'c1', bool group = false, bool canShare = false, bool pending = false, bool verified = false, bool blocked = false, String? assignee, List<ConnectParticipant> people = const []}) =>
      ConnectInboxItem(
        conversation: ConnectConversation(id: id, kind: group ? ConnectConversationKind.group : ConnectConversationKind.direct, title: 'Khách', participants: people),
        status: ConnectInboxStatus.open,
        assigneeId: assignee,
        customer: group ? null : ConnectCustomerInfo(id: 'cu', displayName: 'Khách', canShare: canShare, pending: pending, verified: verified, blocked: blocked),
      );

  group('quyền từng thao tác (khớp web)', () {
    const all = ConnectDirectoryCaps(zalo: false);
    const none = ConnectDirectoryCaps(create: false, message: false, share: false, group: false, transfer: false, zalo: false);

    test('được chia sẻ khách: giao trao đổi, chuyển phụ trách, tạo nhóm, cấp lại link vào', () {
      expect(connectStaffActionsFor(item(canShare: true, assignee: 'u1'), all, canManage: false),
          [ConnectStaffAction.share, ConnectStaffAction.assign, ConnectStaffAction.createGroup, ConnectStaffAction.reentry]);
    });
    test('không được chia sẻ: giao trao đổi chỉ khi mình đã là thành viên; phụ trách chỉ khi khách chưa ai nhận và mình quản lý hộp thư', () {
      const me = ConnectParticipant(id: 'me', displayName: 'Tôi', isStaff: true);
      expect(connectStaffActionsFor(item(assignee: 'u1'), none, canManage: true, selfId: 'me'), [ConnectStaffAction.reentry]);
      expect(connectStaffActionsFor(item(assignee: 'u1', people: [me]), none, canManage: false, selfId: 'me'), [ConnectStaffAction.share, ConnectStaffAction.reentry]);
      expect(connectStaffActionsFor(item(), none, canManage: true), [ConnectStaffAction.assign, ConnectStaffAction.reentry]);
    });
    test('khách chưa vào: gửi lại link (không cấp lại link vào); đã xác minh số hoặc bị chặn thì không', () {
      expect(connectStaffActionsFor(item(pending: true), all, canManage: false), [ConnectStaffAction.createGroup, ConnectStaffAction.resend]);
      expect(connectStaffActionsFor(item(pending: true, verified: true), all, canManage: false), [ConnectStaffAction.createGroup]);
      expect(connectStaffActionsFor(item(blocked: true, canShare: true), all, canManage: false), [ConnectStaffAction.share, ConnectStaffAction.assign]);
    });
    test('nhóm khách: không có phụ trách / tạo nhóm / link theo khách', () {
      expect(connectStaffActionsFor(item(group: true), all, canManage: true), isEmpty);
    });
  });

  group('số chưa đọc + thông báo', () {
    test('biểu tượng chat cộng tin khách như máy chủ: bỏ hội thoại tắt thông báo, mỗi hội thoại một lần', () {
      ConnectInboxItem row(String id, int n, {bool muted = false}) => ConnectInboxItem(
        conversation: ConnectConversation(id: id, kind: ConnectConversationKind.direct, title: id, participants: const [], unreadCount: n, muted: muted),
        status: ConnectInboxStatus.open,
      );
      expect(connectChatListUnread([row('a', 2), row('b', 3, muted: true), row('a', 2), row('c', 0)]), 2);
    });

    test('mở hội thoại khách gỡ cả thẻ tin khách lẫn thẻ chat nội bộ; gói tin khách/chuông khách làm mới số', () {
      expect(chatActiveConversationTags('ABC'), ['ep-chat-c:abc', 'ep-chat-conv:abc', 'ep-chat-x:connect:abc', 'ep-chat-w:abc']);
      expect(isConnectStaffPush({'type': 'connect.inbox.message', 'conversationId': 'c'}), isTrue);
      expect(isConnectStaffPush({'type': 'connect.inbox.call-missed', 'conversationId': 'c'}), isTrue);
      expect(isConnectStaffPush({'type': 'notification.created', 'module': 'chat', 'category': 'customer-chat'}), isTrue);
      expect(isConnectStaffPush({'type': 'chat.message', 'conversationId': 'c'}), isFalse);
      expect(shouldSuppressChatNotice({'type': 'connect.inbox.message', 'conversationId': 'C1'}, 'c1'), isTrue, reason: 'đang mở đúng hội thoại khách thì không báo');
    });

    test('chuông kênh khách (khách mới vào, được phân công) mở màn Khách hàng, KHÔNG mở nhầm chat nội bộ', () {
      // Gói FCM của chuông: targetId = mã hội thoại (khách mới vào), webLink do máy chủ đổi.
      final fcm = NotificationTargetResolver.resolve({
        'type': 'notification.created', 'module': 'chat', 'category': 'customer-chat', 'sourceType': 'connect_customer',
        'targetId': 'conv-9', 'deepLink': '/connect/conv-9', 'webLink': '/customers?conversation=conv-9',
      });
      expect((fcm.kind, fcm.id), (NotificationTargetKind.connectCustomers, 'conv-9'));
      // Bấm trong danh sách chuông của app: chỉ có deepLink gốc `/connect/<id>`, sourceId có hậu tố sự kiện.
      final record = NotificationTargetResolver.resolve({'module': 'chat', 'category': 'customer-chat', 'sourceType': 'connect_assignment', 'targetId': 'conv-7:evt-1', 'deepLink': '/connect/conv-7'});
      expect((record.kind, record.id), (NotificationTargetKind.connectCustomers, 'conv-7'));
      expect(NotificationTargetResolver.resolveWebLink('/connect/abc'), '/customers?conversation=abc');
    });

    test('khung chat khách nhân viên: tín hiệu chung (không mã hội thoại) tải lại khung đang mở, "đã đọc" chung bỏ qua; đọc xong báo làm mới số', () async {
      final repo = _EventsRepo();
      var onRead = 0;
      final backend = ConnectChatThreadBackend(repository: repo, conversationId: 'c1', title: 'K', selfId: 'u1', onRead: () => onRead++);
      final signals = <ChatThreadChange>[];
      final off = backend.subscribe(ChatThreadListener(onChanged: (s) => signals.add(s.change), onTyping: (_, _) {}, onReconnected: () {}));
      repo.ctl.add(const ConnectEvent(ConnectEventKind.message, conversationId: ''));
      repo.ctl.add(const ConnectEvent(ConnectEventKind.message, conversationId: ''));
      repo.ctl.add(const ConnectEvent(ConnectEventKind.read, conversationId: ''));
      repo.ctl.add(const ConnectEvent(ConnectEventKind.message, conversationId: 'khac'));
      await Future<void>.delayed(const Duration(milliseconds: 500));
      expect(signals, [ChatThreadChange.reload], reason: 'gom hai tín hiệu thành một lần tải');
      backend.markRead('m1');
      await Future<void>.delayed(Duration.zero);
      expect((repo.reads, onRead), (1, 1));
      off();
    });

    testWidgets('đọc hội thoại khách: số chưa đọc (biểu tượng chat, tab Nội bộ, mục Khách hàng) giảm ngay, không chờ chu kỳ', (tester) async {
      await setScreen(tester, width: 360, height: 800);
      final t = backend.tenant('demo');
      final i = t.inbox['conv-direct']!;
      t.inbox['conv-direct'] = i.copyWith(conversation: i.conversation.copyWith(unreadCount: 3));
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view'});
      await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: SizedBox())));
      ConnectUnreadWatcher.bind(auth);
      addTearDown(ConnectUnreadWatcher.unbind);
      await settle(tester, frames: 10);
      expect(ConnectChatListController.unread.value, 3);
      expect(ConnectInboxAccess.unread.value, 1, reason: 'mục Khách hàng: số HỘI THOẠI chưa đọc (GET unread)');

      await ConnectServices.instance.staffChat.markRead('conv-direct', 'm2');
      ConnectInboxAccess.requestRefresh();
      await settle(tester, frames: 12);
      expect(ConnectChatListController.unread.value, 0);
      expect(ConnectInboxAccess.unread.value, 0);
      ConnectUnreadWatcher.unbind();
      await settle(tester);
    });

    testWidgets('khung chat bị che (màn khác đè lên) thì KHÔNG đánh dấu đã đọc; hiện lại mới đánh dấu', (tester) async {
      await setScreen(tester, width: 390, height: 900);
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view'});
      final s = ConnectServices.instance;
      final it = (await s.inbox.listConversations()).firstWhere((i) => i.conversation.id == 'conv-direct');
      await tester.pumpWidget(wrapApp(auth: auth, home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, it), child: const Text('go'))))));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      final readsBefore = backend.calls.where((c) => c == 'chat.staff.read').length;
      expect(readsBefore, greaterThan(0), reason: 'mở khung chat thì đánh dấu đã đọc');

      // Mở màn Thông tin khách đè lên rồi khách nhắn: không đánh dấu đã đọc.
      await tapChatTool(tester, 'chatTools-info', frames: 12);
      expect(find.byType(ConnectInboxDetail), findsOneWidget);
      backend.append('demo', 'conv-direct', 'cust-1', 'Anh ơi');
      await settle(tester, frames: 30);
      expect(backend.calls.where((c) => c == 'chat.staff.read').length, readsBefore);

      Navigator.of(tester.element(find.byType(ConnectInboxDetail))).pop();
      await settle(tester, frames: 12);
      expect(backend.calls.where((c) => c == 'chat.staff.read').length, greaterThan(readsBefore), reason: 'quay lại khung chat thì đánh dấu');
    });
  });

  group('giao diện thao tác ở mọi chỗ', () {
    testWidgets('đầu khung chat khách: nút "Phụ trách & chia sẻ" mở menu (tên, người phụ trách, thao tác); không tràn ở 320px', (tester) async {
      await setScreen(tester, width: 320, height: 700);
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
      final s = ConnectServices.instance;
      final it = (await s.inbox.listConversations()).firstWhere((i) => i.conversation.id == 'conv-direct');
      await tester.pumpWidget(wrapApp(auth: auth, home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, it), child: const Text('go'))))));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester, frames: 12);
      expect(tester.takeException(), isNull);
      // Thanh đầu chỉ còn tên + Gọi + Video + "⋯"; hàng trạng thái chỉ còn Xong: "Phụ trách & chia sẻ" ở "⋯".
      expect(find.byKey(const Key('staffActionsButton')), findsNothing);
      expect(find.byKey(const Key('inboxDetailButton')), findsNothing);
      await tapChatTool(tester, 'chatTools-staffActions');
      expect(find.byKey(const Key('staffActionsSheet')), findsOneWidget);
      expect(find.byKey(const Key('staffActionsOwner')), findsOneWidget);
      for (final a in ['share', 'assign', 'createGroup', 'reentry', 'info']) {
        expect(find.byKey(Key('staffAction_$a')), findsOneWidget, reason: a);
      }
      expect(tester.getSize(find.byKey(const Key('staffAction_share'))).height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);

      // Chuyển phụ trách từ menu.
      await tester.tap(find.byKey(const Key('staffAction_assign')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('pick_staff-2')));
      await settle(tester);
      expect(backend.tenant('demo').inbox['conv-direct']!.assigneeId, 'staff-2');
    });

    testWidgets('nhấn giữ dòng khách trong tab Khách hàng của khung Tin nhắn: menu thao tác như chat nội bộ; Tạo nhóm mở nhóm mới', (tester) async {
      await setScreen(tester, width: 360, height: 800);
      final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage', 'connect.invite.manage'});
      await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ChatInternalView(tab: ChatListTab.customers))));
      await settle(tester, frames: 10);
      await tester.longPress(find.byKey(const Key('connectChatRow_conv-direct')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('staffActionsSheet')), findsOneWidget);
      await tester.tap(find.byKey(const Key('staffAction_createGroup')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('newGroupCreate')));
      await settle(tester, frames: 15);
      expect(backend.tenant('demo').conversations.values.where((c) => c.isGroup && c.title.startsWith('Nhóm ')), isNotEmpty);
      expect(find.byType(ChatThreadScreen), findsOneWidget, reason: 'mở nhóm vừa tạo');
      expect(tester.takeException(), isNull);
    });
  });
}
