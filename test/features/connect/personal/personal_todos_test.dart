import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_api.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_todo_store.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_thread.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_todos.dart';
import 'package:power_quality_analysis/features/connect/presentation/customer/cx_theme.dart';

import '../connect_test_support.dart';
import '../personal_test_support.dart';
import 'todo_test_support.dart';

Widget _host(Widget child) => wrapApp(auth: TestAuth(), home: Builder(builder: (ctx) => cxThemed(ctx, Scaffold(body: child))));

void main() {
  connectTestSetUpAll();

  group('API "Việc cần làm" (personal/todos)', () {
    late List<({String method, String path, Object? data, Map<String, dynamic>? query})> sent;
    late Object? reply;
    late PersonalApi api;

    setUp(() {
      sent = [];
      reply = {};
      api = PersonalApi.via((method, path, {data, query}) async {
        sent.add((method: method, path: path, data: data, query: query));
        return reply;
      });
    });

    test('GET: scope / status / conversationId / limit; đọc {items, nextCursor} và mảng trần', () async {
      reply = {
        'items': [todoJson('t1', 'Mua vé', dueAt: '2027-01-05T02:00:00Z')],
        'nextCursor': 'c2',
      };
      final page = await api.todos(scope: PersonalTodoScope.conversation, conversationId: 'pg-lop', status: PersonalTodoStatus.all, limit: 100);
      expect(sent.single.method, 'GET');
      expect(sent.single.path, 'personal/todos');
      expect(sent.single.query, {'scope': 'conversation', 'conversationId': 'pg-lop', 'status': 'all', 'limit': '100'});
      expect(page.items.single.title, 'Mua vé');
      expect(page.nextCursor, 'c2');
      reply = [todoJson('t2', 'Gọi điện')];
      expect((await api.todos()).items.single.id, 't2');
      expect(sent.last.query, {'scope': 'mine', 'status': 'open'});
    });

    test('đọc phòng thủ: máy chủ thiếu trường → mặc định (sửa / xoá được, không hạn, việc riêng)', () {
      final t = ConnectPersonalTodo.tryParse({'id': 'x', 'title': 'Việc'})!;
      expect(t.canEdit, isTrue);
      expect(t.canDelete, isTrue);
      expect(t.dueAt, isNull);
      expect(t.shared, isFalse);
      expect(t.done, isFalse);
      expect(ConnectPersonalTodo.tryParse({'title': 'không mã'}), isNull);
      expect(ConnectPersonalTodoPage.parse(null).items, isEmpty);
      final full = ConnectPersonalTodo.tryParse({
        ...todoJson('y', 'Chung', conversationId: 'pg-lop', conversationTitle: 'Lớp 12A', assignee: {'id': 'pa-lan', 'displayName': 'Lan'}, canEdit: false, canDelete: false),
        'sourceConversationId': 'pc-lan',
      })!;
      expect(full.shared, isTrue);
      expect(full.assignee?.displayName, 'Lan');
      expect(full.canEdit, isFalse);
      expect(full.sourceConversationId, 'pc-lan');
    });

    test('POST / PATCH (xoá giá trị = null, chỉ gửi khoá có đổi) / DELETE', () async {
      reply = todoJson('t9', 'Mua quà');
      final created = await api.createTodo(title: '  Mua quà ', dueAt: '2027-01-05', allDay: true, conversationId: 'pg-lop', assigneeId: 'pa-lan', sourceMessageId: 'm1');
      expect(created.id, 't9');
      expect(sent.last.data, {'title': 'Mua quà', 'dueAt': '2027-01-05', 'allDay': true, 'conversationId': 'pg-lop', 'assigneeId': 'pa-lan', 'sourceMessageId': 'm1'});
      await api.updateTodo('t9', done: true);
      expect(sent.last.method, 'PATCH');
      expect(sent.last.path, 'personal/todos/t9');
      expect(sent.last.data, {'done': true});
      await api.updateTodo('t9', title: 'Mua hoa', dueAt: kTodoClear, assigneeId: kTodoClear, note: kTodoClear);
      expect(sent.last.data, {'title': 'Mua hoa', 'note': null, 'dueAt': null, 'assigneeId': null});
      await api.deleteTodo('t9');
      expect((sent.last.method, sent.last.path), ('DELETE', 'personal/todos/t9'));
    });

    test('cài đặt / trang chính: diaryEnabled (vắng = tắt), todoOpenCount, todoDueToday', () async {
      reply = {'items': [], 'todoOpenCount': 4, 'todoDueToday': 2, 'diaryEnabled': false};
      final home = await api.home();
      expect(home.todoOpenCount, 4);
      expect(home.todoDueToday, 2);
      expect(home.diaryEnabled, isFalse);
      reply = {'items': []};
      final old = await api.home();
      expect(old.todoOpenCount, 0);
      expect(old.diaryEnabled, isNull);
    });
  });

  group('kho việc (PersonalTodoStore)', () {
    test('máy chủ chưa có route (404 không mã riêng): rỗng, không lỗi', () async {
      final store = PersonalTodoStore(
        api: () => PersonalApi.via((method, path, {data, query}) async => throw const ConnectApiException(status: 404, code: 'not-found')),
        ensure: () async => true,
      );
      addTearDown(store.dispose);
      await store.load();
      expect(store.unavailable, isTrue);
      expect(store.open, isEmpty);
      expect(store.error, isNull);
      expect(await store.forConversation('pg-lop'), isEmpty);
    });

    test('Việc hôm nay: quá hạn + hạn hôm nay trước; đánh dấu xong lỗi thì trả lại', () async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      var fail = false;
      final store = PersonalTodoStore(
        api: () => PersonalApi.via((method, path, {data, query}) async {
          if (method == 'PATCH' && fail) throw const ConnectApiException(status: 403, code: 'todo_forbidden');
          if (method == 'PATCH') return {...todoJson('a', 'Không hạn'), 'done': true};
          return {
            'items': [
              todoJson('a', 'Không hạn'),
              todoJson('b', 'Hôm nay', dueAt: vnDayIso(today), allDay: true),
              todoJson('c', 'Quá hạn', dueAt: today.subtract(const Duration(days: 2)).toUtc().toIso8601String()),
              todoJson('d', 'Tuần sau', dueAt: vnDayIso(today.add(const Duration(days: 7))), allDay: true),
            ],
          };
        }),
        ensure: () async => true,
      );
      addTearDown(store.dispose);
      await store.load();
      expect([for (final t in store.today) t.id], ['c', 'b', 'd', 'a']);
      fail = true;
      await expectLater(store.setDone(store.open!.firstWhere((t) => t.id == 'a'), true), throwsA(isA<ConnectApiException>()));
      expect(store.open!.any((t) => t.id == 'a' && !t.done), isTrue, reason: 'trả lại như cũ');
      expect(personalTodoErrorText(const ConnectApiException(status: 403, code: 'todo_forbidden')), 'Không có quyền');
      fail = false;
      await store.setDone(store.open!.firstWhere((t) => t.id == 'a'), true);
      expect(store.open!.any((t) => t.id == 'a'), isFalse, reason: 'xong thì rời danh sách đang mở');
    });
  });

  group('tab To do (PersonalTodoView)', () {
    testWidgets('chip Tất cả | Hôm nay | Nhóm | Đã xong; thêm nhanh; ô chọn để xong; bấm để sửa / xoá', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final todos = FakeTodoServer(p.server, [
        todoJson('t1', 'Nộp báo cáo', dueAt: vnDayIso(today), allDay: true),
        todoJson('t2', 'Mua bánh sinh nhật', conversationId: 'pg-lop', conversationTitle: 'Lớp 12A', assignee: {'id': 'pa-lan', 'displayName': 'Trần Thị Lan'}),
        todoJson('t3', 'Đặt vé', dueAt: vnDayIso(today.add(const Duration(days: 3))), allDay: true, conversationId: 'pc-lan', conversationTitle: 'Trần Thị Lan'),
        todoJson('t4', 'Việc cũ', done: true),
      ]);
      await setScreen(tester, width: 320, height: 760);
      await tester.pumpWidget(_host(PersonalTodoView(controller: p.controller, isGroup: (id) => id == 'pg-lop')));
      await settle(tester, frames: 8);

      for (var i = 0; i < 4; i++) {
        expect(find.byKey(Key('todoFilter_$i')), findsOneWidget);
      }
      expect(find.byKey(const Key('todo_t1')), findsOneWidget);
      expect(find.byKey(const Key('todo_t2')), findsOneWidget);
      expect(find.byKey(const Key('todo_t4')), findsNothing, reason: 'Tất cả = việc đang mở');
      expect(find.text('Hôm nay'), findsWidgets);
      expect(find.byKey(const Key('todoChat_t2')), findsOneWidget, reason: 'chip cuộc trò chuyện');
      expect(find.byKey(const Key('todoAssigneeAvatar_t2')), findsOneWidget, reason: 'ảnh người được giao');
      expect(tester.takeException(), isNull);

      await tester.ensureVisible(find.byKey(const Key('todoFilter_1')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('todoFilter_1')));
      await settle(tester);
      expect(find.byKey(const Key('todo_t1')), findsOneWidget);
      expect(find.byKey(const Key('todo_t2')), findsNothing, reason: 'Hôm nay: chỉ việc hạn hôm nay / quá hạn');
      await tester.ensureVisible(find.byKey(const Key('todoFilter_2')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('todoFilter_2')));
      await settle(tester);
      expect(find.byKey(const Key('todo_t2')), findsOneWidget);
      expect(find.byKey(const Key('todo_t3')), findsNothing, reason: 'Nhóm: việc của nhóm, không phải chat 1-1');
      await tester.ensureVisible(find.byKey(const Key('todoFilter_3')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('todoFilter_3')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('todo_t4')), findsOneWidget);
      expect(find.byKey(const Key('todoQuickAdd')), findsNothing);
      await tester.ensureVisible(find.byKey(const Key('todoFilter_0')));
      await tester.pump();
      await tester.tap(find.byKey(const Key('todoFilter_0')));
      await settle(tester);

      await tester.enterText(find.byKey(const Key('todoQuickAdd')), 'Gửi hồ sơ');
      await tester.tap(find.byKey(const Key('todoQuickAddButton')));
      await settle(tester, frames: 8);
      expect(todos.calls('POST').single.body, {'title': 'Gửi hồ sơ'});
      expect(find.text('Gửi hồ sơ'), findsOneWidget);

      await tester.tap(find.byKey(const Key('todoCheck_t1')));
      await settle(tester, frames: 8);
      expect(todos.calls('PATCH').last.body, {'done': true});
      expect(find.byKey(const Key('todo_t1')), findsNothing, reason: 'xong rời danh sách đang mở');

      await tester.tap(find.byKey(const Key('todo_t2')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('todoSheet')), findsOneWidget);
      expect(find.byKey(const Key('todoAssignee')), findsOneWidget, reason: 'việc của nhóm: có "Giao cho"');
      await tester.enterText(find.byKey(const Key('todoTitle')), 'Mua bánh kem');
      await tester.tap(find.byKey(const Key('todoSave')));
      await settle(tester, frames: 8);
      expect(todos.calls('PATCH').last.body, {'title': 'Mua bánh kem'}, reason: 'chỉ gửi khoá có đổi');
      expect(find.text('Mua bánh kem'), findsOneWidget);

      await tester.tap(find.byKey(const Key('todo_t3')));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('todoAssignee')), findsNothing, reason: 'chat 1-1: không giao');
      await tester.tap(find.byKey(const Key('todoDelete')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('todoDeleteConfirm')));
      await settle(tester, frames: 8);
      expect(todos.calls('DELETE').single.path, '$kTodoBase/t3');
      expect(find.byKey(const Key('todo_t3')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('không phải người tạo: không sửa được, chỉ "Xong"; không có Xoá', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      final todos = FakeTodoServer(p.server, [todoJson('t5', 'Việc được giao', conversationId: 'pg-lop', conversationTitle: 'Lớp 12A', canEdit: false, canDelete: false)]);
      await setScreen(tester, width: 360, height: 760);
      await tester.pumpWidget(_host(PersonalTodoView(controller: p.controller, isGroup: (_) => true)));
      await settle(tester, frames: 8);
      await tester.tap(find.byKey(const Key('todo_t5')));
      await settle(tester, frames: 8);
      expect(tester.widget<TextField>(find.byKey(const Key('todoTitle'))).enabled, isFalse);
      expect(find.byKey(const Key('todoDelete')), findsNothing);
      expect(find.byKey(const Key('todoSave')), findsNothing);
      await tester.tap(find.byKey(const Key('todoToggleDone')));
      await settle(tester, frames: 8);
      expect(todos.calls('PATCH').single.body, {'done': true});
    });

    testWidgets('máy chủ chưa có "Việc cần làm": trống gọn, không lỗi', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      await setScreen(tester, width: 320, height: 700);
      await tester.pumpWidget(_host(PersonalTodoView(controller: p.controller)));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('todoEmpty')), findsOneWidget);
      expect(p.controller.todos.unavailable, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('màn thông tin hội thoại: "Việc cần làm" của chat', () {
    testWidgets('liệt kê việc của cuộc này, thêm việc gắn conversationId; tín hiệu đổi hội thoại → tải lại', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      final todos = FakeTodoServer(p.server, [
        todoJson('g1', 'Chuẩn bị loa', conversationId: 'pg-lop', conversationTitle: 'Lớp 12A'),
        todoJson('g2', 'Đã đặt bàn', conversationId: 'pg-lop', done: true),
        todoJson('x1', 'Của cuộc khác', conversationId: 'pc-lan'),
      ]);
      await setScreen(tester, width: 360, height: 800);
      await tester.pumpWidget(_host(ListView(children: [PersonalChatTodosCard(controller: p.controller, conversationId: 'pg-lop', group: true)])));
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('todo_g1')), findsOneWidget);
      expect(find.byKey(const Key('todo_x1')), findsNothing);
      expect(find.byKey(const Key('todoChat_g1')), findsNothing, reason: 'trong chính cuộc đó: không chip cuộc trò chuyện');
      expect(find.byKey(const Key('todo_g2')), findsNothing, reason: 'đã xong thu gọn');
      expect(find.text('Đã xong (1)'), findsOneWidget);
      final get = todos.calls('GET').last.uri.queryParameters;
      expect(get['scope'], 'conversation');
      expect(get['conversationId'], 'pg-lop');

      await tester.tap(find.byKey(const Key('chatTodoAdd')));
      await settle(tester, frames: 8);
      await tester.enterText(find.byKey(const Key('todoTitle')), 'Thuê xe');
      await tester.tap(find.byKey(const Key('todoSave')));
      await settle(tester, frames: 10);
      expect(todos.calls('POST').single.body, {'title': 'Thuê xe', 'conversationId': 'pg-lop'});
      expect(find.text('Thuê xe'), findsOneWidget);

      // Người khác thêm việc chung: máy chủ phát connect.customer.changed {change: 'conversation'} → tải lại.
      todos.byId['g3'] = todoJson('g3', 'Lan thêm việc', conversationId: 'pg-lop');
      final before = todos.calls('GET').length;
      backend.events.add(const ConnectEvent(ConnectEventKind.conversation, conversationId: 'pg-lop', tenantCode: 'ca-nhan'));
      await settle(tester, frames: 8);
      expect(todos.calls('GET').length, greaterThan(before));
      expect(find.text('Lan thêm việc'), findsOneWidget);
    });
  });

  group('"Tạo việc" từ tin nhắn (chat cá nhân)', () {
    testWidgets('menu nhấn giữ của tin chữ có "Tạo việc": tên = chữ của tin, gắn tin nguồn + cuộc trò chuyện', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      final todos = FakeTodoServer(p.server);
      final b = PersonalChatThreadBackend(controller: p.controller, repository: p.controller.personalChatRepository, conversationId: 'pc-lan', title: 'Lan', selfId: 'pa-me');
      addTearDown(b.dispose);
      late BuildContext ctx;
      await setScreen(tester, width: 360, height: 800);
      await tester.pumpWidget(_host(Builder(builder: (c) {
        ctx = c;
        return const SizedBox();
      })));
      unawaited(p.controller.ensureSession());
      await settle(tester);
      ChatMessage msg(String id, String kind, String body) => ChatMessage(id: id, conversationId: 'pc-lan', senderId: 'pa-lan', kind: kind, body: body, createdAt: '2027-01-02T00:00:00Z', updatedAt: '2027-01-02T00:00:00Z');
      expect(b.extraMessageActions(ctx, msg('s1', 'system', 'Lan đã vào nhóm')), isEmpty);
      final actions = b.extraMessageActions(ctx, msg('m1', 'text', 'Nhớ mang hồ sơ sáng mai'));
      expect(actions.single.title, 'Tạo việc');
      actions.single.onTap();
      await settle(tester, frames: 8);
      expect(tester.widget<TextField>(find.byKey(const Key('todoTitle'))).controller!.text, 'Nhớ mang hồ sơ sáng mai');
      await tester.tap(find.byKey(const Key('todoSave')));
      await settle(tester, frames: 8);
      expect(todos.calls('POST').single.body, {'title': 'Nhớ mang hồ sơ sáng mai', 'conversationId': 'pc-lan', 'sourceMessageId': 'm1'});
      expect(find.text('Đã tạo việc'), findsOneWidget);
    });
  });

  test('nhãn hạn ngắn', () {
    final now = DateTime(2027, 1, 2, 10);
    String label(String? due, {bool allDay = false}) => personalTodoDueLabel(ConnectPersonalTodo(id: 'x', title: 'x', dueAt: due == null ? null : DateTime.parse(due), allDay: allDay), now);
    expect(label(null), '');
    expect(label(vnDayIso(DateTime(2027, 1, 2)), allDay: true), 'Hôm nay');
    expect(label(vnDayIso(DateTime(2027, 1, 3)), allDay: true), 'Mai');
    expect(label(vnDayIso(DateTime(2027, 3, 9)), allDay: true), '09/03');
    expect(label(DateTime(2027, 1, 2, 14, 30).toUtc().toIso8601String()), 'Hôm nay 14:30');
    expect(label(vnDayIso(DateTime(2028, 1, 2)), allDay: true), '02/01/2028');
  });
}
