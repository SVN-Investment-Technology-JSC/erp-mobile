import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/communication_hub_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_entry.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_view.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_staff_area_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_invite_sheet.dart';

import 'connect_test_support.dart';

Widget _hub(TestAuth auth) => wrapApp(
  auth: auth,
  home: const CommunicationHubScreen(
    debugInternalView: Center(child: Text('NOI-BO')),
    debugCustomersView: Center(child: Text('KHACH-HANG')),
    debugWorkView: Center(child: Text('CONG-VIEC')),
    debugSkipWorkUnread: true,
  ),
);

void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;

  setUp(() async {
    backend = await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
  });

  for (final grants in [<String>{'connect.invite.manage'}, <String>{'connect.inbox.view', 'connect.inbox.manage'}]) {
    testWidgets('(5) khung Tin nhắn: một hàng tab Nội bộ | Khách hàng | Công việc, không có hộp thư quản lý (quyền: ${grants.join(', ')})', (tester) async {
      await setScreen(tester, width: 320, height: 800);
      await tester.pumpWidget(_hub(TestAuth(staff: true, grants: grants)));
      await settle(tester);
      expect(find.text('Nội bộ'), findsOneWidget);
      expect(find.text('Khách hàng'), findsOneWidget);
      expect(find.text('Công việc'), findsOneWidget);
      // Thứ tự tab: Nội bộ, Khách hàng, Công việc.
      final x = [for (final k in ['internal', 'customers', 'work']) tester.getCenter(find.byKey(Key('chatListTab_$k'))).dx];
      expect(x[0] < x[1] && x[1] < x[2], isTrue);
      expect(find.byType(ConnectInboxView), findsNothing, reason: 'hộp thư quản lý (Của tôi / Chờ nhận / Tất cả) vẫn là màn Khách hàng riêng');
      expect(backend.calls.where((c) => c.startsWith('inbox.') && c != 'inbox.chatEnabled' && c != 'inbox.chatList'), isEmpty);
      await tester.tap(find.byKey(const Key('chatListTab_customers')));
      await settle(tester);
      expect(find.text('KHACH-HANG'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('(5) nhân viên không được chat với khách: chỉ Nội bộ | Công việc, không hỏi máy chủ về khách', (tester) async {
    await setScreen(tester, width: 320, height: 800);
    await tester.pumpWidget(_hub(TestAuth(staff: true, grants: const {})));
    await settle(tester);
    expect(find.text('Nội bộ'), findsOneWidget);
    expect(find.text('Công việc'), findsOneWidget);
    expect(find.text('Khách hàng'), findsNothing);
    expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty);
  });

  testWidgets('mục Khách hàng (màn hình chính / liên kết /customers) mở màn Khách hàng riêng có hộp thư quản lý', (tester) async {
    await setScreen(tester, width: 360, height: 800);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
    await tester.pumpWidget(wrapApp(
      auth: auth,
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectStaffArea(ctx), child: const Text('go')))),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester, frames: 12);
    expect(find.byType(ConnectStaffAreaScreen), findsOneWidget);
    expect(find.byType(ConnectInboxView), findsOneWidget);
    expect(find.byKey(const Key('scopeWaiting')), findsOneWidget, reason: 'có nhóm Chờ nhận của hộp thư quản lý');
    expect(find.widgetWithText(AppBar, 'Khách hàng'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.tap(find.descendant(of: find.byType(AppBar), matching: find.byType(IconButton)).first);
    await settle(tester, frames: 15);
    expect(find.byType(ConnectStaffAreaScreen), findsNothing);
  });

  test('ConnectInboxAccess: quyền + cờ máy chủ; lỗi mạng thì ẩn', () async {
    final noPerm = TestAuth(staff: true);
    expect(await ConnectInboxAccess.resolve(noPerm), isFalse);
    final ok = TestAuth(staff: true, grants: {'connect.inbox.view'});
    expect(await ConnectInboxAccess.resolve(ok), isTrue);
    expect(ConnectInboxAccess.cachedVisible(ok), isTrue);
    final asCustomer = TestAuth();
    expect(ConnectInboxAccess.canView(asCustomer), isFalse, reason: 'phiên khách không bao giờ thấy Customer Inbox');
  });

  testWidgets('Customer Inbox: danh sách, lọc trạng thái, thông tin khách + phân công + trạng thái + nhãn + ghi chú nội bộ (chỉ nhân viên)', (tester) async {
    await setScreen(tester, width: 400, height: 1000);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
    await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ConnectInboxView())));
    await settle(tester);
    expect(find.text('Nguyễn Văn An'), findsWidgets);
    expect(find.text('Nhóm dự án ABC'), findsNothing, reason: 'Của tôi: chỉ khách mình phụ trách');

    // Chờ nhận: chỉ còn nhóm chưa ai phụ trách.
    await tester.tap(find.byKey(const Key('scopeWaiting')));
    await settle(tester);
    expect(find.text('Nhóm dự án ABC'), findsOneWidget);
    expect(find.text('Nguyễn Văn An'), findsNothing);
    await tester.ensureVisible(find.byKey(const Key('scopeAll')));
    await tester.tap(find.byKey(const Key('scopeAll')));
    await settle(tester);
    expect(find.text('Nhóm dự án ABC'), findsOneWidget);

    // Mở hội thoại 1-1 -> bảng thông tin.
    await tester.tap(find.text('Nguyễn Văn An').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inboxDetailButton')));
    await tester.pumpAndSettle();
    // Số điện thoại che sẵn như web; bấm "Hiện số" mới thấy đủ.
    expect(find.text('0901 ••• 567'), findsOneWidget);
    await tester.tap(find.byKey(const Key('phoneReveal')));
    await tester.pumpAndSettle();
    expect(find.text('0901234567'), findsOneWidget, reason: 'nhân viên thấy số điện thoại khách');
    expect(find.textContaining('Khách quan trọng'), findsOneWidget, reason: 'ghi chú nội bộ chỉ hiện ở màn nhân viên');

    await tester.tap(find.byKey(const Key('status_resolved')));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').inbox['conv-direct']!.status, ConnectInboxStatus.resolved);

    await tester.ensureVisible(find.byKey(const Key('noteField')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('noteField')), 'Đã gọi lại khách');
    await tester.ensureVisible(find.byKey(const Key('noteAdd')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('noteAdd')));
    await tester.pumpAndSettle();
    expect(backend.tenant('demo').notes['conv-direct']!.last.body, 'Đã gọi lại khách');
    // Phía khách không bao giờ nhận ghi chú.
    final cust = await ConnectServices.instance.customerChat.loadMessages('conv-direct');
    expect(cust.messages.map((m) => m.body).join('|'), isNot(contains('Đã gọi lại khách')));
  });

  testWidgets('không có quyền manage: thông tin khách chỉ xem, không sửa được', (tester) async {
    await setScreen(tester, width: 400, height: 1000);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view'});
    await tester.pumpWidget(wrapApp(auth: auth, home: const Scaffold(body: ConnectInboxView())));
    await settle(tester);
    await tester.tap(find.text('Nguyễn Văn An').first);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('inboxDetailButton')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('noteField')), findsNothing);
    final chip = tester.widget<ChoiceChip>(find.byKey(const Key('status_pending')));
    expect(chip.onSelected, isNull);
  });

  group('Mời khách (nhân viên): ngăn trượt SĐT (tên không bắt buộc) -> Mời -> màn QR', () {
    final opened = <String>[];
    Future<List<String>> pumpHost(WidgetTester tester) async {
      await setScreen(tester, width: 400, height: 1000);
      final shared = <String>[];
      opened.clear();
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(staff: true, grants: {'connect.invite.manage'}),
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: TextButton(
                key: const Key('openInvite'),
                onPressed: () => showConnectInviteSheet(
                  ctx,
                  repository: ConnectServices.instance.invite,
                  share: (text, subject) async => shared.add(text),
                  tenantName: 'savina',
                  onOpenConversation: (id) async => opened.add(id),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('openInvite')));
      await settle(tester);
      return shared;
    }

    testWidgets('SĐT sai hoặc trống cả hai thì báo; Zalo OA tự gửi thì màn QR báo "Đã gửi qua Zalo"; "Mở trò chuyện" mở đúng khách vừa mời', (tester) async {
      backend.zaloAutoAvailable = true;
      await pumpHost(tester);
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester);
      expect(find.text('Nhập số điện thoại hoặc tên khách.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('invitePhone')), '12345');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester);
      expect(find.text('Số điện thoại chưa đúng.'), findsOneWidget);
      expect(find.byKey(const Key('inviteQr')), findsNothing);

      await tester.enterText(find.byKey(const Key('invitePhone')), '0912 345 678');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('inviteQr')), findsOneWidget);
      expect(find.text('Mời 0912 345 678'), findsOneWidget, reason: 'mời chỉ bằng SĐT: tên tạm là số');
      expect(tester.widget<Text>(find.byKey(const Key('inviteZaloStatus'))).data, 'Đã gửi lời mời qua Zalo tới 0912 345 678');
      final created = backend.tenant('demo').inbox.values.last;
      expect(created.assigneeId, 'staff-1', reason: 'người mời là người phụ trách');
      await tester.ensureVisible(find.byKey(const Key('inviteOpenChat')));
      await tester.tap(find.byKey(const Key('inviteOpenChat')));
      await settle(tester, frames: 10);
      expect(opened, [created.conversation.id]);
      expect(find.byKey(const Key('inviteQr')), findsNothing);
    });

    testWidgets('SĐT của khách ĐÃ vào: không cần link, mở luôn trò chuyện; SĐT chưa vào: link mới', (tester) async {
      backend.zaloAutoAvailable = false;
      await pumpHost(tester);
      await tester.enterText(find.byKey(const Key('invitePhone')), '0987000111');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('inviteZaloStatus')), findsNothing, reason: 'OA chưa cấu hình: không báo gì, nhân viên tự gửi link');
      final first = tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data!;
      await tester.tap(find.byKey(const Key('inviteQrClose')));
      await settle(tester);

      await tester.tap(find.byKey(const Key('openInvite')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('invitePhone')), '+84987000111');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(find.textContaining('Link mới, link cũ hết hiệu lực'), findsOneWidget);
      expect(tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data, isNot(first));
      await tester.tap(find.byKey(const Key('inviteQrClose')));
      await settle(tester);

      final t = backend.tenant('demo');
      final item = t.inbox.values.firstWhere((i) => i.customer?.phone == '0987000111');
      t.inbox[item.conversation.id] = ConnectInboxItem(conversation: item.conversation, status: item.status, assigneeId: item.assigneeId, customer: ConnectCustomerInfo(id: item.customer!.id, displayName: item.customer!.displayName, phone: '0987000111'));
      await tester.tap(find.byKey(const Key('openInvite')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('invitePhone')), '0987000111');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('inviteQr')), findsNothing);
      expect(opened, [item.conversation.id]);
    });

    testWidgets('chỉ cần tên (SĐT không bắt buộc) -> QR lớn, "Gửi qua Zalo" soạn sẵn câu mời, "Sao chép link"; không có email', (tester) async {
      var copied = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final shared = await pumpHost(tester);

      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester);
      expect(find.text('Nhập số điện thoại hoặc tên khách.'), findsOneWidget, reason: 'thiếu cả SĐT và tên');
      expect(find.byKey(const Key('inviteQr')), findsNothing);

      await tester.enterText(find.byKey(const Key('inviteName')), 'Chị Lan');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('inviteQr')), findsOneWidget);
      expect(find.text('Mời Chị Lan'), findsOneWidget);
      expect(find.textContaining('Dùng 1 lần'), findsOneWidget);
      final link = tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data!;
      expect(link, startsWith('https://connect.svndts.com/demo/moi/'));

      await tester.tap(find.byKey(const Key('inviteCopy')));
      await settle(tester);
      expect(copied, link);
      expect(find.text('Đã sao chép'), findsOneWidget);
      await tester.tap(find.byKey(const Key('inviteShare')));
      await settle(tester);
      expect(shared.single, allOf(contains(link), contains('SAVINA mời bạn trò chuyện'), contains('apps.apple.com/vn/app/svn-erp/id6833822060'), contains('play.google.com/store/apps/details?id=com.savina.enterprise.platform')));
      expect(find.text('Gửi qua Zalo'), findsOneWidget);
      expect(find.text('Đưa khách quét bằng camera hoặc Zalo'), findsOneWidget);
      expect(find.textContaining('mail'), findsNothing);
      expect(find.textContaining('Email'), findsNothing);
    });

    testWidgets('có số điện thoại thì lưu kèm lời mời', (tester) async {
      await pumpHost(tester);
      await tester.enterText(find.byKey(const Key('inviteName')), 'Anh Bình');
      await tester.enterText(find.byKey(const Key('invitePhone')), '0987654321');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(backend.invites.values.last.phone, '0987654321');
      expect(backend.tenant('demo').inbox.values.last.customer?.phone, '0987654321');
      expect(find.text('Mời Anh Bình'), findsOneWidget);
    });

    testWidgets('QR chung của doanh nghiệp: chỉ hiện khi tenant bật', (tester) async {
      backend.orgInviteEnabled = false;
      await pumpHost(tester);
      expect(find.byKey(const Key('inviteOrg')), findsNothing);
      Navigator.of(tester.element(find.byKey(const Key('inviteName')))).pop();
      await settle(tester);

      backend.orgInviteEnabled = true;
      await pumpHost(tester);
      await tester.ensureVisible(find.byKey(const Key('inviteOrg')));
      await tester.tap(find.byKey(const Key('inviteOrg')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('inviteQr')), findsOneWidget);
      expect(find.text('QR chung'), findsOneWidget);
      expect(tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data, endsWith('/demo/chung/ORG1'));
    });
  });
}
