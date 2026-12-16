import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../core/security/tls_policy.dart';

/// Lỗi "chưa nối API thật": hợp đồng API cổng khách chưa chốt. Giao diện hiển thị lỗi chung, không crash.
class ConnectApiNotReady implements Exception {
  const ConnectApiNotReady(this.operation);
  final String operation;
  @override
  String toString() => 'ConnectApiNotReady($operation)';
}

/// Máy khách HTTP DUY NHẤT của kênh khách. Cố ý KHÔNG dùng `ApiClientHelper` của ERP:
/// - gốc là `AppEnvironment.connectBaseUrl` (subdomain riêng, cookie/phiên tách khỏi ERP),
/// - xác thực bằng token phiên KHÁCH ([tokenProvider]), không đọc cookie nhân viên,
/// - kiểm chứng chỉ theo [TlsPolicy].
/// Bản repository thật (sau này) chỉ cần dùng [dio]; thay mock bằng thật ở `ConnectServices`.
class ConnectApiClient {
  ConnectApiClient({String? baseUrl, required this.tokenProvider, Dio? dio})
    : dio = dio ?? Dio(BaseOptions(
        baseUrl: baseUrl ?? AppEnvironment.connectBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 20),
      )) {
    final adapter = this.dio.httpClientAdapter;
    if (adapter is IOHttpClientAdapter) {
      adapter.createHttpClient = () => TlsPolicy.apply(HttpClient());
    }
    this.dio.interceptors.add(InterceptorsWrapper(onRequest: (options, handler) {
      final token = tokenProvider();
      if (token != null && token.isNotEmpty) options.headers['Authorization'] = 'Bearer $token';
      handler.next(options);
    }));
  }

  final Dio dio;

  /// Trả token phiên khách hiện tại (null khi chưa đăng nhập).
  final String? Function() tokenProvider;
}
