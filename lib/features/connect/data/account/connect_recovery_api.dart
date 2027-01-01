import '../../../../core/utils/vn_phone.dart';
import '../../domain/connect_models.dart';
import '../api/connect_api_client.dart';
import '../api/connect_http.dart';
import '../connect_services.dart';
import 'connect_account_gateway.dart';

/// EMAIL KHÔI PHỤC của KHÁCH (thay xác thực số điện thoại; docs/connect-chat-nhu-zalo.md mục 6):
/// - đã đăng nhập (thẻ tài khoản): `POST account/email/start {email}` → mã 6 số gửi tới email; `POST account/email/verify {requestId, code}`;
/// - công khai: quên mật khẩu `POST account/forgot/start {phone, email}` (luôn 200, không khớp thì không gửi thư) → `POST account/forgot/complete
///   {requestId, code, newPassword}`.
/// Máy chủ cũ chưa có (404) → [ConnectRecoveryError.unsupported] (giao diện về lời nhắc cũ).

/// Phiếu mã vừa gửi.
class ConnectEmailTicket {
  const ConnectEmailTicket({required this.requestId, this.maskedEmail, this.expiresInSeconds = 600, this.resendAfterSeconds = 60});
  final String requestId;
  final String? maskedEmail;
  final int expiresInSeconds;
  final int resendAfterSeconds;

  static ConnectEmailTicket? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['requestId']);
    if (id == null) return null;
    int sec(Object? v, int fallback) => v is num && v >= 0 ? v.toInt() : fallback;
    return ConnectEmailTicket(
      requestId: id,
      maskedEmail: str(j['maskedEmail']),
      expiresInSeconds: sec(j['expiresInSeconds'], 600),
      resendAfterSeconds: sec(j['resendAfterSeconds'], 60),
    );
  }
}

enum ConnectRecoveryError {
  invalidCode,
  expired,
  tooMany,
  invalidEmail,
  invalidPhone,
  invalidPassword,
  mailNotConfigured,
  rateLimited,
  network,
  unsupported,
  sessionExpired,
  other,
}

class ConnectRecoveryException implements Exception {
  const ConnectRecoveryException(this.error, {this.message});
  final ConnectRecoveryError error;

  /// Câu máy chủ (nếu có).
  final String? message;

  /// Câu ngắn cho người dùng.
  String get text => switch (error) {
    ConnectRecoveryError.invalidCode => 'Mã không đúng',
    ConnectRecoveryError.expired => 'Mã đã hết hạn',
    ConnectRecoveryError.tooMany => 'Sai quá nhiều lần. Gửi lại mã',
    ConnectRecoveryError.invalidEmail => 'Email không hợp lệ',
    ConnectRecoveryError.invalidPhone => 'Số điện thoại không hợp lệ',
    ConnectRecoveryError.invalidPassword => message ?? 'Mật khẩu chưa đạt',
    ConnectRecoveryError.mailNotConfigured => 'Chưa gửi được email. Thử lại sau',
    ConnectRecoveryError.rateLimited => 'Thử lại sau ít phút',
    ConnectRecoveryError.network => 'Không có mạng',
    ConnectRecoveryError.unsupported => 'Chưa dùng được',
    ConnectRecoveryError.sessionExpired => 'Phiên đã hết hạn. Đăng nhập lại',
    ConnectRecoveryError.other => message ?? 'Không thực hiện được',
  };

  @override
  String toString() => 'ConnectRecoveryException($error, $message)';
}

ConnectRecoveryException mapRecoveryError(ConnectApiException e) {
  if (e.network) return const ConnectRecoveryException(ConnectRecoveryError.network);
  final message = (e.message ?? '').trim().isEmpty ? null : e.message!.trim();
  switch (e.code) {
    case 'invalid_code':
      return ConnectRecoveryException(ConnectRecoveryError.invalidCode, message: message);
    case 'expired':
      return ConnectRecoveryException(ConnectRecoveryError.expired, message: message);
    case 'too_many':
      return ConnectRecoveryException(ConnectRecoveryError.tooMany, message: message);
    case 'invalid_email':
      return ConnectRecoveryException(ConnectRecoveryError.invalidEmail, message: message);
    case 'invalid_phone':
      return ConnectRecoveryException(ConnectRecoveryError.invalidPhone, message: message);
    case 'invalid_password':
      return ConnectRecoveryException(ConnectRecoveryError.invalidPassword, message: message);
    case 'mail_not_configured':
    case 'email_not_ready':
      return ConnectRecoveryException(ConnectRecoveryError.mailNotConfigured, message: message);
  }
  final status = e.status ?? 0;
  if (status == 404) return const ConnectRecoveryException(ConnectRecoveryError.unsupported);
  if (status == 429) return const ConnectRecoveryException(ConnectRecoveryError.rateLimited);
  if (status == 401) return const ConnectRecoveryException(ConnectRecoveryError.sessionExpired);
  if (status == 409 || status == 503) return ConnectRecoveryException(ConnectRecoveryError.mailNotConfigured, message: message);
  return ConnectRecoveryException(ConnectRecoveryError.other, message: message);
}

/// Email dạng hợp lệ (kiểm trước khi gửi; máy chủ kiểm lại).
bool connectLooksLikeEmail(String raw) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(raw.trim());

abstract class ConnectRecoveryApi {
  /// Gửi mã tới [email] (thẻ tài khoản). Đổi email cũng đi đường này.
  Future<ConnectEmailTicket> startEmail(String email);

  /// Xác nhận mã → email đã xác nhận.
  Future<String> verifyEmail({required String requestId, required String code});

  /// Quên mật khẩu (công khai): luôn trả phiếu (không lộ số / email có khớp không).
  Future<ConnectEmailTicket> forgotStart({required String phone, required String email});

  /// Đặt mật khẩu mới bằng mã (xong: đăng xuất mọi máy, đăng nhập lại bằng SĐT + mật khẩu mới).
  Future<void> forgotComplete({required String requestId, required String code, required String newPassword});
}

/// Chọn bản theo chế độ của [ConnectServices]; test gán [debugOverride].
class ConnectRecoveryApis {
  ConnectRecoveryApis._();
  static ConnectRecoveryApi? debugOverride;
  static ApiConnectRecoveryApi? _api;
  static final Expando<MockConnectRecoveryApi> _mocks = Expando<MockConnectRecoveryApi>();

  static ConnectRecoveryApi get current {
    final o = debugOverride;
    if (o != null) return o;
    final services = ConnectServices.instance..ensureReady();
    final mock = services.mockBackend;
    if (mock != null) return _mocks[mock] ??= MockConnectRecoveryApi();
    return _api ??= ApiConnectRecoveryApi();
  }
}

const String _root = '/api/connect/v1';

class ApiConnectRecoveryApi implements ConnectRecoveryApi {
  ApiConnectRecoveryApi({ConnectAccountGateway? gateway, ConnectApiClient? client}) : _gateway = gateway, _client = client;

  final ConnectAccountGateway? _gateway;
  final ConnectApiClient? _client;
  ConnectApiClient? _anon;

  ConnectAccountGateway get gateway => _gateway ?? ConnectAccountGateways.current;
  ConnectApiClient get _c => _client ?? (_anon ??= ConnectApiClient(access: const _NoAccess()));

  Future<T> _guard<T>(Future<T> Function() body) async {
    try {
      return await body();
    } on ConnectApiException catch (e) {
      throw mapRecoveryError(e);
    }
  }

  Future<dynamic> _account(String method, String path, {Object? data}) async {
    final token = await gateway.accountToken();
    if (token == null) throw const ConnectRecoveryException(ConnectRecoveryError.sessionExpired);
    try {
      return await _c.withToken(method, '$_root/$path', token, data: data);
    } on ConnectApiException catch (e) {
      if (!e.unauthorized) rethrow;
      final fresh = await gateway.accountToken(forceRefresh: true);
      if (fresh == null || fresh == token) rethrow;
      return _c.withToken(method, '$_root/$path', fresh, data: data);
    }
  }

  ConnectEmailTicket _ticket(Object? raw) {
    final t = ConnectEmailTicket.tryParse(raw);
    if (t == null) throw const ConnectRecoveryException(ConnectRecoveryError.unsupported);
    return t;
  }

  @override
  Future<ConnectEmailTicket> startEmail(String email) => _guard(() async => _ticket(await _account('POST', 'account/email/start', data: {'email': email.trim()})));

  @override
  Future<String> verifyEmail({required String requestId, required String code}) => _guard(() async {
    final j = asMap(await _account('POST', 'account/email/verify', data: {'requestId': requestId, 'code': code.trim()}));
    return str(j['email']) ?? '';
  });

  @override
  Future<ConnectEmailTicket> forgotStart({required String phone, required String email}) => _guard(() async => _ticket(
    await _c.publicCall('POST', '$_root/account/forgot/start', data: {'phone': localVnPhone(phone) ?? phone.trim(), 'email': email.trim()}),
  ));

  @override
  Future<void> forgotComplete({required String requestId, required String code, required String newPassword}) => _guard(() async {
    await _c.publicCall('POST', '$_root/account/forgot/complete', data: {'requestId': requestId, 'code': code.trim(), 'newPassword': newPassword});
  });
}

class _NoAccess implements ConnectSessionAccess {
  const _NoAccess();
  @override
  CustomerSession? get active => null;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async => null;
}

/// Bản giả (chế độ mock, test): mã đúng luôn là [code]; [verified] ghi email đã xác nhận; [accounts] = SĐT (`0…`) → email đã xác nhận (quên mật khẩu).
class MockConnectRecoveryApi implements ConnectRecoveryApi {
  MockConnectRecoveryApi({this.code = '123456', Map<String, String>? accounts}) : accounts = accounts ?? {};

  final String code;
  final Map<String, String> accounts;
  final List<String> calls = [];
  String? verified;
  String? newPassword;

  /// Máy chủ cũ (404 mọi đường).
  bool unsupported = false;

  /// Lỗi ném ở lời gọi kế tiếp.
  ConnectRecoveryException? failNext;
  int _seq = 0;
  final Map<String, ({String email, String? phone})> _pending = {};

  void _hit(String name) {
    calls.add(name);
    if (unsupported) throw const ConnectRecoveryException(ConnectRecoveryError.unsupported);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
  }

  static String mask(String email) {
    final at = email.indexOf('@');
    if (at <= 1) return email;
    return '${email[0]}***${email.substring(at)}';
  }

  @override
  Future<ConnectEmailTicket> startEmail(String email) async {
    _hit('email.start $email');
    if (!connectLooksLikeEmail(email)) throw const ConnectRecoveryException(ConnectRecoveryError.invalidEmail);
    final id = 'er-${++_seq}';
    _pending[id] = (email: email.trim(), phone: null);
    return ConnectEmailTicket(requestId: id, maskedEmail: mask(email.trim()));
  }

  @override
  Future<String> verifyEmail({required String requestId, required String code}) async {
    _hit('email.verify $requestId');
    final p = _pending[requestId];
    if (p == null) throw const ConnectRecoveryException(ConnectRecoveryError.expired);
    if (code.trim() != this.code) throw const ConnectRecoveryException(ConnectRecoveryError.invalidCode);
    _pending.remove(requestId);
    return verified = p.email;
  }

  @override
  Future<ConnectEmailTicket> forgotStart({required String phone, required String email}) async {
    _hit('forgot.start ${localVnPhone(phone) ?? phone} $email');
    final id = 'fr-${++_seq}';
    _pending[id] = (email: email.trim(), phone: localVnPhone(phone));
    return ConnectEmailTicket(requestId: id, maskedEmail: mask(email.trim()));
  }

  @override
  Future<void> forgotComplete({required String requestId, required String code, required String newPassword}) async {
    _hit('forgot.complete $requestId');
    final p = _pending[requestId];
    if (p == null) throw const ConnectRecoveryException(ConnectRecoveryError.expired);
    // Số / email không khớp: như mã sai (không lộ).
    final match = accounts[p.phone]?.toLowerCase() == p.email.toLowerCase();
    if (!match || code.trim() != this.code) throw const ConnectRecoveryException(ConnectRecoveryError.invalidCode);
    _pending.remove(requestId);
    this.newPassword = newPassword;
  }
}
