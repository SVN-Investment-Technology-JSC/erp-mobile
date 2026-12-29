import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_partner.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_sheets.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_group_info_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';

import 'connect_test_support.dart';

/// Lời gọi đã ghi của [RecordingTransport].
typedef RecordedCall = ({String method, String path, Object? data, Map<String, dynamic>? query});

/// Đường gửi giả của [ApiConnectChatRepository]: ghi lời gọi, trả theo [reply] (mặc định `{}`).
class RecordingTransport implements ConnectChatTransport {
  RecordingTransport({this.staffSide = false, this.selfId = 'me'});
  @override
  final bool staffSide;
  @override
  final String selfId;
  final List<RecordedCall> calls = [];
  Object? Function(String method, String path)? reply;

  @override
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    calls.add((method: method, path: path, data: data, query: query));
    return reply?.call(method, path) ?? <String, dynamic>{};
  }

  @override
  Future<void> putSigned(String url, List<int> bytes, Map<String, String> headers) async {}
  @override
  Stream<ConnectEvent> events() => const Stream.empty();
  @override
  void emit(String event, Object data) {}
}

Map<String, dynamic> reminderJson(String id, {String audience = 'SELF', bool canManage = true}) => {
  'id': id,
  'conversationId': 'c1',
  'messageId': null,
  'title': 'Gọi lại khách',
  'remindAt': '2027-01-02T02:00:00.000Z',
  'repeat': 'NONE',
  'audience': audience,
  'createdBy': 'me',
  'createdByName': 'An',
  'done': false,
  'fired': false,
  'canManage': canManage,
};

void main() {
  connectTestSetUpAll();

  group('API nhắc hẹn chat với khách (svn-connect.md 4.3.16)', () {
    test('nhân viên: GET/POST/PATCH/DELETE đúng hậu tố chat/reminders, "Cả cuộc" gửi ALL', () async {
      final t = RecordingTransport(staffSide: true)
        ..reply = (m, p) => p.endsWith('conversations/c1') && m == 'GET' ? {'reminders': [reminderJson('r1', audience: 'ALL')]} : reminderJson('r2');
      final repo = ApiConnectChatRepository(t);
      expect(repo.capabilities.reminders, isTrue);
      expect(repo.capabilities.reminderAll, isTrue);
      final list = await repo.listReminders('c1');
      expect((list.single.id, list.single.audience, list.single.canManage), ('r1', 'ALL', true));
      expect(t.calls.last.path, 'chat/reminders/conversations/c1');
      final at = DateTime.utc(2027, 1, 2, 9);
      final r = await repo.createReminder('c1', title: ' Gọi lại ', remindAt: at, repeat: 'DAILY', audience: 'ALL', messageId: 'm9');
      expect(r.id, 'r2');
      expect((t.calls.last.method, t.calls.last.path), ('POST', 'chat/reminders/conversations/c1'));
      expect(t.calls.last.data, {'title': 'Gọi lại', 'remindAt': at.toIso8601String(), 'repeat': 'DAILY', 'audience': 'ALL', 'messageId': 'm9'});
      await repo.updateReminder('r2', done: true);
      expect((t.calls.last.method, t.calls.last.path), ('PATCH', 'chat/reminders/r2'));
      expect(t.calls.last.data, {'done': true});
      await repo.deleteReminder('r2');
      expect((t.calls.last.method, t.calls.last.path), ('DELETE', 'chat/reminders/r2'));
    });

    test('khách (và cầu nối): không bao giờ gửi ALL; bản trả bọc { reminder } vẫn đọc được', () async {
      final t = RecordingTransport()..reply = (m, p) => {'reminder': reminderJson('r3')};
      final repo = ApiConnectChatRepository(t);
      expect(repo.capabilities.reminderAll, isFalse);
      final r = await repo.createReminder('c1', title: 'x', remindAt: DateTime.utc(2027), audience: 'ALL');
      expect(r.id, 'r3');
      expect((t.calls.last.data as Map)['audience'], 'SELF');
      await repo.updateReminder('r3', audience: 'ALL', title: 'y');
      expect(t.calls.last.data, {'title': 'y'});
    });

    test('cầu nối tài khoản ERP: chat/reminders, vị trí trực tiếp, trạng thái trực tuyến đều qua được', () {
      for (final p in [
        'chat/reminders/conversations/c1',
        'chat/reminders/r1',
        'chat/conversations/c1/messages/m1/location',
        'chat/conversations/c1/messages/m1/location/stop',
        'chat/conversations/c1/messages/m1/location/trail',
        'chat/presence',
      ]) {
        expect(connectPartnerRouteAllowed(p), isTrue, reason: p);
      }
    });
  });

  group('giao diện nhắc hẹn', () {
    late MockConnectBackend backend;
    HttpOverrides? previous;

    setUp(() async {
      backend = await setUpConnectEnv();
      previous = HttpOverrides.current;
      HttpOverrides.global = RecordingHttpOverrides();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
    });
    tearDown(() => HttpOverrides.global = previous);

    Future<void> openSheet(WidgetTester tester, {required bool staff, double width = 400, double scale = 1.0}) async {
      await setScreen(tester, width: width, height: 800);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = staff ? ConnectServices.instance.staffChat : ConnectServices.instance.customerChat;
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: staff),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(key: const Key('go'), onPressed: () => showConnectRemindersSheet(ctx, repository: repo, conversationId: 'conv-1'), child: const Text('go')),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester, frames: 10);
    }

    for (final width in [320.0, 480.0]) {
      for (final scale in [1.3, 1.6]) {
        testWidgets('nhân viên: "Nhắc tôi" / "Cả cuộc", tạo nhắc Cả cuộc (rộng $width, chữ x$scale)', (tester) async {
          await openSheet(tester, staff: true, width: width, scale: scale);
          expect(find.text('Nhắc hẹn'), findsOneWidget);
          await tester.tap(find.byKey(const Key('remindersCreate')));
          await settle(tester);
          expect(find.text('Nhắc tôi'), findsOneWidget);
          expect(find.text('Cả cuộc'), findsOneWidget);
          await tester.scrollUntilVisible(find.byKey(const Key('reminderAudienceAll')), 40, scrollable: find.descendant(of: find.byType(AlertDialog), matching: find.byType(Scrollable)).first);
          await settle(tester, frames: 2);
          await tester.tap(find.byKey(const Key('reminderAudienceAll')));
          await settle(tester, frames: 2);
          await tester.enterText(find.byKey(const Key('reminderTitle')), 'Gửi báo giá');
          await tester.ensureVisible(find.byKey(const Key('reminderSave')));
          await tester.tap(find.byKey(const Key('reminderSave')));
          await settle(tester, frames: 10);
          final saved = backend.tenant('demo').reminders.values.single;
          expect((saved.title, saved.audience), ('Gửi báo giá', 'ALL'));
          expect(find.text('Gửi báo giá'), findsOneWidget, reason: 'danh sách tải lại');
          expect(tester.takeException(), isNull);
        });

        testWidgets('khách: chỉ "Nhắc tôi" (không có phần chọn phạm vi) (rộng $width, chữ x$scale)', (tester) async {
          await openSheet(tester, staff: false, width: width, scale: scale);
          await tester.tap(find.byKey(const Key('remindersCreate')));
          await settle(tester);
          expect(find.byKey(const Key('reminderAudienceAll')), findsNothing);
          expect(find.text('Cả cuộc'), findsNothing);
          await tester.enterText(find.byKey(const Key('reminderTitle')), 'Nhớ chuyển khoản');
          await tester.ensureVisible(find.byKey(const Key('reminderSave')));
          await tester.tap(find.byKey(const Key('reminderSave')));
          await settle(tester, frames: 10);
          expect(backend.tenant('demo').reminders.values.single.audience, 'SELF');
          expect(find.text('Nhớ chuyển khoản'), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }

    testWidgets('khung chat khách phía nhân viên: "⋯ > Nhắc hẹn", "Nhắc về tin này", mục Nhắc hẹn ở thông tin nhóm', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      backend.append('demo', 'conv-group', 'cust-1', 'Mai giao hàng nhé');
      final item = await ConnectServices.instance.inbox.conversation('conv-group');
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}),
        home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item), child: const Text('go')))),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      // ⋯ > Nhắc hẹn
      await tapChatTool(tester, 'chatToolsReminders');
      expect(find.text('Nhắc hẹn'), findsWidgets);
      expect(find.byKey(const Key('remindersCreate')), findsOneWidget);
      Navigator.of(tester.element(find.byKey(const Key('remindersCreate')))).pop();
      await settle(tester);
      // Nhấn giữ tin → "Nhắc về tin này" mở hộp tạo nhắc kèm nội dung tin.
      await tester.longPress(find.text('Mai giao hàng nhé'));
      await settle(tester);
      expect(find.text('Nhắc về tin này'), findsOneWidget);
      await tester.tap(find.text('Nhắc về tin này'));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('reminderTitle')), findsOneWidget);
      expect(find.widgetWithText(TextField, 'Mai giao hàng nhé'), findsOneWidget);
      await tester.tap(find.byKey(const Key('reminderSave')));
      await settle(tester, frames: 10);
      final saved = backend.tenant('demo').reminders.values.single;
      expect(saved.messageId, backend.tenant('demo').messages['conv-group']!.last.id);
      expect(tester.takeException(), isNull);
    });

    testWidgets('màn thông tin nhóm khách có mục "Nhắc hẹn"', (tester) async {
      await setScreen(tester, width: 360, height: 900);
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true),
        home: ConnectGroupInfoScreen(repository: ConnectServices.instance.staffChat, conversationId: 'conv-group', selfId: MockConnectBackend.staffId),
      ));
      await settle(tester, frames: 10);
      final tile = find.byKey(const Key('infoReminders'));
      await tester.scrollUntilVisible(tile, 200, scrollable: find.byType(Scrollable).first);
      await tester.tap(tile);
      await settle(tester, frames: 8);
      expect(find.byKey(const Key('remindersCreate')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
