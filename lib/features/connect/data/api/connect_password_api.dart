import 'dart:io' show Platform;

import '../../domain/connect_models.dart';
import '../../domain/connect_password.dart';
import '../../domain/connect_phone.dart';
import '../connect_services.dart';
import '../mock/mock_connect_backend.dart';
import 'connect_api_client.dart';
import 'connect_http.dart';
import 'connect_parsers.dart';

/// Chọn bản API mật khẩu theo chế độ của [ConnectServices] (mock ở dev/test, thật ở production). Test gán [debugOverride].
class ConnectPasswordApis {
  ConnectPasswordApis._();

  static ConnectPasswordApi? debugOverride;
  static ApiConnectPasswordApi? _api;
  static final Expando<MockConnectPasswordApi> _mocks = Expando<MockConnectPasswordApi>();

  static ConnectPasswordApi get current {
    final o = debugOverride;
    if (o != null) return o;
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) return _mocks[mock] ??= MockConnectPasswordApi(mock);
    return _api ??= ApiConnectPasswordApi();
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
String connectPasswordPhone(String raw) => connectPhoneE164(raw) ?? raw.trim();

ConnectPasswordStatus parsePasswordStatus(Object? raw) {
  final j = asMap(raw);
  return ConnectPasswordStatus(
    hasPassword: j['hasPassword'] == true,
    loginPhone: str(j['loginPhone']),
    suggestedPhone: str(j['suggestedPhone']),
    canResetWithoutCurrent: j['canResetWithoutCurrent'] == true,
  );
}

/// `CustomerPasswordLoginResponse`: `ok` kèm phiên như lối vào bằng link, hoặc `choose` kèm danh sách doanh nghiệp.
ConnectPasswordLoginResult parsePasswordLogin(Object? raw) {
  final j = asMap(raw);
  switch (j['status']?.toString()) {
    case 'ok':
      final s = parseSessionResponse(j['session']);
      if (s.accessToken.isEmpty) throw const ConnectPasswordException(ConnectPasswordError.unavailable);
      final code = s.tenantCode.isNotEmpty ? s.tenantCode : (str(j['tenantCode']) ?? '').toLowerCase();
      if (code.isEmpty) throw const ConnectPasswordException(ConnectPasswordError.unavailable);
      return ConnectPasswordLoginOk(s.tenantCode == code
          ? s
          : CustomerSession(
              accountId: s.accountId,
              displayName: s.displayName,
              tenantCode: code,
              tenantName: s.tenantName,
              accessToken: s.accessToken,
              refreshToken: s.refreshToken,
              expiresAt: s.expiresAt,
              verified: s.verified,
              logoUrl: s.logoUrl,
              joinedConversationId: s.joinedConversationId,
            ));
    case 'choose':
      final tenants = [
        for (final t in asList(j['tenants']))
          if ((str(asMap(t)['tenantCode']) ?? '').isNotEmpty)
            ConnectTenantChoice(tenantCode: str(asMap(t)['tenantCode'])!.toLowerCase(), tenantName: str(asMap(t)['tenantName']) ?? str(asMap(t)['tenantCode'])!),
      ];
      if (tenants.isEmpty) throw const ConnectPasswordException(ConnectPasswordError.invalidCredentials);
      return ConnectPasswordLoginChoose(tenants);
    default:
      throw const ConnectPasswordException(ConnectPasswordError.unavailable);
  }
}

/// Lỗi máy chủ -> lỗi màn hình.
/// - Đăng nhập (`POST auth/password`): MỌI thất bại là 401 chung (không lộ số nào có tài khoản), 429 khi quá nhanh, 5xx khi chưa sẵn sàng.
/// - Đặt/đổi (`PUT me/password`): 400 kèm câu (mật khẩu ngắn/dài, số không hợp lệ, thiếu số, THIẾU hoặc SAI mật khẩu hiện tại), 409 số đã
///   dùng cho tài khoản khác, 429, 503 (DB doanh nghiệp chưa cập nhật). 401 ở đây là PHIÊN hết hạn (đã thử làm mới), không phải sai mật khẩu.
ConnectPasswordException _mapped(ConnectApiException e, {required bool login}) {
  if (e.network) return const ConnectPasswordException(ConnectPasswordError.network);
  final status = e.status ?? 0;
  final message = (e.message ?? '').trim().isEmpty ? null : e.message!.trim();
  if (status == 429) return const ConnectPasswordException(ConnectPasswordError.rateLimited);
  if (status >= 500) return ConnectPasswordException(ConnectPasswordError.unavailable, message: login || status != 503 ? null : message);
  if (login) return const ConnectPasswordException(ConnectPasswordError.invalidCredentials);
  if (status == 409) return ConnectPasswordException(ConnectPasswordError.phoneTaken, message: message);
  if (status == 400 && message == 'Mật khẩu hiện tại không đúng.') return ConnectPasswordException(ConnectPasswordError.wrongCurrent, message: message);
  if (status == 401) return ConnectPasswordException(ConnectPasswordError.unavailable, message: message);
  return ConnectPasswordException(ConnectPasswordError.invalid, message: message);
}

/// Bản thật: `/api/connect/v1/me/password` (Bearer thẻ doanh nghiệp, tự làm mới khi 401) và `/api/connect/v1/auth/password` (công khai).
class ApiConnectPasswordApi implements ConnectPasswordApi {
  /// [client] dùng cho mọi lời gọi (test); mặc định thẻ của đúng doanh nghiệp qua [ConnectServices.customerClientFor].
  ApiConnectPasswordApi({ConnectApiClient? client}) : _client = client;

  final ConnectApiClient? _client;
  ConnectApiClient? _public;

  ConnectApiClient _for(CustomerSession s) => _client ?? ConnectServices.instance.customerClientFor(s.tenantCode);
  ConnectApiClient get _anon => _client ?? (_public ??= ConnectApiClient(access: const _NoSessionAccess()));

  @override
  Future<ConnectPasswordStatus> status(CustomerSession session) async {
    try {
      return parsePasswordStatus(await _for(session).call('GET', '/api/connect/v1/me/password', session: session));
    } on ConnectApiException catch (e) {
      throw _mapped(e, login: false);
    }
  }

  @override
  Future<ConnectPasswordStatus> setPassword(CustomerSession session, {String? phone, required String newPassword, String? currentPassword}) async {
    try {
      final j = await _for(session).call('PUT', '/api/connect/v1/me/password', session: session, data: {
        if ((phone ?? '').trim().isNotEmpty) 'phone': connectPasswordPhone(phone!),
        'newPassword': newPassword,
        if ((currentPassword ?? '').isNotEmpty) 'currentPassword': currentPassword,
      });
      return parsePasswordStatus(j);
    } on ConnectApiException catch (e) {
      throw _mapped(e, login: false);
    }
  }

  @override
  Future<ConnectPasswordLoginResult> login({required String phone, required String password, String? tenantCode}) async {
    try {
      final j = await _anon.publicCall('POST', '/api/connect/v1/auth/password', data: {
        'phone': connectPasswordPhone(phone),
        'password': password,
        if ((tenantCode ?? '').isNotEmpty) 'tenantCode': tenantCode,
        'platform': _platformName(),
      });
      return parsePasswordLogin(j);
    } on ConnectApiException catch (e) {
      throw _mapped(e, login: true);
    }
  }
}

class _NoSessionAccess implements ConnectSessionAccess {
  const _NoSessionAccess();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

/// Bản giả (dev/test, chế độ mock): nhớ mật khẩu trong bộ nhớ theo từng tài khoản của từng doanh nghiệp.
class MockConnectPasswordApi implements ConnectPasswordApi {
  MockConnectPasswordApi(this.backend);
  final MockConnectBackend backend;

  /// `tenantCode|accountId` -> số đăng nhập, mật khẩu, thẻ mẫu để cấp lại khi đăng nhập.
  final Map<String, ({String phone, String password, CustomerSession session})> accounts = {};

  /// Thẻ cấp bằng đăng nhập mật khẩu: đổi mật khẩu phải nhập mật khẩu cũ (thẻ vào bằng link/QR thì không).
  final Set<String> passwordTokens = {};
  int _n = 0;

  static String _key(CustomerSession s) => '${s.tenantCode}|${s.accountId}';

  @override
  Future<ConnectPasswordStatus> status(CustomerSession session) => backend.run('password.status', () {
    final a = accounts[_key(session)];
    return ConnectPasswordStatus(
      hasPassword: a != null,
      loginPhone: a?.phone,
      suggestedPhone: a == null ? '+84901234567' : null,
      canResetWithoutCurrent: !passwordTokens.contains(session.accessToken),
    );
  });

  @override
  Future<ConnectPasswordStatus> setPassword(CustomerSession session, {String? phone, required String newPassword, String? currentPassword}) async {
    final st = await status(session);
    return backend.run('password.set', () {
      final prev = accounts[_key(session)];
      final p = connectPhoneE164((phone ?? '').trim().isEmpty ? (prev?.phone ?? '') : phone!);
      if (p == null || newPassword.length < kConnectPasswordMinLength || newPassword.length > kConnectPasswordMaxLength) {
        throw const ConnectPasswordException(ConnectPasswordError.invalid);
      }
      if (st.needsCurrent && currentPassword != prev?.password) throw const ConnectPasswordException(ConnectPasswordError.wrongCurrent);
      final taken = accounts.entries.any((e) => e.key != _key(session) && e.value.session.tenantCode == session.tenantCode && e.value.phone == p);
      if (taken) throw const ConnectPasswordException(ConnectPasswordError.phoneTaken);
      accounts[_key(session)] = (phone: p, password: newPassword, session: session);
      return ConnectPasswordStatus(hasPassword: true, loginPhone: p, canResetWithoutCurrent: st.canResetWithoutCurrent);
    });
  }

  @override
  Future<ConnectPasswordLoginResult> login({required String phone, required String password, String? tenantCode}) => backend.run('password.login', () {
    final p = connectPhoneE164(phone);
    final matches = [
      for (final a in accounts.values)
        if (a.phone == p && a.password == password && (tenantCode == null || a.session.tenantCode == tenantCode)) a,
    ];
    if (matches.isEmpty) throw const ConnectPasswordException(ConnectPasswordError.invalidCredentials);
    if (matches.length > 1) {
      return ConnectPasswordLoginChoose([for (final a in matches) ConnectTenantChoice(tenantCode: a.session.tenantCode, tenantName: a.session.tenantName)]);
    }
    final s = matches.single.session.copyWith(accessToken: 'mock-pw-${matches.single.session.tenantCode}-${++_n}');
    passwordTokens.add(s.accessToken);
    return ConnectPasswordLoginOk(s);
  });
}
