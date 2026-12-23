import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/app_root.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_account_api.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/connect_account_service.dart';
import 'package:power_quality_analysis/features/connect/data/connect_biometric.dart';
import 'package:power_quality_analysis/features/connect/data/connect_workspace_actions.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_account.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/connect_account_unlock_screen.dart';

import 'connect_test_support.dart';
import 'fake_connect_server.dart';

class RestoringAuth extends AuthProvider {
  Future<void> restore() => init();
}

class _NoAccess implements ConnectSessionAccess {
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

const _base = 'https://connect.test';

Map<String, Object?> _accountJson({String token = 'cid1.a', String refresh = 'idr1.a', Object? session, List<Object?> companies = const []}) => {
  'identity': {'id': 'acct-1', 'displayName': 'Minh Phát', 'phoneMasked': '090***567'},
  'csrfToken': 'x',
  'accessToken': token,
  'refreshToken': refresh,
  'accessExpiresAt': DateTime.now().add(const Duration(minutes: 15)).toIso8601String(),
  'tenants': const [],
  'pendingInvitation': null,
  'session': session,
  'account': {'id': 'acct-1', 'displayName': 'Minh Phát', 'phone': '+84901234567', 'phoneVerified': false, 'language': 'vi', 'hasPassword': true, 'createdAt': '2026-12-23T00:00:00Z'},
  'companies': companies,
};

Map<String, Object?> _companySessionJson(String code) => {
  'profile': {'id': 'cust-$code', 'displayName': 'Minh Phát', 'tenantCode': code.toUpperCase(), 'tenantName': 'Cty $code', 'verification': 'guest'},
  'csrfToken': 'c',
  'accessToken': 'cx1.$code',
  'refreshToken': 'cxr.$code',
  'accessExpiresAt': DateTime.now().add(const Duration(minutes: 15)).toIso8601String(),
  'joinedConversationId': 'conv-$code',
};

void main() {
  connectTestSetUpAll();

  group('dữ liệu & tiện ích hợp đồng', () {
    test('mã mời gõ tay: chuẩn hoá như normalizeInviteShortCode, bỏ ký tự dễ nhầm; via = code', () {
      expect(normalizeInviteShortCode('abc7k2q'), 'ABC-7K2Q');
      expect(normalizeInviteShortCode(' ABC-7K2Q '), 'ABC-7K2Q');
      expect(normalizeInviteShortCode('AB0-7K2Q'), isNull, reason: 'không có số 0');
      expect(normalizeInviteShortCode('ABC-7K2'), isNull);
      expect(inviteVia('ABC-7K2Q'), 'code');
      expect(inviteVia('dai-ma-moi-dai'), 'link');
    });

    test('hạn lời mời: "hết hạn sau 7 ngày, dùng 1 lần"; QR công ty (≥ 10 năm) không nói hạn', () {
      final now = DateTime(2026, 12, 23, 8);
      expect(inviteExpiryParts(now.add(const Duration(days: 7)), 1, now: now), (days: 7, hours: null, uses: 1));
      expect(inviteExpiryParts(now.add(const Duration(hours: 20)), null, now: now), (days: null, hours: 20, uses: null));
      expect(inviteExpiryParts(now.add(const Duration(days: 3700)), 5, now: now), (days: null, hours: null, uses: 5));
      expect(inviteExpiryParts(now.subtract(const Duration(hours: 1)), null, now: now), (days: null, hours: null, uses: null));
    });

    test('tên chào màn 2: tên điền sẵn, không có thì tên công ty CRM', () {
      expect(welcomeName(inviteeName: 'Anh Khách'), 'Anh Khách');
      expect(welcomeName(crmCustomerLabel: 'KH0123 – Cty Minh Phát'), 'Cty Minh Phát');
      expect(welcomeName(), '');
    });

    test('phiên tài khoản: bật sinh trắc học thì KHÔNG ghi thẻ vào ví và mở lại ở trạng thái khoá', () {
      final s = ConnectAccountSession(accountId: 'a1', displayName: 'Lan', phone: '+84901234567', accessToken: 'cid1.x', refreshToken: 'idr1.x', expiresAt: DateTime(2030), biometric: true);
      final j = s.toJson(withTokens: false);
      expect(j.containsKey('accessToken'), isFalse);
      expect(j.containsKey('refreshToken'), isFalse);
      final back = ConnectAccountSession.tryParse(jsonDecode(jsonEncode(j)))!;
      expect(back.locked, isTrue);
      expect(back.biometric, isTrue);
      expect(back.phone, '+84901234567');
      // Không sinh trắc học mà mất thẻ: phiên hỏng, bỏ.
      expect(ConnectAccountSession.tryParse({'accountId': 'a1', 'biometric': false}), isNull);
      final plain = ConnectAccountSession.tryParse(s.copyWith(biometric: false).toJson())!;
      expect(plain.locked, isFalse);
      expect(plain.refreshToken, 'idr1.x');
    });

    test('thẻ doanh nghiệp: cờ viaAccount được lưu và khôi phục', () {
      final s = kTestSession.copyWith(viaAccount: true);
      expect(CustomerSession.tryParse(s.toJson())!.viaAccount, isTrue);
      expect(CustomerSession.tryParse(kTestSession.toJson())!.viaAccount, isFalse);
    });

    test('lỗi máy chủ: mã W0 thắng; đăng nhập sai gì cũng 401 chung; 401 thẻ tài khoản = hết phiên; 404 = lời mời sai', () {
      expect(mapAccountError(const ConnectApiException(status: 409, code: 'phone_taken')).error, ConnectAccountError.phoneTaken);
      expect(mapAccountError(const ConnectApiException(status: 409, code: 'terms_outdated')).error, ConnectAccountError.termsOutdated);
      expect(mapAccountError(const ConnectApiException(status: 409, code: 'company_already_linked')).error, ConnectAccountError.companyAlreadyLinked);
      expect(mapAccountError(const ConnectApiException(status: 409, code: 'account_already_linked')).error, ConnectAccountError.accountAlreadyLinked);
      expect(mapAccountError(const ConnectApiException(status: 400, code: 'current_password_required')).error, ConnectAccountError.currentPasswordRequired);
      expect(mapAccountError(const ConnectApiException(status: 403, code: 'company_blocked')).error, ConnectAccountError.companyBlocked);
      expect(mapAccountError(const ConnectApiException(status: 401), login: true).error, ConnectAccountError.invalidCredentials);
      expect(mapAccountError(const ConnectApiException(status: 401)).error, ConnectAccountError.sessionExpired);
      expect(mapAccountError(const ConnectApiException(status: 404)).error, ConnectAccountError.inviteInvalid);
      expect(mapAccountError(const ConnectApiException(status: 429)).error, ConnectAccountError.rateLimited);
      expect(mapAccountError(const ConnectApiException(status: 503)).error, ConnectAccountError.unavailable);
      expect(mapAccountError(const ConnectApiException(network: true)).error, ConnectAccountError.network);
      final bad = mapAccountError(const ConnectApiException(status: 400, message: 'Mật khẩu cần từ 8 ký tự.'));
      expect((bad.error, bad.message), (ConnectAccountError.invalid, 'Mật khẩu cần từ 8 ký tự.'));
    });
  });

  group('API thật (máy chủ giả)', () {
    late FakeConnectServer server;
    late ApiConnectAccountApi api;

    setUp(() {
      server = FakeConnectServer();
      api = ApiConnectAccountApi(client: ConnectApiClient(access: _NoAccess(), dio: server.dio(_base)));
    });

    test('account/login: số chuẩn +84, platform, header mobile, KHÔNG Bearer; đọc phiên tài khoản + doanh nghiệp', () async {
      server.reply('POST /api/connect/v1/account/login', _accountJson(companies: [
        {'tenantCode': 'POSO', 'tenantName': 'POSO', 'unread': 3, 'status': 'active', 'portalPermissions': ['orders'], 'myCompanyName': 'Cty Minh Phát', 'inviteTrace': {'invitedByName': 'Lan'}},
        {'tenantCode': 'savina', 'tenantName': 'SAVINA', 'status': 'blocked'},
      ]));
      final r = await api.login(phone: '0901 234 567', password: 'matkhau123');
      final req = server.requests.single;
      expect(req.body, {'phone': '+84901234567', 'password': 'matkhau123', 'platform': 'android'});
      expect(req.header('x-connect-client'), 'mobile');
      expect(req.header('authorization'), isNull);
      expect(r.session.accessToken, 'cid1.a');
      expect(r.session.refreshToken, 'idr1.a');
      expect(r.session.phone, '+84901234567');
      expect(r.profile.displayName, 'Minh Phát');
      expect(r.companies.map((c) => (c.tenantCode, c.unread, c.isActive, c.myCompanyName, c.invitedByName)), [('poso', 3, true, 'Cty Minh Phát', 'Lan'), ('savina', 0, false, null, null)]);
      expect(r.companySession, isNull);
    });

    test('account/login sai: 401 chung → invalidCredentials', () async {
      server.reply('POST /api/connect/v1/account/login', {'statusCode': 401, 'message': 'Số điện thoại hoặc mật khẩu không đúng.'}, status: 401);
      await expectLater(api.login(phone: '0901234567', password: 'x'), throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.invalidCredentials)));
    });

    test('account/register: đủ trường, via=code với mã ngắn; phiên doanh nghiệp kèm là thẻ con (viaAccount)', () async {
      server.reply('POST /api/connect/v1/account/register', _accountJson(session: _companySessionJson('demo')));
      final r = await api.register(tenantCode: 'demo', invitationCode: 'ABC-7K2Q', displayName: ' Minh Phát ', phone: '0901234567', password: 'matkhau123', acceptTermsVersion: '2026-12-23', via: 'code');
      expect(server.requests.single.body, {
        'tenantCode': 'demo',
        'invitationCode': 'ABC-7K2Q',
        'displayName': 'Minh Phát',
        'phone': '+84901234567',
        'password': 'matkhau123',
        'acceptTermsVersion': '2026-12-23',
        'via': 'code',
        'platform': 'android',
      });
      expect(r.companySession!.tenantCode, 'demo');
      expect(r.companySession!.viaAccount, isTrue);
      expect(r.companySession!.joinedConversationId, 'conv-demo');
    });

    test('account/register 409 phone_taken', () async {
      server.reply('POST /api/connect/v1/account/register', {'statusCode': 409, 'code': 'phone_taken', 'message': 'Số đã có tài khoản.'}, status: 409);
      await expectLater(
        api.register(tenantCode: 'demo', invitationCode: 'x', displayName: 'A', phone: '0901234567', password: 'matkhau123', acceptTermsVersion: 'v'),
        throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.phoneTaken)),
      );
    });

    test('identity/refresh: thẻ mới; bị từ chối → null; máy chủ lỗi → ném (KHÔNG bỏ phiên)', () async {
      const stale = ConnectAccountSession(accountId: 'acct-1', displayName: 'Minh Phát', phone: '+84901234567', accessToken: 'cid1.old', refreshToken: 'idr1.old');
      server.reply('POST /api/connect/v1/identity/refresh', {
        'identity': {'id': 'acct-1', 'displayName': 'Minh Phát'},
        'accessToken': 'cid1.new',
        'refreshToken': 'idr1.new',
        'accessExpiresAt': '2030-01-01T00:00:00Z',
      });
      final fresh = (await api.refresh(stale))!;
      expect(server.requests.single.body, {'refreshToken': 'idr1.old'});
      expect((fresh.accessToken, fresh.refreshToken, fresh.phone), ('cid1.new', 'idr1.new', '+84901234567'));

      server.reply('POST /api/connect/v1/identity/refresh', {'statusCode': 401}, status: 401);
      expect(await api.refresh(stale), isNull);
      server.reply('POST /api/connect/v1/identity/refresh', {'statusCode': 502}, status: 502);
      await expectLater(api.refresh(stale), throwsA(isA<ConnectAccountException>()));
    });

    test('Bearer thẻ tài khoản: companies/:mã/token, link, biometric, leave, logout', () async {
      server.reply('POST /api/connect/v1/account/companies/poso/token', _companySessionJson('poso'));
      server.reply('POST /api/connect/v1/account/link', {'companies': [{'tenantCode': 'abc', 'tenantName': 'ABC'}], 'session': _companySessionJson('abc')});
      server.reply('PUT /api/connect/v1/account/biometric', {'password': true, 'otpAvailable': false, 'qrPairing': true, 'biometricDevices': []});
      server.reply('POST /api/connect/v1/account/companies/poso/leave', null, status: 204);
      server.reply('POST /api/connect/v1/account/logout', null, status: 204);
      final s = await api.companyToken('cid1.a', 'poso');
      expect((s.tenantCode, s.accessToken, s.viaAccount), ('poso', 'cx1.poso', true));
      final linked = await api.link('cid1.a', tenantCode: 'abc', invitationCode: 'ABC-7K2Q', via: 'code');
      expect(linked.session.viaAccount, isTrue);
      expect(server.requests[1].body, {'tenantCode': 'abc', 'invitationCode': 'ABC-7K2Q', 'via': 'code'});
      await api.setBiometric('cid1.a', enabled: true, deviceLabel: 'iPhone của Lan');
      expect(server.requests[2].body, {'enabled': true, 'deviceLabel': 'iPhone của Lan'});
      await api.leaveCompany('cid1.a', 'poso');
      await api.logout('cid1.a');
      for (final r in server.requests) {
        expect(r.header('authorization'), 'Bearer cid1.a', reason: '$r');
        expect(r.header('x-connect-client'), 'mobile');
      }
    });

    test('account/claim bằng thẻ DOANH NGHIỆP; existing sai mật khẩu → lỗi chung; invite-code/resolve; terms/current', () async {
      server.reply('POST /api/connect/v1/account/claim', _accountJson());
      final r = await api.claim(kTestSession, phone: '0901234567', password: 'matkhau123', displayName: 'Khách', acceptTermsVersion: 'v1');
      expect(server.requests.last.header('authorization'), 'Bearer tok');
      expect(server.requests.last.body, {'phone': '+84901234567', 'password': 'matkhau123', 'displayName': 'Khách', 'acceptTermsVersion': 'v1'});
      expect(r.session.accessToken, 'cid1.a');

      server.reply('POST /api/connect/v1/account/claim', {'statusCode': 401}, status: 401);
      await expectLater(
        api.claim(kTestSession, phone: '0901234567', password: 'sai', existing: true),
        throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.invalidCredentials)),
      );
      expect(server.requests.last.body['existing'], isTrue);

      server.reply('POST /api/connect/v1/invite-code/resolve', {'tenantCode': 'demo', 'kind': 'tenant', 'path': '/demo/moi/ABC-7K2Q'});
      expect(await api.resolveInviteCode('ABC-7K2Q'), '/demo/moi/ABC-7K2Q');
      server.reply('POST /api/connect/v1/invite-code/resolve', {'statusCode': 404}, status: 404);
      await expectLater(api.resolveInviteCode('ABC-7K2Q'), throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.inviteInvalid)));

      server.reply('GET /api/connect/v1/account/terms/current', {'version': '2026-12-23', 'title': 'Thoả thuận', 'body': '1. …', 'acceptedVersion': null, 'acceptedAt': null});
      expect((await api.currentTerms()).version, '2026-12-23');
    });
  });

  group('dịch vụ tài khoản + ví phiên', () {
    late MockConnectBackend backend;
    late MockConnectAccountApi api;

    setUp(() async {
      backend = await setUpConnectEnv();
      api = MockConnectAccountApi(backend);
      ConnectAccountApis.debugOverride = api;
      addTearDown(() => ConnectAccountApis.debugOverride = null);
    });

    test('đăng nhập: phiên tài khoản + MỘT thẻ con cho mỗi doanh nghiệp đang hoạt động; thẻ vào nhanh doanh nghiệp khác vẫn giữ', () async {
      final a = api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Minh Phát')..companies.addAll(['demo', 'abc']);
      final auth = TestAuth();
      await auth.addWalletSession(const CustomerSession(accountId: 'g1', displayName: 'Khách', tenantCode: 'zeta', tenantName: 'Zeta', accessToken: 'guest'));
      final service = ConnectAccountService(auth: auth, api: api);
      await service.login(phone: '0901 234 567', password: 'matkhau123');
      expect(auth.customerAccount!.accountId, a.id);
      expect({for (final s in auth.customerWallet) s.tenantCode: s.viaAccount}, {'zeta': false, 'demo': true, 'abc': true});
      expect(api.calls.where((c) => c.startsWith('companyToken:')).length, 2);

      // Đồng bộ lại: đã đủ thẻ thì không đổi thêm; doanh nghiệp đã rời thì bỏ thẻ con.
      a.companies.remove('abc');
      await service.syncCompanies();
      expect(auth.customerWallet.map((s) => s.tenantCode).toSet(), {'zeta', 'demo'});
      expect(api.calls.where((c) => c.startsWith('companyToken:')).length, 2);
    });

    test('sai mật khẩu: lỗi chung, không có phiên', () async {
      api.createAccount(phone: '0901234567', password: 'matkhau123');
      final auth = TestAuth();
      await expectLater(
        ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'sai-roi-nhe'),
        throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.invalidCredentials)),
      );
      expect(auth.isCustomerSession, isFalse);
    });

    test('máy đang đăng nhập nhân viên: không vào tài khoản khách', () async {
      api.createAccount(phone: '0901234567', password: 'matkhau123');
      await expectLater(
        ConnectAccountService(auth: TestAuth(staff: true), api: api).login(phone: '0901234567', password: 'matkhau123'),
        throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.staffSession)),
      );
    });

    test('thẻ tài khoản hết hạn (401): làm mới MỘT lần cho các lời gọi đồng thời rồi gọi lại', () async {
      api.createAccount(phone: '0901234567', password: 'matkhau123').companies.add('demo');
      final auth = TestAuth();
      final service = ConnectAccountService(auth: auth, api: api);
      await service.login(phone: '0901234567', password: 'matkhau123');
      final old = auth.customerAccount!.accessToken;
      api.expiredAccess.add(old);
      final results = await Future.wait([service.withAccount(api.companies), service.withAccount(api.companies), service.withAccount(api.me)]);
      expect((results[0] as List).length, 1);
      expect(api.calls.where((c) => c == 'refresh').length, 1, reason: 'single-flight');
      expect(auth.customerAccount!.accessToken, isNot(old));
    });

    test('thẻ làm mới bị từ chối: bỏ phiên tài khoản + thẻ con, giữ thẻ vào nhanh; ném sessionExpired', () async {
      final a = api.createAccount(phone: '0901234567', password: 'matkhau123')..companies.add('demo');
      final auth = TestAuth();
      await auth.addWalletSession(const CustomerSession(accountId: 'g1', displayName: 'Khách', tenantCode: 'abc', tenantName: 'ABC', accessToken: 'guest'));
      final service = ConnectAccountService(auth: auth, api: api);
      await service.login(phone: '0901234567', password: 'matkhau123');
      api.expiredAccess.add(auth.customerAccount!.accessToken);
      api.revokeAll(a.id);
      await expectLater(service.withAccount(api.companies), throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.sessionExpired)));
      expect(auth.customerAccount, isNull);
      expect(auth.customerWallet.map((s) => (s.tenantCode, s.viaAccount)), [('abc', false)]);
      expect(auth.isCustomerSession, isTrue, reason: 'vẫn còn thẻ vào nhanh');
    });

    test('thẻ doanh nghiệp con hết hạn và không làm mới được: ConnectServices đổi thẻ mới từ tài khoản (không bỏ doanh nghiệp)', () async {
      api.createAccount(phone: '0901234567', password: 'matkhau123').companies.add('demo');
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      final before = auth.customerWallet.single;
      final again = await ConnectAccountService(auth: auth, api: api).reissueCompany('demo');
      expect(again!.accessToken, isNot(before.accessToken));
      expect(again.viaAccount, isTrue);
      expect(auth.customerWallet.single.accessToken, again.accessToken);

      // Doanh nghiệp không còn trong tài khoản: bỏ khỏi ví.
      api.accounts.values.single.companies.clear();
      expect(await ConnectAccountService(auth: auth, api: api).reissueCompany('demo'), isNull);
      expect(auth.customerWallet, isEmpty);
      expect(auth.isCustomerSession, isTrue, reason: 'tài khoản vẫn đăng nhập (vùng Công việc rỗng)');
    });

    test('rời doanh nghiệp của tài khoản: gọi account/companies/:mã/leave, không phải auth/logout', () async {
      api.createAccount(phone: '0901234567', password: 'matkhau123').companies.addAll(['demo', 'abc']);
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      await ConnectWorkspaceActions(auth).leave(auth.customerWallet.firstWhere((s) => s.tenantCode == 'abc'));
      expect(api.calls, contains('leave:abc'));
      expect(backend.calls.where((c) => c == 'auth.leave'), isEmpty);
      expect(auth.customerWallet.map((s) => s.tenantCode), ['demo']);
    });

    test('nhận tài khoản (claim) từ thẻ vào nhanh: thẻ đó thành thẻ con; tài khoản có sẵn thì gom các doanh nghiệp khác', () async {
      final auth = TestAuth();
      await auth.addWalletSession(kTestSession);
      final service = ConnectAccountService(auth: auth, api: api);
      expect(await service.companyHasAccount(kTestSession), isFalse);
      await service.claim(kTestSession, phone: '0901234567', password: 'matkhau123', acceptTermsVersion: api.termsVersion);
      expect(auth.customerAccount, isNotNull);
      expect(auth.customerWallet.single.viaAccount, isTrue);
      expect(auth.customerWallet.single.accessToken, kTestSession.accessToken, reason: 'giữ thẻ đang dùng (máy chủ gắn nó làm con)');
      expect(await service.companyHasAccount(auth.customerWallet.single), isTrue);

      // Máy khác: thẻ vào nhanh của ABC, số đã có tài khoản → existing: đăng nhập + nối, gom luôn Demo.
      final other = TestAuth();
      await other.addWalletSession(kTestSessionAbc);
      final s2 = ConnectAccountService(auth: other, api: api);
      await expectLater(
        s2.claim(kTestSessionAbc, phone: '0901234567', password: 'matkhau123', acceptTermsVersion: api.termsVersion),
        throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.phoneTaken)),
      );
      await s2.claim(kTestSessionAbc, phone: '0901234567', password: 'matkhau123', existing: true);
      expect({for (final s in other.customerWallet) s.tenantCode: s.viaAccount}, {'abc': true, 'demo': true});
    });

    test('mã mời gõ tay → link mời; mã sai → inviteInvalid', () async {
      final service = ConnectAccountService(auth: TestAuth(), api: api);
      final link = await service.resolveInviteCode('abc7k2q');
      expect((link.tenantCode, link.inviteCode), ('demo', 'KH-ANH'));
      await expectLater(service.resolveInviteCode('ZZZ-9999'), throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.inviteInvalid)));
      await expectLater(service.resolveInviteCode('12'), throwsA(isA<ConnectAccountException>().having((e) => e.error, 'error', ConnectAccountError.invalid)));
    });
  });

  group('lưu phiên + Face ID / vân tay', () {
    late MockConnectBackend backend;
    late MockConnectAccountApi api;
    late InMemorySecureKeyValueStore store;
    late FakeBiometric bio;

    setUp(() async {
      backend = await setUpConnectEnv();
      store = InMemorySecureKeyValueStore();
      SessionVault.resetForTest(store);
      api = MockConnectAccountApi(backend);
      ConnectAccountApis.debugOverride = api;
      bio = FakeBiometric(available: true);
      ConnectAccountBiometric.authenticator = bio;
      addTearDown(() => ConnectAccountApis.debugOverride = null);
      api.createAccount(phone: '0901234567', password: 'matkhau123', displayName: 'Minh Phát').companies.addAll(['demo', 'abc']);
    });

    Map<String, dynamic> wallet() => jsonDecode(store.data[SessionVault.customerWalletKey]!) as Map<String, dynamic>;

    test('không bật sinh trắc học: phiên tài khoản + thẻ con nằm trong ví (kho an toàn), mở lại vào thẳng', () async {
      final auth = TestAuth();
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      expect(wallet()['account']['accessToken'], isNotEmpty);
      final reopened = RestoringAuth();
      await reopened.restore();
      expect(reopened.customerAccount!.locked, isFalse);
      expect(reopened.customerWallet.length, 2);
      expect(rootScreenFor(reopened), isNot(isA<ConnectAccountUnlockScreen>()));
    });

    test('bật: xác thực một lần, thẻ làm mới sang khoá riêng, ví không còn thẻ tài khoản / thẻ con; báo máy chủ', () async {
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      final b = ConnectAccountBiometric(auth: auth, service: ConnectAccountService(auth: auth, api: api));
      expect(await b.enable(reason: 'r'), isTrue);
      expect(bio.prompts, 1);
      expect(b.enabled, isTrue);
      expect(api.accounts.values.single.biometric, isTrue, reason: 'PUT account/biometric');
      final w = wallet();
      expect(w['account']['biometric'], isTrue);
      expect((w['account'] as Map).containsKey('accessToken'), isFalse);
      expect((w['account'] as Map).containsKey('refreshToken'), isFalse);
      expect(w['sessions'], isEmpty, reason: 'thẻ con không ghi xuống máy');
      expect(store.data[SessionVault.customerBiometricKey], auth.customerAccount!.refreshToken);
      expect(auth.customerWallet.length, 2, reason: 'trong lần chạy này vẫn dùng bình thường');

      // Mở lại app: khoá, gốc là màn mở khoá.
      final reopened = RestoringAuth();
      await reopened.restore();
      expect(reopened.customerAccountLocked, isTrue);
      expect(reopened.customerWallet, isEmpty);
      expect(rootScreenFor(reopened), isA<ConnectAccountUnlockScreen>());

      // Huỷ: vẫn khoá.
      bio.accept = false;
      final ub = ConnectAccountBiometric(auth: reopened, service: ConnectAccountService(auth: reopened, api: api));
      expect(await ub.unlock(reason: 'r'), ConnectBiometricUnlock.cancelled);
      expect(reopened.customerAccountLocked, isTrue);

      // Đúng: làm mới bằng thẻ sau sinh trắc học, đổi lại thẻ từng doanh nghiệp; thẻ làm mới đã quay vòng được ghi lại.
      bio.accept = true;
      final oldRefresh = store.data[SessionVault.customerBiometricKey];
      expect(await ub.unlock(reason: 'r'), ConnectBiometricUnlock.ok);
      expect(reopened.customerAccountLocked, isFalse);
      expect(reopened.customerAccount!.biometric, isTrue);
      expect(reopened.customerWallet.map((s) => s.tenantCode).toSet(), {'demo', 'abc'});
      expect(store.data[SessionVault.customerBiometricKey], isNot(oldRefresh));
      expect(store.data[SessionVault.customerBiometricKey], reopened.customerAccount!.refreshToken);
    });

    test('máy không hỗ trợ / người dùng huỷ: không bật; tắt thì thẻ về lại ví và xoá khoá riêng', () async {
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      final b = ConnectAccountBiometric(auth: auth, service: ConnectAccountService(auth: auth, api: api));
      bio.available = false;
      expect(await b.enable(reason: 'r'), isFalse);
      bio
        ..available = true
        ..accept = false;
      expect(await b.enable(reason: 'r'), isFalse);
      expect(b.enabled, isFalse);
      bio.accept = true;
      expect(await b.enable(reason: 'r'), isTrue);
      await b.disable();
      expect(b.enabled, isFalse);
      expect(store.data.containsKey(SessionVault.customerBiometricKey), isFalse);
      expect(wallet()['account']['refreshToken'], isNotEmpty);
      expect(api.accounts.values.single.biometric, isFalse);
    });

    test('mở khoá khi phiên đã bị thu hồi ở máy khác: hết phiên, về màn đăng nhập', () async {
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      await ConnectAccountBiometric(auth: auth, service: ConnectAccountService(auth: auth, api: api)).enable(reason: 'r');
      api.revokeAll(api.accounts.values.single.id);
      final reopened = RestoringAuth();
      await reopened.restore();
      expect(await ConnectAccountBiometric(auth: reopened, service: ConnectAccountService(auth: reopened, api: api)).unlock(reason: 'r'), ConnectBiometricUnlock.expired);
      expect(reopened.customerAccount, isNull);
      expect(reopened.isCustomerSession, isFalse);
      expect(store.data.containsKey(SessionVault.customerBiometricKey), isFalse);
    });

    test('đăng xuất: account/logout (thu hồi cả thẻ con), xoá sạch ví và khoá sinh trắc học', () async {
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      await ConnectAccountBiometric(auth: auth, service: ConnectAccountService(auth: auth, api: api)).enable(reason: 'r');
      await auth.logout();
      expect(api.calls, contains('logout'));
      expect(backend.calls.where((c) => c == 'auth.leave'), isEmpty, reason: 'thẻ con thu hồi theo phiên tài khoản');
      expect(store.data, isEmpty);
      expect(auth.isCustomerSession, isFalse);
    });

    test('đổi sang tài khoản khác: thẻ con của tài khoản cũ bỏ đi, Face ID của tài khoản cũ không áp', () async {
      final auth = TestAuth();
      AuthProvider.instance = auth;
      await ConnectAccountService(auth: auth, api: api).login(phone: '0901234567', password: 'matkhau123');
      await ConnectAccountBiometric(auth: auth, service: ConnectAccountService(auth: auth, api: api)).enable(reason: 'r');
      api.createAccount(phone: '0912345678', password: 'matkhau456', displayName: 'Lan').companies.add('demo');
      await ConnectAccountService(auth: auth, api: api).login(phone: '0912345678', password: 'matkhau456');
      expect(auth.customerAccount!.displayName, 'Lan');
      expect(auth.customerAccount!.biometric, isFalse);
      expect(auth.customerWallet.map((s) => s.tenantCode), ['demo']);
      expect(store.data.containsKey(SessionVault.customerBiometricKey), isFalse);
      expect(wallet()['account']['accountId'], auth.customerAccount!.accountId);
    });
  });
}
