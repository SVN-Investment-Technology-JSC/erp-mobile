import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../../core/security/tls_policy.dart';
import '../../presentation/providers/auth_provider.dart';

/// Email khôi phục (email cá nhân) + quên mật khẩu của nhân viên ERP, theo hợp đồng chung web / máy chủ / mobile / trợ lý:
/// - Đã đăng nhập: `GET|PUT|DELETE /api/platform/v1/me/recovery-email`, `POST .../verify`, `POST .../resend`.
/// - Công khai: `POST /api/auth/v1/password/forgot` (cùng trường định danh như đăng nhập nhân viên), `.../verify`, `.../resend`.
///
/// Máy chủ cũ chưa có các đường này (404) thì báo [RecoveryErrorKind.unsupported] để màn hình ẩn / tắt nút, không báo lỗi.
class PasswordRecoveryApi {
  PasswordRecoveryApi({required Dio authed, required Dio public}) : _authed = authed, _public = public;

  /// Máy khách thật: phiên nhân viên (cookie + CSRF + tự làm mới phiên) cho `/me/...`; Dio trơn cho đường công khai.
  factory PasswordRecoveryApi.live() {
    final authed = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
    ));
    ApiClientHelper.configureDio(authed);
    final public = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 20),
      headers: {'Origin': AuthProvider.authBaseUrl},
    ));
    (public.httpClientAdapter as IOHttpClientAdapter).createHttpClient = () => TlsPolicy.apply(HttpClient());
    return PasswordRecoveryApi(authed: authed, public: public);
  }

  static PasswordRecoveryApi? _live;

  /// Test gắn máy chủ giả ở đây.
  static PasswordRecoveryApi? debugOverride;

  static PasswordRecoveryApi get instance => debugOverride ?? (_live ??= PasswordRecoveryApi.live());

  /// Máy chủ đã trả 404 cho đường quên mật khẩu trong lần chạy này: màn đăng nhập ẩn lối "Quên mật khẩu?" của nhân viên.
  static bool forgotUnsupported = false;

  static const recoveryEmailPath = '/api/platform/v1/me/recovery-email';
  static const forgotPath = '/api/auth/v1/password/forgot';

  final Dio _authed;
  final Dio _public;

  // ---- Email cá nhân (đã đăng nhập) ----

  Future<RecoveryEmailStatus> getRecoveryEmail() async {
    final data = await _call(() => _authed.get<Object?>(recoveryEmailPath));
    if (data is! Map) throw const RecoveryApiException(RecoveryErrorKind.unsupported, '');
    return RecoveryEmailStatus.fromJson(data);
  }

  /// Gửi mã 6 số tới [email] (email mới chưa xác nhận tới khi nhập đúng mã).
  Future<RecoveryCodeTicket> setRecoveryEmail(String email) async =>
      _ticket(await _call(() => _authed.put<Object?>(recoveryEmailPath, data: {'email': email.trim()})));

  Future<RecoveryEmailStatus> verifyRecoveryEmail({required String requestId, required String code}) async {
    final data = await _call(
      () => _authed.post<Object?>('$recoveryEmailPath/verify', data: {'requestId': requestId, 'code': code}),
    );
    if (data is! Map) throw RecoveryApiException.generic();
    return RecoveryEmailStatus.fromJson({...data, 'verified': data['verified'] ?? true});
  }

  Future<RecoveryCodeTicket> resendRecoveryEmail(String requestId) async =>
      _ticket(await _call(() => _authed.post<Object?>('$recoveryEmailPath/resend', data: {'requestId': requestId})));

  Future<void> removeRecoveryEmail() async {
    await _call(() => _authed.delete<Object?>(recoveryEmailPath));
  }

  // ---- Quên mật khẩu (công khai) ----

  /// Thân yêu cầu: đúng trường `email` của `POST /api/auth/v1/login` (tenant suy từ email `ten@<slug>.<đuôi>`, không có trường
  /// tenant riêng — máy chủ chốt 24/12).
  static Map<String, Object?> forgotBody(String login) => {'email': login.trim()};

  Future<RecoveryCodeTicket> startForgot(String login) async =>
      _ticket(await _call(() => _public.post<Object?>(forgotPath, data: forgotBody(login)), forgot: true), forgot: true);

  /// Đúng mã: máy chủ sinh mật khẩu mới, thu hồi mọi phiên, gửi mật khẩu về email cá nhân đã xác nhận.
  Future<void> verifyForgot({required String requestId, required String code}) async {
    await _call(() => _public.post<Object?>('$forgotPath/verify', data: {'requestId': requestId, 'code': code}), forgot: true);
  }

  Future<RecoveryCodeTicket> resendForgot(String requestId) async => _ticket(
    await _call(() => _public.post<Object?>('$forgotPath/resend', data: {'requestId': requestId}), forgot: true),
    forgot: true,
  );

  // ---- chung ----

  RecoveryCodeTicket _ticket(Object? data, {bool forgot = false}) {
    final ticket = data is Map ? RecoveryCodeTicket.tryParse(data) : null;
    if (ticket != null) return ticket;
    // Đường quên mật khẩu trả 200 nhưng không phải JSON đúng hình dạng: coi như máy chủ chưa có chức năng.
    if (forgot) forgotUnsupported = true;
    throw forgot ? const RecoveryApiException(RecoveryErrorKind.unsupported, '') : RecoveryApiException.generic();
  }

  Future<Object?> _call(Future<Response<Object?>> Function() send, {bool forgot = false}) async {
    try {
      final res = await send();
      return res.data;
    } on DioException catch (e) {
      final error = RecoveryApiException.fromDio(e);
      if (forgot && error.kind == RecoveryErrorKind.unsupported) forgotUnsupported = true;
      throw error;
    }
  }
}

/// Trạng thái email cá nhân của tài khoản đang đăng nhập.
class RecoveryEmailStatus {
  const RecoveryEmailStatus({
    this.email,
    this.verified = false,
    this.verifiedAt,
    this.pendingEmail,
    this.pendingRequestId,
    this.pendingExpiresInSeconds,
    this.pendingResendAfterSeconds,
  });

  factory RecoveryEmailStatus.fromJson(Map<dynamic, dynamic> json) {
    String? text(Object? v) {
      final s = v?.toString().trim() ?? '';
      return s.isEmpty ? null : s;
    }

    int? seconds(Object? v) => v is num ? v.toInt() : int.tryParse('${v ?? ''}');

    final email = text(json['email']);
    return RecoveryEmailStatus(
      email: email,
      verified: email != null && json['verified'] == true,
      verifiedAt: DateTime.tryParse(text(json['verifiedAt']) ?? ''),
      pendingEmail: text(json['pendingEmail']),
      pendingRequestId: text(json['pendingRequestId']),
      pendingExpiresInSeconds: seconds(json['expiresInSeconds']),
      pendingResendAfterSeconds: seconds(json['resendAfterSeconds']),
    );
  }

  final String? email;
  final bool verified;
  final DateTime? verifiedAt;

  /// Email mới đang chờ nhập mã (khác [email] khi đang đổi). [email] vẫn là email đã xác nhận tới khi email mới xác nhận xong.
  final String? pendingEmail;

  /// Mã đang chờ của [pendingEmail] còn hạn: mở lại màn vẫn nhập tiếp được.
  final String? pendingRequestId;
  final int? pendingExpiresInSeconds;
  final int? pendingResendAfterSeconds;

  /// Phiếu mã đang chờ (nếu còn hạn) để nhập tiếp.
  RecoveryCodeTicket? get pendingTicket => pendingRequestId == null || pendingEmail == null
      ? null
      : RecoveryCodeTicket(
          requestId: pendingRequestId!,
          expiresInSeconds: pendingExpiresInSeconds ?? 600,
          resendAfterSeconds: pendingResendAfterSeconds ?? 0,
        );

  /// Email chờ xác nhận cần hiện riêng (khác email hiện tại).
  String? get pendingOther => pendingEmail != null && pendingEmail!.toLowerCase() != email?.toLowerCase() ? pendingEmail : null;

  bool get isEmpty => email == null && pendingEmail == null;
}

/// Kết quả gửi mã: dùng [requestId] để xác nhận / gửi lại.
class RecoveryCodeTicket {
  const RecoveryCodeTicket({
    required this.requestId,
    this.maskedEmail,
    this.expiresInSeconds = 600,
    this.resendAfterSeconds = 60,
  });

  static RecoveryCodeTicket? tryParse(Map<dynamic, dynamic> json) {
    final id = json['requestId']?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    int seconds(Object? v, int fallback) {
      final n = v is num ? v.toInt() : int.tryParse('${v ?? ''}');
      return n == null || n < 0 ? fallback : n;
    }

    final masked = json['maskedEmail']?.toString().trim() ?? '';
    return RecoveryCodeTicket(
      requestId: id,
      maskedEmail: masked.isEmpty ? null : masked,
      expiresInSeconds: seconds(json['expiresInSeconds'], 600),
      resendAfterSeconds: seconds(json['resendAfterSeconds'], 60),
    );
  }

  final String requestId;

  /// Email đã che bớt; null = máy chủ không tiết lộ (quên mật khẩu: không cho biết tài khoản có tồn tại không).
  final String? maskedEmail;
  final int expiresInSeconds;
  final int resendAfterSeconds;
}

enum RecoveryErrorKind {
  /// Máy chủ chưa có đường này (404/405): ẩn / tắt chức năng, không báo lỗi.
  unsupported,

  /// "Hệ thống chưa cấu hình email": hiện gọn.
  notConfigured,
  rateLimited,
  network,

  /// Lỗi khác; [RecoveryApiException.message] là câu máy chủ trả (tiếng Việt) nếu có.
  server,
}

class RecoveryApiException implements Exception {
  const RecoveryApiException(this.kind, this.message, {this.statusCode});

  factory RecoveryApiException.generic() =>
      RecoveryApiException(RecoveryErrorKind.server, 'auth.recovery.error.generic'.tr());

  factory RecoveryApiException.fromDio(DioException e) {
    final res = e.response;
    if (res == null) {
      return RecoveryApiException(RecoveryErrorKind.network, 'auth.recovery.error.network'.tr());
    }
    final status = res.statusCode ?? 0;
    final data = res.data;
    final raw = data is Map ? data['message'] : null;
    final message = (raw is List ? raw.join(' ') : raw?.toString() ?? '').trim();
    final code = data is Map ? (data['code'] ?? data['error'])?.toString().toLowerCase() ?? '' : '';
    // Nest trả "Cannot POST /api/..." cho đường chưa có; cổng có thể trả HTML.
    if ((status == 404 || status == 405) && (message.isEmpty || message.startsWith('Cannot '))) {
      return RecoveryApiException(RecoveryErrorKind.unsupported, '', statusCode: status);
    }
    if (isMailNotConfigured(message) || code.contains('mail_not_configured') || code.contains('mail-not-configured')) {
      return RecoveryApiException(RecoveryErrorKind.notConfigured, 'auth.recovery.not_configured'.tr(), statusCode: status);
    }
    if (status == 429) {
      return RecoveryApiException(
        RecoveryErrorKind.rateLimited,
        message.isNotEmpty ? message : 'auth.recovery.error.rate'.tr(),
        statusCode: status,
      );
    }
    return RecoveryApiException(
      RecoveryErrorKind.server,
      message.isNotEmpty ? message : 'auth.recovery.error.generic'.tr(),
      statusCode: status,
    );
  }

  static final RegExp _notConfigured = RegExp(r'chưa\s+cấu\s+hình\s+(email|e-mail|mail|thư)', caseSensitive: false);

  static bool isMailNotConfigured(String message) => _notConfigured.hasMatch(message);

  final RecoveryErrorKind kind;
  final String message;
  final int? statusCode;

  @override
  String toString() => 'RecoveryApiException($kind, $statusCode, $message)';
}
