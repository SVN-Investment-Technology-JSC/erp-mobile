import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:power_quality_analysis/features/auth/data/services/password_recovery_api.dart';

/// Một lần gọi máy chủ giả: phương thức, đường dẫn, thân JSON.
typedef RecoveryCall = ({String method, String path, Object? body});

/// Trả lời của máy chủ giả: mã HTTP + thân (Map/List → JSON; String → văn bản).
typedef RecoveryReply = (int, Object?);

/// Máy chủ giả cho email cá nhân + quên mật khẩu, theo hợp đồng chung. Mặc định trả đúng hình dạng hợp đồng; test đổi
/// [routes] để giả lập lỗi / máy chủ cũ (404).
class FakeRecoveryServer implements HttpClientAdapter {
  FakeRecoveryServer() {
    routes.addAll({
      'GET ${PasswordRecoveryApi.recoveryEmailPath}': (_) => (200, status),
      'PUT ${PasswordRecoveryApi.recoveryEmailPath}': (body) {
        final email = (body as Map)['email'] as String;
        final t = ticket(masked: mask(email));
        status = {
          ...status,
          'pendingEmail': email,
          'pendingRequestId': t['requestId'],
          'expiresInSeconds': 600,
          'resendAfterSeconds': resendAfter,
        };
        return (200, t);
      },
      'POST ${PasswordRecoveryApi.recoveryEmailPath}/verify': (body) {
        if ((body as Map)['code'] != code) return (400, {'code': 'CODE_INVALID', 'message': 'Mã không đúng hoặc đã hết hạn.'});
        status = {'email': status['pendingEmail'], 'verified': true, 'verifiedAt': '2026-12-24T08:00:00.000Z', 'pendingEmail': null, 'pendingRequestId': null};
        return (200, {'email': status['email'], 'verified': true, 'verifiedAt': status['verifiedAt']});
      },
      'POST ${PasswordRecoveryApi.recoveryEmailPath}/resend': (_) => (200, ticket(masked: mask('${status['pendingEmail']}'))),
      'DELETE ${PasswordRecoveryApi.recoveryEmailPath}': (_) {
        status = {'email': null, 'verified': false, 'verifiedAt': null, 'pendingEmail': null};
        return (204, null);
      },
      'POST ${PasswordRecoveryApi.forgotPath}': (_) => (200, ticket(masked: forgotMasked)),
      'POST ${PasswordRecoveryApi.forgotPath}/resend': (_) => (200, ticket(masked: forgotMasked)),
      'POST ${PasswordRecoveryApi.forgotPath}/verify': (body) =>
          (body as Map)['code'] == code ? (200, {'sent': true}) : (400, {'code': 'CODE_INVALID', 'message': 'Mã không đúng hoặc đã hết hạn.'}),
    });
  }

  final List<RecoveryCall> calls = [];
  final Map<String, RecoveryReply Function(Object? body)> routes = {};

  /// Trạng thái `GET /me/recovery-email`.
  Map<String, Object?> status = {'email': null, 'verified': false, 'verifiedAt': null, 'pendingEmail': null};
  String code = '123456';
  int resendAfter = 60;
  String? forgotMasked = 'n***@gmail.com';
  int _seq = 0;

  Map<String, Object?> ticket({String? masked}) => {
    'requestId': 'req-${++_seq}',
    'maskedEmail': masked,
    'expiresInSeconds': 600,
    'resendAfterSeconds': resendAfter,
  };

  static String mask(String email) {
    final at = email.indexOf('@');
    return at <= 1 ? email : '${email[0]}***${email.substring(at)}';
  }

  /// Máy chủ cũ: mọi đường của chức năng trả 404 như Nest ("Cannot GET ...").
  void makeLegacy() {
    for (final key in routes.keys.toList()) {
      routes[key] = (_) => (404, {'message': 'Cannot $key', 'error': 'Not Found', 'statusCode': 404});
    }
  }

  /// Chưa cấu hình mail ở super admin: 409 `MAIL_NOT_CONFIGURED` (máy chủ chốt 24/12).
  void makeMailNotConfigured() {
    for (final key in [
      'PUT ${PasswordRecoveryApi.recoveryEmailPath}',
      'POST ${PasswordRecoveryApi.recoveryEmailPath}/resend',
      'POST ${PasswordRecoveryApi.forgotPath}',
      'POST ${PasswordRecoveryApi.forgotPath}/resend',
    ]) {
      routes[key] = (_) => (409, {'code': 'MAIL_NOT_CONFIGURED', 'message': 'Hệ thống chưa cấu hình email.'});
    }
  }

  List<RecoveryCall> callsTo(String method, String path) => [
    for (final c in calls)
      if (c.method == method && c.path == path) c,
  ];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    final body = options.data;
    calls.add((method: options.method, path: options.path, body: body));
    final route = routes['${options.method} ${options.path}'];
    final (status, data) = route == null ? (404, {'message': 'Cannot ${options.method} ${options.path}'}) : route(body);
    if (data == null) return ResponseBody.fromString('', status);
    if (data is String) {
      return ResponseBody.fromString(data, status, headers: {Headers.contentTypeHeader: ['text/html']});
    }
    return ResponseBody.fromString(jsonEncode(data), status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

/// API dùng máy chủ giả (cả đường đã đăng nhập lẫn công khai).
PasswordRecoveryApi fakeRecoveryApi(FakeRecoveryServer server) {
  Dio dio() => Dio(BaseOptions(baseUrl: 'https://erp.test'))..httpClientAdapter = server;
  return PasswordRecoveryApi(authed: dio(), public: dio());
}
