import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_staff_signal.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';
import 'package:power_quality_analysis/features/notifications/domain/chat_push_logic.dart' show ChatInAppAlert, ChatInAppAlerts, ChatNotices;

import 'connect_test_support.dart';

const _me = 'staff-1';

ConnectInboxItem _row(String id, {int unread = 0, DateTime? at, bool group = false, int mentions = 0, List<ConnectParticipant> people = const []}) => ConnectInboxItem(
  conversation: ConnectConversation(
    id: id,
    kind: group ? ConnectConversationKind.group : ConnectConversationKind.direct,
    title: id,
    participants: people,
    unreadCount: unread,
    unreadMentionCount: mentions,
    lastMessageAt: at ?? DateTime.utc(2026, 12, 29, 8),
  ),
  status: ConnectInboxStatus.open,
);

Map<String, dynamic> _signal(
  String id, {
  String change = 'message',
  String senderType = 'customer',
  String? senderId = 'cu-1',
  bool preview = true,
  String? actorType,
  String? actorId,
  bool mentionsMe = true,
  String? alert,
}) => {
  'conversationId': id,
  'messageId': 'msg-9',
  'change': change,
  'actorType': actorType ?? senderType,
  'actorId': actorId ?? senderId,
  if (alert != null) 'alert': alert,
  if (preview)
    'preview': {'excerpt': 'Em gửi báo giá nhé', 'senderType': senderType, 'senderId': senderId, 'hasAttachments': false, 'at': '2026-12-29T10:00:00.000Z', 'mentionsMe': mentionsMe},
};

ConnectStaffSignal _s(Map<String, dynamic> j) => connectStaffEventFromSignal(j).staffSignal!;

/// Kênh chat giả: chỉ có luồng sự kiện (danh sách không gọi gì khác của kênh chat ngoài trạng thái trực tuyến, đã bọc lỗi).
class _Chat implements ConnectChatRepository {
  final StreamController<ConnectEvent> ctrl = StreamController<ConnectEvent>.broadcast();
  @override
  Stream<ConnectEvent> events() => ctrl.stream;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  connectTestSetUpAll();

  group('connect.staff.changed: sửa dòng tại chỗ (như web applyStaffSignal)', () {
    final items = [_row('a', unread: 2), _row('b')];

    test('tin mới của khách có xem trước: tin cuối, giờ (dòng lên đầu), +1 chưa đọc; đang mở cuộc thì không cộng; mình gửi thì về 0', () {
      final r = applyConnectStaffSignal(items, _s(_signal('B')), me: _me);
      expect((r.changed, r.reload), (true, false));
      final b = r.items[1].conversation;
      expect((b.unreadCount, b.lastMessage?.body, b.lastMessage?.id, b.lastMessageAt), (1, 'Em gửi báo giá nhé', 'msg-9', DateTime.utc(2026, 12, 29, 10)));
      expect(b.lastMessage?.mentions, [_me]);
      expect(applyConnectStaffSignal(items, _s(_signal('b')), me: _me, viewing: (id) => id == 'b').items[1].conversation.unreadCount, 0);
      final mine = applyConnectStaffSignal(items, _s(_signal('a', senderType: 'staff', senderId: _me)), me: _me);
      expect(mine.items[0].conversation.unreadCount, 0);
    });

    test('đọc: mình đọc ở máy khác về 0; người khác đọc không đổi, không tải lại', () {
      final read = applyConnectStaffSignal(items, _s(_signal('a', change: 'read', preview: false, actorType: 'staff', actorId: _me)), me: _me);
      expect((read.changed, read.reload, read.items[0].conversation.unreadCount), (true, false, 0));
      final other = applyConnectStaffSignal(items, _s(_signal('a', change: 'read', preview: false, actorType: 'staff', actorId: 'staff-2')), me: _me);
      expect((other.changed, other.reload), (false, false));
    });

    test('tải lại: dòng chưa có, tin không có xem trước, đổi thành viên / phụ trách, bản không mã', () {
      expect(applyConnectStaffSignal(items, _s(_signal('zzz')), me: _me).reload, isTrue);
      expect(applyConnectStaffSignal(items, _s(_signal('a', preview: false)), me: _me).reload, isTrue);
      expect(applyConnectStaffSignal(items, _s(_signal('a', change: 'members')), me: _me).reload, isTrue);
      expect(applyConnectStaffSignal(items, _s(_signal('')), me: _me).reload, isTrue);
      expect(_s(_signal('')).affectsCounts, isTrue);
      expect(_s(_signal('a')).affectsCounts, isFalse);
      expect(_s(_signal('a', change: 'assignment')).affectsCounts, isTrue);
    });
  });

  group('nhóm khách: tin đồng nghiệp tính chưa đọc, @all là nhắc mình (máy chủ 29/12)', () {
    test('nhóm: tin của đồng nghiệp +1 chưa đọc (+1 @nhắc khi mentionsMe); 1-1: tin nhân viên khác không tính', () {
      final items = [_row('g', group: true), _row('d')];
      final g = applyConnectStaffSignal(items, _s(_signal('g', senderType: 'staff', senderId: 'staff-2')), me: _me).items[0].conversation;
      expect((g.unreadCount, g.unreadMentionCount), (1, 1));
      final quiet = applyConnectStaffSignal(items, _s(_signal('g', senderType: 'staff', senderId: 'staff-2', mentionsMe: false)), me: _me).items[0].conversation;
      expect((quiet.unreadCount, quiet.unreadMentionCount), (1, 0));
      final d = applyConnectStaffSignal(items, _s(_signal('d', senderType: 'staff', senderId: 'staff-2')), me: _me).items[1].conversation;
      expect((d.unreadCount, d.unreadMentionCount), (0, 0), reason: '1-1 với khách: chỉ tin của khách tính');
      final own = applyConnectStaffSignal([_row('g', group: true, unread: 3, mentions: 1)], _s(_signal('g', senderType: 'staff', senderId: _me)), me: _me).items[0].conversation;
      expect((own.unreadCount, own.unreadMentionCount), (0, 0), reason: 'mình gửi: đã đọc hết');
    });

    test('mình đọc ở máy khác: về 0 cả số @nhắc', () {
      final r = applyConnectStaffSignal([_row('g', group: true, mentions: 2)], _s(_signal('g', change: 'read', preview: false, actorType: 'staff', actorId: _me)), me: _me);
      expect((r.changed, r.items[0].conversation.unreadMentionCount), (true, 0));
    });

    test('chấm đỏ / số trên icon: cuộc tắt thông báo chỉ tính tin nhắc mình (kể cả @all); đánh dấu chưa đọc tính 1', () {
      ConnectInboxItem muted(String id, int unread, int mentions) => ConnectInboxItem(
        conversation: ConnectConversation(id: id, kind: ConnectConversationKind.group, title: id, participants: const [], unreadCount: unread, unreadMentionCount: mentions, muted: true),
        status: ConnectInboxStatus.open,
      );
      final marked = ConnectInboxItem(
        conversation: const ConnectConversation(id: 'm', kind: ConnectConversationKind.direct, title: 'm', participants: [], markedUnread: true),
        status: ConnectInboxStatus.open,
      );
      expect(connectChatListUnread([muted('x', 5, 2), _row('a', unread: 3), marked]), 2 + 3 + 1);
      expect(connectChatListUnread([muted('x', 1, 4)]), 1, reason: 'không quá số chưa đọc');
    });

    test('máy chủ trả unreadMentionCount trong danh sách', () {
      final c = ConnectConversation(id: 'g', kind: ConnectConversationKind.group, title: 'g', participants: const []).copyWith(unreadMentionCount: 3);
      expect(c.unreadMentionCount, 3);
    });
  });

  group('alert: báo trong app tin "Chờ nhận" / nhóm nhờ "Thêm người" / cuộc gọi nhỡ', () {
    final mine = [_row('a')];

    test('đọc trường alert của tín hiệu', () {
      expect(_s(_signal('a', alert: 'message')).alert, 'message');
      expect(_s(_signal('a', alert: 'call')).alert, 'call');
      expect(_s(_signal('a', alert: 'khac')).alert, isNull);
      expect(_s(_signal('a')).alert, isNull);
    });

    test('báo khi hội thoại không ở "Của tôi" hoặc là cuộc gọi nhỡ; không alert / đang mở đúng cuộc / tin ở "Của tôi" thì không', () {
      expect(connectStaffSignalNeedsAlert(_s(_signal('cho-nhan', alert: 'message')), mine), isTrue);
      expect(connectStaffSignalNeedsAlert(_s(_signal('A', alert: 'message')), mine), isFalse, reason: '"Của tôi" đã có thông báo đẩy / số chưa đọc');
      expect(connectStaffSignalNeedsAlert(_s(_signal('a', alert: 'call')), mine), isTrue);
      expect(connectStaffSignalNeedsAlert(_s(_signal('cho-nhan')), mine), isFalse);
      expect(connectStaffSignalNeedsAlert(_s(_signal('cho-nhan', alert: 'message')), mine, viewing: (id) => id == 'cho-nhan'), isFalse);
      expect(connectStaffSignalNeedsAlert(_s(_signal('a', alert: 'call')), mine, viewing: (id) => id == 'a'), isFalse);
      expect(connectStaffSignalNeedsAlert(_s(_signal('cho-nhan', change: 'read', alert: 'message')), mine), isFalse);
    });

    test('chữ banner như thông báo đẩy của máy chủ', () {
      final direct = _row('Chị Lan');
      expect(connectStaffAlertText(_s(_signal('x', alert: 'message')), direct), (title: 'Chị Lan · Khách hàng', body: 'Em gửi báo giá nhé'));
      final group = _row('Nhóm dự án A', group: true, people: const [ConnectParticipant(id: 'staff-2', displayName: 'Anh Tú', isStaff: true)]);
      expect(connectStaffAlertText(_s(_signal('x', senderType: 'staff', senderId: 'staff-2', alert: 'message')), group).title, 'Anh Tú · Nhóm dự án A');
      expect(connectStaffAlertText(_s(_signal('x', alert: 'call', preview: false)), direct).title, 'Cuộc gọi nhỡ từ Chị Lan');
      expect(connectStaffAlertText(_s(_signal('x', alert: 'message')), null).title, 'Khách hàng');
    });
  });

  group('ConnectChatListController', () {
    late MockConnectBackend backend;
    late _Chat chat;
    late ValueNotifier<bool> connected;
    late ConnectChatListController c;

    Future<void> start() async {
      backend = await setUpConnectEnv();
      chat = _Chat();
      connected = ValueNotifier<bool>(true);
      c = ConnectChatListController(inbox: ConnectServices.instance.inbox, chat: chat, connection: connected, pollInterval: const Duration(hours: 1), viewing: (_) => false);
      await c.start(TestAuth(staff: true, uid: MockConnectBackend.staffId, grants: {'connect.inbox.view'}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }

    int loads() => backend.calls.where((n) => n == 'inbox.chatList').length;

    test('tín hiệu có xem trước: sửa dòng, KHÔNG gọi API; dòng chưa có / không mã: gom nhiều tín hiệu thành MỘT lần tải sau ~1,2 giây', () async {
      await start();
      expect(c.items, isNotEmpty);
      final id = c.items.first.conversation.id;
      final before = loads();
      final unread = c.items.first.conversation.unreadCount;
      chat.ctrl.add(connectStaffEventFromSignal(_signal(id)));
      await Future<void>.delayed(const Duration(milliseconds: 1700));
      expect(loads(), before, reason: 'đủ dữ liệu: không tải lại');
      final row = c.items.firstWhere((i) => i.conversation.id == id).conversation;
      expect((row.unreadCount, row.lastMessage?.body), (unread + 1, 'Em gửi báo giá nhé'));
      for (var i = 0; i < 5; i++) {
        chat.ctrl.add(connectStaffEventFromSignal(_signal('moi-$i')));
      }
      chat.ctrl.add(connectStaffEventFromSignal(_signal('')));
      await Future<void>.delayed(const Duration(milliseconds: 600));
      expect(loads(), before, reason: 'chưa hết nhịp gom');
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      expect(loads(), before + 1, reason: 'gom thành một lần tải');
      c.dispose();
    });

    test('mình đọc ở máy khác (web / trợ lý): gỡ thông báo tin khách của hội thoại đó; người khác đọc thì không', () async {
      final dismissed = <String>[];
      ChatNotices.onDismiss = dismissed.add;
      addTearDown(() => ChatNotices.onDismiss = null);
      await start();
      final id = c.items.first.conversation.id;
      chat.ctrl.add(connectStaffEventFromSignal(_signal(id, change: 'read', actorType: 'staff', actorId: 'nguoi-khac', preview: false)));
      chat.ctrl.add(connectStaffEventFromSignal(_signal(id, change: 'read', actorType: 'staff', actorId: MockConnectBackend.staffId.toUpperCase(), preview: false)));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(dismissed, [id.toLowerCase()]);
      c.dispose();
    });

    test('tải xong danh sách: báo dịch vụ đẩy số chưa đọc từng hội thoại để gỡ thông báo của hội thoại đã đọc', () async {
      final swept = <Map<String, int>>[];
      ChatNotices.onSweep = (m, _) => swept.add(m);
      addTearDown(() => ChatNotices.onSweep = null);
      await start();
      expect(swept, isNotEmpty);
      expect(swept.last.keys.toSet(), {for (final i in c.items) i.conversation.id});
      expect(swept.last[c.items.first.conversation.id], c.items.first.conversation.unreadCount);
      c.dispose();
    });

    test('alert: bộ đếm nền báo trong app tin ở "Chờ nhận" (chưa có trong danh sách) và cuộc gọi nhỡ; tin ở "Của tôi" thì không', () async {
      final alerts = <ChatInAppAlert>[];
      ChatInAppAlerts.onAlert = alerts.add;
      addTearDown(() => ChatInAppAlerts.onAlert = null);
      backend = await setUpConnectEnv();
      chat = _Chat();
      connected = ValueNotifier<bool>(true);
      c = ConnectChatListController(
        inbox: ConnectServices.instance.inbox,
        chat: chat,
        connection: connected,
        pollInterval: const Duration(hours: 1),
        viewing: (_) => false,
        announceAlerts: true,
      );
      await c.start(TestAuth(staff: true, uid: MockConnectBackend.staffId, grants: {'connect.inbox.view'}));
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final id = c.items.first.conversation.id;
      chat.ctrl.add(connectStaffEventFromSignal(_signal(id, alert: 'message')));
      chat.ctrl.add(connectStaffEventFromSignal(_signal('cho-nhan-1', alert: 'message')));
      chat.ctrl.add(connectStaffEventFromSignal(_signal(id, alert: 'call', preview: false)));
      chat.ctrl.add(connectStaffEventFromSignal(_signal('cho-nhan-2')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect([for (final a in alerts) (a.conversationId, a.call)], [('cho-nhan-1', false), (id.toLowerCase(), true)]);
      expect(alerts.first.body, 'Em gửi báo giá nhé');
      expect(alerts.first.tag, 'ep-chat-x:connect:cho-nhan-1');
      expect(alerts.last.title, startsWith('Cuộc gọi nhỡ từ '));
      c.dispose();
    });

    test('alert: danh sách thường (không phải bộ đếm nền) không báo', () async {
      final alerts = <ChatInAppAlert>[];
      ChatInAppAlerts.onAlert = alerts.add;
      addTearDown(() => ChatInAppAlerts.onAlert = null);
      await start();
      chat.ctrl.add(connectStaffEventFromSignal(_signal('cho-nhan-1', alert: 'message')));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(alerts, isEmpty);
      c.dispose();
    });

    test('socket rớt rồi nối lại: tải bù một lần', () async {
      await start();
      final before = loads();
      connected.value = false;
      connected.value = true;
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(loads(), before + 1);
      c.dispose();
    });
  });
}
