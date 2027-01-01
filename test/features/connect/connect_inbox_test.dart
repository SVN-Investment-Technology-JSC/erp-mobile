import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/chat/data/services/chat_list_tab_memory.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/communication_hub_screen.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_entry.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_view.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_customers_screen.dart';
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
      expect(backend.calls.where((c) => c.startsWith('inbox.') && c != 'inbox.chatEnabled' && c != 'inbox.chatList' && c != 'inbox.list'), isEmpty);
      await tester.tap(find.byKey(const Key('chatListTab_customers')));
      await settle(tester);
      expect(find.text('KHACH-HANG'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('(5) nhân viên không được chat với khách, công ty chưa bật Connect: chỉ Nội bộ | Công việc, không hỏi máy chủ về khách', (tester) async {
    await setScreen(tester, width: 320, height: 800);
    backend.featureEnabled = false;
    await tester.pumpWidget(_hub(TestAuth(staff: true, grants: const {})));
    await settle(tester);
    expect(find.text('Nội bộ'), findsOneWidget);
    expect(find.text('Công việc'), findsOneWidget);
    expect(find.text('Khách hàng'), findsNothing);
    expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty);
  });

  testWidgets('liên kết /customers?view=customers: mở khung Chat ở tab Khách hàng rồi danh bạ khách đè lên (không còn màn Khách hàng riêng)', (tester) async {
    await setScreen(tester, width: 360, height: 800);
    final auth = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage'});
    await tester.pumpWidget(wrapApp(
      auth: auth,
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => openConnectCustomersList(ctx, view: ConnectStaffView.customers), child: const Text('go')))),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester, frames: 12);
    expect(ChatListTabMemory.selected.value, ChatListTab.customers);
    expect(find.byType(CommunicationHubScreen, skipOffstage: false), findsOneWidget);
    expect(find.byType(ConnectCustomersScreen), findsOneWidget);
    expect(tester.takeException(), isNull);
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
    addWaitingDirect(backend);
    await pumpStaffCustomers(tester, auth);
    expect(find.text('Nguyễn Văn An'), findsWidgets);
    expect(find.text('Nhóm dự án ABC'), findsNothing, reason: 'Của tôi: chỉ khách mình phụ trách');

    // Chờ nhận: chỉ khách 1-1 chưa ai nhận (nhóm không bao giờ chờ nhận).
    await tester.tap(find.byKey(const Key('customerScope_waiting')));
    await settle(tester);
    expect(find.text('Trần Minh'), findsOneWidget);
    expect(find.text('Nhóm dự án ABC'), findsNothing);
    expect(find.text('Nguyễn Văn An'), findsNothing);
    // Chat với khách là riêng tư: không còn "Tất cả".
    expect(find.byKey(const Key('customerScope_all')), findsNothing);
    await tester.tap(find.byKey(const Key('customerScope_mine')));
    await settle(tester);

    // Mở hội thoại 1-1 -> bảng thông tin.
    await tester.tap(find.text('Nguyễn Văn An').first);
    await tester.pumpAndSettle();
    await tapChatTool(tester, 'chatTools-info');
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
    await pumpStaffCustomers(tester, auth);
    expect(find.byKey(const Key('customerScope_waiting')), findsNothing, reason: 'Chờ nhận / Tất cả chỉ khi có quyền quản lý');
    expect(find.byKey(const Key('customerScope_done')), findsOneWidget);
    await tester.tap(find.text('Nguyễn Văn An').first);
    await tester.pumpAndSettle();
    await tapChatTool(tester, 'chatTools-info');
    expect(find.byKey(const Key('noteField')), findsNothing);
    final chip = tester.widget<ChoiceChip>(find.byKey(const Key('status_pending')));
    expect(chip.onSelected, isNull);
  });

  group('Mời khách (nhân viên): ngăn trượt SĐT (tên không bắt buộc) -> Mời -> màn QR', () {
    final opened = <String>[];
    Future<List<Uint8List>> pumpHost(WidgetTester tester) async {
      await setScreen(tester, width: 400, height: 1000);
      final saved = <Uint8List>[];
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
                  saveQr: (png, name) async {
                    saved.add(png);
                    return true;
                  },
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
      return saved;
    }

    testWidgets('SĐT sai hoặc trống cả hai thì báo; máy chủ tự gửi thì màn QR báo "Đã gửi lời mời tới …"; "Mở trò chuyện" mở đúng khách vừa mời', (tester) async {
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
      expect(find.text('Mời 0912345678'), findsOneWidget, reason: 'mời chỉ bằng SĐT: tên tạm là số');
      expect(tester.widget<Text>(find.byKey(const Key('inviteZaloStatus'))).data, 'Đã gửi lời mời tới 0912345678');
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
      expect(find.text('Link mới'), findsOneWidget, reason: 'không hết hạn: không có dòng hạn');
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

    testWidgets('chỉ cần tên (SĐT không bắt buộc) -> QR lớn, "Sao chép link", "Tải mã QR" lưu ảnh PNG; không nhắc Zalo, không email', (tester) async {
      var copied = '';
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, null));
      final saved = await pumpHost(tester);

      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester);
      expect(find.text('Nhập số điện thoại hoặc tên khách.'), findsOneWidget, reason: 'thiếu cả SĐT và tên');
      expect(find.byKey(const Key('inviteQr')), findsNothing);

      await tester.enterText(find.byKey(const Key('inviteName')), 'Chị Lan');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('inviteQr')), findsOneWidget);
      expect(find.text('Mời Chị Lan'), findsOneWidget);
      expect(find.textContaining('Hết hạn'), findsNothing, reason: 'mặc định không hết hạn: bỏ dòng hạn dùng');
      expect(find.byKey(const Key('inviteQrSub')), findsNothing);
      final link = tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data!;
      expect(link, startsWith('https://connect.svndts.com/demo/moi/'));

      await tester.tap(find.byKey(const Key('inviteCopy')));
      await settle(tester);
      expect(copied, link);
      expect(find.text('Đã sao chép'), findsOneWidget);
      // "Tải mã QR": vẽ PNG (cần vòng lặp thật) rồi lưu vào máy, báo một dòng.
      await tester.runAsync(() async {
        await tester.tap(find.byKey(const Key('inviteQrDownload')));
        for (var i = 0; i < 50 && saved.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
        }
      });
      await settle(tester);
      expect(saved, hasLength(1));
      expect(saved.single.sublist(1, 4), [0x50, 0x4E, 0x47], reason: 'ảnh PNG');
      expect(find.text('Đã lưu mã QR vào máy'), findsOneWidget);
      expect(find.textContaining('Zalo'), findsNothing);
      expect(find.byKey(const Key('inviteQrCaption')), findsNothing);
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
      expect(find.text('QR công ty'), findsOneWidget);
      expect(tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data, endsWith('/demo/chung/ORG1'));
      expect(find.textContaining('QRC-7K2Q', findRichText: true), findsOneWidget, reason: 'mã mời gõ tay của QR công ty');
      expect(find.byKey(const Key('inviteQrDownload')), findsOneWidget);
      expect(find.byKey(const Key('inviteRotate')), findsNothing, reason: 'không phải quản trị: không Đổi mã');
      expect(find.textContaining('Zalo'), findsNothing);
      expect(backend.calls.where((c) => c == 'invite.create'), isEmpty, reason: 'không tạo lời mời mới');
    });

    testWidgets('QR công ty: quản trị "Đổi mã" có xác nhận → link + mã mới; mở lại vẫn mã mới', (tester) async {
      backend.orgInviteCanRotate = true;
      await pumpHost(tester);
      await tester.ensureVisible(find.byKey(const Key('inviteOrg')));
      await tester.tap(find.byKey(const Key('inviteOrg')));
      await settle(tester, frames: 10);
      final before = tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data!;
      await tester.ensureVisible(find.byKey(const Key('inviteRotate')));
      await tester.tap(find.byKey(const Key('inviteRotate')));
      await settle(tester);
      expect(find.text('Đổi mã QR công ty?'), findsOneWidget);
      await tester.tap(find.text('connect.common.cancel'.tr()));
      await settle(tester);
      expect(tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data, before, reason: 'Huỷ: giữ mã cũ');
      await tester.tap(find.byKey(const Key('inviteRotate')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('inviteRotateConfirm')));
      await settle(tester);
      final after = tester.widget<SelectableText>(find.byKey(const Key('inviteLink'))).data!;
      expect(after, isNot(before));
      expect(after, endsWith('/demo/chung/${backend.orgInviteCode}'));
      expect(find.text('Đã đổi mã'), findsOneWidget);
    });
  });
}

/// Hội thoại riêng với khách CHƯA ai nhận (nhóm không bao giờ "Chờ nhận" — như máy chủ/web).
void addWaitingDirect(MockConnectBackend backend) {
  final t = backend.tenant('demo');
  const c = ConnectConversation(id: 'conv-wait', kind: ConnectConversationKind.direct, title: 'Trần Minh', participants: [MockConnectBackend.customerB]);
  t.conversations[c.id] = c;
  t.messages[c.id] = [];
  t.inbox[c.id] = const ConnectInboxItem(conversation: c, status: ConnectInboxStatus.pending);
}
