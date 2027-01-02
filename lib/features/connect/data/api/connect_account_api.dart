import 'dart:io' show Platform;

import '../../domain/connect_account.dart';
import '../../domain/connect_account_models.dart' show ConnectEmailVerificationHint;
import '../../domain/connect_models.dart';
import '../../domain/connect_phone.dart';
import '../connect_services.dart';
import '../mock/mock_connect_backend.dart';
import 'connect_api_client.dart';
import 'connect_http.dart';
import 'connect_parsers.dart';

/// Chọn bản API tài khoản theo chế độ của [ConnectServices] (mock ở dev/test, thật ở production). Test gán [debugOverride].
class ConnectAccountApis {
  ConnectAccountApis._();

  static ConnectAccountApi? debugOverride;
  static ApiConnectAccountApi? _api;
  static final Expando<MockConnectAccountApi> _mocks = Expando<MockConnectAccountApi>();

  static ConnectAccountApi get current {
    final o = debugOverride;
    if (o != null) return o;
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) return _mocks[mock] ??= MockConnectAccountApi(mock);
    return _api ??= ApiConnectAccountApi();
  }
}

String _platformName() {
  try {
    return Platform.isIOS ? 'ios' : 'android';
  } catch (_) {
    return 'android';
  }
}

/// Số gửi máy chủ: dạng chuẩn +84… khi hợp lệ, không thì giữ chữ khách gõ (máy chủ tự chuẩn hoá / trả lỗi chung).
String connectAccountPhone(String raw) => connectPhoneE164(raw) ?? raw.trim();

const String _base = '/api/connect/v1';

ConnectAccountProfile parseAccountProfile(Object? raw) {
  final j = asMap(raw);
  return ConnectAccountProfile(
    id: str(j['id']) ?? '',
    displayName: str(j['displayName']) ?? '',
    avatarUrl: str(j['avatarUrl']),
    jobTitle: str(j['jobTitle']),
    phone: str(j['phone']),
    phoneVerified: j['phoneVerified'] == true,
    language: j['language'] == 'en' ? 'en' : 'vi',
    hasPassword: j['hasPassword'] != false,
    createdAt: date(j['createdAt']),
  );
}

ConnectAccountCompany parseAccountCompany(Object? raw) {
  final j = asMap(raw);
  final status = switch (j['status']?.toString()) {
    'blocked' => ConnectAccountCompanyStatus.blocked,
    'left' => ConnectAccountCompanyStatus.left,
    _ => ConnectAccountCompanyStatus.active,
  };
  return ConnectAccountCompany(
    tenantCode: (str(j['tenantCode']) ?? '').toLowerCase(),
    tenantName: str(j['tenantName']) ?? str(j['tenantCode']) ?? '',
    logoUrl: str(j['logoUrl']),
    unread: j['unread'] is num ? (j['unread'] as num).toInt() : 0,
    lastMessagePreview: str(j['lastMessagePreview']),
    lastMessageAt: date(j['lastMessageAt']),
    status: status,
    portalPermissions: [for (final p in asList(j['portalPermissions'])) p.toString()],
    myCompanyName: str(j['myCompanyName']),
    invitedByName: str(asMap(j['inviteTrace'])['invitedByName']),
    accent: str(j['accent']),
  );
}

List<ConnectAccountCompany> parseAccountCompanies(Object? raw) => [
  for (final c in asList(raw))
    if ((str(asMap(c)['tenantCode']) ?? '').isNotEmpty) parseAccountCompany(c),
];

ConnectAccountTerms parseAccountTerms(Object? raw) {
  final j = asMap(raw);
  return ConnectAccountTerms(version: str(j['version']) ?? '', title: str(j['title']) ?? '', body: str(j['body']) ?? '', acceptedVersion: str(j['acceptedVersion']));
}

ConnectAccountPasswordStatus parseAccountPasswordStatus(Object? raw) {
  final j = asMap(raw);
  return ConnectAccountPasswordStatus(
    hasPassword: j['hasPassword'] == true,
    phone: str(j['phone']),
    canResetWithoutCurrent: j['canResetWithoutCurrent'] == true,
    viaCompanySession: j['viaCompanySession'] == true,
  );
}

/// Thẻ doanh nghiệp kèm trong phản hồi tài khoản (`session`, `ConnectAccountLinkResponse.session`): luôn là con của phiên tài khoản.
CustomerSession? _companyOf(Object? raw) {
  if (raw is! Map) return null;
  final s = parseSessionResponse(raw);
  if (s.accessToken.isEmpty || s.tenantCode.isEmpty) return null;
  return s.copyWith(viaAccount: true, joinedConversationId: s.joinedConversationId);
}

/// `ConnectAccountSessionResponse` (thẻ trong thân vì app gửi `x-connect-client: mobile`).
ConnectAccountAuthResult parseAccountSessionResponse(Object? raw) {
  final j = asMap(raw);
  final token = str(j['accessToken']) ?? '';
  if (token.isEmpty) throw const ConnectAccountException(ConnectAccountError.unavailable);
  // Nhắc xác thực email (nếu phản hồi phiên có cờ): dùng khi `account/me` không mang trường này.
  ConnectEmailVerificationHint.readSession(j);
  final profile = parseAccountProfile(j['account']);
  final identity = asMap(j['identity']);
  final id = profile.id.isNotEmpty ? profile.id : (str(identity['id']) ?? '');
  return ConnectAccountAuthResult(
    session: ConnectAccountSession(
      accountId: id,
      displayName: profile.displayName.isNotEmpty ? profile.displayName : (str(identity['displayName']) ?? ''),
      phone: profile.phone,
      accessToken: token,
      refreshToken: str(j['refreshToken']),
      expiresAt: date(j['accessExpiresAt']),
    ),
    profile: profile,
    companies: parseAccountCompanies(j['companies']),
    companySession: _companyOf(j['session']),
  );
}

/// Lỗi máy chủ → lỗi màn hình. Mã `{code}` của W0 thắng; đăng nhập sai gì cũng 401 chung; 401 bằng thẻ tài khoản = phiên hết hạn.
ConnectAccountException mapAccountError(ConnectApiException e, {bool login = false}) {
  if (e.network) return const ConnectAccountException(ConnectAccountError.network);
  final status = e.status ?? 0;
  final message = (e.message ?? '').trim().isEmpty ? null : e.message!.trim();
  switch (e.code) {
    case 'phone_taken':
      return ConnectAccountException(ConnectAccountError.phoneTaken, message: message);
    case 'terms_outdated':
      return ConnectAccountException(ConnectAccountError.termsOutdated, message: message);
    case 'company_already_linked':
      return ConnectAccountException(ConnectAccountError.companyAlreadyLinked, message: message);
    case 'account_already_linked':
      return ConnectAccountException(ConnectAccountError.accountAlreadyLinked, message: message);
    case 'current_password_required':
      return ConnectAccountException(ConnectAccountError.currentPasswordRequired, message: message);
    case 'company_blocked':
      return ConnectAccountException(ConnectAccountError.companyBlocked, message: message);
    case 'account_required':
      return ConnectAccountException(ConnectAccountError.accountRequired, message: message);
    case 'invite_phone_mismatch':
      return ConnectAccountException(ConnectAccountError.invitePhoneMismatch, message: message);
    case 'otp_required':
      return ConnectAccountException(ConnectAccountError.otpRequired, message: message);
    case 'reset_not_allowed':
      return ConnectAccountException(ConnectAccountError.resetNotAllowed, message: message);
    case 'password_required':
      return ConnectAccountException(ConnectAccountError.passwordRequired, message: message);
    case 'signup_closed':
      return ConnectAccountException(ConnectAccountError.signupClosed, message: message);
    case 'signup_limit':
      return ConnectAccountException(ConnectAccountError.signupLimit, message: message);
  }
  if (status == 429) return const ConnectAccountException(ConnectAccountError.rateLimited);
  if (status >= 500) return const ConnectAccountException(ConnectAccountError.unavailable);
  if (status == 401) return ConnectAccountException(login ? ConnectAccountError.invalidCredentials : ConnectAccountError.sessionExpired);
  if (status == 403) return ConnectAccountException(ConnectAccountError.companyBlocked, message: message);
  if (status == 404) return const ConnectAccountException(ConnectAccountError.inviteInvalid);
  return ConnectAccountException(ConnectAccountError.invalid, message: message);
}

class _NoSessionAccess implements ConnectSessionAccess {
  const _NoSessionAccess();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

/// Bản thật: các route `/api/connect/v1/account/*`, `identity/refresh`, `invite-code/resolve` (W0).
class ApiConnectAccountApi implements ConnectAccountApi {
  /// [client] dùng cho mọi lời gọi (test); mặc định: máy khách công khai, và thẻ doanh nghiệp qua [ConnectServices.customerClientFor] (tự làm mới).
  ApiConnectAccountApi({ConnectApiClient? client}) : _client = client;

  final ConnectApiClient? _client;
  ConnectApiClient? _public;

  ConnectApiClient get _anon => _client ?? (_public ??= ConnectApiClient(access: const _NoSessionAccess()));
  ConnectApiClient _company(CustomerSession s) => _client ?? ConnectServices.instance.customerClientFor(s.tenantCode);

  Future<T> _guard<T>(Future<T> Function() body, {bool login = false}) async {
    try {
      return await body();
    } on ConnectApiException catch (e) {
      throw mapAccountError(e, login: login);
    }
  }

  @override
  Future<ConnectAccountAuthResult> login({required String phone, required String password}) => _guard(
    () async => parseAccountSessionResponse(
      await _anon.publicCall('POST', '$_base/account/login', data: {'phone': connectAccountPhone(phone), 'password': password, 'platform': _platformName()}),
    ),
    login: true,
  );

  @override
  Future<ConnectAccountAuthResult> register({
    required String tenantCode,
    required String invitationCode,
    required String displayName,
    required String? phone,
    required String password,
    required String acceptTermsVersion,
    String via = 'link',
    String? otpRequestId,
    String? otpCode,
  }) => _guard(
    () async => parseAccountSessionResponse(
      await _anon.publicCall('POST', '$_base/account/register', data: {
        'tenantCode': tenantCode,
        'invitationCode': invitationCode,
        'displayName': displayName.trim(),
        if (phone != null) 'phone': connectAccountPhone(phone),
        'password': password,
        'acceptTermsVersion': acceptTermsVersion,
        'via': via,
        'platform': _platformName(),
        if (otpRequestId != null) 'otpRequestId': otpRequestId,
        if (otpCode != null) 'otpCode': otpCode.trim(),
      }),
    ),
  );

  @override
  Future<ConnectInvitePhoneCheck> invitePhone({required String tenantCode, required String invitationCode, String? phone}) => _guard(() async {
    final j = asMap(await _anon.publicCall('POST', '$_base/account/invite/phone', data: {
      'tenantCode': tenantCode,
      'invitationCode': invitationCode,
      if (phone != null) 'phone': connectAccountPhone(phone),
    }));
    return ConnectInvitePhoneCheck(
      phoneMasked: str(j['phoneMasked']) ?? '',
      fixed: j['fixed'] == true,
      hasAccount: j['hasAccount'] == true,
      otpRequired: j['otpRequired'] == true,
      canReset: j['canReset'] == true,
      signupBlocked: j['hasAccount'] == true ? null : str(j['signupBlocked']),
    );
  });

  @override
  Future<ConnectAccountAuthResult> inviteLogin({required String tenantCode, required String invitationCode, String? phone, required String password, String via = 'link'}) => _guard(
    () async => parseAccountSessionResponse(
      await _anon.publicCall('POST', '$_base/account/invite/login', data: {
        'tenantCode': tenantCode,
        'invitationCode': invitationCode,
        if (phone != null) 'phone': connectAccountPhone(phone),
        'password': password,
        'via': via,
        'platform': _platformName(),
      }),
    ),
    login: true,
  );

  @override
  Future<ConnectAccountAuthResult> inviteResetPassword({required String tenantCode, required String invitationCode, required String newPassword}) => _guard(
    () async => parseAccountSessionResponse(
      await _anon.publicCall('POST', '$_base/account/invite/reset-password', data: {
        'tenantCode': tenantCode,
        'invitationCode': invitationCode,
        'newPassword': newPassword,
        'platform': _platformName(),
      }),
    ),
  );

  @override
  Future<String> requestInviteOtp({required String tenantCode, required String invitationCode, String? phone}) => _guard(() async {
    final j = asMap(await _anon.publicCall('POST', '$_base/auth/otp/request', data: {
      'tenantCode': tenantCode,
      'invitationCode': invitationCode,
      if (phone != null) 'phone': connectAccountPhone(phone),
    }));
    final id = str(j['requestId']);
    if (id == null) throw const ConnectAccountException(ConnectAccountError.unavailable);
    return id;
  });

  @override
  Future<ConnectAccountTerms> currentTerms() => _guard(() async => parseAccountTerms(await _anon.publicCall('GET', '$_base/account/terms/current')));

  @override
  Future<String> resolveInviteCode(String code) => _guard(() async {
    final path = str(asMap(await _anon.publicCall('POST', '$_base/invite-code/resolve', data: {'code': code}))['path']);
    if (path == null) throw const ConnectAccountException(ConnectAccountError.inviteInvalid);
    return path;
  });

  @override
  Future<ConnectAccountSession?> refresh(ConnectAccountSession session) async {
    final rt = session.refreshToken;
    if (rt == null || rt.isEmpty) return null;
    try {
      final j = asMap(await _anon.publicCall('POST', '$_base/identity/refresh', data: {'refreshToken': rt}));
      final token = str(j['accessToken']) ?? '';
      if (token.isEmpty) return null;
      final identity = asMap(j['identity']);
      return session.copyWith(
        accessToken: token,
        refreshToken: str(j['refreshToken']) ?? rt,
        expiresAt: date(j['accessExpiresAt']),
        displayName: str(identity['displayName']),
      );
    } on ConnectApiException catch (e) {
      // Máy chủ trục trặc / mất mạng: KHÔNG bỏ phiên (lần sau thử lại). Chỉ thẻ bị từ chối mới là hết phiên.
      if (e.network) throw const ConnectAccountException(ConnectAccountError.network);
      if ((e.status ?? 0) >= 500 || e.status == 429) throw const ConnectAccountException(ConnectAccountError.unavailable);
      return null;
    }
  }

  @override
  Future<ConnectAccountAuthResult> claim(
    CustomerSession company, {
    required String phone,
    required String password,
    String? displayName,
    String acceptTermsVersion = '',
    bool existing = false,
  }) => _guard(
    () async => parseAccountSessionResponse(
      await _company(company).call('POST', '$_base/account/claim', session: company, data: {
        'phone': connectAccountPhone(phone),
        'password': password,
        if ((displayName ?? '').trim().isNotEmpty) 'displayName': displayName!.trim(),
        'acceptTermsVersion': acceptTermsVersion,
        if (existing) 'existing': true,
      }),
    ),
    // Đăng nhập tài khoản có sẵn sai mật khẩu: 401 chung như ô đăng nhập.
    login: existing,
  );

  @override
  Future<bool?> companyHasAccount(CustomerSession company) async {
    try {
      final v = asMap(await _company(company).call('GET', '$_base/me', session: company))['hasAccount'];
      return v is bool ? v : null;
    } on ConnectApiException {
      return null;
    }
  }

  @override
  Future<({bool? hasAccount, bool? hasPassword})> companyAccountState(CustomerSession company) async {
    try {
      final j = asMap(await _company(company).call('GET', '$_base/me', session: company));
      final a = j['hasAccount'];
      final p = j['hasPassword'];
      return (hasAccount: a is bool ? a : null, hasPassword: p is bool ? p : null);
    } on ConnectApiException {
      return (hasAccount: null, hasPassword: null);
    }
  }

  @override
  Future<({List<ConnectAccountCompany> companies, CustomerSession session})> link(String accessToken, {required String tenantCode, required String invitationCode, String via = 'link'}) =>
      _guard(() async {
        final j = asMap(await _anon.withToken('POST', '$_base/account/link', accessToken, data: {'tenantCode': tenantCode, 'invitationCode': invitationCode, 'via': via}));
        final session = _companyOf(j['session']);
        if (session == null) throw const ConnectAccountException(ConnectAccountError.unavailable);
        return (companies: parseAccountCompanies(j['companies']), session: session);
      });

  @override
  Future<ConnectAccountMe> me(String accessToken) => _guard(() async {
    final j = asMap(await _anon.withToken('GET', '$_base/account/me', accessToken));
    return ConnectAccountMe(
      profile: parseAccountProfile(j['account']),
      companies: parseAccountCompanies(j['companies']),
      terms: j['terms'] is Map ? parseAccountTerms(j['terms']) : null,
      canResetPasswordWithoutCurrent: j['canResetPasswordWithoutCurrent'] == true,
      personalEnabled: j['personalEnabled'] == true,
    );
  });

  @override
  Future<List<ConnectAccountCompany>> companies(String accessToken) =>
      _guard(() async => parseAccountCompanies(asMap(await _anon.withToken('GET', '$_base/account/companies', accessToken))['companies']));

  @override
  Future<CustomerSession> companyToken(String accessToken, String tenantCode) => _guard(() async {
    final s = _companyOf(await _anon.withToken('POST', '$_base/account/companies/${Uri.encodeComponent(tenantCode)}/token', accessToken));
    if (s == null) throw const ConnectAccountException(ConnectAccountError.unavailable);
    return s;
  });

  @override
  Future<void> leaveCompany(String accessToken, String tenantCode) =>
      _guard(() => _anon.withToken('POST', '$_base/account/companies/${Uri.encodeComponent(tenantCode)}/leave', accessToken));

  @override
  Future<void> logout(String accessToken) => _guard(() => _anon.withToken('POST', '$_base/account/logout', accessToken));

  @override
  Future<void> setBiometric(String accessToken, {required bool enabled, String? deviceLabel}) => _guard(
    () => _anon.withToken('PUT', '$_base/account/biometric', accessToken, data: {'enabled': enabled, if ((deviceLabel ?? '').trim().isNotEmpty) 'deviceLabel': deviceLabel!.trim()}),
  );

  @override
  Future<ConnectAccountPasswordStatus> passwordStatus({String? accessToken, CustomerSession? company}) => _guard(() async {
    if (accessToken != null) return parseAccountPasswordStatus(await _anon.withToken('GET', '$_base/account/password', accessToken));
    if (company == null) throw const ConnectAccountException(ConnectAccountError.sessionExpired);
    return parseAccountPasswordStatus(await _company(company).call('GET', '$_base/account/password', session: company));
  });

  @override
  Future<ConnectAccountPasswordStatus> setPassword({String? accessToken, CustomerSession? company, required String newPassword, String? currentPassword}) => _guard(() async {
    final data = {'newPassword': newPassword, if ((currentPassword ?? '').isNotEmpty) 'currentPassword': currentPassword};
    if (accessToken != null) return parseAccountPasswordStatus(await _anon.withToken('PUT', '$_base/account/password', accessToken, data: data));
    if (company == null) throw const ConnectAccountException(ConnectAccountError.sessionExpired);
    return parseAccountPasswordStatus(await _company(company).call('PUT', '$_base/account/password', session: company, data: data));
  });
}

/// Một tài khoản của bản giả.
class MockAccount {
  MockAccount({required this.id, required this.phone, required this.password, required this.displayName});
  final String id;
  String phone;
  String password;
  String displayName;
  final Set<String> companies = {};
  bool biometric = false;
}

/// Bản giả (dev, chế độ mock, test): tài khoản trong bộ nhớ, thẻ doanh nghiệp lấy từ [MockConnectBackend].
class MockConnectAccountApi implements ConnectAccountApi {
  MockConnectAccountApi(this.backend);
  final MockConnectBackend backend;

  /// Số (+84…) → tài khoản.
  final Map<String, MockAccount> accounts = {};
  final Map<String, String> _access = {};
  final Map<String, String> _refresh = {};

  /// `tenantCode|accountId` của tài khoản khách doanh nghiệp đã nối với một tài khoản chung (claim / đăng ký / liên kết).
  final Map<String, String> linkedCompanyAccounts = {};

  /// Lời mời cá nhân gắn sẵn số (mã mời → +84…): dùng chung với trang mời của [backend].
  Map<String, String> get invitePhones => backend.invitePhones;

  /// Lời mời "link vào lại" cho đúng tài khoản (mã mời → id tài khoản): "Quên mật khẩu" đặt lại được.
  final Map<String, String> resetInvites = {};

  /// Bật OTP giả (nền tảng bật Zalo OA): đăng ký phải kèm mã [otpCodeForTest].
  bool otpRequired = false;

  /// Chặn tạo tài khoản mới giả (`signup_closed` / `signup_limit`): `invite/phone` báo, `register` trả 403.
  String? signupBlocked;
  static const String otpCodeForTest = '123456';

  /// Mã ngắn → đường dẫn cổng.
  final Map<String, String> shortCodes = {'ABC-7K2Q': '/demo/moi/KH-ANH'};
  String termsVersion = '2026-12-23';

  /// Nhật ký lời gọi ('login', 'register', 'refresh', 'companyToken:demo'...).
  final List<String> calls = [];

  /// Thẻ truy cập bị coi là hết hạn ngay (giả lập 401 để kiểm tra làm mới).
  final Set<String> expiredAccess = {};
  int _n = 0;

  MockAccount createAccount({required String phone, required String password, String displayName = 'Khách'}) {
    final p = connectPhoneE164(phone) ?? phone;
    return accounts[p] = MockAccount(id: 'acct-${++_n}', phone: p, password: password, displayName: displayName);
  }

  ConnectAccountProfile _profile(MockAccount a) => ConnectAccountProfile(id: a.id, displayName: a.displayName, phone: a.phone);

  List<ConnectAccountCompany> _companies(MockAccount a) => [
    for (final code in a.companies)
      if (backend.tenants[code] != null) ConnectAccountCompany(tenantCode: code, tenantName: backend.tenants[code]!.info.name, unread: backend.unreadOf(code)),
  ];

  ConnectAccountSession _open(MockAccount a) {
    final access = 'mock-cid1-${a.id}-${++_n}';
    final refresh = 'mock-idr1-${a.id}-$_n';
    _access[access] = a.id;
    _refresh[refresh] = a.id;
    return ConnectAccountSession(accountId: a.id, displayName: a.displayName, phone: a.phone, accessToken: access, refreshToken: refresh, expiresAt: DateTime.now().add(const Duration(minutes: 15)));
  }

  MockAccount _byToken(String token) {
    final id = _access[token];
    if (id == null || expiredAccess.contains(token)) throw const ConnectAccountException(ConnectAccountError.sessionExpired);
    return accounts.values.firstWhere((a) => a.id == id);
  }

  CustomerSession _companySession(MockAccount a, String code, {String? joined}) {
    final t = backend.tenant(code);
    return CustomerSession(
      accountId: t.meId,
      displayName: a.displayName,
      tenantCode: code,
      tenantName: t.info.name,
      accessToken: 'mock-cx1-$code-${++_n}',
      joinedConversationId: joined,
      viaAccount: true,
    );
  }

  ConnectAccountAuthResult _result(MockAccount a, {CustomerSession? company}) =>
      ConnectAccountAuthResult(session: _open(a), profile: _profile(a), companies: _companies(a), companySession: company);

  Future<T> _run<T>(String name, T Function() body) => backend.run('account.$name', () {
    calls.add(name);
    return body();
  });

  MockAccount _check(String phone, String password) {
    final a = accounts[connectPhoneE164(phone) ?? phone];
    if (a == null || a.password != password) throw const ConnectAccountException(ConnectAccountError.invalidCredentials);
    return a;
  }

  @override
  Future<ConnectAccountAuthResult> login({required String phone, required String password}) => _run('login', () => _result(_check(phone, password)));

  @override
  Future<ConnectAccountAuthResult> register({
    required String tenantCode,
    required String invitationCode,
    required String displayName,
    required String? phone,
    required String password,
    required String acceptTermsVersion,
    String via = 'link',
    String? otpRequestId,
    String? otpCode,
  }) async {
    calls.add('register');
    final fixed = invitePhones[invitationCode];
    final typed = phone == null ? null : connectPhoneE164(phone);
    if (fixed != null && typed != null && typed != fixed) throw const ConnectAccountException(ConnectAccountError.invitePhoneMismatch);
    final p = fixed ?? typed;
    if (p == null || password.length < kConnectPasswordMinLength) throw const ConnectAccountException(ConnectAccountError.invalid);
    if (accounts.containsKey(p)) throw const ConnectAccountException(ConnectAccountError.phoneTaken);
    final blocked = signupBlocked;
    if (blocked != null) {
      throw ConnectAccountException(blocked == 'signup_limit' ? ConnectAccountError.signupLimit : ConnectAccountError.signupClosed, message: connectSignupBlockedText(blocked));
    }
    if (acceptTermsVersion != termsVersion) throw const ConnectAccountException(ConnectAccountError.termsOutdated);
    if (otpRequired && (otpRequestId == null || otpCode?.trim() != otpCodeForTest)) throw const ConnectAccountException(ConnectAccountError.otpRequired);
    CustomerSession joined;
    try {
      joined = await MockConnectAuthRepository(backend).startWithInvite(tenantCode: tenantCode, inviteCode: invitationCode, displayName: displayName);
    } on ConnectAuthException {
      throw const ConnectAccountException(ConnectAccountError.inviteInvalid);
    }
    final a = createAccount(phone: p, password: password, displayName: displayName.trim());
    a.companies.add(joined.tenantCode);
    linkedCompanyAccounts['${joined.tenantCode}|${joined.accountId}'] = a.id;
    return _result(a, company: joined.copyWith(viaAccount: true, joinedConversationId: joined.joinedConversationId));
  }


  void _checkInvite(String tenantCode, String invitationCode) {
    final code = tenantCode.toLowerCase();
    final isOrg = invitationCode == 'ORG1';
    if (backend.tenants[code] == null || (!isOrg && backend.inviteTenant[invitationCode] != code)) throw const ConnectAccountException(ConnectAccountError.inviteInvalid);
  }

  String _phoneFor(String invitationCode, String? phone) {
    final fixed = invitePhones[invitationCode];
    final typed = phone == null ? null : connectPhoneE164(phone);
    if (fixed != null) {
      if (typed != null && typed != fixed) throw const ConnectAccountException(ConnectAccountError.invitePhoneMismatch);
      return fixed;
    }
    if (typed == null) throw const ConnectAccountException(ConnectAccountError.invalid);
    return typed;
  }

  @override
  Future<ConnectInvitePhoneCheck> invitePhone({required String tenantCode, required String invitationCode, String? phone}) => _run('invitePhone', () {
    _checkInvite(tenantCode, invitationCode);
    final p = _phoneFor(invitationCode, phone);
    final a = accounts[p];
    return ConnectInvitePhoneCheck(
      phoneMasked: connectMaskPhone(p),
      fixed: invitePhones.containsKey(invitationCode),
      hasAccount: a != null,
      otpRequired: a == null && otpRequired,
      canReset: a != null && resetInvites[invitationCode] == a.id,
      signupBlocked: a == null ? signupBlocked : null,
    );
  });

  @override
  Future<ConnectAccountAuthResult> inviteLogin({required String tenantCode, required String invitationCode, String? phone, required String password, String via = 'link'}) async {
    final a = await _run('inviteLogin', () {
      _checkInvite(tenantCode, invitationCode);
      return _check(_phoneFor(invitationCode, phone), password);
    });
    final code = tenantCode.toLowerCase();
    a.companies.add(code);
    final t = backend.tenant(code);
    final direct = t.conversations.values.where((c) => !c.isGroup).map((c) => c.id).firstOrNull;
    return _result(a, company: _companySession(a, code, joined: direct));
  }

  @override
  Future<ConnectAccountAuthResult> inviteResetPassword({required String tenantCode, required String invitationCode, required String newPassword}) async {
    final a = await _run('inviteReset', () {
      _checkInvite(tenantCode, invitationCode);
      final id = resetInvites[invitationCode];
      final a = id == null ? null : accounts.values.where((x) => x.id == id).firstOrNull;
      if (a == null) throw const ConnectAccountException(ConnectAccountError.resetNotAllowed);
      if (newPassword.length < kConnectPasswordMinLength) throw const ConnectAccountException(ConnectAccountError.invalid);
      a.password = newPassword;
      revokeAll(a.id);
      resetInvites.remove(invitationCode);
      return a;
    });
    final code = tenantCode.toLowerCase();
    a.companies.add(code);
    return _result(a, company: _companySession(a, code));
  }

  @override
  Future<String> requestInviteOtp({required String tenantCode, required String invitationCode, String? phone}) => _run('inviteOtp', () {
    _checkInvite(tenantCode, invitationCode);
    _phoneFor(invitationCode, phone);
    return 'otp-${++_n}';
  });

  @override
  Future<ConnectAccountTerms> currentTerms() => _run(
    'terms',
    () => ConnectAccountTerms(version: termsVersion, title: 'Thoả thuận ứng dụng ERP Connect', body: '1. Tài khoản: bạn dùng số điện thoại và mật khẩu của mình để đăng nhập.'),
  );

  @override
  Future<String> resolveInviteCode(String code) => _run('resolve', () {
    final path = shortCodes[normalizeInviteShortCode(code) ?? code];
    if (path == null) throw const ConnectAccountException(ConnectAccountError.inviteInvalid);
    return path;
  });

  @override
  Future<ConnectAccountSession?> refresh(ConnectAccountSession session) => _run('refresh', () {
    final id = _refresh.remove(session.refreshToken ?? '');
    if (id == null) return null;
    final a = accounts.values.firstWhere((x) => x.id == id);
    return _open(a).copyWith(biometric: session.biometric);
  });

  /// Thu hồi mọi thẻ của tài khoản (giả lập đổi mật khẩu ở máy khác / đăng xuất từ xa).
  void revokeAll(String accountId) {
    _access.removeWhere((_, v) => v == accountId);
    _refresh.removeWhere((_, v) => v == accountId);
  }

  @override
  Future<ConnectAccountAuthResult> claim(
    CustomerSession company, {
    required String phone,
    required String password,
    String? displayName,
    String acceptTermsVersion = '',
    bool existing = false,
  }) => _run('claim', () {
    final key = '${company.tenantCode}|${company.accountId}';
    if (linkedCompanyAccounts.containsKey(key)) throw const ConnectAccountException(ConnectAccountError.accountAlreadyLinked);
    MockAccount a;
    if (existing) {
      a = _check(phone, password);
      if (a.companies.contains(company.tenantCode)) throw const ConnectAccountException(ConnectAccountError.companyAlreadyLinked);
    } else {
      final p = connectPhoneE164(phone);
      if (p == null || password.length < kConnectPasswordMinLength) throw const ConnectAccountException(ConnectAccountError.invalid);
      if (accounts.containsKey(p)) throw const ConnectAccountException(ConnectAccountError.phoneTaken);
      if (acceptTermsVersion != termsVersion) throw const ConnectAccountException(ConnectAccountError.termsOutdated);
      a = createAccount(phone: p, password: password, displayName: (displayName ?? '').trim().isEmpty ? company.displayName : displayName!.trim());
    }
    a.companies.add(company.tenantCode);
    linkedCompanyAccounts[key] = a.id;
    return _result(a);
  });

  @override
  Future<bool?> companyHasAccount(CustomerSession company) =>
      _run('hasAccount', () => company.viaAccount || linkedCompanyAccounts.containsKey('${company.tenantCode}|${company.accountId}'));

  /// `tenantCode|accountId` của khách đã gắn tài khoản nhưng tài khoản CHƯA có mật khẩu (danh tính OTP cũ) — kiểm thử màn "Đặt mật khẩu để tiếp tục".
  final Set<String> passwordlessCompanyAccounts = {};

  @override
  Future<({bool? hasAccount, bool? hasPassword})> companyAccountState(CustomerSession company) => _run('accountState', () {
    final key = '${company.tenantCode}|${company.accountId}';
    final has = company.viaAccount || linkedCompanyAccounts.containsKey(key) || passwordlessCompanyAccounts.contains(key);
    return (hasAccount: has, hasPassword: has && !passwordlessCompanyAccounts.contains(key));
  });

  @override
  Future<({List<ConnectAccountCompany> companies, CustomerSession session})> link(String accessToken, {required String tenantCode, required String invitationCode, String via = 'link'}) async {
    final a = await _run('link', () => _byToken(accessToken));
    final code = tenantCode.toLowerCase();
    final isOrg = invitationCode == 'ORG1';
    if (backend.tenants[code] == null || (!isOrg && backend.inviteTenant[invitationCode] != code)) throw const ConnectAccountException(ConnectAccountError.inviteInvalid);
    a.companies.add(code);
    final t = backend.tenant(code);
    final direct = t.conversations.values.where((c) => !c.isGroup).map((c) => c.id).firstOrNull;
    return (companies: _companies(a), session: _companySession(a, code, joined: direct));
  }

  @override
  Future<ConnectAccountMe> me(String accessToken) => _run('me', () {
    final a = _byToken(accessToken);
    return ConnectAccountMe(profile: _profile(a), companies: _companies(a));
  });

  @override
  Future<List<ConnectAccountCompany>> companies(String accessToken) => _run('companies', () => _companies(_byToken(accessToken)));

  @override
  Future<CustomerSession> companyToken(String accessToken, String tenantCode) => _run('companyToken:$tenantCode', () {
    final a = _byToken(accessToken);
    if (!a.companies.contains(tenantCode) || backend.tenants[tenantCode] == null) throw const ConnectAccountException(ConnectAccountError.companyBlocked);
    return _companySession(a, tenantCode);
  });

  @override
  Future<void> leaveCompany(String accessToken, String tenantCode) => _run('leave:$tenantCode', () {
    _byToken(accessToken).companies.remove(tenantCode);
  });

  @override
  Future<void> logout(String accessToken) => _run('logout', () {
    final id = _access[accessToken];
    if (id != null) revokeAll(id);
  });

  @override
  Future<void> setBiometric(String accessToken, {required bool enabled, String? deviceLabel}) => _run('biometric:$enabled', () {
    _byToken(accessToken).biometric = enabled;
  });

  @override
  Future<ConnectAccountPasswordStatus> passwordStatus({String? accessToken, CustomerSession? company}) => _run('password.status', () {
    if (accessToken != null) {
      final a = _byToken(accessToken);
      return ConnectAccountPasswordStatus(hasPassword: true, phone: a.phone);
    }
    if (company != null && passwordlessCompanyAccounts.contains('${company.tenantCode}|${company.accountId}')) {
      return const ConnectAccountPasswordStatus(hasPassword: false, viaCompanySession: true);
    }
    return const ConnectAccountPasswordStatus(hasPassword: true, canResetWithoutCurrent: true, viaCompanySession: true);
  });

  @override
  Future<ConnectAccountPasswordStatus> setPassword({String? accessToken, CustomerSession? company, required String newPassword, String? currentPassword}) =>
      _run('password.set', () {
        if (newPassword.length < kConnectPasswordMinLength) throw const ConnectAccountException(ConnectAccountError.invalid);
        if (accessToken != null) {
          final a = _byToken(accessToken);
          if (currentPassword != a.password) throw const ConnectAccountException(ConnectAccountError.currentPasswordRequired);
          a.password = newPassword;
          return ConnectAccountPasswordStatus(hasPassword: true, phone: a.phone);
        }
        if (company != null) passwordlessCompanyAccounts.remove('${company.tenantCode}|${company.accountId}');
        return const ConnectAccountPasswordStatus(hasPassword: true, canResetWithoutCurrent: true, viaCompanySession: true);
      });
}
