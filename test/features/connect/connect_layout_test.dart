import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_entry_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/device_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/invite_start_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/login_choice_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/inbox/connect_invite_sheet.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';

import 'connect_test_support.dart';

const _widths = [320.0, 360.0, 412.0, 600.0];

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

      testWidgets('không tràn ở $tag: vỏ khách (danh sách doanh nghiệp, 3 tab, chuyển doanh nghiệp) và hộp Mời khách', (tester) async {
        await setUpConnectEnv();
        await setScreen(tester, width: w, height: 760, keyboard: keyboard);
        final auth = TestAuth();
        await auth.addWalletSession(kTestSession, activate: false);
        await auth.addWalletSession(kTestSessionAbc, activate: false);

        await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
        await settle(tester);
        await check(tester, 'Workspaces $tag');

        await auth.setActiveWorkspace('demo');
        await settle(tester);
        await check(tester, 'Chats $tag');
        for (final tab in ['Thông báo', 'Tài khoản', 'Trò chuyện']) {
          await tester.tap(find.text(tab).last);
          await settle(tester);
          await check(tester, '$tab $tag');
        }
        await tester.tap(find.byKey(const Key('workspaceSwitcher')));
        await settle(tester);
        await check(tester, 'Switcher $tag');

        final backend = ConnectServices.instance.mockBackend!;
        backend.orgInviteEnabled = true;
        await tester.pumpWidget(wrapApp(auth: TestAuth(staff: true), home: Scaffold(body: ConnectInviteSheet(repository: ConnectServices.instance.invite, share: (_, _) async {}))));
        await settle(tester);
        await tester.enterText(find.byKey(const Key('inviteName')), 'Nguyễn Văn Khách Hàng Rất Dài Tên');
        await tester.enterText(find.byKey(const Key('invitePhone')), '0912345678');
        await tester.tap(find.byKey(const Key('inviteCreate')));
        await settle(tester);
        expect(find.byKey(const Key('inviteQr')), findsOneWidget);
        await check(tester, 'InviteSheet $tag');
      });
    }
  }

  testWidgets('chữ to 1.6x vẫn không tràn ở 320px', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 320, height: 760);
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    for (final home in <Widget>[const LoginChoiceScreen(), const CustomerEntryScreen(), const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH'), const CustomerLoginScreen()]) {
      await tester.pumpWidget(wrapApp(auth: TestAuth(), home: home));
      await settle(tester);
      await check(tester, '${home.runtimeType} 1.6x');
    }
  });
}
