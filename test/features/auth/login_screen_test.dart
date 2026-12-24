import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/data/login_theme.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/tenant_input_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/providers/chat_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../connect/connect_test_support.dart' show FakeChatProvider, setScreen, settle;
import 'login_theme_fixture.dart';

/// AuthProvider giả: không đọc kho lưu, không gọi mạng; ghi lại lần gọi đăng nhập.
class FakeLoginAuth extends AuthProvider {
  FakeLoginAuth({this.loading = false, this.error});

  final bool loading;
  final String? error;
  final List<(String, String)> calls = [];

  @override
  Future<void> init() async {}

  @override
  bool get isLoading => loading;

  @override
  String? get errorMessage => error;

  @override
  Future<bool> login({required String email, required String password, String? portal, String? tenantSlug}) async {
    calls.add((email, password));
    return false;
  }
}

Widget wrap(AuthProvider auth, Widget home) => MultiProvider(
  key: UniqueKey(),
  providers: [
    ChangeNotifierProvider<AuthProvider>.value(value: auth),
    ChangeNotifierProvider<ChatProvider>.value(value: FakeChatProvider()),
    ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
  ],
  child: MaterialApp(home: home),
);

Map<String, Object?> customTheme() {
  final raw = liveSample();
  (raw['vars']! as Map<String, Object?>)
    ..['--ept-login-accent-from'] = '#7c3aed'
    ..['--ept-login-accent-to'] = '#4c1d95'
    ..['--ept-login-radius'] = '12px'
    ..['--ept-login-error'] = '#b91c1c';
  (raw['texts']! as Map<String, Object?>)
    ..['brandName'] = 'ACME Cloud'
    ..['title'] = 'Chào mừng trở lại'
    ..['eyebrow'] = 'CỔNG NHÂN VIÊN'
    ..['footer'] = 'Cần hỗ trợ? Gọi IT.';
  return raw;
}

Future<void> pumpLogin(
  WidgetTester tester,
  AuthProvider auth, {
  Object? theme,
  double width = 390,
  double height = 800,
  double keyboard = 0,
}) async {
  LoginThemeService.instance.resetForTest(fetcher: () async => theme);
  await setScreen(tester, width: width, height: height, keyboard: keyboard);
  await tester.pumpWidget(wrap(auth, const LoginScreen()));
  await settle(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
    await AppI18n.instance.setLocale(const Locale('vi'));
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => LoginThemeService.instance.resetForTest());

  testWidgets('mặc định: chữ và màu giống trang đăng nhập web', (tester) async {
    await pumpLogin(tester, FakeLoginAuth());
    expect(find.text('ĐĂNG NHẬP DOANH NGHIỆP'), findsOneWidget);
    // Tiêu đề lớn đã bỏ khỏi thẻ đăng nhập (user 20/12).
    expect(find.text('Không gian làm việc số'), findsNothing);
    expect(find.text('SVN ERP', findRichText: true), findsOneWidget);
    // Dòng cuối mặc định "Liên hệ quản trị viên…" đã bỏ (user 24/12); chữ Super admin đặt riêng vẫn hiện (test dưới).
    expect(find.text('Chưa có tài khoản? Liên hệ quản trị viên doanh nghiệp.'), findsNothing);
    expect(find.byKey(const Key('login.footer')), findsNothing);
    expect(find.text('Đăng nhập'), findsOneWidget);
    final surface = tester.widget<DecoratedBox>(find.byKey(const Key('login.submit.surface')));
    final gradient = (surface.decoration as BoxDecoration).gradient! as LinearGradient;
    expect(gradient.colors, [parseLoginColor('#2563eb'), parseLoginColor('#1b47a9')]);
    expect(find.byKey(const Key('login.app_version')), findsOneWidget);
    // Khách lần đầu: lối nhận lời mời (QR / link) ngay dưới thẻ, mọi bản build.
    expect(find.byKey(const Key('loginCustomerLink')), LoginScreen.customerLoginEnabled ? findsOneWidget : findsNothing);
    if (LoginScreen.customerLoginEnabled) {
      expect(find.text('Khách hàng lần đầu? Quét QR, dán link hoặc nhập mã mời'), findsOneWidget);
      expect(find.text('Email hoặc số điện thoại'), findsOneWidget, reason: 'một ô chung cho nhân viên (email) và khách (số điện thoại)');
    }
    // Khung hẹp: không có cột giới thiệu.
    expect(find.byKey(const Key('login.intro')), findsNothing);
  });

  testWidgets('cấu hình từ máy chủ: nút gradient, bo góc, chữ theo cấu hình', (tester) async {
    await pumpLogin(tester, FakeLoginAuth(), theme: customTheme());
    final surface = tester.widget<DecoratedBox>(find.byKey(const Key('login.submit.surface')));
    final gradient = (surface.decoration as BoxDecoration).gradient! as LinearGradient;
    expect(gradient.colors, [parseLoginColor('#7c3aed'), parseLoginColor('#4c1d95')]);
    final card = tester.widget<Container>(find.byKey(const Key('login.card')));
    expect((card.decoration! as BoxDecoration).borderRadius, BorderRadius.circular(12));
    expect(find.text('ACME Cloud', findRichText: true), findsOneWidget);
    expect(find.text('Chào mừng trở lại'), findsNothing);
    expect(find.text('CỔNG NHÂN VIÊN'), findsOneWidget);
    expect(find.text('Cần hỗ trợ? Gọi IT.'), findsOneWidget);
    // Lần mở sau dùng ngay bản đã lưu.
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(LoginThemeService.cacheKey), contains('#7c3aed'));
  });

  testWidgets('kiểm tra ô nhập: trống, không phải email/số điện thoại, rồi gửi đúng email đã cắt khoảng trắng', (tester) async {
    final auth = FakeLoginAuth();
    final customer = LoginScreen.customerLoginEnabled;
    await pumpLogin(tester, auth);
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pump();
    expect(find.text((customer ? 'login.error.identifier_required' : 'login.error.email_required').tr()), findsOneWidget);
    expect(find.text('login.error.password_required'.tr()), findsOneWidget);
    expect(auth.calls, isEmpty);

    final fields = find.descendant(of: find.byKey(const Key('login.email')), matching: find.byType(TextField));
    await tester.enterText(fields, 'abc');
    await tester.enterText(find.descendant(of: find.byKey(const Key('login.password')), matching: find.byType(TextField)), 'pw');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pump();
    expect(find.text((customer ? 'login.error.identifier_invalid' : 'login.error.email_invalid').tr()), findsOneWidget);
    expect(auth.calls, isEmpty);

    await tester.enterText(fields, '  an@demo.com ');
    await tester.tap(find.byKey(const Key('login.submit')));
    await tester.pump();
    expect(auth.calls, [('an@demo.com', 'pw')]);
  });

  testWidgets('ẩn/hiện mật khẩu, quên mật khẩu, ghi nhớ', (tester) async {
    await pumpLogin(tester, FakeLoginAuth());
    TextField password() =>
        tester.widget<TextField>(find.descendant(of: find.byKey(const Key('login.password')), matching: find.byType(TextField)));
    expect(password().obscureText, isTrue);
    await tester.tap(find.byKey(const Key('login.toggle_password')));
    await tester.pump();
    expect(password().obscureText, isFalse);

    // "Quên mật khẩu?" của nhân viên mở màn quên mật khẩu (test riêng: forgot_password_screen_test.dart), không còn ghi chú.
    expect(find.byKey(const Key('login.forgot')), findsOneWidget);
    expect(find.byKey(const Key('login.forgot_note')), findsNothing);

    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await tester.tap(find.byKey(const Key('login.remember')));
    await tester.pump();
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isFalse);
  });

  testWidgets('email đã ghi nhớ được điền sẵn', (tester) async {
    SharedPreferences.setMockInitialValues({'saved_remember_me': true, 'saved_login_email': 'an@demo.com'});
    await pumpLogin(tester, FakeLoginAuth());
    expect(find.text('an@demo.com'), findsOneWidget);
  });

  testWidgets('lỗi đăng nhập hiện bằng màu báo lỗi của cấu hình; đang gửi thì hiện "Đang xác minh"', (tester) async {
    await pumpLogin(tester, FakeLoginAuth(error: 'Sai email hoặc mật khẩu.'), theme: customTheme());
    expect(find.text('Sai email hoặc mật khẩu.'), findsOneWidget);
    final box = tester.widget<Container>(find.byKey(const Key('login.error')));
    expect((box.decoration! as BoxDecoration).border, Border.all(color: parseLoginColor('#b91c1c')!));

    await pumpLogin(tester, FakeLoginAuth(loading: true));
    expect(find.text('login.form.verifying'.tr()), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  testWidgets('đổi ngôn ngữ: chữ mặc định của giao diện đăng nhập dịch theo', (tester) async {
    await pumpLogin(tester, FakeLoginAuth());
    await tester.tap(find.text('EN'));
    await settle(tester);
    expect(find.text('Digital workspace'), findsNothing);
    expect(find.text('login.form.submit'.tr()), findsOneWidget);
    await AppI18n.instance.setLocale(const Locale('vi'));
    await settle(tester);
    expect(find.text('Không gian làm việc số'), findsNothing);
  });

  group('bố cục', () {
    for (final w in [320.0, 360.0, 390.0, 600.0, 768.0]) {
      for (final keyboard in [0.0, 320.0]) {
        testWidgets('không tràn ở ${w.toInt()}px${keyboard > 0 ? ' + bàn phím' : ''}', (tester) async {
          await pumpLogin(
            tester,
            FakeLoginAuth(error: 'Lỗi dài ' * 20),
            width: w,
            height: 700,
            keyboard: keyboard,
          );
          expect(tester.takeException(), isNull);
          final card = tester.getRect(find.byKey(const Key('login.card')));
          expect(card.left, greaterThanOrEqualTo(0));
          expect(card.right, lessThanOrEqualTo(w));
          expect(card.width, lessThanOrEqualTo(480));
          // Bàn phím không che ô: cuộn tới ô mật khẩu được.
          final password = find.byKey(const Key('login.password'));
          await tester.ensureVisible(password);
          await tester.pump();
          expect(tester.getRect(password).bottom, lessThanOrEqualTo(700 - keyboard + 0.5));
        });
      }
    }

    testWidgets('máy tính bảng ngang (>= 1024): cột giới thiệu như web, bật/tắt khối theo cấu hình', (tester) async {
      await pumpLogin(tester, FakeLoginAuth(), width: 1280, height: 800);
      expect(tester.takeException(), isNull);
      expect(find.byKey(const Key('login.intro')), findsOneWidget);
      expect(find.text('Nhân sự'), findsOneWidget);
      expect(find.text('Triển khai nhanh'), findsOneWidget);

      final raw = liveSample();
      raw['show'] = {'modules': false, 'illustration': false, 'strengths': false};
      await pumpLogin(tester, FakeLoginAuth(), theme: raw, width: 1280, height: 800);
      expect(tester.takeException(), isNull);
      expect(find.text('Nhân sự'), findsNothing);
      expect(find.text('Triển khai nhanh'), findsNothing);
    });
  });

  group('màn nhập doanh nghiệp', () {
    testWidgets('cùng khung giao diện, kiểm tra ô trống như cũ', (tester) async {
      LoginThemeService.instance.resetForTest(fetcher: () async => customTheme());
      await setScreen(tester, width: 360, height: 700);
      await tester.pumpWidget(wrap(FakeLoginAuth(), const TenantInputScreen()));
      await settle(tester);
      expect(tester.takeException(), isNull);
      expect(find.text('ACME Cloud', findRichText: true), findsOneWidget);
      expect(find.text('tenant.form.title'.tr()), findsOneWidget);
      final surface = tester.widget<DecoratedBox>(find.byKey(const Key('login.submit.surface')));
      expect(((surface.decoration as BoxDecoration).gradient! as LinearGradient).colors.first, parseLoginColor('#7c3aed'));
      await tester.tap(find.byKey(const Key('tenant.submit')));
      await tester.pump();
      expect(find.text('tenant.form.url_required'.tr()), findsOneWidget);
    });
  });
}
