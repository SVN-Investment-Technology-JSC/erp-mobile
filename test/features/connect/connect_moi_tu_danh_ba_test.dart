import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/thread/chat_contact_card.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_parsers.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/personal/domain/personal_models.dart';
import 'package:power_quality_analysis/features/connect/personal/presentation/personal_contacts.dart';
import 'package:power_quality_analysis/features/connect/presentation/customer/cx_theme.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';
import 'personal_test_support.dart';

/// Đợt 01/01/2027 "ERP Connect dùng như Zalo" (docs/connect-chat-nhu-zalo.md), phía KHÁCH: một danh sách chat gộp doanh nghiệp + người quen,
/// Danh bạ người quen, Nhắn tin mới bằng số (mở chat ngay / mời dùng ERP Connect).
void main() {
  connectTestSetUpAll();

  group('mô hình', () {
    test('chat người quen (personalDirect) là 1-1: không nhóm, không rời nhóm, đặt được tên gợi nhớ; peerId', () {
      final c = parseConversation({
        'id': 'pc-1',
        'kind': 'group',
        'title': 'Trần Thị Lan',
        'personalDirect': true,
        'peerId': 'pa-lan',
        'alias': 'Lan lớp 12',
        'people': [
          {'id': 'pa-lan', 'displayName': 'Trần Thị Lan'},
          {'id': 'pa-me', 'displayName': 'Tôi'},
        ],
      }, selfId: 'pa-me');
      expect((c.kind, c.isGroup, c.personalDirect, c.peerId, c.canLeave), (ConnectConversationKind.group, false, true, 'pa-lan', false));
      expect(c.displayTitle, 'Lan lớp 12');
      final viaSettings = parseConversation({'id': 'pc-2', 'kind': 'group', 'title': 'Minh', 'groupSettings': {'personalDirect': true}, 'people': []}, selfId: 'me');
      expect(viaSettings.isGroup, isFalse);
      final group = parseConversation({'id': 'g', 'kind': 'group', 'title': 'Lớp 12A', 'people': []}, selfId: 'me');
      expect((group.isGroup, group.personalDirect, group.peerId), (true, false, null));
      expect(c.copyWith(unreadCount: 2).personalDirect, isTrue, reason: 'copyWith giữ cờ');
    });

    test('câu mời, link SMS (Android ?body / iPhone &body), danh bạ theo chữ cái, tìm bỏ dấu / theo số', () {
      expect(personalInviteText(name: 'Chị Mai', shareText: 'Lan mời bạn dùng ERP Connect.', url: 'https://c.test/ca-nhan/moi/X'), 'Chào Chị Mai! Lan mời bạn dùng ERP Connect.\nhttps://c.test/ca-nhan/moi/X');
      expect(personalInviteText(name: ' ', shareText: 'Lan mời bạn.', url: 'u'), 'Lan mời bạn.\nu', reason: 'không tên thì bỏ lời chào');
      expect(personalSmsUri('0912 345 678', 'a b', ios: false).toString(), 'sms:0912345678?body=a%20b');
      expect(personalSmsUri('0912345678', 'a', ios: true).toString(), 'sms:0912345678&body=a');
      const a = PersonalFriend(id: '1', displayName: 'Đặng An');
      const b = PersonalFriend(id: '2', displayName: 'bình');
      const c = PersonalFriend(id: '3', displayName: '123 Shop', phone: '0912000111');
      expect(sortPersonalContacts([c, b, a]).map((f) => f.id), ['2', '1', '3'], reason: 'B, D (Đ bỏ dấu), # cuối');
      expect(personalContactLetter('Đặng An'), 'D');
      expect(personalContactMatches(a, 'dang an'), isTrue);
      expect(personalContactMatches(a, 'lan'), isFalse);
      expect(personalContactMatches(a, 'xyz', alias: 'Anh Xyz'), isTrue);
      expect(personalContactMatches(c, '0912000'), isTrue);
      expect(personalContactMatches(c, '84912000'), isTrue, reason: 'gõ 84… cũng ra');
    });
  });

  test('push vùng Cá nhân (khách): đăng ký thiết bị bằng thẻ cá nhân khi có token; đăng xuất gỡ thiết bị và bỏ thẻ cá nhân', () async {
    final backend = await setUpConnectEnv();
    final p = personalTestController(backend);
    p.server.reply('POST /api/connect/v1/devices', {'ok': true});
    p.server.reply('POST /api/connect/v1/devices/remove', {'ok': true});
    await p.controller.registerPushToken('fcm-1');
    expect(p.server.requests.where((r) => r.path == '/api/connect/v1/devices'), isEmpty, reason: 'chưa có thẻ cá nhân thì chưa đăng ký');
    expect(await p.controller.ensureSession(), isTrue);
    await p.controller.registerPushToken('fcm-1');
    final reg = p.server.requests.lastWhere((r) => r.path == '/api/connect/v1/devices');
    expect((reg.body as Map)['token'], 'fcm-1');
    expect(reg.header('authorization'), 'Bearer cx1.personal');
    await p.controller.signOut(pushToken: 'fcm-1');
    expect(p.server.requests.any((r) => r.path == '/api/connect/v1/devices/remove'), isTrue);
    expect(p.controller.session, isNull, reason: 'tài khoản khác đăng nhập sau không dùng thẻ cũ');
    expect(p.controller.friends, isNull);
  });

  group('vỏ khách', () {
    testWidgets('danh sách gộp: doanh nghiệp + người quen (tên người, ảnh người, không nhãn nhóm); số chưa đọc cộng cả hai; tìm lọc cả hai', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      backend.tenant('ca-nhan').conversations['pc-lan'] = backend.tenant('ca-nhan').conversations['pc-lan']!.copyWith(alias: 'Lan lớp 12');
      await setScreen(tester, width: 390, height: 860);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 12);

      expect(find.byKey(const Key('thread_demo/conv-direct')), findsOneWidget);
      final lan = find.byKey(const Key('thread_ca-nhan/pc-lan'));
      expect(lan, findsOneWidget, reason: 'chat người quen chung một danh sách');
      expect(find.byKey(const Key('thread_ca-nhan/pg-lop')), findsOneWidget, reason: 'nhóm cá nhân cũng trong danh sách');
      expect(find.descendant(of: lan, matching: find.text('Lan lớp 12')), findsOneWidget, reason: 'tên gợi nhớ thay tên người');
      expect(find.descendant(of: lan, matching: find.text('Tối nay đi ăn nhé')), findsOneWidget, reason: '1-1: không kèm tên người gửi');
      expect(find.descendant(of: lan, matching: find.byType(CxAvatar)), findsOneWidget, reason: 'ảnh người, không ảnh nhóm');
      expect(find.byKey(const Key('cxSpaces')), findsNothing);
      // Tổng chưa đọc trên tab Chat: 1 (Demo) + 1 (Lan).
      final badge = find.descendant(of: find.byKey(const Key('customerNav')), matching: find.byType(CxBadge));
      expect(tester.widget<CxBadge>(badge).count, 2);

      await tester.enterText(find.byKey(const Key('convSearch')), 'l');
      await settle(tester);
      expect(find.byKey(const Key('thread_ca-nhan/pc-lan')), findsOneWidget);
      expect(find.byKey(const Key('thread_demo/conv-direct')), findsNothing);
      await tester.enterText(find.byKey(const Key('convSearch')), '');
      await settle(tester);

      await tester.tap(lan);
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      expect(find.text('Tối nay đi ăn nhé'), findsWidgets, reason: 'mở bằng thẻ cá nhân, đúng hội thoại');
      expect(backend.calls.any((c) => c.contains('list') && c.contains('customer')), isTrue);
    });

    testWidgets('nhấn giữ chat người quen: menu có Tên gợi nhớ (như 1-1), không có Đổi tên nhóm', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      await setScreen(tester, width: 390, height: 860);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 12);
      await tester.longPress(find.byKey(const Key('thread_ca-nhan/pc-lan')));
      await settle(tester);
      expect(find.byKey(const Key('convMenu_setAlias')), findsOneWidget);
      expect(find.byKey(const Key('convMenu_renameGroup')), findsNothing);
    });

    testWidgets('thanh đầu kiểu Zalo: ô "Tìm kiếm" + quét QR + "+" (Thêm bạn, Tạo nhóm; không còn Lịch / Nhật ký); Lucide, không emoji', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      await setScreen(tester, width: 320, height: 760);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      final bar = find.byKey(const Key('cxChatBar'));
      expect(find.descendant(of: bar, matching: find.byKey(const Key('convSearch'))), findsOneWidget);
      expect(find.descendant(of: bar, matching: find.text('Tìm kiếm')), findsOneWidget);
      expect(find.descendant(of: bar, matching: find.byKey(const Key('cxScan'))), findsOneWidget);
      expect(find.byKey(const Key('customerListMore')), findsNothing, reason: 'gộp vào "+"');
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('cxNewMenu')));
      await settle(tester);
      for (final id in ['new-chat', 'new-group', 'saved', 'staff']) {
        expect(find.byKey(Key('cxNewMenu_$id')), findsOneWidget, reason: id);
      }
      for (final label in ['Thêm bạn', 'Tạo nhóm']) {
        expect(find.text(label), findsOneWidget, reason: label);
      }
      // 02/01/2027: Lịch, sự kiện vào màn thông tin / Trang chủ; Nhật ký bỏ (thay bằng To do).
      for (final id in ['calendar', 'diary']) {
        expect(find.byKey(Key('cxNewMenu_$id')), findsNothing, reason: id);
      }
      await tester.tap(find.byKey(const Key('cxNewMenu_new-chat')));
      await settle(tester);
      expect(find.byKey(const Key('personalNewChat')), findsOneWidget, reason: '"Thêm bạn" = nhắn bằng số');
    });

    testWidgets('Danh bạ: chỉ người đã kết nối (theo chữ cái), ô tìm bỏ dấu / số, lời mời cũ Đồng ý, bấm là mở chat; không mục nhân viên / đồng nghiệp', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      p.server.reply('POST /api/connect/v1/personal/friends/requests/rq-1/accept', personalFriendsJson());
      await setScreen(tester, width: 390, height: 900);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('customerTab_contacts')));
      await settle(tester, frames: 8);

      expect(find.byKey(const Key('cxCallLog')), findsNothing, reason: 'nhật ký cuộc gọi ở Thêm › Cuộc gọi');
      expect(find.byKey(const Key('contactsSegments')), findsOneWidget, reason: 'Bạn bè | Nhóm | Danh bạ máy');
      final contacts = find.byKey(const Key('cxContacts'));
      expect(find.descendant(of: contacts, matching: find.textContaining('Nhân viên')), findsNothing);
      expect(find.descendant(of: contacts, matching: find.textContaining('Đồng nghiệp')), findsNothing);
      expect(find.descendant(of: find.byKey(const Key('cxContactsBar')), matching: find.text('Công ty Demo')), findsNothing, reason: 'đầu trang không ghi tên công ty');
      expect(find.byKey(const Key('contactRow_pa-lan')), findsOneWidget);
      expect(find.byKey(const Key('contactRow_pa-tuan')), findsOneWidget);
      expect(find.byKey(const Key('contactsLetter_D')), findsOneWidget, reason: 'Đặng An → D');
      expect(find.byKey(const Key('contactsLetter_L')), findsOneWidget);
      expect(find.byKey(const Key('contactsLetter_T')), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(const Key('contactRow_pa-an'))).dy, lessThan(tester.getTopLeft(find.byKey(const Key('contactRow_pa-tuan'))).dy));
      expect(find.text('Bạn Cũ'), findsOneWidget, reason: 'lời mời của app cũ vẫn hiện');
      expect(find.byKey(const Key('unblock_pa-x')), findsOneWidget);

      await tester.enterText(find.byKey(const Key('contactsSearch')), 'tran thi');
      await settle(tester);
      expect(find.byKey(const Key('contactRow_pa-lan')), findsOneWidget);
      expect(find.byKey(const Key('contactRow_pa-tuan')), findsNothing);
      await tester.enterText(find.byKey(const Key('contactsSearch')), '0912000');
      await settle(tester);
      expect(find.byKey(const Key('contactRow_pa-tuan')), findsOneWidget, reason: 'tìm theo số');
      expect(find.byKey(const Key('contactRow_pa-lan')), findsNothing);
      await tester.enterText(find.byKey(const Key('contactsSearch')), '');
      await settle(tester);

      await tester.tap(find.byKey(const Key('acceptRequest_rq-1')));
      await settle(tester);
      expect(p.server.requests.any((r) => r.path.endsWith('/friends/requests/rq-1/accept')), isTrue);

      await tester.tap(find.byKey(const Key('contactRow_pa-lan')));
      await settle(tester, frames: 12);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      expect(find.text('Tối nay đi ăn nhé'), findsWidgets);
    });

    testWidgets('Nhắn tin mới: số đã có tài khoản → mở chat ngay (gửi 0366820736); số sai → báo ngắn; 409 → đang chặn', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      await setScreen(tester, width: 360, height: 800);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('cxNewMenu')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('cxNewMenu_new-chat')));
      await settle(tester);
      expect(find.byKey(const Key('personalNewChat')), findsOneWidget);
      expect(find.textContaining('kết bạn'), findsNothing);

      await tester.enterText(find.byKey(const Key('newChatPhone')), '0212345678');
      await tester.tap(find.byKey(const Key('newChatSubmit')));
      await settle(tester);
      expect(find.text('Số điện thoại không hợp lệ'), findsOneWidget);
      expect(p.server.requests.where((r) => r.path.endsWith('/contacts/open')), isEmpty, reason: 'số sai không gửi máy chủ');

      await tester.enterText(find.byKey(const Key('newChatPhone')), '0900.000.009');
      await tester.tap(find.byKey(const Key('newChatSubmit')));
      await settle(tester);
      expect(find.text('Bạn đang chặn người này. Bỏ chặn để nhắn.'), findsOneWidget);

      await tester.enterText(find.byKey(const Key('newChatPhone')), '+84 366 820 736');
      await tester.tap(find.byKey(const Key('newChatSubmit')));
      await settle(tester, frames: 14);
      final open = p.server.requests.lastWhere((r) => r.path.endsWith('/contacts/open'));
      expect((open.body as Map)['phone'], '0366820736');
      expect(find.byKey(const Key('personalNewChat')), findsNothing, reason: 'đóng sheet');
      expect(find.byType(ChatThreadScreen), findsOneWidget, reason: 'mở chat 1-1 ngay, không bước "đồng ý"');
      expect(find.text('Tối nay đi ăn nhé'), findsWidgets);
    });

    testWidgets('Nhắn tin mới: chưa có tài khoản → khối mời (link dùng 1 lần, 7 ngày) Gửi SMS / Chia sẻ / Sao chép; chọn từ danh bạ điền số + lời chào', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      final actions = FakeInviteActions()..install();
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String?;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      await setScreen(tester, width: 320, height: 760);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      await tester.tap(find.byKey(const Key('customerTab_contacts')));
      await settle(tester, frames: 6);
      await tester.tap(find.byKey(const Key('contactsAdd')));
      await settle(tester);

      await tester.enterText(find.byKey(const Key('newChatPhone')), '0912 345 678');
      await tester.tap(find.byKey(const Key('newChatSubmit')));
      await settle(tester, frames: 8);
      expect(tester.takeException(), isNull);
      expect(find.text('Chưa có 0912345678 trên ERP Connect'), findsOneWidget);
      final link = p.server.requests.where((r) => r.path.endsWith('/friends/invite-link')).single;
      expect((link.body as Map)['maxUses'], 1);
      expect((link.body as Map)['expiresInHours'], 168);

      await tester.tap(find.byKey(const Key('newChatInviteSms')));
      await settle(tester);
      final sms = actions.sms.single;
      expect(sms.toString(), startsWith('sms:0912345678?body='));
      final body = Uri.decodeComponent(sms.toString().split('body=').last);
      expect(body, startsWith('Phạm Quốc Khách mời bạn dùng ERP Connect.\n'), reason: 'không có tên danh bạ: bỏ lời chào');
      expect(body, endsWith('/ca-nhan/moi/MOI123'));
      await tester.tap(find.byKey(const Key('newChatInviteShare')));
      await settle(tester);
      expect(actions.shared.single, body);
      await tester.tap(find.byKey(const Key('newChatInviteCopy')));
      await settle(tester);
      expect(copied, body);
      expect(p.server.requests.where((r) => r.path.endsWith('/friends/invite-link')).length, 1, reason: 'một link cho một lần mời');

      // Chọn từ danh bạ máy: điền số chuẩn + nhớ tên → lời chào theo tên.
      actions.contact = const ChatContactCard(name: 'Chị Mai', phone: '+84 988 777 666');
      await tester.tap(find.byKey(const Key('newChatPickContact')));
      await settle(tester);
      expect(tester.widget<TextField>(find.byKey(const Key('newChatPhone'))).controller!.text, '0988777666');
      expect(find.byKey(const Key('newChatContactName')), findsOneWidget);
      await tester.tap(find.byKey(const Key('newChatSubmit')));
      await settle(tester, frames: 8);
      expect(find.text('Chưa có Chị Mai trên ERP Connect'), findsOneWidget);
      await tester.tap(find.byKey(const Key('newChatInviteSms')));
      await settle(tester);
      expect(Uri.decodeComponent(actions.sms.last.toString().split('body=').last), startsWith('Chào Chị Mai! Phạm Quốc Khách mời bạn dùng ERP Connect.\n'));
      expect(actions.sms.last.toString(), startsWith('sms:0988777666?body='));
    });

    testWidgets('thông báo / link của vùng Cá nhân: hội thoại người quen mở đúng chat trong vỏ khách', (tester) async {
      final backend = await setUpConnectEnv();
      final p = personalTestController(backend);
      await setScreen(tester, width: 390, height: 860);
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: p.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      ConnectLinkInbox.pending.value = ConnectLink.fromPushData({'type': 'connect.message', 'tenantCode': kPersonalTenantCode, 'conversationId': 'pc-lan'});
      await settle(tester, frames: 14);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
      expect(find.text('Tối nay đi ăn nhé'), findsWidgets);
      expect(auth.customerSession?.tenantCode, 'demo', reason: 'không đổi doanh nghiệp đang mở');
    });
  });
}
