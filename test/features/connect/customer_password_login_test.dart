import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/app_root.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_password_api.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_password.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_entry_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_password_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/invite_start_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_test_support.dart';

/// API mật khẩu giả: ghi lại lời gọi, trả theo cấu hình của từng test.
class FakePasswordApi implements ConnectPasswordApi {
  ConnectPasswordStatus statusValue = const ConnectPasswordStatus(hasPassword: false, suggestedPhone: '+84901234567', canResetWithoutCurrent: true);
  ConnectPasswordException? setError;
  ConnectPasswordLoginResult Function(String? tenantCode) onLogin = (_) => const ConnectPasswordLoginOk(kTestSession);
  final List<({String phone, String password, String? tenantCode})> logins = [];
  final List<({String tenant, String? phone, String newPassword, String? currentPassword})> sets = [];
  int statusCalls = 0;

  @override
  Future<ConnectPasswordStatus> status(CustomerSession session) async {
    statusCalls++;
    return statusValue;
  }

  @override
  Future<ConnectPasswordStatus> setPassword(CustomerSession session, {String? phone, required String newPassword, String? currentPassword}) async {
    sets.add((tenant: session.tenantCode, phone: phone, newPassword: newPassword, currentPassword: currentPassword));
    final e = setError;
    if (e != null) throw e;
    return statusValue = ConnectPasswordStatus(hasPassword: true, loginPhone: phone ?? statusValue.loginPhone, canResetWithoutCurrent: statusValue.canResetWithoutCurrent);
  }

  @override
  Future<ConnectPasswordLoginResult> login({required String phone, required String password, String? tenantCode}) async {
    logins.add((phone: phone, password: password, tenantCode: tenantCode));
    return onLogin(tenantCode);
  }
}

/// Phiên giả ghi lại lần đăng nhập NHÂN VIÊN (để chứng minh số điện thoại không đi đường nhân viên).
class RecordingAuth extends TestAuth {
  final List<String> staffLogins = [];

  @override
  Future<bool> login({required String email, required String password, String? portal, String? tenantSlug}) async {
    staffLogins.add(email);
    return false;
  }
}

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField));

Future<FakePasswordApi> _env(WidgetTester tester, {double height = 800}) async {
  await setUpConnectEnv();
  await setScreen(tester, width: 360, height: height);
  LoginThemeService.instance.resetForTest(fetcher: () async => null);
  addTearDown(LoginThemeService.instance.resetForTest);
  final api = FakePasswordApi();
  ConnectPasswordApis.debugOverride = api;
  addTearDown(() => ConnectPasswordApis.debugOverride = null);
  return api;
}

Widget _root(AuthProvider auth) => wrapApp(auth: auth, home: Consumer<AuthProvider>(builder: (_, a, _) => rootScreenFor(a)));

Future<void> _login(WidgetTester tester, String id, String password) async {
  await tester.enterText(_field('login.email'), id);
  await tester.enterText(_field('login.password'), password);
  await _submit(tester);
}

Future<void> _submit(WidgetTester tester) async {
  await tester.ensureVisible(find.byKey(const Key('login.submit')));
  await tester.pump();
  await tester.tap(find.byKey(const Key('login.submit')));
  await settle(tester, frames: 10);
}

void main() {
  connectTestSetUpAll();

  group('màn đăng nhập chung', () {
    testWidgets('số điện thoại + mật khẩu -> lối khách (không gọi đăng nhập nhân viên) -> vỏ khách; nhớ số đã nhập', (tester) async {
      final api = await _env(tester);
      final auth = RecordingAuth();
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      expect(find.byType(LoginScreen), findsOneWidget);

      await _login(tester, ' 0901 234 567 ', 'matkhau123');
      expect(api.logins.single.phone, '0901 234 567');
      expect(api.logins.single.password, 'matkhau123');
      expect(api.logins.single.tenantCode, isNull);
      expect(auth.staffLogins, isEmpty);
      expect(auth.isCustomerSession, isTrue);
      expect(auth.customerSession!.tenantCode, 'demo');
      expect(find.byType(CustomerShell), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
      expect((await SharedPreferences.getInstance()).getString('saved_login_email'), '0901 234 567');
    });

    testWidgets('màn đăng nhập không nằm dưới gốc (sau khi nhân viên đăng xuất): vẫn về đúng vỏ khách', (tester) async {
      await _env(tester);
      final auth = RecordingAuth();
      await tester.pumpWidget(wrapApp(auth: auth, home: const LoginScreen()));
      await settle(tester);
      await _login(tester, '0901234567', 'matkhau123');
      expect(auth.isCustomerSession, isTrue);
      expect(find.byType(CustomerShell), findsOneWidget);
      expect(find.byType(LoginScreen), findsNothing);
    });

    testWidgets('email -> đăng nhập nhân viên như cũ, không gọi API khách', (tester) async {
      final api = await _env(tester);
      final auth = RecordingAuth();
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      await _login(tester, 'an@demo.com', 'matkhau123');
      expect(auth.staffLogins, ['an@demo.com']);
      expect(api.logins, isEmpty);
      expect(auth.isCustomerSession, isFalse);
    });

    testWidgets('sai số hoặc mật khẩu: lỗi chung + cách lấy lại mật khẩu; quá nhiều lần: không gợi ý lấy lại', (tester) async {
      final api = await _env(tester);
      api.onLogin = (_) => throw const ConnectPasswordException(ConnectPasswordError.invalidCredentials);
      final auth = RecordingAuth();
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      await _login(tester, '0901234567', 'saimatkhau');
      expect(find.text('Số điện thoại hoặc mật khẩu không đúng.'), findsOneWidget);
      expect(find.byKey(const Key('login.customer_forgot')), findsOneWidget);
      expect(find.textContaining('link vào lại'), findsOneWidget);
      expect(auth.isCustomerSession, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);

      api.onLogin = (_) => throw const ConnectPasswordException(ConnectPasswordError.rateLimited);
      await _submit(tester);
      expect(find.text('connect.login.error.rate'.tr()), findsOneWidget);
      expect(find.byKey(const Key('login.customer_forgot')), findsNothing);
    });

    testWidgets('"Quên mật khẩu?" khi ô là số điện thoại: chỉ cách lấy lại của khách', (tester) async {
      await _env(tester);
      await tester.pumpWidget(_root(RecordingAuth()));
      await settle(tester);
      await tester.tap(find.byKey(const Key('login.forgot')));
      await tester.pump();
      expect(find.text('login.form.forgot_note'.tr()), findsOneWidget);
      await tester.enterText(_field('login.email'), '0901234567');
      await tester.pump();
      expect(find.text('connect.login.forgot_password'.tr()), findsOneWidget);
      expect(find.text('login.form.forgot_note'.tr()), findsNothing);
    });

    testWidgets('cùng số ở nhiều doanh nghiệp: chọn doanh nghiệp rồi gửi lại kèm mã; huỷ thì ở lại màn đăng nhập', (tester) async {
      final api = await _env(tester);
      api.onLogin = (tenant) => tenant == null
          ? const ConnectPasswordLoginChoose([ConnectTenantChoice(tenantCode: 'demo', tenantName: 'Công ty Demo'), ConnectTenantChoice(tenantCode: 'abc', tenantName: 'ABC Logistics')])
          : ConnectPasswordLoginOk(tenant == 'abc' ? kTestSessionAbc : kTestSession);
      final auth = RecordingAuth();
      await tester.pumpWidget(_root(auth));
      await settle(tester);

      await _login(tester, '0901234567', 'matkhau123');
      expect(find.byKey(const Key('connectTenantChooser')), findsOneWidget);
      expect(find.text('ABC Logistics'), findsOneWidget);
      // Huỷ (chạm ngoài bảng): không vào, nút đăng nhập dùng lại được.
      await tester.tapAt(const Offset(180, 40));
      await settle(tester);
      expect(find.byKey(const Key('connectTenantChooser')), findsNothing);
      expect(auth.isCustomerSession, isFalse);
      expect(api.logins, hasLength(1));

      await _submit(tester);
      await tester.tap(find.byKey(const Key('chooseTenant_abc')));
      await settle(tester, frames: 10);
      expect(api.logins, hasLength(3));
      expect(api.logins.last.tenantCode, 'abc');
      expect(auth.customerSession!.tenantCode, 'abc');
      expect(find.byType(CustomerShell), findsOneWidget);
    });

    testWidgets('khách lần đầu: dòng "Quét QR hoặc dán link" mở màn nhận lời mời', (tester) async {
      await _env(tester);
      await tester.pumpWidget(_root(RecordingAuth()));
      await settle(tester);
      await tester.ensureVisible(find.byKey(const Key('loginCustomerLink')));
      await tester.tap(find.byKey(const Key('loginCustomerLink')));
      await settle(tester);
      expect(find.byType(CustomerEntryScreen), findsOneWidget);
      expect(find.byKey(const Key('entryPhone')), findsNothing, reason: 'không có ô đăng nhập thứ hai bằng OTP');
    });
  });

  group('màn "Mật khẩu đăng nhập"', () {
    Future<List<bool?>> pumpScreen(WidgetTester tester, FakePasswordApi api, {CustomerSession session = kTestSession}) async {
      final results = <bool?>[];
      await tester.pumpWidget(wrapApp(
        auth: TestAuth(),
        home: Builder(
          builder: (ctx) => Scaffold(
            body: TextButton(
              key: const Key('go'),
              onPressed: () async => results.add(await Navigator.of(ctx).push<bool>(MaterialPageRoute(builder: (_) => CustomerPasswordScreen(session: session, api: api)))),
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('go')));
      await settle(tester);
      return results;
    }

    Future<void> save(WidgetTester tester) async {
      await tester.ensureVisible(find.byKey(const Key('passwordSave')));
      await tester.tap(find.byKey(const Key('passwordSave')));
      await settle(tester);
    }

    testWidgets('đặt lần đầu: số điền sẵn, không hỏi mật khẩu cũ; kiểm tra số, độ dài, nhập lại; lưu xong báo và quay lại', (tester) async {
      final api = await _env(tester);
      final results = await pumpScreen(tester, api);
      expect(tester.widget<TextField>(_field('passwordPhone')).controller!.text, '0901 234 567');
      expect(find.byKey(const Key('passwordCurrent')), findsNothing);
      expect(find.textContaining('Công ty Demo'), findsOneWidget, reason: 'mật khẩu của đúng doanh nghiệp');

      await tester.enterText(_field('passwordNew'), 'ngan');
      await tester.enterText(_field('passwordConfirm'), 'ngan');
      await save(tester);
      expect(find.text('connect.account.password.error_short'.tr()), findsOneWidget);

      await tester.enterText(_field('passwordNew'), 'matkhau123');
      await tester.enterText(_field('passwordConfirm'), 'matkhau124');
      await save(tester);
      expect(find.text('connect.account.password.error_confirm'.tr()), findsOneWidget);

      await tester.enterText(_field('passwordPhone'), '12');
      await tester.enterText(_field('passwordConfirm'), 'matkhau123');
      await save(tester);
      expect(find.text('connect.account.password.error_phone'.tr()), findsOneWidget);
      expect(api.sets, isEmpty);

      await tester.enterText(_field('passwordPhone'), '0912 345 678');
      await save(tester);
      expect(api.sets.single.phone, '+84912345678');
      expect(api.sets.single.newPassword, 'matkhau123');
      expect(api.sets.single.currentPassword, isNull);
      expect(find.text('connect.account.password.saved'.tr()), findsOneWidget);
      expect(results, [true]);
      await settle(tester);
      expect(find.byType(CustomerPasswordScreen), findsNothing);
    });

    testWidgets('đổi mật khẩu: cần mật khẩu cũ; sai mật khẩu cũ / số đã dùng thì báo; giữ số thì không gửi số', (tester) async {
      final api = await _env(tester);
      api.statusValue = const ConnectPasswordStatus(hasPassword: true, loginPhone: '+84901234567');
      await pumpScreen(tester, api);
      expect(find.byKey(const Key('passwordCurrent')), findsOneWidget);
      expect(find.byKey(const Key('passwordResetHint')), findsNothing);

      await tester.enterText(_field('passwordNew'), 'matkhau456');
      await tester.enterText(_field('passwordConfirm'), 'matkhau456');
      await save(tester);
      expect(find.text('connect.account.password.error_current_required'.tr()), findsOneWidget);
      expect(api.sets, isEmpty);

      api.setError = const ConnectPasswordException(ConnectPasswordError.wrongCurrent);
      await tester.enterText(_field('passwordCurrent'), 'matkhau-cu');
      await save(tester);
      expect(find.text('Mật khẩu hiện tại không đúng.'), findsOneWidget);
      expect(api.sets.last.phone, isNull, reason: 'số không đổi thì không gửi');
      expect(api.sets.last.currentPassword, 'matkhau-cu');

      api.setError = const ConnectPasswordException(ConnectPasswordError.phoneTaken);
      await tester.enterText(_field('passwordPhone'), '0912345678');
      await save(tester);
      expect(find.text('connect.account.password.error_phone_taken'.tr()), findsOneWidget);
      expect(api.sets.last.phone, '+84912345678');
    });

    testWidgets('vào lại bằng "link vào lại" (phiên mới): đặt mật khẩu mới không cần mật khẩu cũ', (tester) async {
      final api = await _env(tester);
      api.statusValue = const ConnectPasswordStatus(hasPassword: true, loginPhone: '+84901234567', canResetWithoutCurrent: true);
      await pumpScreen(tester, api);
      expect(find.byKey(const Key('passwordCurrent')), findsNothing);
      expect(find.byKey(const Key('passwordResetHint')), findsOneWidget);
      await tester.enterText(_field('passwordNew'), 'matkhau-moi');
      await tester.enterText(_field('passwordConfirm'), 'matkhau-moi');
      await save(tester);
      expect(api.sets.single.currentPassword, isNull);
    });
  });

  group('gợi ý đặt mật khẩu sau khi vào bằng link', () {
    Future<FakePasswordApi> promptEnv(WidgetTester tester) async {
      final api = await _env(tester);
      ConnectPasswordPrompt.enabled = true;
      addTearDown(() => ConnectPasswordPrompt.enabled = false);
      return api;
    }

    Future<RecordingAuth> start(WidgetTester tester, {String invite = 'KH-ANH', String? name}) async {
      final auth = RecordingAuth();
      await tester.pumpWidget(wrapApp(auth: auth, home: InviteStartScreen(tenantCode: 'demo', inviteCode: invite)));
      await settle(tester);
      if (name != null) {
        await tester.enterText(find.byKey(const Key('inviteNameField')), name);
        await tester.pump();
      }
      await tester.tap(find.byKey(const Key('inviteStart')));
      await settle(tester, frames: 10);
      return auth;
    }

    testWidgets('chưa có mật khẩu: hiện một lần; "Để sau" vào chat và nhớ theo doanh nghiệp + tài khoản', (tester) async {
      final api = await promptEnv(tester);
      final auth = await start(tester);
      expect(find.byKey(const Key('passwordPrompt')), findsOneWidget);
      expect(find.text('Đặt mật khẩu để lần sau đăng nhập bằng số điện thoại'), findsOneWidget);
      expect(find.text('Đặt ngay'), findsOneWidget);
      await tester.tap(find.byKey(const Key('passwordPromptLater')));
      await settle(tester, frames: 12);
      expect(find.byKey(const Key('passwordPrompt')), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget, reason: 'vẫn vào thẳng cuộc trò chuyện');
      final session = auth.customerSession!;
      expect((await SharedPreferences.getInstance()).getBool(ConnectPasswordPrompt.laterKey(session)), isTrue);

      // Lần vào sau (link chung, cùng tài khoản ở doanh nghiệp này): không hỏi lại.
      final calls = api.statusCalls;
      final again = await start(tester, invite: 'ORG1', name: 'Khách');
      expect(again.isCustomerSession, isTrue);
      expect(again.customerSession!.accountId, session.accountId);
      expect(find.byKey(const Key('passwordPrompt')), findsNothing);
      expect(api.statusCalls, calls + 1);
    });

    testWidgets('"Đặt ngay": mở màn mật khẩu, lưu xong vào chat', (tester) async {
      final api = await promptEnv(tester);
      await start(tester);
      await tester.tap(find.byKey(const Key('passwordPromptNow')));
      await settle(tester);
      expect(find.byType(CustomerPasswordScreen), findsOneWidget);
      await tester.enterText(_field('passwordNew'), 'matkhau123');
      await tester.enterText(_field('passwordConfirm'), 'matkhau123');
      await tester.tap(find.byKey(const Key('passwordSave')));
      await settle(tester, frames: 12);
      expect(api.sets.single.phone, '+84901234567', reason: 'số gợi ý của tài khoản điền sẵn');
      expect(find.byType(CustomerPasswordScreen), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });

    testWidgets('đã có mật khẩu: phiên mới bằng link thì mời đặt mật khẩu mới; không thì không hỏi', (tester) async {
      final api = await promptEnv(tester);
      api.statusValue = const ConnectPasswordStatus(hasPassword: true, loginPhone: '+84901234567', canResetWithoutCurrent: true);
      await start(tester);
      expect(find.text('connect.account.password.reset_title'.tr()), findsOneWidget);
      await tester.tap(find.byKey(const Key('passwordPromptLater')));
      await settle(tester, frames: 12);

      api.statusValue = const ConnectPasswordStatus(hasPassword: true, loginPhone: '+84901234567');
      await start(tester, invite: 'ORG1', name: 'Khách');
      expect(find.byKey(const Key('passwordPrompt')), findsNothing);
    });

    testWidgets('máy chủ chưa có API / lỗi mạng: không hỏi, vào chat như cũ', (tester) async {
      await promptEnv(tester);
      ConnectPasswordApis.debugOverride = _FailingApi();
      final auth = await start(tester);
      expect(auth.isCustomerSession, isTrue);
      expect(find.byKey(const Key('passwordPrompt')), findsNothing);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });
  });

  testWidgets('tab Tôi: "Mật khẩu đăng nhập"; ví nhiều doanh nghiệp thì hỏi doanh nghiệp nào', (tester) async {
    await _env(tester, height: 900);
    final auth = TestAuth();
    await auth.addWalletSession(kTestSession);
    await auth.addWalletSession(kTestSessionAbc, activate: false);
    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester);
    await tester.tap(find.text('Tôi').last);
    await settle(tester);
    await tester.ensureVisible(find.byKey(const Key('customerPasswordItem')));
    expect(find.text('Mật khẩu đăng nhập'), findsOneWidget);
    await tester.tap(find.byKey(const Key('customerPasswordItem')));
    await settle(tester);
    expect(find.byKey(const Key('connectTenantChooser')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chooseTenant_abc')));
    await settle(tester);
    expect(find.byType(CustomerPasswordScreen), findsOneWidget);
    expect(find.textContaining('ABC Logistics'), findsOneWidget);
  });

  testWidgets('không tràn: màn mật khẩu và bảng gợi ý ở 320px, chữ to, bàn phím mở', (tester) async {
    final api = await _env(tester);
    await setScreen(tester, width: 320, height: 640, keyboard: 300);
    tester.platformDispatcher.textScaleFactorTestValue = 1.3;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    api.statusValue = const ConnectPasswordStatus(hasPassword: true, loginPhone: '+84901234567');
    await tester.pumpWidget(wrapApp(auth: TestAuth(), home: CustomerPasswordScreen(session: kTestSession, api: api)));
    await settle(tester);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(wrapApp(
      auth: TestAuth(),
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('go'), onPressed: () => ConnectPasswordPrompt.maybeShow(ctx, [kTestSession], api: FakePasswordApi()), child: const Text('go')))),
    ));
    ConnectPasswordPrompt.enabled = true;
    addTearDown(() => ConnectPasswordPrompt.enabled = false);
    await tester.tap(find.byKey(const Key('go')));
    await settle(tester);
    expect(find.byKey(const Key('passwordPrompt')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

class _FailingApi extends FakePasswordApi {
  @override
  Future<ConnectPasswordStatus> status(CustomerSession session) async => throw const ConnectPasswordException(ConnectPasswordError.unavailable);
}
