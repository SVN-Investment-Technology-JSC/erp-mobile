import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';

import 'connect_test_support.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  connectTestSetUpAll();
  setUpAll(() async {
    await ChatStickerCatalog.load();
    await ChatEmojiCatalog.load();
  });

  late MockConnectBackend backend;
  late FakeChatProvider chat;
  late RecordingHttpOverrides http;
  HttpOverrides? previous;

  setUp(() async {
    backend = await setUpConnectEnv();
    chat = FakeChatProvider();
    http = RecordingHttpOverrides();
    previous = HttpOverrides.current;
    HttpOverrides.global = http;
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
  });
  tearDown(() => HttpOverrides.global = previous);

  Future<void> openThread(WidgetTester tester, String conversationId, {bool staff = false}) async {
    await setScreen(tester, width: 600, height: 1200);
    final repo = staff ? ConnectServices.instance.staffChat : ConnectServices.instance.customerChat;
    final conv = (await repo.listConversations()).firstWhere((c) => c.id == conversationId);
    final auth = TestAuth(staff: staff);
    if (!staff) await auth.addWalletSession(kTestSession);
    final be = ConnectChatThreadBackend(
      repository: repo,
      conversationId: conv.id,
      title: conv.title,
      selfId: staff ? MockConnectBackend.staffId : 'cust-1',
      participants: conv.participants,
      isGroup: conv.isGroup,
    );
    await tester.pumpWidget(wrapApp(auth: auth, chat: chat, home: ChatThreadScreen(key: UniqueKey(), conversation: connectConversationToChat(conv), title: conv.title, backend: be)));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    await tester.pumpAndSettle();
  }

  Future<void> menu(WidgetTester tester, String text) async {
    await tester.longPress(find.text(text));
    await tester.pumpAndSettle();
  }

  testWidgets('nhóm khách: hiện tin + TÊN người gửi, không gọi danh bạ nhân viên ERP, không HTTP ERP', (tester) async {
    await openThread(tester, 'conv-group');
    expect(find.text('Mai mấy giờ giao hàng vậy anh?'), findsOneWidget);
    expect(find.text('Trần Minh'), findsWidgets, reason: 'chỉ tên hiển thị');
    expect(find.text('Nguyễn Văn An'), findsWidgets);
    expect(chat.loadPeopleCalls, 0);
    expect(chat.loadAliasesCalls, 0);
    expect(http.requests, isEmpty);
    // Ghi chú nội bộ không bao giờ nằm trong tin khách nhận.
    expect(find.textContaining('Khách quan trọng'), findsNothing);
  });

  testWidgets('menu tin nhắn dùng chung: cảm xúc, trả lời, chuyển tiếp, sao chép, ghim, lưu, nhắc hẹn, chưa đọc, xoá phía tôi; cảm xúc + ghim chạy', (tester) async {
    await openThread(tester, 'conv-group');
    await menu(tester, 'Mai mấy giờ giao hàng vậy anh?');
    for (final t in ['Trả lời', 'Chuyển tiếp', 'Sao chép', 'Ghim tin nhắn', 'Lưu tin nhắn', 'Nhắc hẹn', 'Đánh dấu chưa đọc', 'Xoá chỉ ở phía tôi', '❤️']) {
      expect(find.text(t), findsOneWidget, reason: t);
    }
    // Tin của người khác: không có "Thu hồi".
    expect(find.text('Thu hồi'), findsNothing);
    await tester.tap(find.text('❤️'));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').messages['conv-group']!.firstWhere((m) => m.id == 'm3').reactions['love'], ['cust-1']);

    await menu(tester, 'Mai mấy giờ giao hàng vậy anh?');
    await tester.tap(find.text('Ghim tin nhắn'));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').pins['conv-group']!.single.message.id, 'm3');
    expect(find.byIcon(LucideIcons.pin), findsWidgets);
  });

  testWidgets('trả lời + gửi: tin gửi kèm replyTo, composer sạch', (tester) async {
    await openThread(tester, 'conv-group');
    await menu(tester, '9 giờ sáng nhé cả nhà.');
    await tester.tap(find.text('Trả lời'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Dạ vâng ạ');
    await tester.tap(find.byIcon(LucideIcons.send));
    await tester.pumpAndSettle();
    final sent = backend.tenant('demo').messages['conv-group']!.last;
    expect(sent.body, 'Dạ vâng ạ');
    expect(sent.senderId, 'cust-1');
    expect(sent.replyTo?.id, 'm4');
    expect(find.text('Dạ vâng ạ'), findsWidgets);
  });

  testWidgets('sửa và thu hồi tin của mình: sửa hiện "đã sửa", thu hồi để lại dòng đã thu hồi', (tester) async {
    await openThread(tester, 'conv-direct');
    await tester.enterText(find.byType(TextField).last, 'Tin cần sửa');
    await tester.tap(find.byIcon(LucideIcons.send));
    await tester.pumpAndSettle();
    expect(find.text('Tin cần sửa'), findsWidgets);

    await menu(tester, 'Tin cần sửa');
    await tester.tap(find.text('Sửa tin'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'Tin đã sửa xong');
    // Dấu đã gửi của tin cũng là LucideIcons.check (web: Check): bấm nút xác nhận sửa của ô soạn tin.
    await tester.tap(find.widgetWithIcon(IconButton, LucideIcons.check));
    await tester.pumpAndSettle();
    final edited = backend.tenant('demo').messages['conv-direct']!.last;
    expect(edited.body, 'Tin đã sửa xong');
    expect(edited.isEdited, isTrue);

    await menu(tester, 'Tin đã sửa xong');
    await tester.ensureVisible(find.text('Thu hồi'));
    await tester.tap(find.text('Thu hồi'));
    await tester.pumpAndSettle();
    expect(find.text('Thu hồi tin nhắn?'), findsOneWidget);
    await tester.tap(find.byKey(const Key('msgConfirm')));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').messages['conv-direct']!.last.isDeleted, isTrue);
    expect(find.text('Bạn đã thu hồi một tin nhắn'), findsOneWidget);
  });

  testWidgets('chuyển tiếp CHỈ trong kênh khách: hộp chọn chỉ có hội thoại khách của doanh nghiệp, không có chat nội bộ', (tester) async {
    await openThread(tester, 'conv-group');
    await menu(tester, 'Mai mấy giờ giao hàng vậy anh?');
    await tester.tap(find.text('Chuyển tiếp'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('forward_conv-direct')), findsOneWidget);
    expect(find.byKey(const Key('forward_conv-group')), findsNothing, reason: 'không chuyển vào chính hội thoại này');
    await tester.tap(find.byKey(const Key('forward_conv-direct')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('forwardSend')));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').messages['conv-direct']!.last.body, 'Mai mấy giờ giao hàng vậy anh?');
    expect(http.requests, isEmpty);
  });

  testWidgets('tìm tin trong hội thoại và nhắc hẹn hoạt động (không bị ẩn)', (tester) async {
    await openThread(tester, 'conv-group');
    // Tìm / Nhắc hẹn nằm trong "⋯" của thanh đầu.
    expect(find.byIcon(LucideIcons.search), findsNothing);
    await tester.tap(find.byKey(const Key('chatToolsMenu')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('chatToolsSearch')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chatToolsReminders')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('remindersCreate')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('reminderTitle')), 'Gọi lại');
    await tester.tap(find.byKey(const Key('reminderSave')));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').reminders.length, 1);
    expect(find.text('Gọi lại'), findsOneWidget);
  });

  test('repository mock: sửa/thu hồi chỉ tin của mình; cảm xúc bật/tắt; chuyển tiếp ngoài doanh nghiệp bị chặn; ghi chú nội bộ không có trong DTO khách', () async {
    final customer = ConnectServices.instance.customerChat;
    final staff = ConnectServices.instance.staffChat;

    // Khách không sửa/thu hồi được tin của nhân viên.
    await expectLater(customer.editMessage('m4', 'x'), throwsA(isA<StateError>()));
    await expectLater(customer.recallMessage('m4'), throwsA(isA<StateError>()));

    var m = await customer.reactToMessage('m3', 'like');
    expect(m.reactions['like'], ['cust-1']);
    m = await customer.reactToMessage('m3', null);
    expect(m.reactions, isEmpty);

    await expectLater(customer.forwardMessage('m3', ['conv-abc-1']), throwsA(isA<StateError>()), reason: 'không có đường sang doanh nghiệp/chat khác');

    // Khách thấy gì: không có trường ghi chú, không có số điện thoại của người khác.
    final page = await customer.loadMessages('conv-direct');
    expect(page.participants.map((p) => p.displayName), isNot(contains('0901234567')));
    final all = await customer.listConversations();
    expect(all.expand((c) => c.participants).map((p) => p.displayName).join('|'), isNot(contains('0901')));
    expect(backend.tenant('demo').notes['conv-direct']!.single.body, contains('Khách quan trọng'));
    expect(page.messages.map((m) => m.body).join('|'), isNot(contains('Khách quan trọng')));

    // Nhân viên (phía staff) vẫn nhắn được vào cùng hội thoại.
    await staff.sendMessage(conversationId: 'conv-direct', body: 'Em chào chị', clientId: 'c1');
    expect((await customer.loadMessages('conv-direct')).messages.last.body, 'Em chào chị');
  });

  test('nhóm theo vai trò: phó nhóm đổi tên/thêm/bớt/tạo link; thành viên thường bị từ chối; trưởng nhóm phải nhường trước khi rời', () async {
    final customer = ConnectServices.instance.customerChat; // cust-1 là PHÓ NHÓM trong dữ liệu mẫu
    var g = await customer.getGroup('conv-group');
    expect(g.myRole, ConnectRole.deputy);
    expect(g.canManage, isTrue);
    await customer.renameGroup('conv-group', 'Nhóm ABC mới');
    await customer.addGroupMembers('conv-group', ['cust-4']);
    await customer.removeGroupMember('conv-group', 'cust-3');
    final link = await customer.createGroupInviteLink('conv-group');
    expect(link, contains('/demo/nhom/'));
    g = await customer.getGroup('conv-group');
    expect(g.title, 'Nhóm ABC mới');
    expect(g.members.map((m) => m.id), containsAll(['cust-4']));
    expect(g.members.map((m) => m.id), isNot(contains('cust-3')));
    expect(g.inviteLink, link);
    // Phó nhóm không bổ nhiệm được (chỉ trưởng nhóm) và không gỡ được trưởng nhóm.
    await expectLater(customer.setGroupMemberRole('conv-group', 'cust-2', ConnectRole.member), throwsA(isA<StateError>()));
    await expectLater(customer.removeGroupMember('conv-group', 'staff-1'), throwsA(isA<StateError>()));
    // Thao tác hội thoại.
    await customer.setConversationPinned('conv-direct', true);
    expect((await customer.listConversations()).first.id, 'conv-direct');
    await customer.hideConversation('conv-direct');
    expect((await customer.listConversations()).any((c) => c.id == 'conv-direct'), isFalse);
    await customer.leaveGroup('conv-group');
    expect((await customer.listConversations()).any((c) => c.id == 'conv-group'), isFalse);
  });
}
