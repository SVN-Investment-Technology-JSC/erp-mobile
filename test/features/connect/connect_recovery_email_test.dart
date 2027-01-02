import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/account/connect_recovery_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_account_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_recovery_email.dart';
import 'package:power_quality_analysis/features/connect/presentation/settings/customer_settings_tab.dart';

import 'connect_test_support.dart';

/// Email khôi phục của KHÁCH (thay xác thực số điện thoại; docs/connect-chat-nhu-zalo.md mục 6): thêm / xác nhận email bằng mã 6 số, quên mật khẩu
/// bằng Số điện thoại + Email đã xác nhận.
void main() {
  connectTestSetUpAll();
  tearDown(() => ConnectRecoveryApis.debugOverride = null);

  Finder inner(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

  test('account/me: email khôi phục đọc được ở account / profile / gốc; mã lỗi máy chủ → câu ngắn', () {
    final a = ConnectAccountMe.fromJson({'account': {'id': 'a', 'displayName': 'Lan', 'email': 'lan@example.com', 'emailVerified': true}});
    expect((a.account.email, a.account.emailVerified, a.account.hasRecoveryEmail), ('lan@example.com', true, true));
    final b = ConnectAccountMe.fromJson({'account': {'id': 'b', 'displayName': 'B'}, 'profile': {'email': 'b@example.com', 'emailVerified': false}});
    expect((b.account.email, b.account.hasRecoveryEmail), ('b@example.com', false));
    expect(ConnectAccountMe.fromJson({'account': {'id': 'c'}}).account.hasRecoveryEmail, isFalse);
    expect(mapRecoveryError(const ConnectApiException(status: 400, code: 'invalid_code')).text, 'Mã không đúng');
    expect(mapRecoveryError(const ConnectApiException(status: 400, code: 'expired')).error, ConnectRecoveryError.expired);
    expect(mapRecoveryError(const ConnectApiException(status: 400, code: 'too_many')).error, ConnectRecoveryError.tooMany);
    expect(mapRecoveryError(const ConnectApiException(status: 409, code: 'mail_not_configured')).error, ConnectRecoveryError.mailNotConfigured);
    expect(mapRecoveryError(const ConnectApiException(status: 404)).error, ConnectRecoveryError.unsupported);
    expect(ConnectEmailTicket.tryParse({'requestId': 'r1', 'maskedEmail': 'l***@example.com', 'expiresInSeconds': 600, 'resendAfterSeconds': 60})!.maskedEmail, 'l***@example.com');
  });

  testWidgets('Quên mật khẩu (khách): Số + Email → mã → mật khẩu mới → Đặt lại mật khẩu; mã sai báo ngắn; xong trả số để đăng nhập', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 320, height: 760);
    final api = MockConnectRecoveryApi(accounts: {'0912345678': 'lan@example.com'});
    String? result;
    await tester.pumpWidget(wrapApp(
      auth: TestAuth(),
      home: Builder(
        builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () async => result = await openConnectForgotPassword(ctx, phone: '0912 345 678', api: api), child: const Text('go'))),
      ),
    ));
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester);
    expect(find.byKey(const Key('customerForgot')), findsOneWidget);
    expect(tester.widget<TextField>(inner('forgotPhone')).controller!.text, '0912345678', reason: 'số điền sẵn, một định dạng');
    await tester.tap(find.byKey(const Key('forgotSend')));
    await settle(tester);
    expect(find.text('Email không hợp lệ'), findsOneWidget);
    await tester.enterText(inner('forgotEmail'), 'lan@example.com');
    await tester.tap(find.byKey(const Key('forgotSend')));
    await settle(tester);
    expect(api.calls, contains('forgot.start 0912345678 lan@example.com'));
    expect(find.text('l***@example.com'), findsOneWidget);
    expect(find.text('Mã xác thực'), findsOneWidget);
    expect(find.textContaining('Gửi lại mã'), findsOneWidget);

    await tester.enterText(find.descendant(of: find.byKey(const Key('forgotCode')), matching: find.byType(TextField)), '000000');
    await tester.enterText(inner('forgotPassword'), 'matkhaumoi1');
    await tester.enterText(inner('forgotConfirm'), 'matkhaumoi1');
    await tester.ensureVisible(find.byKey(const Key('forgotSubmit')));
    await tester.tap(find.byKey(const Key('forgotSubmit')));
    await settle(tester);
    expect(find.text('Mã không đúng'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.enterText(find.descendant(of: find.byKey(const Key('forgotCode')), matching: find.byType(TextField)), '123456');
    await tester.ensureVisible(find.byKey(const Key('forgotSubmit')));
    await tester.tap(find.byKey(const Key('forgotSubmit')));
    await settle(tester, frames: 10);
    expect(api.newPassword, 'matkhaumoi1');
    expect(find.byKey(const Key('customerForgot')), findsNothing);
    expect(result, '0912345678');
  });

  testWidgets('máy chủ cũ (404): màn quên mật khẩu về lời nhắc cũ (xin link vào lại)', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 760);
    final api = MockConnectRecoveryApi()..unsupported = true;
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: ConnectForgotPasswordScreen(initialPhone: '0912345678', api: api)));
    await settle(tester);
    await tester.enterText(inner('forgotEmail'), 'lan@example.com');
    await tester.tap(find.byKey(const Key('forgotSend')));
    await settle(tester);
    expect(find.byKey(const Key('customerForgotLegacy')), findsOneWidget);
  });

  testWidgets('Cài đặt: tài khoản chưa có email → "Email khôi phục · Thêm email"; thêm → mã → xác nhận → đọc lại hồ sơ', (tester) async {
    await setUpConnectEnv();
    final api = MockConnectRecoveryApi();
    ConnectRecoveryApis.debugOverride = api;
    await setScreen(tester, width: 360, height: 900);
    var reloads = 0;
    final settings = CustomerSettingsContext(
      account: const ConnectAccountMe(account: ConnectAccountProfile(id: 'acc', displayName: 'Nguyễn Hùng', phone: '+84903123456')),
      session: kTestSession,
      threads: const [],
      companies: const [],
      onAccountChanged: () async => reloads++,
      onReadAll: () async => 0,
      onCleared: () {},
      onLogout: () async {},
      onDeleted: () async {},
      onAddBusiness: () {},
      onLeave: (_) async {},
    );
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: CustomerSettingsTab(settings: settings)));
    await settle(tester);
    expect(find.text('Email khôi phục'), findsOneWidget);
    expect(find.byKey(const Key('cxSet_emailAdd')), findsOneWidget);
    await tester.tap(find.byKey(const Key('cxSet_email')));
    await settle(tester);
    expect(find.byKey(const Key('recoveryEmailPage')), findsOneWidget);
    await tester.enterText(inner('recoveryEmail'), 'hung@example.com');
    await tester.tap(find.byKey(const Key('recoveryEmailSend')));
    await settle(tester);
    expect(api.calls, contains('email.start hung@example.com'));
    expect(find.text('h***@example.com'), findsOneWidget);
    await tester.enterText(find.descendant(of: find.byKey(const Key('recoveryEmailCode')), matching: find.byType(TextField)), '123456');
    await settle(tester, frames: 10);
    if (find.byKey(const Key('recoveryEmailPage')).evaluate().isNotEmpty) {
      await tester.tap(find.byKey(const Key('recoveryEmailVerify')));
      await settle(tester, frames: 10);
    }
    expect(api.verified, 'hung@example.com');
    expect(find.byKey(const Key('recoveryEmailPage')), findsNothing);
    expect(reloads, 1);
  });

  testWidgets('đã có email đã xác nhận: dòng hiện email, không "Thêm email"', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 900);
    final settings = CustomerSettingsContext(
      account: const ConnectAccountMe(account: ConnectAccountProfile(id: 'acc', displayName: 'Lan', email: 'lan@example.com', emailVerified: true)),
      session: kTestSession,
      threads: const [],
      companies: const [],
      onAccountChanged: () async {},
      onReadAll: () async => 0,
      onCleared: () {},
      onLogout: () async {},
      onDeleted: () async {},
      onAddBusiness: () {},
      onLeave: (_) async {},
    );
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: CustomerSettingsTab(settings: settings)));
    await settle(tester);
    expect(find.text('lan@example.com'), findsOneWidget);
    expect(find.byKey(const Key('cxSet_emailAdd')), findsNothing);
  });
}
