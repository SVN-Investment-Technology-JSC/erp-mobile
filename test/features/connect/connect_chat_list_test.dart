import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/communication_hub_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/widgets/components/chat_internal_view.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_phone.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat_list/connect_chat_list.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_entry.dart';

import 'connect_test_support.dart';

/// Khung Tin nhắn một hàng tab "Nội bộ | Khách hàng | Công việc" (tab Khách hàng chỉ có với người được chat với khách: quyền
/// `connect.inbox.view` hoặc `connect.invite.manage` và công ty bật tính năng). Mỗi tab một huy hiệu, một ô tìm riêng; nhớ tab; thông báo
/// tin khách chuyển sang tab Khách hàng. Không còn tab con trong tab Nội bộ.
void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;

  setUp(() async {
    backend = await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
    ChatListTabMemory.resetForTest();
  });

  ConnectInboxItem customer(String id, {DateTime? at, bool pending = false, String? phone, String? name}) => ConnectInboxItem(
    conversation: ConnectConversation(id: id, kind: ConnectConversationKind.direct, title: name ?? 'Khách $id', participants: const [], lastMessageAt: at),
    status: ConnectInboxStatus.open,
    customer: ConnectCustomerInfo(id: 'c-$id', displayName: name ?? 'Khách $id', phone: phone, pending: pending, joinedAt: DateTime.utc(2026, 12, 1)),
  );

  final internalChats = [
    // Nhóm chung toàn công ty (máy chủ đã chạy migration 0080): thẻ ghim đầu danh sách Nội bộ.
    ChatConversation(id: 'g-cty', kind: 'group', companyWide: true, title: 'Tất cả nội bộ', memberCount: 12, createdAt: '2026-10-01T00:00:00Z'),
    ChatConversation(id: 'g-kt', kind: 'group', title: 'Nhóm Kỹ thuật', createdAt: '2026-11-01T00:00:00Z', lastMessageAt: '2026-12-20T08:00:00Z', unreadCount: 2),
    ChatConversation(id: 'd-lan', kind: 'direct', title: 'Trần Thị Lan', createdAt: '2026-11-01T00:00:00Z', lastMessageAt: '2026-12-19T08:00:00Z'),
  ];
  SeededChatProvider chat({int unread = 2}) => SeededChatProvider(seededConversations: internalChats, seededUnread: unread);

  Future<void> pumpList(WidgetTester tester, Set<String> grants, {SeededChatProvider? provider, int initialIndex = 0}) async {
    final auth = TestAuth(staff: true, grants: grants);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(wrapApp(
      auth: auth,
      chat: provider ?? chat(),
      home: CommunicationHubScreen(
        initialIndex: initialIndex,
        debugWorkView: const Center(child: Text('CONG-VIEC')),
        debugSkipWorkUnread: true,
      ),
    ));
    await settle(tester, frames: 10);
  }

  Future<void> tapTab(WidgetTester tester, CommunicationHubTab tab) async {
    await tester.tap(find.byKey(Key('chatListTab_${tab.name}')));
    // Chờ hết hiệu ứng chuyển trang của TabBarView rồi mới bấm vào nội dung tab.
    await settle(tester, frames: 15);
  }

  List<String> tabLabels(WidgetTester tester) => [
    for (final tab in CommunicationHubTab.values)
      if (find.byKey(Key('chatListTab_${tab.name}')).evaluate().isNotEmpty) tab.name,
  ];

  Finder searchField() => find.descendant(of: find.byKey(const Key('chatInternalSearchBar')), matching: find.byType(TextField));
  String hintOfSearch(WidgetTester tester) => tester.widget<TextField>(searchField()).decoration!.hintText!;

  test('khách xếp theo hoạt động mới nhất (chưa có tin thì theo lúc mời); tìm theo tên bỏ dấu, nhóm, số điện thoại', () {
    final rows = sortConnectChatItemsByLatest([customer('cu', at: DateTime.utc(2026, 12, 2)), customer('moi_moi'), customer('moi', at: DateTime.utc(2026, 12, 10))]);
    expect(rows.map((i) => i.conversation.id).toList(), ['moi', 'cu', 'moi_moi']);

    final k = customer('k1', name: 'Công ty Đông Á', phone: '+84912345678');
    expect(connectChatListMatches(k, ''), isTrue);
    expect(connectChatListMatches(k, 'dong a'), isTrue);
    expect(connectChatListMatches(k, 'Đông'), isTrue);
    expect(connectChatListMatches(k, '0912 345'), isTrue);
    expect(connectChatListMatches(k, '912345'), isTrue);
    expect(connectChatListMatches(k, '84912'), isTrue);
    expect(connectChatListMatches(k, '12'), isFalse, reason: 'ít hơn 3 chữ số không dò số điện thoại');
    expect(connectChatListMatches(k, 'Lan'), isFalse);
  });

  test('SĐT cùng luật với máy chủ: nhận 0/+84/84, chặn số sai; hiện kiểu 0912 345 678', () {
    expect(connectPhoneE164('0912 345 678'), '+84912345678');
    expect(connectPhoneE164('+84 912.345.678'), '+84912345678');
    expect(connectPhoneE164('84912345678'), '+84912345678');
    expect(connectPhoneE164('0212345678'), isNull);
    expect(connectPhoneE164('12345'), isNull);
    expect(connectPhoneLabel('+84912345678'), '0912345678');
  });

  testWidgets('một hàng tab Nội bộ | Khách hàng | Công việc: Nội bộ chỉ hội thoại nội bộ, Khách hàng chỉ khách; mỗi tab một huy hiệu chưa đọc', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    await pumpList(tester, {'connect.invite.manage'});
    expect(backend.calls, containsAll(['inbox.chatEnabled', 'inbox.chatList']));
    expect(tabLabels(tester), ['internal', 'customers', 'work']);
    expect(find.text('Nội bộ'), findsOneWidget, reason: 'không còn tab con lặp chữ "Nội bộ"');
    // Nội bộ chỉ đếm chat nội bộ (2), khách đếm riêng (1).
    expect(find.descendant(of: find.byKey(const Key('chatListTabBadge_internal')), matching: find.text('2')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('chatListTabBadge_customers')), matching: find.text('1')), findsOneWidget);

    // Mặc định tab Nội bộ: hội thoại nội bộ, kênh công ty, không có dòng khách; nút Tạo nhóm, không có Mời khách.
    expect(find.text('Nhóm Kỹ thuật'), findsOneWidget);
    expect(find.text('Tất cả nội bộ'), findsOneWidget);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsNothing);
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
    expect(find.byTooltip('Tạo nhóm'), findsOneWidget);

    await tapTab(tester, CommunicationHubTab.customers);
    final row = find.byKey(const Key('connectChatRow_conv-direct'));
    expect(row, findsOneWidget);
    expect(find.text('Nhóm Kỹ thuật'), findsNothing);
    expect(find.text('Tất cả nội bộ'), findsNothing);
    expect(find.descendant(of: row, matching: find.text('Khách')), findsNothing, reason: 'đã ở tab riêng, bỏ nhãn "Khách"');
    expect(find.descendant(of: row, matching: find.text('Bạn: Chào chị, anh gửi báo giá trong chiều nay nhé.')), findsOneWidget);
    expect(find.byKey(const Key('connectChatRow_conv-group')), findsNothing, reason: 'nhóm khách vẫn ở màn Khách hàng của hub');
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsOneWidget);
    expect(find.byTooltip('Tạo nhóm'), findsNothing);

    // Bấm dòng: mở khung chat với khách như trước.
    await tester.tap(row);
    await settle(tester, frames: 10);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
  });

  testWidgets('nhóm chung công ty: thẻ ghim đầu có nhãn; chưa là thành viên (nhân viên mới) thì không dựng thẻ giả', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    await pumpList(tester, const {});
    expect(find.text('Tất cả nội bộ'), findsOneWidget);
    expect(find.text('Nhóm chung công ty'), findsOneWidget);
    await pumpList(tester, const {}, provider: SeededChatProvider(seededConversations: internalChats.where((c) => !c.isCompanyWide).toList(), seededUnread: 0));
    expect(find.text('Tất cả nội bộ'), findsNothing);
    expect(find.text('Nhóm Kỹ thuật'), findsOneWidget);
  });

  testWidgets('ô tìm của từng tab: Nội bộ tìm người/nhóm, Khách hàng tìm khách (tên, SĐT)', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    final t = backend.tenant('demo');
    t.inbox['k-lan'] = customer('k-lan', name: 'Lan Phương (khách)', at: DateTime.utc(2026, 12, 1)).copyWith(assigneeId: MockConnectBackend.staffId);
    await pumpList(tester, {'connect.inbox.view'});
    expect(hintOfSearch(tester), 'Tìm người, nhóm, tin nhắn');

    await tester.enterText(searchField(), 'lan');
    await settle(tester);
    // Tab Nội bộ: chỉ hội thoại nội bộ khớp, không có khách tên Lan.
    expect(find.text('Trần Thị Lan'), findsOneWidget);
    expect(find.byKey(const Key('connectChatRow_k-lan')), findsNothing);

    await tapTab(tester, CommunicationHubTab.customers);
    expect(hintOfSearch(tester), 'Tìm khách, SĐT');
    // Từ 2 ký tự: cùng màn kết quả kiểu Zalo với tab Nội bộ; Liên hệ = khách khớp tên (không có người nội bộ).
    await tester.enterText(searchField(), 'lan');
    await settle(tester);
    expect(find.byKey(const Key('chatGlobalSearch')), findsOneWidget);
    expect(find.byKey(const Key('chatSearchThread_k-lan')), findsOneWidget);
    expect(find.byKey(const Key('chatSearchThread_conv-direct')), findsNothing);
    expect(find.text('Trần Thị Lan'), findsNothing);

    // Tìm theo số điện thoại của khách.
    await tester.enterText(searchField(), '0901 234');
    await settle(tester);
    expect(find.byKey(const Key('chatSearchThread_conv-direct')), findsOneWidget);
    expect(find.byKey(const Key('chatSearchThread_k-lan')), findsNothing);

    await tester.enterText(searchField(), 'không ai khớp');
    await settle(tester);
    expect(find.text('Không tìm thấy kết quả'), findsOneWidget);

    // Một ký tự: về danh sách lọc như cũ.
    await tester.enterText(searchField(), 'x');
    await settle(tester);
    expect(find.byKey(const Key('chatGlobalSearch')), findsNothing);
    expect(find.text('Không tìm thấy khách phù hợp'), findsOneWidget);

    await tapTab(tester, CommunicationHubTab.internal);
    expect(hintOfSearch(tester), 'Tìm người, nhóm, tin nhắn');
    expect(find.text('Nhóm Kỹ thuật'), findsOneWidget);
  });

  testWidgets('nhớ tab đang chọn cho lần mở sau (kể cả khởi động lại app)', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    await pumpList(tester, {'connect.invite.manage'});
    await tapTab(tester, CommunicationHubTab.customers);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsOneWidget);

    ChatListTabMemory.resetForTest(); // như app khởi động lại: chỉ còn bộ nhớ máy
    await pumpList(tester, {'connect.invite.manage'});
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsOneWidget);
    expect(find.text('Nhóm Kỹ thuật'), findsNothing);
  });

  testWidgets('bấm thông báo tin khách: danh sách sang tab Khách hàng và mở đúng hội thoại', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    await pumpList(tester, {'connect.invite.manage'});
    expect(find.text('Nhóm Kỹ thuật'), findsOneWidget);

    openConnectInboxConversation(tester.element(find.byType(ChatInternalView)), 'conv-direct');
    // Khung Tin nhắn đang mở đổi ngay sang tab Khách hàng.
    await settle(tester, frames: 10);
    expect(find.byType(ChatThreadScreen), findsOneWidget);
    expect(ChatListTabMemory.selected.value, ChatListTab.customers);

    Navigator.of(tester.element(find.byType(ChatThreadScreen))).pop();
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsOneWidget);
    expect(find.text('Nhóm Kỹ thuật'), findsNothing);
  });

  testWidgets('tab Khách hàng chưa có khách: hướng dẫn Mời khách', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    backend.tenant('demo').inbox.clear();
    await pumpList(tester, {'connect.invite.manage'});
    await tapTab(tester, CommunicationHubTab.customers);
    expect(find.byKey(const Key('chatCustomersEmpty')), findsOneWidget);
    expect(find.text('Chưa có khách nào của bạn.'), findsOneWidget, reason: 'trạng thái trống một dòng ngắn');
    expect(find.byKey(const Key('chatListTabBadge_customers')), findsNothing);
  });

  testWidgets('Mời khách từ tab Khách hàng: nhập SĐT -> QR; khách mới hiện ngay trong danh sách (chưa mở link)', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    backend.zaloAutoAvailable = false;
    await pumpList(tester, {'connect.invite.manage'});
    await tapTab(tester, CommunicationHubTab.customers);
    await tester.tap(find.byKey(const Key('chatInviteCustomerButton')));
    await settle(tester);
    await tester.enterText(find.byKey(const Key('invitePhone')), '0933 222 111');
    await tester.tap(find.byKey(const Key('inviteCreate')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('inviteQr')), findsOneWidget);
    await tester.tap(find.byKey(const Key('inviteQrClose')));
    await settle(tester, frames: 10);
    final created = backend.tenant('demo').inbox.values.last;
    final row = find.byKey(Key('connectChatRow_${created.conversation.id}'));
    expect(row, findsOneWidget);
    expect(find.descendant(of: row, matching: find.text('0933222111')), findsOneWidget, reason: 'số một định dạng');
    expect(find.descendant(of: row, matching: find.text('Chưa mở link mời')), findsOneWidget);
  });

  for (final width in [320.0, 360.0, 390.0, 412.0, 600.0]) {
    testWidgets('không tràn ở ${width.toInt()}px, cả khi bàn phím mở (3 tab có huy hiệu, dòng khách tên dài)', (tester) async {
      await setScreen(tester, width: width, height: 800, keyboard: 320);
      final t = backend.tenant('demo');
      final item = t.inbox['conv-direct']!;
      t.inbox['conv-direct'] = item.copyWith(conversation: item.conversation.copyWith(title: 'Công ty TNHH Thương mại Dịch vụ Kỹ thuật Năng lượng Rất Dài', unreadCount: 128));
      await pumpList(tester, {'connect.inbox.view', 'connect.invite.manage'}, provider: chat(unread: 345));
      expect(find.byKey(const Key('chatHubTabs')), findsOneWidget);
      expect(tabLabels(tester), ['internal', 'customers', 'work']);
      expect(tester.takeException(), isNull);
      await tapTab(tester, CommunicationHubTab.customers);
      await tester.showKeyboard(searchField());
      await tester.enterText(searchField(), 'công ty');
      await settle(tester);
      expect(find.byKey(const Key('chatInviteCustomerButton')), findsOneWidget);
      expect(find.byKey(const Key('chatSearchThread_conv-direct')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('không có quyền Connect, công ty chưa bật Connect: không hỏi khách, chỉ 2 tab Nội bộ | Công việc, không dòng khách hay nút mời', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    backend.featureEnabled = false;
    ChatListTabMemory.selected.value = ChatListTab.customers; // máy từng chọn Khách hàng (vd. tài khoản khác)
    await pumpList(tester, const {});
    expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty);
    expect(tabLabels(tester), ['internal', 'work']);
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsNothing);
    expect(find.text('Nhóm Kỹ thuật'), findsOneWidget, reason: 'luôn là danh sách nội bộ như cũ');
  });

  testWidgets('không có quyền Khách hàng nhưng công ty bật Connect (01/01/2027): có tab Khách hàng (người quen, nút Danh bạ), không dòng khách / nút mời', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    await pumpList(tester, const {});
    expect(tabLabels(tester), ['internal', 'customers', 'work']);
    expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty, reason: 'không hỏi danh sách khách của công ty');
    await tester.tap(find.byKey(const Key('chatListTab_customers')));
    await settle(tester, frames: 8);
    expect(find.byKey(const Key('partnerContactsOpen')), findsOneWidget);
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsNothing);
  });

  testWidgets('công ty chưa bật tính năng: ẩn hết dù có quyền', (tester) async {
    await setScreen(tester, width: 390, height: 900);
    backend.featureEnabled = false;
    await pumpList(tester, {'connect.inbox.view', 'connect.invite.manage'});
    expect(tabLabels(tester), ['internal', 'work']);
    expect(find.byKey(const Key('chatInviteCustomerButton')), findsNothing);
    expect(find.byKey(const Key('connectChatRow_conv-direct')), findsNothing);
    expect(backend.calls, isNot(contains('inbox.chatList')));
  });

  testWidgets('initialIndex 1 mở tab Công việc dù lần trước chọn Khách hàng; bấm Nội bộ thì nhớ Nội bộ', (tester) async {
    await setScreen(tester, width: 360, height: 800);
    await ChatListTabMemory.select(ChatListTab.customers);
    await pumpList(tester, {'connect.invite.manage'}, initialIndex: 1);
    expect(find.text('CONG-VIEC'), findsOneWidget);
    await tapTab(tester, CommunicationHubTab.internal);
    expect(find.text('Nhóm Kỹ thuật'), findsOneWidget);
    expect(ChatListTabMemory.selected.value, ChatListTab.internal);
  });

  testWidgets('3 tab vừa màn 360px với chữ to: không tràn', (tester) async {
    await setScreen(tester, width: 360, height: 800);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpList(tester, {'connect.invite.manage'}, provider: chat(unread: 345));
    expect(tabLabels(tester), ['internal', 'customers', 'work']);
    expect(tester.takeException(), isNull);
  });

  group('thanh đầu màn Chat chỉ MỘT hàng: ‹ | tab | Họp (bỏ chữ "Chat", bỏ viên "Trực tuyến")', () {
    for (final tabs in [2, 3]) {
      for (final width in [320.0, 360.0, 390.0, 430.0]) {
        for (final scale in [1.0, 1.3, 1.5]) {
          testWidgets('$tabs tab · ${width.toInt()}px · chữ ${scale}x: một hàng, nhãn đủ chữ trên một dòng, hẹp thì bỏ icon trước, huy hiệu không đè chữ', (tester) async {
            await setScreen(tester, width: width, height: 800);
            tester.platformDispatcher.textScaleFactorTestValue = scale;
            addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
            // 2 tab: công ty chưa bật Connect (bật thì mọi nhân viên có tab Khách hàng).
            if (tabs == 2) backend.featureEnabled = false;
            await pumpList(tester, tabs == 3 ? {'connect.invite.manage'} : const {}, provider: chat(unread: 345));
            expect(tester.takeException(), isNull);
            final names = tabLabels(tester);
            expect(names, tabs == 3 ? ['internal', 'customers', 'work'] : ['internal', 'work']);

            final appBar = find.byType(AppBar);
            expect(tester.widget<AppBar>(appBar).bottom, isNull, reason: 'không còn hàng tab thứ hai dưới AppBar');
            expect(find.descendant(of: appBar, matching: find.text('Chat')), findsNothing);
            expect(find.text('Trực tuyến'), findsNothing);
            final bar = tester.getRect(find.byKey(const Key('chatHubTabs')));
            final back = tester.getRect(find.byKey(const Key('chatHubBack')));
            final meeting = tester.getRect(find.byKey(const Key('chatHubMeeting')));
            expect((back.center.dy - bar.center.dy).abs(), lessThan(1), reason: 'nút quay lại cùng hàng với tab');
            expect((meeting.center.dy - bar.center.dy).abs(), lessThan(1), reason: 'nút Họp cùng hàng với tab');
            expect(back.right, lessThanOrEqualTo(bar.left + 0.5));
            expect(bar.right, lessThanOrEqualTo(meeting.left + 0.5));
            expect(meeting.right, lessThanOrEqualTo(width + 0.5));
            expect(tester.getRect(appBar).height, lessThan(bar.height + 20), reason: 'AppBar chỉ cao bằng một hàng tab');

            for (final name in names) {
              final cell = tester.getRect(find.byKey(Key('chatListTab_$name')));
              final textFinder = find.byKey(Key('chatListTabText_$name'));
              final text = tester.getRect(textFinder);
              final paragraph = tester.renderObject<RenderParagraph>(textFinder);
              expect(paragraph.didExceedMaxLines, isFalse, reason: name);
              expect(paragraph.size.height, lessThan(12.5 * scale * 1.6), reason: '$name: một dòng');
              expect(text.left, greaterThanOrEqualTo(cell.left - 0.5), reason: name);
              expect(text.right, lessThanOrEqualTo(cell.right + 0.5), reason: '$name: không mất chữ');
              final iconInCell = find.descendant(of: find.byKey(Key('chatListTab_$name')), matching: find.byWidgetPredicate((w) => w is Icon || w is SvgPicture));
              if (text.width < paragraph.size.width - 0.5) {
                expect(iconInCell, findsNothing, reason: '$name: phải bỏ icon trước khi thu nhỏ chữ');
              }
              final badge = find.byKey(Key('chatListTabBadge_$name'));
              if (badge.evaluate().isNotEmpty) {
                expect(tester.getRect(badge).left, greaterThanOrEqualTo(text.right - 0.5), reason: '$name: huy hiệu không đè chữ');
              }
            }
            expect(tester.takeException(), isNull);
          });
        }
      }
    }

    testWidgets('màn rộng chữ thường: tab giữ icon', (tester) async {
      await setScreen(tester, width: 430, height: 800);
      backend.featureEnabled = false;
      await pumpList(tester, const {}, provider: chat(unread: 0));
      for (final name in tabLabels(tester)) {
        expect(find.descendant(of: find.byKey(Key('chatListTab_$name')), matching: find.byType(Icon)), findsOneWidget, reason: name);
      }
    });
  });
}
