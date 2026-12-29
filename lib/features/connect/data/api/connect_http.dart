import 'package:dio/dio.dart';

import '../../domain/connect_models.dart';

/// Lỗi gọi API Connect đã chuẩn hoá. [code] là mã máy chủ (`{statusCode, code, message}`), [message] là câu tiếng Việt của máy chủ.
class ConnectApiException implements Exception {
  const ConnectApiException({this.status, this.code, this.message, this.network = false, this.body});
  final int? status;
  final String? code;
  final String? message;

  /// Thân lỗi của máy chủ (vd. 409 `merge_conflict` kèm `conflicts`); null khi không có.
  final Map<String, dynamic>? body;

  /// Không tới được máy chủ (mất mạng, hết hạn kết nối).
  final bool network;

  bool get unauthorized => status == 401;

  @override
  String toString() => 'ConnectApiException($status, $code, $message, network=$network)';

  static ConnectApiException from(DioException e) {
    final data = e.response?.data;
    String? code;
    String? message;
    if (data is Map) {
      code = data['code']?.toString();
      final m = data['message'];
      message = m is List ? m.join('; ') : m?.toString();
    }
    final network = e.response == null &&
        (e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout || e.type == DioExceptionType.receiveTimeout || e.type == DioExceptionType.sendTimeout);
    return ConnectApiException(status: e.response?.statusCode, code: code, message: message, network: network, body: data is Map ? Map<String, dynamic>.from(data) : null);
  }

  /// Chuyển sang lỗi đăng nhập CHUNG (chống dò): 429 -> hạn mức, mạng -> mạng, 401/403/404/400 -> mã không đúng hoặc yêu cầu không hợp lệ.
  ConnectAuthException toAuth({bool otp = false}) {
    if (network) return const ConnectAuthException(ConnectAuthError.network);
    if (status == 429) return const ConnectAuthException(ConnectAuthError.rateLimited);
    // Link cá nhân đã gắn thiết bị khác (hoặc token thiết bị thuộc người khác): 409.
    if (status == 409) return const ConnectAuthException(ConnectAuthError.deviceBound);
    if (status != null && status! >= 500) return const ConnectAuthException(ConnectAuthError.notAvailable);
    return ConnectAuthException(otp ? ConnectAuthError.otpRejected : ConnectAuthError.invalidRequest);
  }
}

/// Chạy một lời gọi Dio và đổi mọi [DioException] thành [ConnectApiException].
Future<T> connectGuard<T>(Future<T> Function() body) async {
  try {
    return await body();
  } on DioException catch (e) {
    throw ConnectApiException.from(e);
  }
}

Map<String, dynamic> asMap(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
List<dynamic> asList(Object? v) => v is List ? v : const [];
String? str(Object? v) => (v == null || v.toString().isEmpty) ? null : v.toString();
DateTime? date(Object? v) => v == null ? null : DateTime.tryParse(v.toString());
