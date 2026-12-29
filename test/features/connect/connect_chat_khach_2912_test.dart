import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_draft_store.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_emoji_logic.dart';
import 'package:power_quality_analysis/features/chat/domain/chat_sticker_logic.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_image_gallery_source.dart';
import 'package:power_quality_analysis/features/connect/data/connect_chat_mapper.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_repositories.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_group_avatar.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_thread.dart';

import 'connect_test_support.dart';

/// Chat khách phía nhân viên ngang bằng chat nội bộ (29/12): nhắn riêng từ nhóm, ảnh nhóm ở đầu khung, dòng phụ như web...
void main() {
  connectTestSetUpAll();
  setUpAll(() async {
    await ChatStickerCatalog.load();
    await ChatEmojiCatalog.load();
  });

  late MockConnectBackend backend;
  HttpOverrides? previous;

  setUp(() async {
    backend = await setUpConnectEnv();
    previous = HttpOverrides.current;
    HttpOverrides.global = RecordingHttpOverrides();
    ChatDraftStore.instance.bind(userId: 'reset', tenantId: 'reset');
  });
  tearDown(() => HttpOverrides.global = previous);

  /// Mở khung chat khách phía nhân viên đúng như app (qua `openConnectStaffThread`).
  Future<void> openStaff(WidgetTester tester, String conversationId, {ConnectStaffDirectOpener? openStaffDirect, double width = 400}) async {
    await setScreen(tester, width: width, height: 900);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
    final item = await ConnectServices.instance.inbox.conversation(conversationId);
    await tester.pumpWidget(wrapApp(
      auth: auth,
      home: Builder(
        builder: (ctx) => Scaffold(
          body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffThread(ctx, item, openStaffDirect: openStaffDirect), child: const Text('go')),
        ),
      ),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester, frames: 12);
  }

  group('#27 bấm người gửi trong nhóm khách', () {
    testWidgets('khách → mở hội thoại 1-1 với khách đó (như "Nhắn riêng"); không còn báo lỗi', (tester) async {
      backend.append('demo', 'conv-group', 'cust-1', 'Em cũng cần hỏi giá');
      await openStaff(tester, 'conv-group');
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      final msg = backend.tenant('demo').messages['conv-group']!.last;
      await tester.tap(find.byKey(Key('senderName-${msg.id}')));
      await settle(tester, frames: 14);
      expect(find.text('Không mở được cuộc trò chuyện.'), findsNothing);
      expect(find.byType(ChatThreadScreen, skipOffstage: false), findsNWidgets(2), reason: 'mở thêm khung chat 1-1 với khách');
      expect(find.text('Chào anh, em cần báo giá lô hàng mới.'), findsOneWidget, reason: 'đúng hội thoại 1-1 của khách');
    });

    testWidgets('đồng nghiệp → mở chat nội bộ 1-1 (không được thì báo ngắn)', (tester) async {
      final asked = <String>[];
      backend.append('demo', 'conv-group', 'staff-2', 'Để em hỗ trợ');
      await openStaff(tester, 'conv-group', openStaffDirect: (id) async {
        asked.add(id);
        return null;
      });
      final msg = backend.tenant('demo').messages['conv-group']!.last;
      await tester.tap(find.byKey(Key('senderAvatar-${msg.id}')));
      await settle(tester, frames: 8);
      expect(asked, ['staff-2']);
      expect(find.text('connect.chat.dm_failed'.tr()), findsOneWidget);
    });

    testWidgets('phía khách: bấm tên người gửi không làm gì, không báo lỗi', (tester) async {
      await setScreen(tester, width: 400, height: 900);
      final repo = ConnectServices.instance.customerChat;
      final conv = (await repo.listConversations()).firstWhere((c) => c.id == 'conv-group');
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      final be = ConnectChatThreadBackend(repository: repo, conversationId: conv.id, title: conv.title, selfId: 'cust-1', participants: conv.participants, isGroup: true);
      expect(be.canOpenSenderDirect('cust-2'), isFalse);
      await tester.pumpWidget(wrapApp(auth: auth, home: ChatThreadScreen(conversation: connectConversationToChat(conv), title: conv.title, backend: be)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('senderName-m3')));
      await settle(tester);
      expect(find.text('Không mở được cuộc trò chuyện.'), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });
  });

  group('#61 + dòng phụ đầu khung', () {
    test('dòng phụ như web: nhóm, đã giải tán, chưa mở link, đã khoá, chưa xác minh, khách hàng', () {
      const group = ConnectConversation(id: 'g', kind: ConnectConversationKind.group, title: 'G', participants: [MockConnectBackend.staffAn, MockConnectBackend.customerB]);
      const direct = ConnectConversation(id: 'd', kind: ConnectConversationKind.direct, title: 'D', participants: []);
      expect(connectStaffThreadSubtitle(group, null), 'Nhóm khách · 2 thành viên');
      expect(connectStaffThreadSubtitle(group.copyWith(dissolvedAt: DateTime(2026)), null), 'Nhóm khách · Đã giải tán');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C', pending: true)), 'Chưa mở link mời');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C', blocked: true, verified: true)), 'Đã khoá');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C')), 'Chưa xác minh SĐT');
      expect(connectStaffThreadSubtitle(direct, const ConnectCustomerInfo(id: 'c', displayName: 'C', verified: true)), 'Khách hàng');
    });

    testWidgets('đầu khung nhóm khách: ảnh nhóm qua API Connect + "Nhóm khách · n thành viên"; 1-1: trạng thái khách', (tester) async {
      final t = backend.tenant('demo');
      t.conversations['conv-group'] = t.conversations['conv-group']!.copyWith(avatarVersion: 3);
      t.inbox['conv-group'] = t.inbox['conv-group']!.copyWith(conversation: t.inbox['conv-group']!.conversation.copyWith(avatarVersion: 3));
      await openStaff(tester, 'conv-group');
      expect(find.byKey(const Key('connectHeaderAvatar')), findsOneWidget);
      expect(find.text('Nhóm khách · 4 thành viên'), findsOneWidget);
      final mapped = connectConversationToChat(t.inbox['conv-group']!.conversation);
      expect(mapped.avatarVersion, 3, reason: 'mapper chép phiên bản ảnh nhóm');
    });

    for (final w in [320.0, 480.0]) {
      testWidgets('1-1 ${w.toInt()}px chữ 1.3x: "Chưa xác minh SĐT" không tràn', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.3;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await openStaff(tester, 'conv-direct', width: w);
        expect(tester.takeException(), isNull);
        expect(find.text('Chưa xác minh SĐT'), findsOneWidget);
      });
    }
  });

  group('#26/#45 đặt ảnh làm ảnh nhóm (nhóm khách)', () {
    test('ảnh của mình: đặt thẳng; ảnh người khác: tải về rồi tải lên lại; chưa biết: thử thẳng, bị từ chối thì tải lại', () async {
      final repo = _AvatarRepo(acceptIds: {'mine'});
      expect(await setConnectGroupAvatarFromAttachment(repository: repo, conversationId: 'g', attachmentId: 'mine', mine: true), 7);
      expect(repo.uploads, isEmpty);
      expect(repo.setCalls, ['mine']);

      final fetched = <String>[];
      await setConnectGroupAvatarFromAttachment(
        repository: repo,
        conversationId: 'g',
        attachmentId: 'other',
        fileName: 'a.png',
        contentType: 'image/png',
        mine: false,
        fetchBytes: (url) async {
          fetched.add(url);
          return Uint8List.fromList([1, 2, 3]);
        },
      );
      expect(fetched, ['https://files/other?download=1']);
      expect(repo.uploads, ['a.png|image/png|3']);
      expect(repo.setCalls.last, 'up-1', reason: 'đặt bằng ảnh vừa tải lên lại');
      expect(repo.setCalls, isNot(contains('other')), reason: 'ảnh người khác: không thử đặt thẳng');

      repo.setCalls.clear();
      await setConnectGroupAvatarFromAttachment(repository: repo, conversationId: 'g', attachmentId: 'x', fetchBytes: (_) async => Uint8List.fromList([9]));
      expect(repo.setCalls, ['x', 'up-2'], reason: 'thử thẳng trước, máy chủ từ chối thì tải lại');
    });

    testWidgets('menu nhấn giữ ảnh của tin: "Đặt làm ảnh nhóm" (trưởng nhóm) → gọi API ảnh nhóm Connect; màn xem ảnh có "Đặt ảnh nhóm"', (tester) async {
      final t = backend.tenant('demo');
      const img = ConnectAttachment(id: 'att-img-1', fileName: 'anh.jpg', contentType: 'image/jpeg', sizeBytes: 10, isImage: true);
      t.attachments[img.id] = img;
      backend.append('demo', 'conv-group', MockConnectBackend.staffId, '', files: const [img]);
      await openStaff(tester, 'conv-group');
      await tester.longPress(find.byKey(const Key('msgImage-att-img-1')));
      await settle(tester);
      expect(find.byKey(const Key('msgMenu-groupAvatar')), findsOneWidget);
      await tester.tap(find.byKey(const Key('msgMenu-groupAvatar')));
      await settle(tester, frames: 10);
      expect(backend.calls, contains('chat.staff.setAvatar'));
      expect(find.text('Đã đặt làm ảnh đại diện nhóm'), findsOneWidget);

      await tester.tap(find.byKey(const Key('msgImage-att-img-1')));
      await settle(tester);
      expect(find.text('Đặt ảnh nhóm'), findsOneWidget);
    });

    testWidgets('1-1 với khách: không có "Đặt làm ảnh nhóm"', (tester) async {
      final t = backend.tenant('demo');
      const img = ConnectAttachment(id: 'att-img-2', fileName: 'anh.jpg', contentType: 'image/jpeg', sizeBytes: 10, isImage: true);
      t.attachments[img.id] = img;
      backend.append('demo', 'conv-direct', MockConnectBackend.staffId, '', files: const [img]);
      await openStaff(tester, 'conv-direct');
      await tester.longPress(find.byKey(const Key('msgImage-att-img-2')));
      await settle(tester);
      expect(find.byKey(const Key('msgMenu')), findsOneWidget);
      expect(find.byKey(const Key('msgMenu-groupAvatar')), findsNothing);
    });
  });

  group('#31/#30/#32 Thông tin khách & thông tin nhóm', () {
    Future<void> pin(WidgetTester tester, String text) async {
      await tester.longPress(find.text(text));
      await settle(tester);
      await tester.tap(find.byKey(const Key('msgMenu-pin')));
      await settle(tester, frames: 8);
    }

    testWidgets('Thông tin khách: Tin đã ghim (tới tin / bỏ ghim), Tìm tin nhắn mở ô tìm của khung chat, Nhóm chung bấm được', (tester) async {
      await openStaff(tester, 'conv-direct');
      await pin(tester, 'Chào anh, em cần báo giá lô hàng mới.');
      expect(backend.tenant('demo').pins['conv-direct'], hasLength(1));

      await tapChatTool(tester, 'chatTools-info', frames: 12);
      expect(find.text('Tin đã ghim (1)'), findsOneWidget);
      expect(find.byKey(const Key('quickSearch')), findsOneWidget);
      // Nhóm chung: tính từ danh sách hội thoại (khách cust-1 cùng ở "Nhóm dự án ABC").
      expect(find.text('Nhóm chung (1)'), findsOneWidget);
      expect(find.byKey(const Key('commonGroup_conv-group')), findsOneWidget);

      // Bấm tin đã ghim: đóng Thông tin khách, về khung chat.
      await tester.ensureVisible(find.byKey(const Key('infoPin-m1')));
      await tester.tap(find.byKey(const Key('infoPin-m1')));
      await settle(tester, frames: 10);
      expect(find.text('Tin đã ghim (1)'), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget);

      // Bỏ ghim ngay trong Thông tin khách.
      await tapChatTool(tester, 'chatTools-info', frames: 12);
      await tester.ensureVisible(find.byKey(const Key('infoUnpin-m1')));
      await tester.tap(find.byKey(const Key('infoUnpin-m1')));
      await settle(tester, frames: 8);
      expect(backend.tenant('demo').pins['conv-direct'] ?? const [], isEmpty);
      expect(find.text('Tin đã ghim (1)'), findsNothing);

      // Tìm tin nhắn: đóng màn thông tin, mở ô tìm của khung chat.
      await tester.ensureVisible(find.byKey(const Key('quickSearch')));
      await settle(tester, frames: 2);
      await tester.tap(find.byKey(const Key('quickSearch')));
      await settle(tester, frames: 10);
      expect(find.text('Tìm tin nhắn trong hội thoại'), findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);

      // Nhóm chung: mở nhóm.
      await tapChatTool(tester, 'chatTools-info', frames: 12);
      await tester.ensureVisible(find.byKey(const Key('commonGroup_conv-group')));
      await tester.tap(find.byKey(const Key('commonGroup_conv-group')));
      await settle(tester, frames: 14);
      expect(find.text('Mai mấy giờ giao hàng vậy anh?'), findsOneWidget, reason: 'đã mở nhóm chung');
    });

    testWidgets('Thông tin nhóm khách (bấm tên nhóm): Tìm tin nhắn + Tin đã ghim', (tester) async {
      await openStaff(tester, 'conv-group');
      await pin(tester, 'Mai mấy giờ giao hàng vậy anh?');
      await tester.tap(find.byKey(const Key('chatThreadHeader')));
      await settle(tester, frames: 12);
      expect(find.byKey(const Key('quickSearch')), findsOneWidget);
      await tester.scrollUntilVisible(find.text('Tin đã ghim (1)'), 200, scrollable: find.byType(Scrollable).first);
      expect(find.text('Tin đã ghim (1)'), findsOneWidget);
      expect(find.byKey(const Key('infoUnpin-m3')), findsOneWidget, reason: 'trưởng nhóm bỏ ghim được');
      await tester.tap(find.byKey(const Key('infoPin-m3')));
      await settle(tester, frames: 10);
      expect(find.text('Tin đã ghim (1)'), findsNothing, reason: 'đã về khung chat');
    });

    for (final w in [320.0, 480.0]) {
      testWidgets('Thông tin khách ${w.toInt()}px chữ 1.5x: hàng nút nhanh có Tìm tin nhắn, không tràn', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await openStaff(tester, 'conv-direct', width: w);
        await tapChatTool(tester, 'chatTools-info', frames: 12);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('quickSearch')), findsOneWidget);
      });
    }
  });

  testWidgets('#22 menu nhấn giữ một ảnh / tệp của album: "Trả lời ảnh này" / "Trả lời tệp này"; cả tin: "Trả lời"', (tester) async {
    final t = backend.tenant('demo');
    const a1 = ConnectAttachment(id: 'alb-1', fileName: '1.jpg', contentType: 'image/jpeg', sizeBytes: 10, isImage: true);
    const a2 = ConnectAttachment(id: 'alb-2', fileName: 'hd.pdf', contentType: 'application/pdf', sizeBytes: 10);
    t.attachments[a1.id] = a1;
    t.attachments[a2.id] = a2;
    final msg = backend.append('demo', 'conv-group', 'cust-2', 'album', files: const [a1, a2]);
    await openStaff(tester, 'conv-group');
    await tester.longPress(find.byKey(const Key('msgImage-alb-1')));
    await settle(tester);
    expect(find.text('Trả lời ảnh này'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await tester.longPress(find.text('hd.pdf'));
    await settle(tester);
    expect(find.text('Trả lời tệp này'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await settle(tester);
    await tester.tap(find.byKey(Key('msgMore-${msg.id}')));
    await settle(tester);
    expect(tester.widget<Text>(find.descendant(of: find.byKey(const Key('msgMenu-reply')), matching: find.byType(Text)).last).data, 'Trả lời');
  });

  group('#44 xem ảnh cả hội thoại khách', () {
    test('nguồn ảnh = ảnh các tin đã tải + nạp lùi qua mục Ảnh/Video Connect (không chỉ tin đã tải); hết tin cũ thì không gọi', () async {
      final t = backend.tenant('demo');
      final ids = <String>[];
      for (var i = 0; i < 3; i++) {
        final a = ConnectAttachment(id: 'g-img-$i', fileName: '$i.jpg', contentType: 'image/jpeg', sizeBytes: 1, isImage: true);
        t.attachments[a.id] = a;
        ids.add(backend.append('demo', 'conv-group', 'cust-2', '', files: [a]).id);
      }
      final repo = ConnectServices.instance.staffChat;
      final be = ConnectChatThreadBackend(repository: repo, conversationId: 'conv-group', title: 'G', selfId: MockConnectBackend.staffId, isGroup: true);
      final page = await be.loadLatest();
      final last = page!.messages.where((m) => m.id == ids.last).toList();
      final g = be.gallerySource(seed: const [], loaded: last, hasOlder: true, nameOf: (_) => 'Trần Minh')!;
      expect(g, isA<ChatOlderPagedGallery>());
      expect(g.items.map((i) => i.attachment.id), ['g-img-2']);
      expect(g.hasOlder, isTrue);
      g.loadOlder();
      for (var i = 0; i < 5 && g.loadingOlder; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      expect(backend.calls, contains('chat.staff.shared'));
      expect(g.items.map((i) => i.attachment.id), ['g-img-0', 'g-img-1', 'g-img-2'], reason: 'ảnh cũ chưa tải tin vẫn xem được, cũ → mới');
      g.dispose();

      final all = be.gallerySource(seed: const [], loaded: page.messages, hasOlder: false)!;
      expect(all.hasOlder, isFalse, reason: 'đã có hết tin: không gọi máy chủ');
    });

    test('mốc nạp lùi đầu: mã tệp nhỏ nhất của tin cũ nhất đang có', () {
      ChatGalleryImage img(String m, String id, String at) =>
          ChatGalleryImage(key: '$m:0', attachment: ChatAttachment(id: id, fileName: 'x.jpg', contentType: 'image/jpeg', isImage: true), messageId: m, createdAt: at);
      final items = chatGalleryMergeStable(const [], [img('m2', 'b9', '2026-12-29T09:00:00Z'), img('m1', 'a7', '2026-12-29T08:00:00Z'), img('m1', 'a3', '2026-12-29T08:00:00Z')]);
      expect(connectGalleryOlderCursor(items), 'a3');
      expect(connectGalleryOlderCursor(const []), isNull);
    });
  });

  group('#18 thanh bảng tin nhóm khách', () {
    testWidgets('nhóm khách: ghi chú đang ghim + bình chọn đang mở ở đầu khung; bấm mở màn Ghi chú / Bình chọn (API nhóm Connect)', (tester) async {
      final board = ConnectServices.instance.staffChat.groupBoard('conv-group');
      await board.createNote(title: 'Lịch giao', body: 'Giao hàng thứ 2 hằng tuần', pinned: true);
      await board.createPoll(question: 'Chọn ngày họp?', options: const ['Thứ 3', 'Thứ 5']);
      await openStaff(tester, 'conv-group');
      expect(find.byKey(const Key('chatBoardBar')), findsOneWidget);
      expect(find.byKey(const Key('chatBoardNote')), findsOneWidget);
      expect(find.byKey(const Key('chatBoardPoll')), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatBoardNote')));
      await settle(tester, frames: 8);
      expect(find.text('Giao hàng thứ 2 hằng tuần'), findsWidgets, reason: 'màn Ghi chú của nhóm');
      tester.state<NavigatorState>(find.byType(Navigator).first).pop();
      await settle(tester, frames: 20);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      await tester.tap(find.byKey(const Key('chatBoardPoll')));
      await settle(tester, frames: 8);
      expect(find.text('Chọn ngày họp?'), findsWidgets, reason: 'màn Bình chọn của nhóm');
    });

    testWidgets('1-1 với khách, nhóm chưa có gì ghim / bình chọn: không có thanh', (tester) async {
      await openStaff(tester, 'conv-group');
      expect(find.byKey(const Key('chatBoardBar')), findsNothing);
      await openStaff(tester, 'conv-direct');
      expect(find.byKey(const Key('chatBoardBar')), findsNothing);
    });

    for (final w in [320.0, 480.0]) {
      testWidgets('${w.toInt()}px chữ 1.5x: thanh bảng tin một dòng mỗi mục, không tràn', (tester) async {
        tester.platformDispatcher.textScaleFactorTestValue = 1.5;
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final board = ConnectServices.instance.staffChat.groupBoard('conv-group');
        await board.createNote(body: 'Một ghi chú rất dài để kiểm tra dòng cắt gọn ở màn hẹp và chữ to', pinned: true);
        await board.createPoll(question: 'Một câu hỏi bình chọn cũng khá dài để thử', options: const ['A', 'B']);
        await openStaff(tester, 'conv-group', width: w);
        expect(tester.takeException(), isNull);
        expect(find.byKey(const Key('chatBoardBar')), findsOneWidget);
      });
    }
  });

  test('mapper: hội thoại kênh khách giữ kind connect (ảnh mặc định không gọi API ảnh nhóm ERP)', () {
    final c = connectConversationToChat(const ConnectConversation(id: 'x', kind: ConnectConversationKind.group, title: 'X', participants: [], avatarVersion: 2));
    expect(c.kind, kConnectConversationKind);
    expect(c.avatarVersion, 2);
    expect(c, isA<ChatConversation>());
  });
}

/// Kho giả tối thiểu cho "đặt ảnh nhóm từ ảnh đã gửi": máy chủ chỉ nhận ảnh trong [acceptIds] hoặc ảnh vừa tải lên lại.
class _AvatarRepo implements ConnectChatRepository {
  _AvatarRepo({this.acceptIds = const {}});
  final Set<String> acceptIds;
  final setCalls = <String>[];
  final uploads = <String>[];

  @override
  Future<int?> setGroupAvatar(String conversationId, String attachmentId) async {
    setCalls.add(attachmentId);
    if (!acceptIds.contains(attachmentId) && !attachmentId.startsWith('up-')) throw StateError('not yours');
    return 7;
  }

  @override
  Future<String?> attachmentUrl(String attachmentId, {bool download = false}) async => 'https://files/$attachmentId${download ? '?download=1' : ''}';

  @override
  Future<ConnectAttachment> uploadAttachment({required String conversationId, required List<int> bytes, required String fileName, required String contentType}) async {
    uploads.add('$fileName|$contentType|${bytes.length}');
    return ConnectAttachment(id: 'up-${uploads.length}', fileName: fileName, contentType: contentType, isImage: true);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError(invocation.memberName.toString());
}
