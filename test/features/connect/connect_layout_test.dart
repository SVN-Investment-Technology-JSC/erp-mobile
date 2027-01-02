import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_entry_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/device_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/invite_start_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/login_choice_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_customers_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_inbox_detail_sheet.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';
import 'personal_test_support.dart';

const _widths = [320.0, 360.0, 390.0, 412.0, 600.0, 768.0];

void main() {
  connectTestSetUpAll();

  Future<void> check(WidgetTester tester, String label) async {
    final e = tester.takeException();
    expect(e, isNull, reason: 'tràn/ngoại lệ ở $label: $e');
  }

  for (final w in _widths) {
    for (final keyboard in [0.0, 300.0]) {
      final tag = '${w.toInt()}px${keyboard > 0 ? ' + bàn phím' : ''}';

      testWidgets('không tràn ở $tag: màn chọn lối, màn vào, link mời, đăng nhập bằng số (2 bước), QR thiết bị', (tester) async {
        await setUpConnectEnv();
        await setScreen(tester, width: w, height: 760, keyboard: keyboard);

        await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const LoginChoiceScreen()));
        await settle(tester);
        await check(tester, 'LoginChoice $tag');

        await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const CustomerEntryScreen()));
        await settle(tester);
        await check(tester, 'Entry $tag');

        await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
        await settle(tester);
        await check(tester, 'InviteStart $tag');

        await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const CustomerLoginScreen()));
        await settle(tester);
        await check(tester, 'Phone $tag');
        await tester.enterText(find.byKey(const Key('phoneField')), '0901234567');
        await tester.tap(find.byKey(const Key('phoneNext')));
        await settle(tester);
        expect(find.byKey(const Key('otpField')), findsOneWidget);
        await check(tester, 'Otp $tag');
        // Ô OTP: 6 ô, mỗi ô cao >= 48 và nằm trọn trong màn.
        for (var i = 0; i < 6; i++) {
          final r = tester.getRect(find.byKey(ValueKey('otpBox$i')));
          expect(r.height, greaterThanOrEqualTo(48));
          expect(r.left, greaterThanOrEqualTo(0));
          expect(r.right, lessThanOrEqualTo(w));
        }
        await tester.enterText(find.byKey(const Key('otpField')), '000000');
        await settle(tester);
        await check(tester, 'OtpError $tag');

        await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const DeviceLoginScreen(deviceName: 'Máy mới')));
        await settle(tester);
        expect(find.byKey(const Key('deviceQr')), findsOneWidget);
        await check(tester, 'DeviceLogin $tag');
      });

      testWidgets('không tràn ở $tag: vỏ khách (Chat gộp doanh nghiệp + người quen, Danh bạ, Nhắn tin mới, Cài đặt + các trang), khung chat khách, Mời khách + màn QR, tab Khách hàng', (tester) async {
        final mock = await setUpConnectEnv();
        final personal = personalTestController(mock);
        await setScreen(tester, width: w, height: 760, keyboard: keyboard);
        final auth = TestAuth();
        await auth.addWalletSession(kTestSession, activate: false);
        await auth.addWalletSession(kTestSessionAbc, activate: false);

        await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: personal.controller, initialTab: CustomerTab.chat)));
        await settle(tester, frames: 10);
        await check(tester, 'Chats $tag');
        await tester.tap(find.byKey(const Key('cxNewMenu')));
        await settle(tester);
        await check(tester, 'NewMenu $tag');
        await tester.tap(find.byKey(const Key('cxNewMenu_new-chat')));
        await settle(tester);
        await tester.enterText(find.byKey(const Key('newChatPhone')), '0912 345 678');
        await tester.tap(find.byKey(const Key('newChatSubmit')));
        await settle(tester, frames: 10);
        expect(find.byKey(const Key('newChatInvite')), findsOneWidget);
        await check(tester, 'NewChatInvite $tag');
        await tester.tapAt(const Offset(4, 4));
        await settle(tester);
        for (final tab in ['home', 'contacts', 'todo', 'more']) {
          await tester.tap(find.byKey(Key('customerTab_$tab')));
          await settle(tester);
          await check(tester, '$tab $tag');
        }
        for (final seg in [1, 2, 0]) {
          await tester.tap(find.byKey(const Key('customerTab_contacts')));
          await settle(tester);
          await tester.tap(find.byKey(Key('cxSegment_$seg')));
          await settle(tester);
          await check(tester, 'contacts-$seg $tag');
        }
        await openCustomerSettings(tester);
        await check(tester, 'settings $tag');
        for (final page in ['cxSet_profile', 'cxSet_security', 'cxSet_privacy', 'cxSet_calls', 'cxSet_notify', 'cxSet_storage', 'cxSet_language', 'cxSet_companies']) {
          await tester.ensureVisible(find.byKey(Key(page)));
          await tester.tap(find.byKey(Key(page)));
          await settle(tester);
          await check(tester, '$page $tag');
          await tester.tap(find.byKey(const Key('cxBack')).last);
          await settle(tester, frames: 12);
        }
        await tester.tap(find.byKey(const Key('cxBack')).last);
        await settle(tester, frames: 12);
        await tester.tap(find.byKey(const Key('customerTab_chat')));
        await settle(tester);
        await tester.tap(find.descendant(of: find.byKey(const Key('customerThreads')), matching: find.text('Nguyễn Văn An')));
        await settle(tester, frames: 10);
        await check(tester, 'CustomerChat $tag');

        final backend = ConnectServices.instance.mockBackend!;
        backend.orgInviteEnabled = true;
        final staff = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage', 'connect.invite.manage'});
        await pumpStaffCustomers(tester, staff);
        await check(tester, 'StaffCustomers $tag');
        // Bộ lọc + "⋯" công cụ mở được, không tràn (không còn "Tất cả": chat với khách là riêng tư).
        expect(find.byKey(const Key('customerScope_all')), findsNothing);
        await tester.tap(find.byKey(const Key('customerScope_done')));
        await settle(tester);
        await tester.tap(find.byKey(const Key('customerToolsButton')));
        await settle(tester);
        await check(tester, 'CustomerTools $tag');
        await tester.tapAt(const Offset(4, 4));
        await settle(tester);
        await tester.tap(find.byKey(const Key('chatInviteCustomerButton')));
        await settle(tester);
        await tester.enterText(find.byKey(const Key('inviteName')), 'Nguyễn Văn Khách Hàng Rất Dài Tên');
        await tester.enterText(find.byKey(const Key('invitePhone')), '0912345678');
        await check(tester, 'InviteSheet $tag');
        await tester.tap(find.byKey(const Key('inviteCreate')));
        await settle(tester, frames: 10);
        expect(find.byKey(const Key('inviteQr')), findsOneWidget);
        await check(tester, 'InviteQr $tag');
      });
    }
  }

  for (final w in _widths) {
    for (final keyboard in [0.0, 300.0]) {
      testWidgets('không tràn ở ${w.toInt()}px${keyboard > 0 ? ' + bàn phím' : ''}: danh bạ khách, tạo khách, chi tiết hộp thư với nút một chạm', (tester) async {
        await setUpConnectEnv();
        await setScreen(tester, width: w, height: 760, keyboard: keyboard);
        final sv = ConnectServices.instance;
        final staff = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage', 'connect.invite.manage'});
        await tester.pumpWidget(wrapApp(auth: staff, home: ConnectCustomersScreen(directory: sv.directory, inbox: sv.inbox, chat: sv.staffChat, onOpenConversation: (_) async {}, tenantName: 'Công ty Demo Rất Dài Tên')));
        await settle(tester);
        await check(tester, 'Customers');
        await tester.tap(find.byKey(const Key('addCustomer')));
        await settle(tester);
        await tester.enterText(find.byKey(const Key('newName')), 'Nguyễn Văn Khách Hàng Rất Dài Tên');
        await check(tester, 'CreateSheet');
        await tester.tap(find.byKey(const Key('newCreate')));
        await settle(tester);
        expect(find.byKey(const Key('newQr')), findsOneWidget);
        await check(tester, 'CreatedQr');

        for (final conv in ['conv-direct', 'conv-group']) {
          final item = (await sv.inbox.listConversations()).firstWhere((i) => i.conversation.id == conv);
          await tester.pumpWidget(wrapApp(auth: staff, home: Scaffold(body: ConnectInboxDetail(item: item, inbox: sv.inbox, canManage: true, directory: sv.directory))));
          await settle(tester);
          await check(tester, 'Detail $conv');
        }
      });
    }
  }

  for (final scale in [1.3, 1.6]) {
    testWidgets('chữ to ${scale}x vẫn không tràn ở 320px: màn khách, vỏ khách, tab Khách hàng, Mời khách', (tester) async {
      await setUpConnectEnv();
      await setScreen(tester, width: 320, height: 760);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      for (final home in <Widget>[const LoginChoiceScreen(), const CustomerEntryScreen(), const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH'), const CustomerLoginScreen()]) {
        await tester.pumpWidget(wrapApp(auth: TestAuth(), home: home));
        await settle(tester);
        await check(tester, '${home.runtimeType} ${scale}x');
      }
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      await auth.addWalletSession(kTestSessionAbc, activate: false);
      final personal = personalTestController(ConnectServices.instance.mockBackend!);
      await tester.pumpWidget(wrapApp(auth: auth, home: CustomerShell(personal: personal.controller, initialTab: CustomerTab.chat)));
      await settle(tester, frames: 10);
      await check(tester, 'Shell ${scale}x');
      for (final tab in ['home', 'contacts', 'todo', 'more']) {
        await tester.tap(find.byKey(Key('customerTab_$tab')));
        await settle(tester);
        await check(tester, '$tab ${scale}x');
      }
      await openCustomerSettings(tester);
      for (final page in ['cxSet_security', 'cxSet_privacy']) {
        await tester.ensureVisible(find.byKey(Key(page)));
        await tester.tap(find.byKey(Key(page)));
        await settle(tester);
        await check(tester, '$page ${scale}x');
        await tester.tap(find.byKey(const Key('cxBack')).last);
        await settle(tester, frames: 12);
      }
      final staff = TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.inbox.manage', 'connect.invite.manage'});
      await pumpStaffCustomers(tester, staff);
      await check(tester, 'StaffCustomers ${scale}x');
      // Bộ lọc + "⋯" công cụ mở được, không tràn.
      await tester.tap(find.byKey(const Key('customerScope_done')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('customerToolsButton')));
      await settle(tester);
      await check(tester, 'CustomerTools ${scale}x');
      await tester.tapAt(const Offset(4, 4));
      await settle(tester);
      await tester.tap(find.byKey(const Key('chatInviteCustomerButton')));
      await settle(tester);
      await tester.enterText(find.byKey(const Key('inviteName')), 'Chị Lan');
      await tester.tap(find.byKey(const Key('inviteCreate')));
      await settle(tester, frames: 10);
      await check(tester, 'InviteQr ${scale}x');
    });
  }
}
