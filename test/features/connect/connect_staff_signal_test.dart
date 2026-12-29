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
import 'package:power_quality_analysis/features/notifications/domain/chat_push_logic.dart' show ChatNotices;

import 'connect_test_support.dart';

const _me = 'staff-1';

ConnectInboxItem _row(String id, {int unread = 0, DateTime? at}) => ConnectInboxItem(
  conversation: ConnectConversation(id: id, kind: ConnectConversationKind.direct, title: id, participants: const [], unreadCount: unread, lastMessageAt: at ?? DateTime.utc(2026, 12, 29, 8)),
  status: ConnectInboxStatus.open,
);

Map<String, dynamic> _signal(String id, {String change = 'message', String senderType = 'customer', String? senderId = 'cu-1', bool preview = true, String? actorType, String? actorId}) => {
  'conversationId': id,
  'messageId': 'msg-9',
  'change': change,
  'actorType': actorType ?? senderType,
  'actorId': actorId ?? senderId,
  if (preview)
    'preview': {'excerpt': 'Em gửi báo giá nhé', 'senderType': senderType, 'senderId': senderId, 'hasAttachments': false, 'at': '2026-12-29T10:00:00.000Z', 'mentionsMe': true},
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
