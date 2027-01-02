import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/app_root.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:power_quality_analysis/features/chat/presentation/screens/chat_thread_screen.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_account_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart' show ConnectApiException;
import 'package:power_quality_analysis/features/connect/data/connect_account_service.dart';
import 'package:power_quality_analysis/features/connect/data/connect_biometric.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_account.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_account_password_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_account_unlock_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_claim.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/customer_entry_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/invite_start_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/connect_customer_theme.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_test_support.dart';

/// Phiên giả ghi lại lần đăng nhập NHÂN VIÊN (để chứng minh số điện thoại không đi đường nhân viên).
class RecordingAuth extends TestAuth {
  final List<String> staffLogins = [];

  @override
  Future<bool> login({required String email, required String password, String? portal, String? tenantSlug}) async {
    staffLogins.add(email);
    return false;
  }
}

class RestoringAuth extends AuthProvider {
  Future<void> restore() => init();
}

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

Widget _root(AuthProvider auth) => wrapApp(auth: auth, home: Consumer<AuthProvider>(builder: (_, a, _) => rootScreenFor(a)));

Future<void> _tap(WidgetTester tester, String key, {int frames = 8}) async {
  final f = find.byKey(Key(key));
  await tester.ensureVisible(f);
  await tester.pump();
  await tester.tap(f);
  await settle(tester, frames: frames);
}

void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;
  late MockConnectAccountApi api;

  Future<void> env(WidgetTester tester, {double height = 900}) async {
    backend = await setUpConnectEnv();
    api = MockConnectAccountApi(backend);
    ConnectAccountApis.debugOverride = api;
    addTearDown(() => ConnectAccountApis.debugOverride = null);
    await setScreen(tester, width: 390, height: height);
    LoginThemeService.instance.resetForTest(fetcher: () async => null);
    addTearDown(LoginThemeService.instance.resetForTest);
  }

  group('màn đăng nhập chung (ô số điện thoại)', () {
    testWidgets('số + mật khẩu → account/login → thẻ mọi doanh nghiệp → vỏ khách; gợi ý Face ID / vân tay một lần', (tester) async {
      await env(tester);
      final bio = FakeBiometric(available: true);
      ConnectAccountBiometric.authenticator = bio;
      api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Minh Phát').companies.addAll(['demo', 'abc']);
      final auth = RecordingAuth();
      AuthProvider.instance = auth;
      await tester.pumpWidget(_root(auth));
      await settle(tester);

      await tester.enterText(_field('login.email'), ' 0901 234 567 ');
      await tester.enterText(_field('login.password'), 'matkhau123');
      await _tap(tester, 'login.submit', frames: 14);
      expect(auth.staffLogins, isEmpty, reason: 'số điện thoại không đi đường nhân viên');
      expect(api.calls.first, 'login');
      expect(auth.customerAccount!.displayName, 'Minh Phát');
      expect(auth.customerWallet.map((s) => s.tenantCode).toSet(), {'demo', 'abc'});
      expect(auth.customerWallet.every((s) => s.viaAccount), isTrue);
      expect(find.byType(CustomerShell), findsOneWidget);
      expect((await SharedPreferences.getInstance()).getString('saved_login_email'), '0901 234 567');

      // Gợi ý sinh trắc học ở vỏ khách (mẫu "Hỗ trợ Face ID / vân tay lần sau").
      expect(find.byKey(const Key('biometricOffer')), findsOneWidget);
      expect(find.text('Hỗ trợ Face ID / vân tay lần sau'), findsOneWidget);
      await _tap(tester, 'biometricOfferYes');
      expect(bio.prompts, 1);
      expect(auth.customerAccount!.biometric, isTrue);
      expect(find.text('connect.account.bio.enabled'.tr()), findsOneWidget);
    });

    testWidgets('sai số hoặc mật khẩu: lỗi chung + cách lấy lại; không có phiên', (tester) async {
      await env(tester);
      api.createAccount(phone: '0901234567', password: 'matkhau123');
      final auth = RecordingAuth();
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      await tester.enterText(_field('login.email'), '0901234567');
      await tester.enterText(_field('login.password'), 'saimatkhau');
      await _tap(tester, 'login.submit');
      expect(find.text('Số điện thoại hoặc mật khẩu không đúng.'), findsOneWidget);
      expect(find.byKey(const Key('login.customer_forgot')), findsOneWidget);
      expect(auth.isCustomerSession, isFalse);
      expect(find.byType(LoginScreen), findsOneWidget);
    });

    testWidgets('email vẫn là nhân viên, không gọi API tài khoản khách', (tester) async {
      await env(tester);
      final auth = RecordingAuth();
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      await tester.enterText(_field('login.email'), 'an@demo.com');
      await tester.enterText(_field('login.password'), 'matkhau123');
      await _tap(tester, 'login.submit');
      expect(auth.staffLogins, ['an@demo.com']);
      expect(api.calls, isEmpty);
    });
  });

  group('lời mời (mẫu màn 1–2)', () {
    testWidgets('màn 1 → xác nhận số → "Chào mừng Anh Khách" → đặt mật khẩu và vào kênh (account/register), dấu tích Lucide, thoả thuận', (tester) async {
      await env(tester);
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
      await settle(tester);

      // Màn 1.
      expect(find.text('Công ty Demo mời bạn tham gia kênh làm việc'), findsOneWidget);
      expect(find.text('Người mời: Nguyễn Văn An · Phòng Kinh doanh'), findsOneWidget);
      expect(find.text('hết hạn sau 7 ngày, dùng 1 lần'), findsOneWidget);
      expect(find.text('Nhập mã mời: ABC-7K2Q'), findsOneWidget);
      expect(find.text('Mã mời gắn sẵn với khách hàng trong ERP (KH0123 – Cty Minh Phát)'), findsOneWidget);
      final bar = tester.widget<AppBar>(find.byType(AppBar));
      expect(bar.backgroundColor, ConnectCustomerTheme.surface, reason: 'thanh trắng kiểu ERP (màn mời: màu ERP mặc định)');
      expect(bar.backgroundColor!.toARGB32(), 0xFFFFFFFF);

      // Xác nhận số.
      await _tap(tester, 'inviteContinue');
      expect(find.text('Chào mừng Anh Khách'), findsOneWidget);
      expect(find.text('Xác nhận số điện thoại để vào kênh của Công ty Demo:'), findsOneWidget);
      expect(find.text('Tên & công ty tự điền từ lời mời'), findsNothing, reason: 'bỏ câu giải thích');
      expect(find.textContaining('✔'), findsNothing, reason: 'không dùng ký tự biểu tượng, dùng icon Lucide');
      expect(find.text('Vào nhanh không cần tài khoản'), findsNothing);
      await tester.enterText(_field('invitePhone'), '0901 234');
      await _tap(tester, 'invitePhoneSubmit');
      expect(find.text('Số điện thoại chưa đúng.'), findsOneWidget);
      await tester.enterText(_field('invitePhone'), '0901234567');
      await _tap(tester, 'invitePhoneSubmit');
      expect(api.calls, contains('invitePhone'));

      // Đặt mật khẩu.
      expect(find.byKey(const Key('regName')), findsNothing, reason: 'tên đã điền sẵn từ lời mời');
      expect(find.text('Số điện thoại: 0901***567'), findsOneWidget);
      await tester.enterText(_field('regPassword'), 'matkhau123');
      await tester.enterText(_field('regConfirm'), 'matkhau124');
      await _tap(tester, 'regSubmit');
      expect(find.text('Hai lần nhập mật khẩu chưa khớp.'), findsOneWidget);
      await tester.enterText(_field('regConfirm'), 'matkhau123');
      await _tap(tester, 'regSubmit');
      expect(find.text('Bạn cần đồng ý Thoả thuận ứng dụng.'), findsOneWidget);

      // Bấm chữ "Thoả thuận ứng dụng" mở nội dung.
      await _tap(tester, 'accountTermsOpen');
      expect(find.byKey(const Key('accountTermsSheet')), findsOneWidget);
      await tester.tapAt(const Offset(195, 30));
      await settle(tester);
      await _tap(tester, 'accountTerms');
      await tester.enterText(_field('regEmail'), 'khach@example.com');
      await _tap(tester, 'regSubmit', frames: 10);
      expect(find.byKey(const Key('inviteEmailStep')), findsOneWidget);
      await completeRecoveryEmail(tester, frames: 16);

      expect(api.calls, contains('register'));
      expect(auth.customerAccount, isNotNull);
      expect(auth.customerWallet.single.tenantCode, 'demo');
      expect(auth.customerWallet.single.viaAccount, isTrue);
      expect(find.byType(CustomerShell, skipOffstage: false), findsOneWidget);
      expect(find.byType(ChatThreadScreen), findsOneWidget, reason: 'vào thẳng cuộc trò chuyện của lời mời');
    });

    testWidgets('số đã có tài khoản → bước mật khẩu → account/invite/login áp lời mời (một lời gọi)', (tester) async {
      await env(tester);
      api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Anh Khách').companies.add('abc');
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
      await settle(tester);
      await _tap(tester, 'inviteContinue');
      await tester.enterText(_field('invitePhone'), '0901234567');
      await _tap(tester, 'invitePhoneSubmit');
      expect(find.byKey(const Key('inviteLogin')), findsOneWidget);
      expect(find.byKey(const Key('regConfirm')), findsNothing);
      expect(auth.customerAccount, isNull);
      await tester.enterText(_field('linkPassword'), 'matkhau123');
      await _tap(tester, 'linkSubmit', frames: 16);
      expect(api.calls, containsAllInOrder(['invitePhone', 'inviteLogin']));
      expect(auth.customerWallet.map((s) => s.tenantCode).toSet(), {'abc', 'demo'});
      expect(auth.customerSession!.tenantCode, 'demo');
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });

    testWidgets('đã đăng nhập tài khoản trên máy: mở link là áp lời mời (account/link) và vào thẳng, không qua bước số/mật khẩu', (tester) async {
      await env(tester);
      api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Anh Khách');
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'ORG1')));
      await settle(tester, frames: 14);
      expect(api.calls, contains('link'));
      expect(find.byKey(const Key('invitePhoneStep')), findsNothing);
      expect(auth.customerWallet.single.tenantCode, 'demo');
      expect(auth.customerWallet.single.viaAccount, isTrue);
      expect(find.byType(ChatThreadScreen), findsOneWidget);
    });

    testWidgets('tên chưa điền sẵn (link chung): ô tên bắt buộc; tiêu đề "Chào mừng bạn"', (tester) async {
      await env(tester);
      await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'ORG1')));
      await settle(tester);
      expect(find.byKey(const Key('inviteShortCode')), findsNothing, reason: 'lời mời không có mã ngắn');
      expect(find.byKey(const Key('inviteExpiry')), findsNothing, reason: 'link chung: không nói hạn, không câu giải thích');
      await _tap(tester, 'inviteContinue');
      expect(find.text('Chào mừng bạn'), findsOneWidget);
      await tester.enterText(_field('invitePhone'), '0909888777');
      await _tap(tester, 'invitePhoneSubmit');
      expect(find.byKey(const Key('regName')), findsOneWidget);
      await _tap(tester, 'regSubmit');
      expect(find.text('Nhập tên của bạn.'), findsOneWidget);
    });

    testWidgets('nền tảng bật OTP: bước đặt mật khẩu có ô mã + "Gửi mã qua Zalo"; thiếu mã thì không đăng ký', (tester) async {
      await env(tester);
      api.otpRequired = true;
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
      await settle(tester);
      await _tap(tester, 'inviteContinue');
      await tester.enterText(_field('invitePhone'), '0901234567');
      await _tap(tester, 'invitePhoneSubmit');
      expect(find.byKey(const Key('regOtp')), findsOneWidget);
      await tester.enterText(_field('regPassword'), 'matkhau123');
      await tester.enterText(_field('regConfirm'), 'matkhau123');
      await _tap(tester, 'accountTerms');
      await _tap(tester, 'regSubmit');
      expect(find.text('Nhập mã xác minh gửi tới số điện thoại của bạn.'), findsOneWidget);
      expect(api.calls, isNot(contains('register')));
      await _tap(tester, 'regOtpSend');
      expect(api.calls, contains('inviteOtp'));
      await tester.enterText(_field('regOtp'), MockConnectAccountApi.otpCodeForTest);
      await tester.enterText(_field('regEmail'), 'khach@example.com');
      await _tap(tester, 'regSubmit', frames: 16);
      expect(api.calls, contains('register'));
      expect(auth.customerAccount, isNotNull);
    });
  });

  group('chặn đăng ký tài khoản mới (02/01/2027)', () {
    for (final code in ['signup_closed', 'signup_limit']) {
      testWidgets('$code: số CHƯA có tài khoản → báo ngay ở bước nhập số, không sang bước đặt mật khẩu', (tester) async {
        await env(tester);
        api.signupBlocked = code;
        final auth = TestAuth();
        AuthProvider.instance = auth;
        await tester.pumpWidget(wrapApp(auth: auth, home: const InviteStartScreen(tenantCode: 'demo', inviteCode: 'KH-ANH')));
        await settle(tester);
        await _tap(tester, 'inviteContinue');
        await tester.enterText(_field('invitePhone'), '0901234567');
        await _tap(tester, 'invitePhoneSubmit');
        expect(find.text(kConnectSignupMessages[code]!), findsOneWidget);
        expect(tester.getTopLeft(find.byKey(const Key('invitePhone'))).dy, lessThan(260), reason: 'ô nhập số ở trên, không chừa khoảng trống lớn');
        expect(find.byKey(const Key('regPassword')), findsNothing, reason: 'không đi tiếp');
        expect(find.byKey(const Key('invitePhoneSubmit')), findsOneWidget);
        expect(api.calls, isNot(contains('register')));
      });
    }

    test('máy chủ trả 403 signup_closed / signup_limit → câu báo đúng', () {
      expect(connectAccountErrorText(mapAccountError(const ConnectApiException(status: 403, code: 'signup_closed', message: 'x'))), 'Hệ thống tạm ngừng đăng ký tài khoản mới');
      expect(connectAccountErrorText(mapAccountError(const ConnectApiException(status: 403, code: 'signup_limit'))), 'Đã đủ số tài khoản đăng ký hôm nay, vui lòng thử lại sau');
    });
  });

  group('mã mời gõ tay', () {
    testWidgets('màn kết nối: "Nhập mã mời" → invite-code/resolve → màn 1 của đúng lời mời; mã sai → lỗi chung', (tester) async {
      await env(tester);
      await tester.pumpWidget(wrapApp(auth: TestAuth(), home: const CustomerEntryScreen()));
      await settle(tester);
      await _tap(tester, 'entryInviteCode');
      expect(find.byKey(const Key('inviteCodeSheet')), findsOneWidget);
      await tester.enterText(find.byKey(const Key('inviteCodeField')), 'zzz9999');
      await _tap(tester, 'inviteCodeSubmit');
      expect(find.text('Mã mời không đúng hoặc đã hết hạn.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('inviteCodeField')), '12');
      await _tap(tester, 'inviteCodeSubmit');
      expect(find.text('Mã mời gồm 7 ký tự, ví dụ ABC-7K2Q.'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('inviteCodeField')), 'abc7k2q');
      expect(tester.widget<TextField>(find.byKey(const Key('inviteCodeField'))).controller!.text, 'ABC7K2Q', reason: 'tự viết hoa');
      await _tap(tester, 'inviteCodeSubmit', frames: 12);
      expect(find.byType(InviteStartScreen), findsOneWidget);
      expect(find.byKey(const Key('inviteLanding')), findsOneWidget);
      expect(find.text('Nhập mã mời: ABC-7K2Q'), findsOneWidget);
    });
  });

  group('khách vào nhanh kiểu cũ (chưa có mật khẩu)', () {
    testWidgets('danh sách bị thay bằng "Đặt mật khẩu để tiếp tục" (không có "Để sau") → account/claim; số đã có tài khoản → "Đăng nhập để liên kết" (existing)', (tester) async {
      await env(tester);
      ConnectClaimBanner.enabled = true;
      addTearDown(() => ConnectClaimBanner.enabled = false);
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await auth.addWalletSession(kTestSession);
      api.createAccount(phone: '0912345678', password: 'matkhau456', displayName: 'Lan').companies.add('abc');
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('claimBanner')), findsOneWidget);
      expect(find.text('Đặt mật khẩu để tiếp tục trò chuyện'), findsOneWidget);
      expect(find.byKey(const Key('claimLater')), findsNothing, reason: 'không còn "Để sau"');
      expect(find.text('Chào chị, anh gửi báo giá trong chiều nay nhé.'), findsNothing, reason: 'chưa đặt mật khẩu thì không thấy chat');

      await _tap(tester, 'claimOpen');
      expect(find.byKey(const Key('claimSheet')), findsOneWidget);
      await tester.enterText(_field('claimPhone'), '0912345678');
      await tester.enterText(_field('claimPassword'), 'matkhaumoi1');
      await tester.enterText(_field('claimConfirm'), 'matkhaumoi1');
      await tester.enterText(_field('claimEmail'), 'lan@example.com');
      await _tap(tester, 'accountTerms');
      await _tap(tester, 'claimSubmit');
      expect(find.text('Số này đã có tài khoản. Đăng nhập để liên kết doanh nghiệp này vào tài khoản đó.'), findsOneWidget);
      expect(find.byKey(const Key('claimConfirm')), findsNothing, reason: 'chế độ đăng nhập tài khoản có sẵn');
      await tester.enterText(_field('claimPassword'), 'matkhau456');
      await _tap(tester, 'claimSubmit', frames: 14);

      expect(find.byKey(const Key('claimSheet')), findsNothing);
      expect(find.byKey(const Key('claimBanner')), findsNothing);
      expect(auth.customerAccount!.displayName, 'Lan');
      expect({for (final s in auth.customerWallet) s.tenantCode: s.viaAccount}, {'demo': true, 'abc': true});
    });

    testWidgets('tài khoản đã gắn nhưng CHƯA có mật khẩu (OTP cũ): cũng bị chặn; "Đặt mật khẩu" (không cần mật khẩu cũ) xong thì mở lại danh sách', (tester) async {
      await env(tester);
      ConnectClaimBanner.enabled = true;
      addTearDown(() => ConnectClaimBanner.enabled = false);
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await auth.addWalletSession(kTestSession);
      api.passwordlessCompanyAccounts.add('demo|${kTestSession.accountId}');
      await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('claimBanner')), findsOneWidget);
      expect(find.text('Chào chị, anh gửi báo giá trong chiều nay nhé.'), findsNothing);
      await _tap(tester, 'claimOpen', frames: 10);
      expect(find.byKey(const Key('passwordForm')), findsOneWidget);
      expect(find.byKey(const Key('passwordCurrent')), findsNothing, reason: 'mật khẩu đầu tiên: không hỏi mật khẩu cũ');
      await tester.enterText(_field('passwordNew'), 'matkhau-dau-1');
      await tester.enterText(_field('passwordConfirm'), 'matkhau-dau-1');
      await _tap(tester, 'passwordSave', frames: 12);
      expect(api.passwordlessCompanyAccounts, isEmpty);
      expect(find.byKey(const Key('claimBanner')), findsNothing);
    });

    testWidgets('doanh nghiệp đã gắn tài khoản: không chặn, thấy danh sách', (tester) async {
      await env(tester);
      ConnectClaimBanner.enabled = true;
      addTearDown(() => ConnectClaimBanner.enabled = false);
      final other = TestAuth();
      AuthProvider.instance = other;
      await other.addWalletSession(kTestSessionAbc);
      api.linkedCompanyAccounts['abc|${kTestSessionAbc.accountId}'] = 'acct-x';
      await tester.pumpWidget(wrapApp(auth: other, home: const CustomerShell()));
      await settle(tester, frames: 10);
      expect(find.byKey(const Key('claimBanner')), findsNothing);
    });
  });

  group('Face ID / vân tay lúc mở app', () {
    testWidgets('đã bật: mở app hỏi sinh trắc học thay vì mật khẩu → mở khoá → vỏ khách; huỷ thì dùng mật khẩu được', (tester) async {
      await env(tester);
      final bio = FakeBiometric(available: true, accept: false);
      ConnectAccountBiometric.authenticator = bio;
      api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Minh Phát').companies.add('demo');
      final first = TestAuth();
      AuthProvider.instance = first;
      await ConnectAccountService(auth: first, api: api).login(phone: '0901234567', password: 'matkhau123');
      bio.accept = true;
      await ConnectAccountBiometric(auth: first, service: ConnectAccountService(auth: first, api: api)).enable(reason: 'r');
      bio.accept = false;

      final auth = RestoringAuth();
      await tester.runAsync(auth.restore);
      AuthProvider.instance = auth;
      expect(auth.customerAccountLocked, isTrue);
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      expect(find.byType(ConnectAccountUnlockScreen), findsOneWidget);
      expect(find.text('Xin chào Minh Phát'), findsOneWidget);
      expect(bio.prompts, 2, reason: 'tự hỏi sinh trắc học khi màn hiện');
      expect(find.text('connect.account.bio.unlock_failed'.tr()), findsOneWidget);

      // Thử lại thành công.
      bio.accept = true;
      await _tap(tester, 'unlockBiometric', frames: 14);
      expect(auth.customerAccountLocked, isFalse);
      expect(find.byType(CustomerShell), findsOneWidget);
      expect(auth.customerWallet.single.tenantCode, 'demo');
    });

    testWidgets('không mở khoá được: "Đăng nhập bằng mật khẩu" (số điền sẵn) vẫn vào được', (tester) async {
      await env(tester);
      final bio = FakeBiometric(available: true);
      ConnectAccountBiometric.authenticator = bio;
      api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Minh Phát').companies.add('demo');
      final first = TestAuth();
      AuthProvider.instance = first;
      await ConnectAccountService(auth: first, api: api).login(phone: '0901234567', password: 'matkhau123');
      await ConnectAccountBiometric(auth: first, service: ConnectAccountService(auth: first, api: api)).enable(reason: 'r');
      bio.accept = false;
      final auth = RestoringAuth();
      await tester.runAsync(auth.restore);
      AuthProvider.instance = auth;
      await tester.pumpWidget(_root(auth));
      await settle(tester);
      await _tap(tester, 'unlockUsePassword');
      await tester.enterText(_field('unlockPassword'), 'matkhau123');
      await _tap(tester, 'unlockPasswordSubmit', frames: 14);
      expect(auth.customerAccountLocked, isFalse);
      expect(auth.customerAccount!.biometric, isTrue, reason: 'vẫn giữ lựa chọn Face ID / vân tay');
      expect(find.byType(CustomerShell), findsOneWidget);
    });
  });

  group('mật khẩu đăng nhập (tài khoản)', () {
    testWidgets('có tài khoản: cần mật khẩu hiện tại; sai → lỗi; đúng → lưu', (tester) async {
      await env(tester);
      api.createAccount(phone: '0901234567', password: 'matkhau123').companies.add('demo');
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      await tester.pumpWidget(wrapApp(auth: auth, home: const ConnectAccountPasswordScreen()));
      await settle(tester);
      expect(find.text('Số đăng nhập: 0901234567'), findsOneWidget);
      await tester.enterText(_field('passwordCurrent'), 'sai');
      await tester.enterText(_field('passwordNew'), 'matkhaumoi1');
      await tester.enterText(_field('passwordConfirm'), 'matkhaumoi1');
      await _tap(tester, 'passwordSave');
      expect(find.byKey(const Key('passwordError')), findsOneWidget);
      await tester.enterText(_field('passwordCurrent'), 'matkhau123');
      await _tap(tester, 'passwordSave');
      expect(api.accounts.values.single.password, 'matkhaumoi1');
    });

    testWidgets('khách vào nhanh chưa có tài khoản: mời "Tạo tài khoản"', (tester) async {
      await env(tester);
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await auth.addWalletSession(kTestSession);
      await tester.pumpWidget(wrapApp(auth: auth, home: ConnectAccountPasswordScreen(service: ConnectAccountService(auth: auth, api: _NoAccountApi(backend)))));
      await settle(tester);
      expect(find.byKey(const Key('passwordNoAccount')), findsOneWidget);
      expect(find.byKey(const Key('passwordClaim')), findsOneWidget);
    });
  });
}

/// Máy chủ trả 401 cho `account/password` bằng thẻ doanh nghiệp chưa gắn tài khoản.
class _NoAccountApi extends MockConnectAccountApi {
  _NoAccountApi(super.backend);

  @override
  Future<ConnectAccountPasswordStatus> passwordStatus({String? accessToken, CustomerSession? company}) async =>
      throw const ConnectAccountException(ConnectAccountError.sessionExpired);
}
