import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:power_quality_analysis/features/auth/data/services/password_recovery_api.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/forgot_password_screen.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../connect/connect_test_support.dart' show setScreen, settle;
import 'login_screen_test.dart' show FakeLoginAuth, wrap;
import 'recovery_test_support.dart';

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

Future<void> _pumpForgot(WidgetTester tester, FakeRecoveryServer server, {String email = '', double width = 390, double height = 844}) async {
  LoginThemeService.instance.resetForTest(fetcher: () async => null);
  await setScreen(tester, width: width, height: height);
  await tester.pumpWidget(MaterialApp(home: ForgotPasswordScreen(initialEmail: email, api: fakeRecoveryApi(server))));
  await settle(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
    await AppI18n.instance.setLocale(const Locale('vi'));
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    PasswordRecoveryApi.forgotUnsupported = false;
    PasswordRecoveryApi.debugOverride = null;
  });
  tearDown(() {
    LoginThemeService.instance.resetForTest();
    PasswordRecoveryApi.debugOverride = null;
    PasswordRecoveryApi.forgotUnsupported = false;
  });

  testWidgets('đủ luồng: email → mã (email ẩn bớt) → dán mã → mật khẩu mới đã gửi → về đăng nhập', (tester) async {
    final server = FakeRecoveryServer();
    await _pumpForgot(tester, server, email: 'an@demo.com');
    expect(find.text('auth.forgot.eyebrow'.tr()), findsOneWidget);
    expect(find.text('an@demo.com'), findsOneWidget, reason: 'điền sẵn email đang gõ ở màn đăng nhập');
    // Không có dòng giải thích / "Liên hệ quản trị viên".
    expect(find.textContaining('quản trị viên'), findsNothing);

    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    expect(server.callsTo('POST', '/api/auth/v1/password/forgot').single.body, {'email': 'an@demo.com'});
    expect(find.text('Đã gửi mã tới n***@gmail.com'), findsOneWidget);
    // Ô mã tự focus.
    final code = tester.widget<TextField>(_field('forgot.code'));
    expect(code.focusNode!.hasFocus, isTrue);
    // Chưa đủ 6 số: nút Xác nhận chưa bấm được.
    await tester.tap(find.byKey(const Key('forgot.verify')));
    await settle(tester);
    expect(server.callsTo('POST', '/api/auth/v1/password/forgot/verify'), isEmpty);

    // Dán cả câu: chỉ lấy 6 chữ số.
    await tester.enterText(_field('forgot.code'), 'Mã của bạn: 123 456.');
    await tester.pump();
    expect(code.controller!.text, '123456');
    await tester.tap(find.byKey(const Key('forgot.verify')));
    await settle(tester);
    expect(server.callsTo('POST', '/api/auth/v1/password/forgot/verify').single.body, {'requestId': 'req-1', 'code': '123456'});
    expect(find.text('Đã gửi mật khẩu mới tới email cá nhân'), findsOneWidget);
    expect(find.byKey(const Key('forgot.back_to_login')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tài khoản không lộ: maskedEmail null → câu chung; mã sai hiện nguyên câu máy chủ, xoá ô để nhập lại', (tester) async {
    final server = FakeRecoveryServer()..forgotMasked = null;
    await _pumpForgot(tester, server, email: 'ai@demo.com');
    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    expect(find.text('auth.forgot.sent_generic'.tr()), findsOneWidget);

    await tester.enterText(_field('forgot.code'), '000000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('forgot.verify')));
    await settle(tester);
    expect(find.text('Mã không đúng hoặc đã hết hạn.'), findsOneWidget);
    expect(tester.widget<TextField>(_field('forgot.code')).controller!.text, isEmpty);
    expect(find.byKey(const Key('forgot.done')), findsNothing);
  });

  testWidgets('gửi lại mã sau đếm ngược; đổi email quay lại bước đầu', (tester) async {
    final server = FakeRecoveryServer()..resendAfter = 3;
    await _pumpForgot(tester, server, email: 'an@demo.com');
    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    expect(find.text('Gửi lại sau 3s'), findsOneWidget);
    expect(find.byKey(const Key('forgot.resend')), findsNothing);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Gửi lại sau 2s'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    expect(find.byKey(const Key('forgot.resend')), findsOneWidget);
    await tester.tap(find.byKey(const Key('forgot.resend')));
    await settle(tester);
    expect(server.callsTo('POST', '/api/auth/v1/password/forgot/resend').single.body, {'requestId': 'req-1'});
    expect(find.text('Gửi lại sau 3s'), findsOneWidget);

    await tester.tap(find.byKey(const Key('forgot.change')));
    await settle(tester);
    expect(find.byKey(const Key('forgot.email')), findsOneWidget);
    expect(find.text('an@demo.com'), findsOneWidget);
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('kiểm tra ô email trống / sai trước khi gửi', (tester) async {
    final server = FakeRecoveryServer();
    await _pumpForgot(tester, server);
    await tester.tap(find.byKey(const Key('forgot.send')));
    await tester.pump();
    expect(find.text('login.error.email_required'.tr()), findsOneWidget);
    await tester.enterText(_field('forgot.email'), '0912345678');
    await tester.tap(find.byKey(const Key('forgot.send')));
    await tester.pump();
    expect(find.text('login.error.email_invalid'.tr()), findsOneWidget);
    expect(server.calls, isEmpty);
  });

  testWidgets('chưa cấu hình email: câu gọn, không hộp lỗi', (tester) async {
    final server = FakeRecoveryServer()..makeMailNotConfigured();
    await _pumpForgot(tester, server, email: 'an@demo.com');
    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    expect(find.text('Hệ thống chưa cấu hình email'), findsOneWidget);
    expect(find.byKey(const Key('forgot.not_configured')), findsOneWidget);
    expect(find.byKey(const Key('login.error')), findsNothing);
  });

  testWidgets('máy chủ cũ (404): tắt nút êm, không hộp lỗi', (tester) async {
    final server = FakeRecoveryServer()..makeLegacy();
    await _pumpForgot(tester, server, email: 'an@demo.com');
    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    expect(find.byKey(const Key('login.error')), findsNothing);
    expect(find.byKey(const Key('forgot.unsupported')), findsOneWidget);
    await tester.tap(find.byKey(const Key('forgot.send')));
    await settle(tester);
    expect(server.calls, hasLength(1), reason: 'nút đã tắt');
  });

  group('từ màn đăng nhập', () {
    testWidgets('"Quên mật khẩu?" (nhân viên) mở thẳng luồng mới, không còn dòng "Liên hệ quản trị viên"; xong điền sẵn email', (tester) async {
      final server = FakeRecoveryServer();
      PasswordRecoveryApi.debugOverride = fakeRecoveryApi(server);
      LoginThemeService.instance.resetForTest(fetcher: () async => null);
      await setScreen(tester, width: 390, height: 844);
      await tester.pumpWidget(wrap(FakeLoginAuth(), const LoginScreen()));
      await settle(tester);
      expect(find.textContaining('Liên hệ quản trị viên'), findsNothing);
      await tester.enterText(_field('login.email'), 'an@demo.com');
      await tester.tap(find.byKey(const Key('login.forgot')));
      await settle(tester, frames: 12);
      expect(find.byType(ForgotPasswordScreen), findsOneWidget);
      expect(find.byKey(const Key('login.forgot_note')), findsNothing);

      await tester.enterText(_field('forgot.email'), 'binh@demo.com');
      await tester.tap(find.byKey(const Key('forgot.send')));
      await settle(tester);
      await tester.enterText(_field('forgot.code'), '123456');
      await tester.pump();
      await tester.tap(find.byKey(const Key('forgot.verify')));
      await settle(tester);
      await tester.tap(find.byKey(const Key('forgot.back_to_login')));
      await settle(tester, frames: 12);
      expect(find.byType(ForgotPasswordScreen), findsNothing);
      expect(tester.widget<TextField>(_field('login.email')).controller!.text, 'binh@demo.com');
    });

    testWidgets('khách (số điện thoại): mở màn quên mật khẩu của khách (số + email đã xác nhận), điền sẵn số', (tester) async {
      if (!LoginScreen.customerLoginEnabled) return;
      LoginThemeService.instance.resetForTest(fetcher: () async => null);
      await setScreen(tester, width: 390, height: 844);
      await tester.pumpWidget(wrap(FakeLoginAuth(), const LoginScreen()));
      await settle(tester);
      await tester.enterText(_field('login.email'), '0912 345 678');
      await tester.pump();
      await tester.tap(find.byKey(const Key('login.forgot')));
      await settle(tester);
      expect(find.byType(ForgotPasswordScreen), findsNothing);
      expect(find.byKey(const Key('customerForgot')), findsOneWidget);
      expect(tester.widget<TextField>(find.descendant(of: find.byKey(const Key('forgotPhone')), matching: find.byType(TextField), matchRoot: true)).controller!.text, '0912345678');
    });

    testWidgets('máy chủ cũ đã trả 404: ẩn lối của nhân viên', (tester) async {
      PasswordRecoveryApi.forgotUnsupported = true;
      LoginThemeService.instance.resetForTest(fetcher: () async => null);
      await setScreen(tester, width: 390, height: 844);
      await tester.pumpWidget(wrap(FakeLoginAuth(), const LoginScreen()));
      await settle(tester);
      expect(find.byKey(const Key('login.forgot')), findsNothing);
    });
  });

  group('bố cục', () {
    for (final w in [320.0, 360.0, 390.0]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('không tràn ở ${w.toInt()}px, chữ ${scale}x (bước nhập email và nhập mã)', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final server = FakeRecoveryServer();
          await _pumpForgot(tester, server, email: 'nguyen.van.an.rat.dai@doanh-nghiep-dai.com.vn', width: w, height: 700);
          expect(tester.takeException(), isNull);
          await tester.tap(find.byKey(const Key('forgot.send')));
          await settle(tester);
          expect(tester.takeException(), isNull);
          final card = tester.getRect(find.byKey(const Key('login.card')));
          expect(card.right, lessThanOrEqualTo(w));
          final code = tester.getRect(find.byKey(const Key('forgot.code')));
          expect(code.left, greaterThanOrEqualTo(card.left));
          expect(code.right, lessThanOrEqualTo(card.right));
          await tester.pump(const Duration(minutes: 2));
        });
      }
    }
  });
}
