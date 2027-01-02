import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_composer_trigger.dart';
import 'package:power_quality_analysis/features/connect/data/api/api_connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_message_actions_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_message_actions.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_composer_triggers.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Lời gọi chat ghi lại (đường dẫn tương đối `chat/...`) để kiểm route hai phía.
class _RecordingTransport implements ConnectChatTransport {
  _RecordingTransport({required this.staffSide, this.reply = const {}});
  @override
  final bool staffSide;
  final Map<String, Object?> reply;
  final calls = <String>[];
  final bodies = <Object?>[];
  final queries = <Map<String, dynamic>?>[];

  @override
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    calls.add('$method $path');
    bodies.add(data);
    queries.add(query);
    return reply['$method $path'] ?? const <String, Object?>{};
  }

  @override
  Future<void> putSigned(String url, List<int> bytes, Map<String, String> headers) async {}
  @override
  String get selfId => staffSide ? 'staff-1' : 'cust-1';
  @override
  Stream<ConnectEvent> events() => const Stream.empty();
  @override
  void emit(String event, Object data) {}
}

void main() {
  connectTestSetUpAll();

  group('logic khớp hợp đồng web connect-message-actions.ts', () {
    test('thời hạn thu hồi: chữ ghi chú và kiểm hạn', () {
      expect(connectRecallWindowText(15), 'Thu hồi trong 15 phút sau khi gửi');
      expect(connectRecallWindowText(120), 'Thu hồi trong 2 giờ sau khi gửi');
      expect(connectRecallWindowText(2880), 'Thu hồi trong 2 ngày sau khi gửi');
      expect(connectRecallWindowText(0), 'Thu hồi không giới hạn thời gian');
      final now = DateTime.utc(2026, 12, 23, 10, 0);
      expect(connectWithinRecallWindow(now.subtract(const Duration(minutes: 14)), 15, now: now), isTrue);
      expect(connectWithinRecallWindow(now.subtract(const Duration(minutes: 16)), 15, now: now), isFalse);
      expect(connectWithinRecallWindow(now.subtract(const Duration(days: 30)), 0, now: now), isTrue);
      expect(kConnectRecalledText, 'Tin nhắn đã được thu hồi', reason: 'cùng câu với chat nội bộ');
    });

    test('mẫu trả lời nhanh: thay biến, chuẩn hoá từ gõ tắt, lọc không dấu', () {
      final day = DateTime(2026, 12, 3);
      expect(expandQuickReply('Chào {ten_khach}, em là {ten_nhan_vien} ({ten_cong_ty}) {ngay} {la}', {'ten_khach': 'Anh Minh', 'ten_nhan_vien': 'Lan', 'ten_cong_ty': 'SVN'}, now: day),
          'Chào Anh Minh, em là Lan (SVN) 03/12/2026 {la}');
      expect(expandQuickReply('Chào {ten_khach}{ten_cong_ty}', {}, now: day), 'Chào anh/chị');
      expect(normalizeQuickReplyShortcut('/Chào khách!'), 'chao-khach');
      expect(normalizeQuickReplyShortcut('   '), isNull);
      expect(foldVietnamese('Xuất KHO Đơn'), 'xuat kho don');
      const a = ConnectQuickReply(id: 'a', scope: QuickReplyScope.shared, title: 'Báo giá', body: 'Gửi báo giá', shortcut: 'bg');
      const b = ConnectQuickReply(id: 'b', scope: QuickReplyScope.personal, title: 'Chào khách', body: 'Xin chào', shortcut: 'chao');
      const c = ConnectQuickReply(id: 'c', scope: QuickReplyScope.personal, title: 'Cảm ơn', body: 'Cảm ơn anh chị đã chào hỏi');
      expect(filterQuickReplies([a, b, c], '').map((x) => x.id), ['c', 'b', 'a'], reason: 'riêng trước chung, theo tên');
      expect(filterQuickReplies([a, b, c], 'chao').map((x) => x.id), ['b', 'c'], reason: 'từ gõ tắt trước, rồi nội dung');
      expect(filterQuickReplies([a, b, c], 'bao gia').map((x) => x.id), ['a']);
    });

    test('đã gửi / đã nhận / đã xem như connectReceiptOf; điểm móc riêng tư W1', () {
      final at = DateTime.utc(2026, 12, 23, 3, 42);
      final later = at.add(const Duration(seconds: 5));
      expect(connectReceiptOf(at, [ConnectReceiptMember(userId: 'me', lastReadAt: later)], 'me').state, ConnectReceiptState.sent);
      expect(connectReceiptOf(at, [ConnectReceiptMember(userId: 'x', lastDeliveredAt: later)], 'me').state, ConnectReceiptState.delivered);
      final seen = connectReceiptOf(at, [ConnectReceiptMember(userId: 'x', lastReadAt: later)], 'me');
      expect(seen.state, ConnectReceiptState.seen);
      expect(seen.readers, ['x']);
      connectShowsReadReceipts = (m) => m.userId != 'x';
      addTearDown(() => connectShowsReadReceipts = null);
      expect(connectReceiptOf(at, [ConnectReceiptMember(userId: 'x', lastReadAt: later)], 'me').state, ConnectReceiptState.delivered, reason: 'người tắt "Hiện Đã xem"');
      final local = at.toLocal();
      final hm = '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
      expect(connectBubbleReceiptText(at, ConnectReceiptState.seen), '$hm ✓ Đã xem');
      expect(connectBubbleReceiptText(at, ConnectReceiptState.delivered), '$hm ✓ Đã nhận');
      expect(connectBubbleReceiptText(at, ConnectReceiptState.sent), '$hm ✓ Đã gửi');
    });

    test('ký tự gợi mở "/" "#" như findComposerTrigger (không mở ở https://)', () {
      expect(findChatComposerTrigger('/ch', 3, ['/', '#'])?.query, 'ch');
      expect(findChatComposerTrigger('xin chao #SO1', 13, ['/', '#'])?.char, '#');
      expect(findChatComposerTrigger('xin chao #SO1', 13, ['/', '#'])?.start, 9);
      expect(findChatComposerTrigger('xem https://a.vn/x', 18, ['/']), isNull);
      expect(findChatComposerTrigger('a/b', 3, ['/']), isNull);
      expect(findChatComposerTrigger('/ab cd', 6, ['/']), isNull);
    });

    test('đoạn tô đậm kết quả tìm không phân biệt dấu', () {
      final r = connectHighlightExcerpt('Đã xuất kho lô hàng', 'xuat kho');
      expect(r.match, 'xuất kho');
      expect(r.before, 'Đã ');
      expect(r.after, ' lô hàng');
    });
  });

  group('API: cùng đường dẫn hai phía', () {
    test('khách và nhân viên gọi đúng route W2; nhân viên có mẫu trả lời nhanh', () async {
      for (final staff in [false, true]) {
        final t = _RecordingTransport(staffSide: staff, reply: {
          'POST chat/messages/m1/unread': {'conversationId': 'c1', 'unreadCount': 3},
          'GET chat/message-settings': {'recallWindowMinutes': 30, 'canRecallLate': true},
          'GET chat/saved-messages': {
            'items': [
              {
                'message': {'id': 'm1', 'conversationId': 'c1', 'senderId': 'x', 'senderName': 'Lan', 'body': 'Hoá đơn VAT', 'kind': 'text', 'createdAt': '2026-12-23T03:42:00Z'},
                'conversation': {'id': 'c1', 'kind': 'group', 'title': 'Nhóm ABC'},
                'savedAt': '2026-12-23T04:00:00Z',
              },
            ],
            'hasMore': true,
            'nextBefore': 'cur1',
          },
          'GET chat/search': {
            'hits': [
              {'message': {'id': 'm2', 'conversationId': 'c2', 'senderId': 'x', 'body': 'xuất kho', 'createdAt': '2026-12-23T03:42:00Z'}, 'conversation': {'id': 'c2', 'kind': 'direct', 'title': 'Lan'}},
            ],
          },
        });
        final repo = ApiConnectChatRepository(t);
        expect(repo, isA<ConnectMessageActions>());
        expect(repo.messageActionsStaffSide, staff);
        await repo.setMessageSaved('m1', true);
        await repo.setMessageSaved('m1', false);
        await repo.hideMessage('m1');
        expect(await repo.markUnreadFrom('m1'), 3);
        final settings = await repo.messageSettings();
        expect(settings.recallWindowMinutes, 30);
        expect(settings.canRecallLate, isTrue);
        final saved = await repo.savedMessages(conversationId: 'c1', before: 'cur0');
        expect(saved.items.single.message.saved, isTrue);
        expect(saved.items.single.message.senderName, 'Lan');
        expect(saved.items.single.conversation.isGroup, isTrue);
        expect(saved.nextBefore, 'cur1');
        expect(t.queries[t.calls.indexOf('GET chat/saved-messages')], containsPair('conversationId', 'c1'));
        final found = await repo.searchAllMessages('xuat');
        expect(found.hits.single.conversation.title, 'Lan');
        expect(t.queries.last, containsPair('q', 'xuat'));
        expect(t.calls, [
          'PUT chat/messages/m1/save',
          'DELETE chat/messages/m1/save',
          'POST chat/messages/m1/hide',
          'POST chat/messages/m1/unread',
          'GET chat/message-settings',
          'GET chat/saved-messages',
          'GET chat/search',
        ]);
        if (staff) {
          await repo.quickReplies();
          await repo.createQuickReply(title: 'Chào', body: 'Xin chào {ten_khach}', shortcut: 'chao', shared: true);
          await repo.updateQuickReply('q1', body: 'Mới');
          await repo.deleteQuickReply('q1');
          expect(t.calls.skip(7), ['GET chat/quick-replies', 'POST chat/quick-replies', 'PATCH chat/quick-replies/q1', 'DELETE chat/quick-replies/q1']);
          expect(t.bodies[8], {'title': 'Chào', 'body': 'Xin chào {ten_khach}', 'shortcut': 'chao', 'shared': true});
        } else {
          expect(() => repo.quickReplies(), throwsUnsupportedError, reason: 'khách không có mẫu trả lời nhanh');
        }
      }
    });

    test('parser chịu trường thiếu', () {
      expect(parseSavedMessagePage(null).items, isEmpty);
      expect(parseMessageSearchPage({'hits': [{}]}).hits.single.conversation.id, '');
    });
  });

  group('khung chat Connect (mock)', () {
    late MockConnectBackend backend;

    setUp(() async {
      backend = await setUpConnectEnv();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
      ConnectComposerTriggers.reset();
    });

    Future<ConnectChatThreadBackend> open(WidgetTester tester, String conversationId, {bool staff = false}) async {
      await setScreen(tester, width: 420, height: 1000);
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
      await tester.pumpWidget(
        wrapApp(
          auth: auth,
          home: Builder(
            builder: (ctx) => Scaffold(
              body: Center(
                child: TextButton(
                  key: const Key('openThread'),
                  onPressed: () => Navigator.of(ctx).push(MaterialPageRoute<void>(
                    builder: (_) => ChatThreadScreen(conversation: connectConversationToChat(conv), title: conv.title, backend: be, toolsInMenu: true),
                  )),
                  child: const Text('mở'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('openThread')));
      await tester.pumpAndSettle();
      return be;
    }

    Future<void> menu(WidgetTester tester, String text) async {
      await tester.longPress(find.text(text));
      await tester.pumpAndSettle();
    }

    testWidgets('khách: gợi ý ô soạn chung, giờ trong bong bóng (không ✔), dòng "Đã gửi" dưới tin cuối → nhân viên đọc thì "Đã xem"', (tester) async {
      await open(tester, 'conv-direct');
      expect(find.textContaining('Nhập tin nhắn tới '), findsOneWidget);
      final time = tester.widget<Text>(find.byKey(const Key('msgTime-m1'))).data!;
      expect(time, matches(RegExp(r'^\d\d:\d\d$')), reason: 'chỉ giờ, không có dấu ✔ trong bong bóng');
      expect(find.textContaining('✔'), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('ownStatus-m1')), matching: find.text('Đã gửi')), findsOneWidget);
      await ConnectServices.instance.staffChat.markRead('conv-direct', 'm2');
      await tester.pump(const Duration(milliseconds: 400));
      await tester.pumpAndSettle();
      expect(find.descendant(of: find.byKey(const Key('ownStatus-m1')), matching: find.text('Đã xem')), findsOneWidget);
    });

    testWidgets('lưu / bỏ lưu tin, tin đã lưu mở từ menu ⋯ và "Xem trong cuộc trò chuyện" quay lại đúng tin', (tester) async {
      await open(tester, 'conv-group');
      await menu(tester, 'Mai mấy giờ giao hàng vậy anh?');
      await tester.tap(find.text('Lưu tin nhắn'));
      await tester.pumpAndSettle();
      expect(backend.tenant('demo').savedMessages['customer:cust-1']!.keys, ['m3']);
      expect(find.text('Đã lưu tin nhắn.'), findsOneWidget);
      await menu(tester, 'Mai mấy giờ giao hàng vậy anh?');
      expect(find.text('Bỏ lưu tin nhắn'), findsOneWidget);
      await tester.tapAt(const Offset(200, 40));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('chatToolsMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatTools-saved')));
      await tester.pumpAndSettle();
      expect(find.text('Tin nhắn đã lưu'), findsOneWidget);
      expect(find.byKey(const Key('saved-m3')), findsOneWidget);
      expect(find.byKey(const Key('savedScopeThis')), findsOneWidget);
      await tester.tap(find.byKey(const Key('openSaved-m3')));
      await tester.pumpAndSettle();
      expect(find.text('Tin nhắn đã lưu'), findsNothing);
      expect(find.text('Mai mấy giờ giao hàng vậy anh?'), findsOneWidget);
    });

    testWidgets('Xoá chỉ ở phía tôi hỏi lại rồi ẩn tin phía mình (nhân viên vẫn thấy); Thu hồi quá hạn mờ "Quá hạn" + ghi chú 15 phút', (tester) async {
      await open(tester, 'conv-direct');
      await menu(tester, 'Chào chị, anh gửi báo giá trong chiều nay nhé.');
      await tester.ensureVisible(find.text('Xoá chỉ ở phía tôi'));
      await tester.tap(find.text('Xoá chỉ ở phía tôi'));
      await tester.pumpAndSettle();
      expect(find.text('Xoá tin nhắn ở phía bạn?'), findsOneWidget);
      expect(find.text('Tin chỉ mất ở phía bạn, người khác vẫn thấy.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('msgConfirm')));
      await tester.pumpAndSettle();
      expect(find.text('Chào chị, anh gửi báo giá trong chiều nay nhé.'), findsNothing);
      final staffPage = await ConnectServices.instance.staffChat.loadMessages('conv-direct');
      expect(staffPage.messages.map((m) => m.id), contains('m2'));

      // Tin của mình gửi 3 giờ trước: quá thời hạn thu hồi 15 phút.
      await menu(tester, 'Chào anh, em cần báo giá lô hàng mới.');
      expect(find.text('Quá hạn'), findsOneWidget);
      expect(find.text('Thu hồi trong 15 phút sau khi gửi.'), findsOneWidget);
      await tester.ensureVisible(find.text('Thu hồi'));
      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      expect(find.text('Thu hồi tin nhắn?'), findsNothing, reason: 'mục đã tắt');
      expect(backend.tenant('demo').messages['conv-direct']!.first.isDeleted, isFalse);
    });

    testWidgets('máy chủ báo quá hạn (409) thì hiện đúng lời nhắn', (tester) async {
      await open(tester, 'conv-direct');
      await tester.enterText(find.byType(TextField).last, 'Tin mới gửi');
      await tester.tap(find.byIcon(LucideIcons.send));
      await tester.pumpAndSettle();
      backend.recallWindowMinutes = 1;
      final m = backend.tenant('demo').messages['conv-direct']!.last;
      backend.tenant('demo').messages['conv-direct']![backend.tenant('demo').messages['conv-direct']!.length - 1] = ConnectMessage(
        id: m.id,
        conversationId: m.conversationId,
        senderId: m.senderId,
        body: m.body,
        createdAt: DateTime.now().subtract(const Duration(minutes: 5)),
      );
      await menu(tester, 'Tin mới gửi');
      // Khung chat đọc thời hạn 15 phút lúc mở: vẫn cho bấm; máy chủ (giả) chặn bằng 409.
      await tester.ensureVisible(find.text('Thu hồi'));
      await tester.tap(find.text('Thu hồi'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('msgConfirm')));
      await tester.pumpAndSettle();
      expect(find.text('Đã quá thời hạn thu hồi. Thu hồi trong 1 phút sau khi gửi.'), findsOneWidget);
    });

    testWidgets('Đánh dấu chưa đọc từ tin: đóng khung chat, hội thoại có dấu chưa đọc', (tester) async {
      await open(tester, 'conv-group');
      await menu(tester, '9 giờ sáng nhé cả nhà.');
      await tester.ensureVisible(find.text('Đánh dấu chưa đọc'));
      await tester.tap(find.text('Đánh dấu chưa đọc'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('openThread')), findsOneWidget, reason: 'đã đóng khung chat');
      final c = backend.tenant('demo').conversations['conv-group']!;
      expect(c.markedUnread, isTrue);
      expect(c.unreadCount, 1);
    });

    testWidgets('nhân viên: gợi ý màn 7, gõ "/" mở bảng mẫu, chọn là chèn đã thay {ten_khach}; quản lý mẫu Của tôi | Dùng chung', (tester) async {
      final staff = ConnectServices.instance.staffChat as ConnectMessageActions;
      await staff.createQuickReply(title: 'Chào khách', body: 'Chào {ten_khach}, em là {ten_nhan_vien} bên {ten_cong_ty}.', shortcut: 'chao');
      await staff.createQuickReply(title: 'Báo giá', body: 'Em gửi báo giá ạ', shortcut: 'bg', shared: true);
      await open(tester, 'conv-direct', staff: true);
      expect(find.textContaining('Nhập tin nhắn tới '), findsOneWidget, reason: 'cùng gợi ý với chat nội bộ; "/" và "#" vẫn dùng được');
      await tester.enterText(find.byType(TextField).last, '/ch');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quickReplyPicker')), findsOneWidget);
      expect(find.text('Chào khách'), findsOneWidget);
      expect(find.text('Báo giá'), findsNothing);
      await tester.tap(find.text('Chào khách'));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(find.byType(TextField).last);
      expect(field.controller!.text, 'Chào Phạm Quốc Khách, em là Nguyễn Văn An bên Công ty Demo.');
      expect(find.byKey(const Key('quickReplyPicker')), findsNothing);

      await tester.tap(find.byKey(const Key('chatToolsMenu')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('chatTools-quickReplies')));
      await tester.pumpAndSettle();
      expect(find.text('Mẫu trả lời nhanh'), findsWidgets);
      expect(find.textContaining('Chào khách'), findsOneWidget);
      await tester.tap(find.byKey(const Key('quickReplyTabShared')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Báo giá'), findsOneWidget);
      expect(find.textContaining('Chào khách'), findsNothing);
    });

    testWidgets('khách không có bảng "/"; chỗ cắm "#" (M4) hiện bảng và chèn chữ', (tester) async {
      final off = ConnectComposerTriggers.register(
        staff: false,
        char: '#',
        factory: (be) => ChatComposerTrigger(
          char: '#',
          builder: (context, args) => TextButton(key: const Key('hashPanel'), onPressed: () => args.insert('#SO-1042 '), child: Text('Đơn: ${args.query}')),
        ),
      );
      addTearDown(off);
      await open(tester, 'conv-direct');
      await tester.enterText(find.byType(TextField).last, '/ch');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('quickReplyPicker')), findsNothing);
      await tester.enterText(find.byType(TextField).last, 'Xem #SO');
      await tester.pumpAndSettle();
      expect(find.text('Đơn: SO'), findsOneWidget);
      await tester.tap(find.byKey(const Key('hashPanel')));
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField).last).controller!.text, 'Xem #SO-1042 ');
    });
  });

  group('danh sách khách (mock)', () {
    testWidgets('ô tìm tìm cả nội dung tin trên mọi hội thoại, bấm kết quả mở đúng hội thoại; menu ⋮ có "Tin nhắn đã lưu"', (tester) async {
      final backend = await setUpConnectEnv();
      ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
      await setScreen(tester, width: 420, height: 1000);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell(initialTab: CustomerTab.chat)));
      await settle(tester);
      // Vỏ khách gộp (M1) dùng CxSearchField (có tiền tố 🔍); tìm ô bằng khoá cho bền.
      expect(find.byKey(const Key('convSearch')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('convSearch')), 'giao hang');
      await tester.pump(const Duration(milliseconds: 400));
      await settle(tester);
      // Cùng màn kết quả kiểu Zalo với chat nội bộ (Tất cả · Liên hệ · Tin nhắn · File).
      expect(find.byKey(const Key('chatGlobalSearch')), findsOneWidget);
      expect(find.byKey(const Key('chatSearchMessage_m3')), findsOneWidget);
      expect(backend.calls, containsAll(['chat.customer.searchAll', 'chat.customer.searchFiles']));
      await tester.tap(find.byKey(const Key('chatSearchMessage_m3')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      expect(find.text('Mai mấy giờ giao hàng vậy anh?'), findsOneWidget);
      Navigator.of(tester.element(find.byType(ChatThreadScreen))).pop();
      await settle(tester, frames: 12);

      await tester.tap(find.byKey(const Key('cxNewMenu')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('cxNewMenu_saved')));
      await settle(tester);
      expect(find.text('Chưa có tin nhắn đã lưu.'), findsOneWidget);
    });
  });
}

