import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_presence.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';

import 'connect_test_support.dart';
import 'recording_transport.dart';

ConnectPresence _p(String conv, String who, {bool online = true, DateTime? seen, String type = 'customer'}) =>
    ConnectPresence(conversationId: conv, participantType: type, participantId: who, online: online, lastSeenAt: seen);

void main() {
  connectTestSetUpAll();

  group('dữ liệu trạng thái trực tuyến (svn-connect.md 4.3.15)', () {
    test('GET chat/presence?conversationIds=a,b (≤ 50 mã), đọc mục', () async {
      final t = RecordingTransport(staffSide: true)
        ..reply = (m, p) => {
          'items': [
            {'conversationId': 'c1', 'participantType': 'customer', 'participantId': 'cu1', 'online': false, 'lastSeenAt': '2026-12-29T08:00:00Z'},
            {'conversationId': null, 'participantId': 'x'},
          ],
        };
      final repo = ApiConnectChatRepository(t);
      expect(repo.capabilities.presenceSignals, isTrue);
      final ids = [for (var i = 0; i < 60; i++) 'c$i'];
      final items = await repo.presence(ids);
      expect((t.calls.last.method, t.calls.last.path), ('GET', 'chat/presence'));
      expect(t.calls.last.query!['conversationIds'], ids.take(50).join(','));
      expect(items.single.participantId, 'cu1');
      expect(items.single.lastSeenAt, DateTime.utc(2026, 12, 29, 8));
      expect(ApiConnectChatRepository(RecordingTransport()).capabilities.presenceSignals, isFalse, reason: 'khách không có tín hiệu đẩy');
    });

    test('chữ: Đang trực tuyến / Hoạt động … trước / không biết lần cuối thì không hiện', () {
      final now = DateTime(2026, 12, 29, 12);
      expect(connectPresenceText(_p('c', 'a')), 'Đang trực tuyến');
      expect(connectPresenceText(_p('c', 'a', online: false, seen: now.subtract(const Duration(minutes: 5))), now: now), 'Hoạt động 5 phút trước');
      expect(connectPresenceText(_p('c', 'a', online: false, seen: now.subtract(const Duration(hours: 3))), now: now), 'Hoạt động 3 giờ trước');
      expect(connectPresenceText(_p('c', 'a', online: false), now: now), isNull);
      expect(connectPresenceText(null), isNull);
      // Khách xem: nhiều nhân viên, ai trực tuyến là trực tuyến.
      expect(connectPresenceMerge([_p('c', 's1', online: false, seen: now), _p('c', 's2')])!.participantId, 's2');
    });

    testWidgets('kho: gom nhiều nơi đăng ký thành một lần hỏi, tín hiệu đẩy cập nhật mọi hội thoại của khách, hết nơi theo dõi thì dừng', (tester) async {
      final asked = <List<String>>[];
      void Function(Map<String, dynamic>)? push;
      final store = ConnectPresenceStore(
        fetch: (ids) async {
          asked.add(ids);
          return [for (final id in ids) _p(id, 'cu1', online: false, seen: DateTime.utc(2026))];
        },
        refreshEvery: const Duration(minutes: 1),
        signals: (onData) {
          push = onData;
          return () => push = null;
        },
      );
      final offA = store.watch(['C1']);
      final offB = store.watch(['c2', 'c1']);
      await tester.pump(const Duration(milliseconds: 300));
      expect(asked.length, 1);
      expect(asked.single.toSet(), {'c1', 'c2'});
      expect(store.onlineOf('c1'), isFalse);
      push!({'participantType': 'customer', 'participantId': 'CU1', 'online': true, 'lastSeenAt': null});
      expect((store.onlineOf('c1'), store.onlineOf('c2')), (true, true));
      offA();
      expect(store.watched, {'c1', 'c2'});
      offB();
      expect(store.watched, isEmpty);
      expect(push, isNull, reason: 'thôi nghe tín hiệu');
      expect(store.presenceOf('c1'), isNull);
    });
  });

  group('giao diện', () {
    late MockConnectBackend backend;
    HttpOverrides? previous;

    setUp(() async {
      backend = await setUpConnectEnv();
      ConnectPresenceStore.resetForTest();
      previous = HttpOverrides.current;
      HttpOverrides.global = RecordingHttpOverrides();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
    });
    tearDown(() => HttpOverrides.global = previous);

    Future<void> openStaff(WidgetTester tester, String id, {double width = 400}) async {
      await setScreen(tester, width: width, height: 900);
      final item = await ConnectServices.instance.inbox.conversation(id);
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}),
        home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item), child: const Text('go')))),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester, frames: 12);
    }

    for (final width in [320.0, 480.0]) {
      testWidgets('nhân viên: đầu khung 1-1 "Đang trực tuyến" + chấm xanh khi khách cho hiện (rộng $width, chữ x1.6)', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.6;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        backend.presence['conv-direct'] = [_p('conv-direct', 'cust-1')];
        await openStaff(tester, 'conv-direct', width: width);
        expect(find.text('Đang trực tuyến'), findsOneWidget);
        expect(find.text('Chưa xác minh SĐT'), findsNothing, reason: 'trạng thái thay dòng phụ "Khách hàng / Chưa xác minh SĐT"');
        expect(find.byKey(const Key('connectOnlineDot')), findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('nhân viên: khách tắt hiện trạng thái (không có mục) thì giữ dòng phụ cũ, không chấm', (tester) async {
      await openStaff(tester, 'conv-direct');
      expect(find.text('Đang trực tuyến'), findsNothing);
      expect(find.text('Chưa xác minh SĐT'), findsOneWidget);
      expect(find.byKey(const Key('connectOnlineDot')), findsNothing);
    });

    testWidgets('nhóm khách: không hỏi trạng thái', (tester) async {
      backend.presence['conv-group'] = [_p('conv-group', 'cust-1')];
      await openStaff(tester, 'conv-group');
      expect(backend.calls.where((c) => c.endsWith('.presence')), isEmpty);
      expect(find.text('Đang trực tuyến'), findsNothing);
    });

    testWidgets('khách: đầu khung hiện nhân viên đang trao đổi trực tuyến / lần cuối', (tester) async {
      await setScreen(tester, width: 360, height: 800);
      backend.presence['conv-direct'] = [_p('conv-direct', MockConnectBackend.staffId, online: false, seen: DateTime.now().subtract(const Duration(minutes: 7)), type: 'staff')];
      final repo = ConnectServices.instance.customerChat;
      final c = (await repo.listConversations()).firstWhere((x) => x.id == 'conv-direct');
      final b = ConnectChatThreadBackend(repository: repo, conversationId: c.id, title: 'Nguyễn Văn An', selfId: backend.tenant('demo').meId, participants: c.participants, initialConversation: c);
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(),
        home: ChatThreadScreen(conversation: connectConversationToChat(c), title: 'Nguyễn Văn An', subtitle: 'Công ty Demo', backend: b),
      ));
      await settle(tester, frames: 10);
      expect(find.text('Hoạt động 7 phút trước'), findsOneWidget);
      expect(find.byKey(const Key('connectOnlineDot')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('tab Khách hàng: chấm xanh ở dòng 1-1 của khách đang trực tuyến', (tester) async {
      await setScreen(tester, width: 360, height: 800);
      backend.presence['conv-direct'] = [_p('conv-direct', 'cust-1')];
      await pumpStaffCustomers(tester, TestAuth(staff: true, grants: {'connect.inbox.view'}), frames: 14);
      final row = find.byKey(customerRow('conv-direct'));
      expect(row, findsOneWidget);
      expect(find.descendant(of: row, matching: find.byKey(const Key('connectOnlineDot'))), findsOneWidget);
      expect(find.byKey(const Key('connectOnlineDot')), findsOneWidget, reason: 'dòng khác (nhóm, khách không cho hiện) không có chấm');
    });
  });
}
