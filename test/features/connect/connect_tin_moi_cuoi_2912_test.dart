import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';

import 'connect_test_support.dart';

/// Góp ý 29/12: trong chat với khách, tin mới nhất phải luôn hiện đủ sau khi gửi / nhận (như chat nội bộ): khung tin thấp lại (thanh "Trả lời",
/// bàn phím, dòng "đang nhập") hay cuối dải tin cao lên (ảnh tải xong đổi tỉ lệ) thì bám theo cuối; hội thoại vừa có tin lên đầu tab Khách hàng ngay.
void main() {
  connectTestSetUpAll();

  late MockConnectBackend backend;
  HttpOverrides? previous;

  setUp(() async {
    backend = await setUpConnectEnv();
    previous = HttpOverrides.current;
    HttpOverrides.global = RecordingHttpOverrides();
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
  });
  tearDown(() => HttpOverrides.global = previous);

  ScrollPosition listPosition(WidgetTester tester) =>
      tester.state<ScrollableState>(find.descendant(of: find.byType(ChatThreadScreen), matching: find.byType(Scrollable)).first).position;

  void expectAtBottom(WidgetTester tester, String why) {
    final p = listPosition(tester);
    expect(p.maxScrollExtent - p.pixels, lessThan(1.0), reason: why);
  }

  Future<void> openStaff(WidgetTester tester, {double width = 360, double keyboard = 0}) async {
    await setScreen(tester, width: width, height: 760, keyboard: keyboard);
    for (var i = 0; i < 24; i++) {
      backend.append('demo', 'conv-direct', i.isEven ? 'cust-1' : MockConnectBackend.staffId, 'Tin số $i: nội dung đủ dài để chiếm chỗ trong khung chat');
    }
    final item = await ConnectServices.instance.inbox.conversation('conv-direct');
    await tester.pumpWidget(wrapApp(
      auth: TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'}),
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item), child: const Text('go')))),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester, frames: 16);
  }

  for (final width in [320.0, 480.0]) {
    testWidgets('thanh "Trả lời" hiện dưới khung tin: tin cuối vẫn hiện đủ (rộng $width, chữ x1.5)', (tester) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.5;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await openStaff(tester, width: width);
      expectAtBottom(tester, 'mở khung: ở cuối');
      await tester.longPress(find.textContaining('Tin số 22'));
      await settle(tester);
      await tester.tap(find.text('Trả lời').first);
      await settle(tester, frames: 8);
      expect(find.textContaining('Trả lời Phạm'), findsOneWidget, reason: 'thanh Trả lời hiện');
      expectAtBottom(tester, 'khung tin thấp lại thì bám cuối, tin đang trả lời không bị che');
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('bàn phím mở (khung tin thấp lại): vẫn ở cuối', (tester) async {
    await openStaff(tester);
    expectAtBottom(tester, 'mở khung');
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await settle(tester, frames: 8);
    expectAtBottom(tester, 'bàn phím mở thì bám cuối');
  });

  // Góp ý 30/12 (anh Hoàng): bấm vào ô soạn, bàn phím trượt lên từng khung hình như máy thật thì không thấy tin. Bàn phím bật dần nhiều bước
  // (mỗi khung một chút), kể cả khi đang cách cuối một đoạn ngắn, vẫn phải bám cuối; bàn phím đang mở mà có tin mới thì tin mới hiện đủ.
  Future<void> slideKeyboard(WidgetTester tester, {double to = 320, int steps = 12}) async {
    for (var i = 1; i <= steps; i++) {
      tester.view.viewInsets = FakeViewPadding(bottom: to * i / steps);
      await tester.pump(const Duration(milliseconds: 16));
    }
    await settle(tester, frames: 6);
  }

  testWidgets('bấm ô soạn, bàn phím trượt lên dần: tin cuối vẫn hiện đủ', (tester) async {
    await openStaff(tester);
    expectAtBottom(tester, 'mở khung');
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await slideKeyboard(tester);
    expectAtBottom(tester, 'bàn phím trượt lên từng khung hình vẫn bám cuối');
    expect(find.textContaining('Tin số 23'), findsOneWidget);
    // Đổi bàn phím (cao hơn, vd. bàn phím emoji) rồi thu lại: vẫn ở cuối.
    await slideKeyboard(tester, to: 380, steps: 4);
    expectAtBottom(tester, 'bàn phím cao thêm vẫn bám cuối');
    await slideKeyboard(tester, to: 0, steps: 6);
    expectAtBottom(tester, 'bàn phím thu lại vẫn ở cuối');
  });

  testWidgets('đang cách cuối một đoạn ngắn (chưa tới ngưỡng) rồi bấm ô soạn: vẫn kéo về cuối', (tester) async {
    await openStaff(tester);
    final p = listPosition(tester);
    p.jumpTo(p.maxScrollExtent - 90);
    await settle(tester, frames: 4);
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await slideKeyboard(tester);
    expectAtBottom(tester, 'gần cuối thì bàn phím mở cũng kéo về cuối');
  });

  testWidgets('đang đọc tin cũ (xa cuối) rồi bấm ô soạn: không bị kéo giật xuống', (tester) async {
    await openStaff(tester);
    final p = listPosition(tester);
    p.jumpTo(0);
    await settle(tester, frames: 4);
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await slideKeyboard(tester);
    expect(listPosition(tester).pixels, lessThan(listPosition(tester).maxScrollExtent - 200), reason: 'đang đọc tin cũ thì giữ chỗ');
  });

  testWidgets('bàn phím đang mở, có tin mới: tự cuộn xuống tin mới', (tester) async {
    await openStaff(tester);
    await tester.tap(find.byType(TextField).last);
    await tester.pump();
    await slideKeyboard(tester);
    backend.append('demo', 'conv-direct', 'cust-1', 'Tin mới lúc đang gõ');
    backend.events.add(const ConnectEvent(ConnectEventKind.message, conversationId: 'conv-direct', tenantCode: 'demo'));
    await settle(tester, frames: 16);
    expect(find.text('Tin mới lúc đang gõ'), findsOneWidget);
    expectAtBottom(tester, 'tin mới hiện đủ trên bàn phím');
  });

  testWidgets('nhận tin mới khi đang ở cuối: tin mới hiện đủ; gửi tin: hiện đủ', (tester) async {
    await openStaff(tester);
    backend.append('demo', 'conv-direct', 'cust-1', 'Khách vừa nhắn tin mới');
    backend.events.add(const ConnectEvent(ConnectEventKind.message, conversationId: 'conv-direct', tenantCode: 'demo'));
    await settle(tester, frames: 16);
    expect(find.text('Khách vừa nhắn tin mới'), findsOneWidget);
    expectAtBottom(tester, 'tin nhận được hiện đủ');
    await tester.enterText(find.byType(TextField).last, 'Em trả lời ngay');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    final send = find.byKey(const Key('chatSendButton'));
    if (send.evaluate().isNotEmpty) await tester.tap(send);
    await settle(tester, frames: 16);
    expect(find.text('Em trả lời ngay'), findsOneWidget);
    expectAtBottom(tester, 'tin vừa gửi hiện đủ');
  });

  test('gửi xong: báo danh sách Khách hàng tải lại ngay (hội thoại lên đầu)', () {
    var sent = 0;
    final b = ConnectChatThreadBackend(repository: ConnectServices.instance.staffChat, conversationId: 'conv-direct', title: 'Khách', selfId: MockConnectBackend.staffId, onSent: () => sent++);
    b.afterSent();
    expect(sent, 1);
  });

  testWidgets('khung chat nhân viên gửi tin: tab Khách hàng nhận lệnh tải lại (refreshPulse)', (tester) async {
    final before = ConnectInboxAccess.refreshPulse.value;
    await openStaff(tester);
    await tester.enterText(find.byType(TextField).last, 'Chào anh');
    await tester.testTextInput.receiveAction(TextInputAction.send);
    await tester.pump();
    final send = find.byKey(const Key('chatSendButton'));
    if (send.evaluate().isNotEmpty) await tester.tap(send);
    await settle(tester, frames: 12);
    expect(backend.tenant('demo').messages['conv-direct']!.last.body, 'Chào anh');
    expect(ConnectInboxAccess.refreshPulse.value, greaterThan(before));
  });
}
