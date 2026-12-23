import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/data/models/chat_models.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_w3_api.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_w3_server.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/chat/connect_chat_thread_backend.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_colleagues_section.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_customer_plus_menu.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_group_events.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_group_invite_link_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_group_invite_preview.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_group_member_tree_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_group_w3_sections.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_invite_colleagues_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_new_customer_group_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_staff_w3.dart';
import 'package:power_quality_analysis/features/connect/presentation/w3/connect_w3_look.dart';

import 'connect_test_support.dart';

Widget _app(Widget home) => MaterialApp(home: home);

void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;
  late MockConnectW3Server server;
  late ConnectCustomerW3Api customer;
  late ConnectGroupW3Api groupCustomer;
  late ConnectGroupW3Api groupStaff;

  setUp(() async {
    backend = await setUpConnectEnv();
    server = MockConnectW3Server.of(backend);
    customer = ConnectCustomerW3Api(call: server.caller(staff: false), selfId: server.customerSelfId, portalOrigin: 'https://connect.test');
    groupCustomer = ConnectGroupW3Api(call: server.caller(staff: false), side: ConnectW3Side.customer, portalOrigin: 'https://connect.test');
    groupStaff = ConnectGroupW3Api(call: server.caller(staff: true), side: ConnectW3Side.staff, portalOrigin: 'https://connect.test');
  });

  Future<void> scrollTo(WidgetTester tester, Finder f) async {
    await tester.scrollUntilVisible(f, 200, scrollable: find.byType(Scrollable).first);
    await tester.pumpAndSettle();
  }

  testWidgets('màn 5 "Mời đồng nghiệp": đúng chữ mẫu, QR có ?v=qr, quyền ≤ quyền mình, đổi tuỳ chọn → tạo mã mới (thu hồi mã cũ), duyệt người chờ', (tester) async {
    final shared = <String>[];
    await tester.pumpWidget(_app(ConnectInviteColleaguesScreen(api: customer, share: (text, subject) async => shared.add('$subject|$text'))));
    await tester.pumpAndSettle();
    expect(find.text('Mời đồng nghiệp'), findsOneWidget);
    expect(find.textContaining('Minh Phát'), findsWidgets);
    expect(find.text('🔗 Sao chép link'), findsOneWidget);
    expect(find.text('📤 Chia sẻ Zalo / Email'), findsOneWidget);
    expect(find.textContaining('connect.test/${backend.activeTenant()}/moi/'), findsOneWidget);
    expect(server.calls.where((c) => c.method == 'POST' && c.path == 'colleague-invites').length, 1);
    // Khách không có quyền phê duyệt: ô bị khoá kèm ghi chú.
    expect(find.text(' (bạn chưa có quyền này)', findRichText: true), findsNothing);
    expect(find.textContaining('bạn chưa có quyền này', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('colleaguePerm_orders.view')));
    await tester.pump();
    await scrollTo(tester, find.byKey(const Key('colleagueRecreate')));
    await tester.tap(find.byKey(const Key('colleagueRecreate')));
    await tester.pumpAndSettle();
    final creates = server.calls.where((c) => c.method == 'POST' && c.path == 'colleague-invites').toList();
    expect(creates.length, 2);
    expect((creates.last.data as Map)['permissions'], ['chat', 'orders.view']);
    expect(server.calls.any((c) => c.method == 'DELETE' && c.path.startsWith('colleague-invites/')), isTrue);
    expect(server.colleagueInvites.first['state'], 'revoked');

    await scrollTo(tester, find.byKey(const Key('colleagueShare')));
    await tester.tap(find.byKey(const Key('colleagueShare')));
    await tester.pump();
    expect(shared.single, contains('/moi/'));

    await scrollTo(tester, find.text('Chờ duyệt: Hoàng Nam'));
    expect(find.text('Qua QR · ${connectDayMonthLocal(DateTime.utc(2026, 12, 2))} · Mời bởi Hùng'), findsOneWidget);
    await tester.tap(find.byKey(const Key('colleagueApprove_creq-1')));
    await tester.pumpAndSettle();
    expect(server.colleagueRequests.single['status'], 'approved');
    expect(find.text('Đã duyệt Hoàng Nam.'), findsOneWidget);
    expect(find.text('Chờ duyệt: Hoàng Nam'), findsNothing);
  });

  testWidgets('màn 5: doanh nghiệp tắt mời đồng nghiệp → chỉ hiện lý do, không tạo mã', (tester) async {
    server.settings['customerColleagueInvite'] = false;
    await tester.pumpWidget(_app(ConnectInviteColleaguesScreen(api: customer)));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('colleagueNotAllowed')), findsOneWidget);
    expect(server.calls.where((c) => c.method == 'POST').isEmpty, isTrue);
  });

  testWidgets('màn 6 "Nhóm mới": nhân viên chọn sẵn, khe chọn đơn, lưu trữ khi đóng đơn cần gắn đơn, Tạo → trả nhóm mới', (tester) async {
    ConnectConversation? created;
    var invited = 0;
    await tester.pumpWidget(_app(Builder(
      builder: (context) => Scaffold(
        body: TextButton(
          onPressed: () async => created = await showConnectNewCustomerGroup(
            context,
            api: customer,
            meName: 'Anh Hùng',
            onInviteMore: () => invited++,
            orderPicker: (context, {required value, required onChanged}) => TextButton(key: const Key('pickOrder'), onPressed: () => onChanged('o-1042', 'SO-1042'), child: Text(value == null ? 'Đơn ▾' : 'Đơn SO-1042 ▾')),
          ),
          child: const Text('open'),
        ),
      ),
    )));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Nhóm mới'), findsOneWidget);
    expect(find.text('Gắn với (tuỳ chọn):'), findsOneWidget);
    expect(find.text('Chị Lan – Sales'), findsOneWidget);
    expect(find.text('Phía Minh Phát'), findsOneWidget);
    expect(find.text('Anh Hùng (bạn)'), findsOneWidget);
    expect(find.text('Nhóm có thể: ẩn lịch sử cũ với người mới · lưu trữ khi đóng đơn'), findsOneWidget);
    // Chưa có tên: nút Tạo tắt.
    expect(tester.widget<TextButton>(find.byKey(const Key('newGroupCreate'))).onPressed, isNull);
    await tester.enterText(find.byKey(const Key('newGroupTitle')), 'Dự án kho Bình Dương');
    await tester.pump();
    // Bỏ chọn một nhân viên, thêm đồng nghiệp.
    await tester.tap(find.text('Anh Tuấn – Kế toán'));
    await tester.tap(find.text('Phạm Tuấn'));
    await tester.pump();
    // "Lưu trữ khi đóng đơn" khoá khi chưa gắn đơn.
    expect(find.textContaining('(cần gắn đơn)', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('pickOrder')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('newGroupArchive')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('newGroupArchive')));
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('newGroupInviteMore')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('newGroupInviteMore')));
    expect(invited, 1);
    await tester.tap(find.byKey(const Key('newGroupCreate')));
    await tester.pumpAndSettle();
    final body = server.calls.lastWhere((c) => c.method == 'POST' && c.path == 'groups').data as Map;
    expect(body['title'], 'Dự án kho Bình Dương');
    expect(body['staffIds'], [MockConnectBackend.staffId]);
    expect(body['colleagueIds'], ['acc-tuan']);
    expect(body['crmOrderId'], 'o-1042');
    expect(body['archiveOnOrderClose'], isTrue);
    expect(created?.title, 'Dự án kho Bình Dương');
    expect(created?.isGroup, isTrue);
    expect(backend.tenant(backend.activeTenant()).conversations[created!.id]?.title, 'Dự án kho Bình Dương');
  });

  testWidgets('menu ＋ của khách: "Tạo nhóm" và "Mời đồng nghiệp" mở đúng màn', (tester) async {
    await tester.pumpWidget(_app(Scaffold(appBar: AppBar(actions: [ConnectCustomerPlusButton(api: customer, meName: 'Anh Hùng')]))));
    final items = connectCustomerPlusMenuItems(tester.element(find.byType(ConnectCustomerPlusButton)), api: customer, meName: 'Anh Hùng');
    expect([for (final i in items) (i.key, i.label)], [('create-group', 'Tạo nhóm'), ('invite-colleagues', 'Mời đồng nghiệp')]);
    await tester.tap(find.byKey(const Key('connectPlusMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mời đồng nghiệp'));
    await tester.pumpAndSettle();
    expect(find.byType(ConnectInviteColleaguesScreen), findsOneWidget);
    await tester.tap(find.byKey(const Key('w3Back')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('connectPlusMenu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo nhóm'));
    await tester.pumpAndSettle();
    expect(find.byType(ConnectNewCustomerGroupScreen), findsOneWidget);
  });

  testWidgets('màn 20 "Mời vào nhóm": truy vết người mời, hết hạn/số lượt, thu hồi, mã khác còn hiệu lực', (tester) async {
    await tester.pumpWidget(_app(ConnectGroupInviteLinkScreen(api: groupCustomer, conversationId: 'g1', groupTitle: 'Lớp 12A', meName: 'Nguyễn Hùng', share: (_, _) async {})));
    await tester.pumpAndSettle();
    expect(find.text('Mời vào “Lớp 12A”'), findsOneWidget);
    expect(find.text('📤 Chia sẻ Zalo / Messenger / SMS'), findsOneWidget);
    expect(find.text('🔎 Truy vết người mời'), findsOneWidget);
    expect(find.textContaining('“Mời bởi '), findsOneWidget);
    expect(find.text('7 ngày ▾'), findsOneWidget);
    expect(find.text('50 ▾'), findsOneWidget);
    expect(find.text('Admin duyệt trước khi vào'), findsOneWidget);
    expect(find.text('Thu hồi / tạo mã mới bất kỳ lúc nào'), findsOneWidget);
    expect(find.textContaining('/nhom/'), findsOneWidget);
    // Chọn 30 ngày rồi tạo mã mới: mã cũ của mình bị thu hồi (replaceMine).
    await tester.ensureVisible(find.text('7 ngày ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('7 ngày ▾'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 ngày').last);
    await tester.pumpAndSettle();
    await scrollTo(tester, find.byKey(const Key('groupLinkRecreate')));
    await tester.tap(find.byKey(const Key('groupLinkRecreate')));
    await tester.pumpAndSettle();
    final posts = server.calls.where((c) => c.method == 'POST' && c.path == 'chat/conversations/g1/invite-links').toList();
    expect(posts.length, 2);
    expect((posts.last.data as Map)['expiresInHours'], 720);
    expect(server.links['g1']!.first['state'], 'revoked');
    await tester.ensureVisible(find.byKey(const Key('groupLinkRevoke')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('groupLinkRevoke')));
    await tester.pumpAndSettle();
    expect(find.text('Đã thu hồi mã.'), findsOneWidget);
  });

  testWidgets('màn 21 "Lời mời tham gia nhóm": tên nhóm, số thành viên, người mời, Xin tham gia / Từ chối', (tester) async {
    var joined = 0;
    var declined = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: SingleChildScrollView(
        child: ConnectGroupInvitePreviewView(api: customer, tenantCode: 'savina', invitationCode: 'L12A', onJoin: () => joined++, onDecline: () => declined++, nameField: const TextField(key: Key('name'))),
      ),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Lời mời tham gia nhóm'), findsOneWidget);
    expect(find.text('Lớp 12A – K2005'), findsOneWidget);
    expect(find.text('32 thành viên'), findsOneWidget);
    expect(find.text('Được mời bởi Nguyễn Hùng'), findsOneWidget);
    expect(find.text('Quản trị viên nhóm · mã L12A-5Q9X'), findsOneWidget);
    expect(find.text('Khi tham gia, thành viên trong nhóm sẽ thấy tên, ảnh của bạn. Bạn không chia sẻ dữ liệu công việc.'), findsOneWidget);
    expect(find.textContaining('Không có mã mời → không thể vào nhóm.'), findsOneWidget);
    expect(find.byKey(const Key('name')), findsOneWidget);
    await tester.tap(find.text('Xin tham gia'));
    await tester.tap(find.text('Từ chối'));
    expect((joined, declined), (1, 1));
    expect(server.calls.last.query, {'invitation': 'L12A'});
  });

  testWidgets('màn 21: lời mời hết hạn → báo lỗi, không có nút', (tester) async {
    await tester.pumpWidget(_app(Scaffold(body: ConnectGroupInvitePreviewView(api: customer, tenantCode: 'savina', invitationCode: 'expired', onJoin: () {}, onDecline: () {}))));
    await tester.pumpAndSettle();
    expect(find.text('Lời mời không còn hiệu lực.'), findsOneWidget);
    expect(find.text('Xin tham gia'), findsNothing);
  });

  testWidgets('màn 24 "Thành viên & cây người mời": người sáng lập, "Do X mời (n)", "Qua link của Tuấn", duyệt người chờ, gỡ cả nhánh, báo cáo spam', (tester) async {
    var changed = 0;
    await tester.pumpWidget(_app(ConnectGroupMemberTreeScreen(api: groupCustomer, conversationId: 'g1', meId: 'acc-hung', onChanged: () => changed++)));
    await tester.pumpAndSettle();
    expect(find.text('Thành viên (4)'), findsOneWidget);
    expect(find.text('Admin · Người sáng lập'), findsOneWidget);
    expect(find.text('Nguyễn Hùng (bạn)'), findsOneWidget);
    expect(find.text('Do Hùng mời (2)'), findsOneWidget);
    expect(find.text('Do Tuấn mời (1)'), findsOneWidget);
    expect(find.text('Quản trị'), findsOneWidget);
    expect(find.text('Qua link của Tuấn · ${connectDayMonthLocal(DateTime.utc(2026, 12, 2))}'), findsOneWidget);
    // Phía khách: nhân viên trong nhóm gắn nhãn "Doanh nghiệp".
    expect(find.text('Doanh nghiệp'), findsOneWidget);
    expect(find.text('Chờ duyệt: Hoàng Nam'), findsOneWidget);
    expect(find.text('Mời bởi Tuấn'), findsOneWidget);
    await tester.tap(find.byKey(const Key('treeApprove_acc-nam')));
    await tester.pumpAndSettle();
    expect(server.calls.any((c) => c.path == 'chat/conversations/g1/join-requests/acc-nam/approve'), isTrue);
    expect(find.text('Chờ duyệt: Hoàng Nam'), findsNothing);
    expect(changed, 1);

    // ⋯ của Tuấn: gỡ cả nhánh.
    await tester.tap(find.byKey(const Key('treeMore_acc-tuan')));
    await tester.pumpAndSettle();
    expect(find.text('Gỡ cả nhánh người Tuấn mời (1+)'), findsOneWidget);
    await tester.tap(find.byKey(const Key('treeBranch')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('treeRemove')));
    await tester.pumpAndSettle();
    final remove = server.calls.lastWhere((c) => c.path == 'chat/conversations/g1/members/remove');
    expect(remove.data, {'memberType': 'customer', 'memberId': 'acc-tuan', 'includeBranch': true});
    expect(find.text('Đã gỡ 2 người khỏi nhóm.'), findsOneWidget);
    expect(find.text('Vũ Mai'), findsNothing);

    // Báo cáo spam người khác (không gỡ được nhân viên ở phía khách: chỉ có nút báo cáo).
    await tester.tap(find.byKey(const Key('treeMore_staff-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('treeRemove')), findsNothing);
    await tester.enterText(find.byKey(const Key('treeReason')), 'Quảng cáo');
    await tester.tap(find.byKey(const Key('treeReport')));
    await tester.pumpAndSettle();
    expect(find.textContaining('Người mời: Phạm Tuấn ← Nguyễn Hùng.'), findsOneWidget);
    expect((server.reports['g1']!.single['reason']), 'Quảng cáo');
  });

  testWidgets('màn 22: thẻ sự kiện trong chat, RSVP đổi số, sinh nhật hồng + gom quà "Tôi đã góp"', (tester) async {
    await tester.pumpWidget(_app(Scaffold(
      body: ListView(children: [
        ConnectGroupEventCard(api: groupCustomer, conversationId: 'g1', eventId: 'evt-meet', fallback: 'Sự kiện'),
        ConnectGroupEventCard(api: groupCustomer, conversationId: 'g1', eventId: 'evt-bday', fallback: 'Sự kiện'),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('🤝 Gặp mặt lớp 12A', findRichText: true), findsOneWidget);
    expect(find.text('📅 24/02 · 🕗 Buổi sáng (8:30)', findRichText: true), findsOneWidget);
    expect(find.text('📍 Nhà hàng Hương Sen, Q.1'), findsOneWidget);
    expect(find.text('Tạo bởi Hùng · ⏰ Nhắc trước 1 ngày'), findsOneWidget);
    expect(find.text('👍 Tham gia 18 · 🤔 Có thể 5 · 👎 Không 3', findRichText: true), findsOneWidget);
    await tester.tap(find.byKey(const Key('eventRsvp_evt-meet_yes')));
    await tester.pumpAndSettle();
    expect(find.text('👍 Tham gia 19 · 🤔 Có thể 5 · 👎 Không 3', findRichText: true), findsOneWidget);
    expect((server.calls.lastWhere((c) => c.path.endsWith('/rsvp')).data as Map)['response'], 'yes');
    // Bấm lại = bỏ trả lời.
    await tester.tap(find.byKey(const Key('eventRsvp_evt-meet_yes')));
    await tester.pumpAndSettle();
    expect((server.calls.lastWhere((c) => c.path.endsWith('/rsvp')).data as Map)['response'], isNull);

    expect(find.text('🎂 Sinh nhật Lan · 15/03', findRichText: true), findsOneWidget);
    expect(find.text('Lặp hàng năm · nhắc trước 3 ngày'), findsOneWidget);
    expect(find.text('🎁 Gom quà: 12/32 đã góp'), findsOneWidget);
    final pink = tester.widget<W3Card>(find.ancestor(of: find.text('🎁 Gom quà: 12/32 đã góp'), matching: find.byType(W3Card)));
    expect(pink.pink, isTrue);
    await tester.tap(find.text('[Tôi đã góp]'));
    await tester.pumpAndSettle();
    expect(find.text('🎁 Gom quà: 13/32 đã góp'), findsOneWidget);
    expect(find.text('[Bỏ đánh dấu]'), findsOneWidget);
  });

  testWidgets('màn 23 "Sự kiện mới": loại, tên, ngày, giờ, địa điểm, lặp, RSVP, nhắc, gom quỹ → Đăng; lịch nhóm hiện sự kiện mới', (tester) async {
    await tester.pumpWidget(_app(ConnectGroupCalendarScreen(api: groupStaff, conversationId: 'g2', groupTitle: 'Lớp 12A – K2005', canCreate: false)));
    await tester.pumpAndSettle();
    expect(find.text('📅 Lớp 12A – K2005'), findsOneWidget);
    // Nhân viên quản lý nhóm (group-meta.canManage) tạo được dù canCreate = false.
    await scrollTo(tester, find.byKey(const Key('calendarCreate')));
    expect(find.text('＋ Tạo sự kiện mới'), findsOneWidget);
    await tester.tap(find.byKey(const Key('calendarCreate')));
    await tester.pumpAndSettle();
    expect(find.text('Sự kiện mới'), findsOneWidget);
    for (final label in ['🎂 Sinh nhật', '🤝 Gặp mặt', '🍽 Tiệc', '✈ Du lịch', '＋ Khác', 'Lặp hàng năm', 'Cho phép RSVP', 'Gom quỹ / chia tiền', 'trước 1 ngày & 1 giờ ▾']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.byKey(const Key('eventType_meetup')));
    await tester.enterText(find.byKey(const Key('eventTitle')), 'Gặp mặt lớp 12A');
    await tester.enterText(find.byKey(const Key('eventTime')), 'Buổi sáng – 08:30');
    await tester.enterText(find.byKey(const Key('eventPlace')), 'Nhà hàng Hương Sen, Q.1');
    await tester.pump();
    // Chưa có ngày: chưa đăng được.
    expect(tester.widget<TextButton>(find.byKey(const Key('eventSave'))).onPressed, isNull);
    await tester.tap(find.byKey(const Key('eventDate')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('OK'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('eventContributionEnabled')));
    await tester.pump();
    expect(find.text('Mỗi người tự đánh dấu “đã góp”; ứng dụng không giữ hay chuyển tiền.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('eventSave')));
    await tester.pumpAndSettle();
    final body = server.calls.lastWhere((c) => c.method == 'POST' && c.path == 'chat/conversations/g2/events').data as Map;
    expect(body['type'], 'meetup');
    expect(body['title'], 'Gặp mặt lớp 12A');
    expect(body['timeLabel'], 'Buổi sáng – 08:30');
    expect(body['reminderMinutes'], [1440, 60]);
    expect(body['contributionEnabled'], isTrue);
    expect(body['repeatYearly'], isFalse);
    expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(body['date'] as String), isTrue);
    expect(find.text('🤝 Gặp mặt lớp 12A', findRichText: true), findsWidgets);
    // Sửa / huỷ (người tạo, trưởng/phó).
    expect(find.text('Huỷ sự kiện'), findsWidgets);
  });

  testWidgets('khung chat: tin hệ thống group.event vẽ thẻ sự kiện; nhóm có nút 📅', (tester) async {
    final repo = ConnectServices.instance.customerChat;
    final backendChat = ConnectChatThreadBackend(repository: repo, conversationId: 'g1', title: 'Lớp 12A', selfId: 'me', isGroup: true, w3Api: groupCustomer);
    late BuildContext ctx;
    await tester.pumpWidget(_app(Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    final msg = ChatMessage(id: 'm1', conversationId: 'g1', senderId: '', kind: 'system', body: 'Hùng đã tạo sự kiện', systemEvent: const {'type': 'group.event', 'eventId': 'evt-meet'}, createdAt: '2026-12-20T00:00:00Z', updatedAt: '2026-12-20T00:00:00Z');
    expect(backendChat.systemCard(ctx, msg), isA<ConnectGroupEventCard>());
    final plain = ChatMessage(id: 'm2', conversationId: 'g1', senderId: '', kind: 'system', body: 'x', systemEvent: const {'type': 'group.dissolved'}, createdAt: '2026-12-20T00:00:00Z', updatedAt: '2026-12-20T00:00:00Z');
    expect(backendChat.systemCard(ctx, plain), isNull);
    expect(backendChat.headerActions(ctx).whereType<IconButton>().any((b) => b.key == const Key('groupCalendarButton')), isTrue);
    final direct = ConnectChatThreadBackend(repository: repo, conversationId: 'd1', title: 'Lan', selfId: 'me', w3Api: groupCustomer);
    expect(direct.headerActions(ctx).any((b) => b.key == const Key('groupCalendarButton')), isFalse);
    backendChat.dispose();
    direct.dispose();
  });

  testWidgets('thông tin nhóm (nhân viên): mục cây người mời / mời vào nhóm / lịch nhóm, thiết lập trưởng/phó, báo cáo spam', (tester) async {
    server.reports['g1'] = [
      {
        'id': 'r1',
        'reported': {'kind': 'customer', 'id': 'acc-mai', 'name': 'Vũ Mai'},
        'reporter': {'kind': 'customer', 'id': 'acc-lan', 'name': 'Trần Lan'},
        'reason': 'Quảng cáo',
        'inviterChain': [
          {'kind': 'customer', 'id': 'acc-tuan', 'name': 'Phạm Tuấn'},
        ],
        'createdAt': '2026-12-20T00:00:00Z',
      },
    ];
    server.metas['g1'] = {'linkedOrder': {'id': 'o1', 'code': 'SO-1042'}};
    await tester.pumpWidget(_app(Scaffold(body: ListView(children: [ConnectGroupW3Sections(api: groupStaff, conversationId: 'g1', groupTitle: 'Lớp 12A', meId: 'staff-1', meName: 'An')]))));
    await tester.pumpAndSettle();
    expect(find.text('Gắn với: Đơn SO-1042', findRichText: true), findsOneWidget);
    expect(find.text('Thành viên & cây người mời'), findsOneWidget);
    expect(find.text('Mời vào nhóm (QR / link)'), findsOneWidget);
    expect(find.text('Lịch nhóm & sự kiện'), findsOneWidget);
    expect(find.text('Báo cáo spam (1)'), findsOneWidget);
    expect(find.text('Trần Lan báo cáo Vũ Mai: Quảng cáo'), findsOneWidget);
    await tester.tap(find.byKey(const Key('groupMembersInvite')));
    await tester.pumpAndSettle();
    expect((server.calls.lastWhere((c) => c.method == 'PATCH').data as Map), {'membersInvite': true});
    expect(find.text('Lưu trữ khi đóng đơn'), findsOneWidget);
  });

  testWidgets('Danh bạ: đồng nghiệp (không số điện thoại) + "＋ Mời đồng nghiệp"; thông báo chờ duyệt tự ẩn khi được duyệt', (tester) async {
    var invite = 0;
    var approved = 0;
    server.myPending = true;
    await tester.pumpWidget(_app(Scaffold(
      body: ListView(children: [
        ConnectColleaguePendingNotice(api: customer, onApproved: () => approved++, refreshEvery: const Duration(seconds: 1)),
        ConnectColleaguesSection(api: customer, onInvite: () => invite++),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.text('Đồng nghiệp · Minh Phát'), findsOneWidget);
    expect(find.text('Phạm Tuấn'), findsOneWidget);
    expect(find.text('Cùng công ty'), findsOneWidget);
    expect(find.text('Bạn mời'), findsOneWidget);
    expect(find.text('Đang chờ duyệt vào kênh'), findsOneWidget);
    expect(find.text('Anh Hùng hoặc doanh nghiệp sẽ duyệt yêu cầu của bạn. Khi được duyệt, cuộc trò chuyện sẽ hiện ở đây.'), findsOneWidget);
    await tester.tap(find.text('＋ Mời đồng nghiệp'));
    expect(invite, 1);
    server.myPending = false;
    await tester.pump(const Duration(seconds: 1));
    await tester.pumpAndSettle();
    expect(find.text('Đang chờ duyệt vào kênh'), findsNothing);
    expect(approved, 1);
  });

  testWidgets('nhân viên: "Ai mời ai" ở thông tin khách + duyệt đồng nghiệp; cài đặt mời/nhóm/sự kiện lưu từng khoá', (tester) async {
    final staffApi = ConnectStaffW3Api(call: server.caller(staff: true));
    var changed = 0;
    await tester.pumpWidget(_app(Scaffold(
      body: ListView(children: [
        ConnectStaffInviteTrace(api: staffApi, customerId: 'k1', onChanged: () => changed++, frame: (c) => Container(key: const Key('frame'), child: c)),
        ConnectInviteGroupSettingsBox(api: staffApi),
      ]),
    )));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('frame')), findsOneWidget);
    expect(find.textContaining('Mời bởi Nguyễn Hùng', findRichText: true), findsOneWidget);
    expect(find.textContaining('Qua QR', findRichText: true), findsWidgets);
    expect(find.text('Đã mời: Vũ Mai'), findsOneWidget);
    await tester.tap(find.byKey(const Key('staffColleagueApprove_creq-1')));
    await tester.pumpAndSettle();
    expect(server.colleagueRequests.single['status'], 'approved');
    expect(changed, 1);

    expect(find.text('Khách mời đồng nghiệp, tạo nhóm, sự kiện'), findsOneWidget);
    await scrollTo(tester, find.byKey(const Key('w3Setting_groupEvents')));
    await tester.tap(find.byKey(const Key('w3Setting_groupEvents')));
    await tester.pumpAndSettle();
    expect(server.settings['groupEvents'], isFalse);
  });

  testWidgets('API W3 theo repository: API thật/giả lập chọn đúng phía', (tester) async {
    expect(ConnectGroupW3Api.forRepository(ConnectServices.instance.customerChat)?.side, ConnectW3Side.customer);
    expect(ConnectGroupW3Api.forRepository(ConnectServices.instance.staffChat)?.side, ConnectW3Side.staff);
    expect(ConnectCustomerW3Api.forTenant('demo').selfId, server.customerSelfId);
  });
}

/// "02/12" theo giờ máy (như giao diện).
String connectDayMonthLocal(DateTime at) => '${at.toLocal().day.toString().padLeft(2, '0')}/${at.toLocal().month.toString().padLeft(2, '0')}';
