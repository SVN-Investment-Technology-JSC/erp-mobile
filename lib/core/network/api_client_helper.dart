import '../security/tls_policy.dart';
import 'dart:io';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import '../../features/dev_tools/data/dev_toolkit_controller.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';

class ApiClientHelper {
  /// Dùng chung 1 HttpClient Keep-Alive cho toàn bộ 27+ Dio instance để tái sử dụng kết nối TCP/TLS tới máy chủ.
  static HttpClient? _sharedHttpClient;

  /// Các đường dẫn ERP bị chặn vì máy đang là phiên khách (test kiểm tra).
  @visibleForTesting
  static final List<String> blockedForCustomer = [];

  static HttpClient _getSharedHttpClient() {
    final existing = _sharedHttpClient;
    if (existing != null) return existing;
    final client = HttpClient()
      ..idleTimeout = const Duration(seconds: 60)
      ..connectionTimeout = const Duration(seconds: 10)
      ..maxConnectionsPerHost = 12
      ..autoUncompress = true
      ..badCertificateCallback = TlsPolicy.callback;
    _sharedHttpClient = client;
    return client;
  }

  static void _applyFreshAuthHeaders(RequestOptions options, String newCookies) {
    options.headers['cookie'] = newCookies;
    final csrf = AuthProvider.extractCsrf(newCookies);
    if (csrf.isNotEmpty) {
      options.headers['x-csrf-token'] = csrf;
    }
    // Gỡ Bearer token cũ đã hết hạn và nạp lại ep_access mới nhất từ cookie
    options.headers.remove('Authorization');
    options.headers.remove('authorization');
    for (final part in newCookies.split('; ')) {
      final trimmed = part.trim();
      if (trimmed.startsWith('ep_access=')) {
        final token = trimmed.substring('ep_access='.length).trim();
        if (token.isNotEmpty) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        break;
      }
    }
  }

  /// Configure Dio with shared Keep-Alive HttpClient, cookie injection, continuous cookie updates,
  /// and automatic silent session renewal on 401 Unauthorized.
  static void configureDio(Dio dio) {
    // 1. Reuse shared Keep-Alive HttpClient across all services
    (dio.httpClientAdapter as IOHttpClientAdapter).createHttpClient = _getSharedHttpClient;

    // 2. Add Auth and Auto-Refresh Interceptor
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // Phiên KHÁCH (ERP Connect) tuyệt đối không gọi API ERP: mọi Dio cấu hình qua đây là API ERP, chặn từ gốc
          // (kênh khách có máy khách HTTP riêng, không đi qua đây).
          if (AuthProvider.instance?.isCustomerSession == true) {
            blockedForCustomer.add(options.path);
            return handler.reject(
              DioException(requestOptions: options, type: DioExceptionType.cancel, error: 'ERP API bị chặn: phiên khách'),
              true,
            );
          }
          // Nhật ký hoạt động ghi đúng thiết bị (App Android / App iOS) thay vì chỉ "Dart". Chỉ gửi tới API ERP (đường dẫn tương đối),
          // không gửi sang URL ngoài (link tải lên có chữ ký…).
          if (!options.path.startsWith('http')) {
            options.headers.putIfAbsent('x-app-platform', () => Platform.isAndroid ? 'android' : Platform.isIOS ? 'ios' : Platform.operatingSystem);
          }
          // Normalize options.path to always have /api/ so domain root resolution preserves the /api gateway prefix
          if (!options.path.startsWith('http')) {
            if (!options.path.startsWith('/api/') && options.path != '/api') {
              final clean = options.path.startsWith('/') ? options.path : '/${options.path}';
              options.path = '/api$clean';
            }
          }

          var cookies = await AuthProvider.getStoredCookies();
          final isAuthEndpoint = options.path.contains('/auth/v1/login') ||
              options.path.contains('/auth/v1/refresh') ||
              options.path.contains('/auth/v1/logout');
          if (!isAuthEndpoint &&
              cookies != null &&
              cookies.isNotEmpty &&
              AuthProvider.isAccessTokenExpiringSoon(cookies)) {
            final refreshed = await AuthProvider.refreshSession();
            if (refreshed) {
              cookies = await AuthProvider.getStoredCookies();
            }
          }
          if (cookies != null && cookies.isNotEmpty) {
            options.headers['cookie'] = cookies;
            final csrf = AuthProvider.extractCsrf(cookies);
            if (csrf.isNotEmpty) {
              options.headers['x-csrf-token'] = csrf;
            }

            // Extract ep_access token for services requiring Bearer auth (FastAPI / savina-agent / microservices)
            for (final part in cookies.split('; ')) {
              final trimmed = part.trim();
              if (trimmed.startsWith('ep_access=')) {
                final token = trimmed.substring('ep_access='.length).trim();
                if (token.isNotEmpty && !options.headers.containsKey('Authorization') && !options.headers.containsKey('authorization')) {
                  options.headers['Authorization'] = 'Bearer $token';
                }
                break;
              }
            }
          }

          // Always set standard browser-like origin and referer for gateway/microservices routing
          if (!options.headers.containsKey('Origin')) {
            options.headers['Origin'] = AuthProvider.authBaseUrl;
          }
          if (!options.headers.containsKey('Referer')) {
            options.headers['Referer'] = '${AuthProvider.authBaseUrl}/applications';
          }
          if (DevToolkitAccess.canAccess() && DevToolkitController.instance.devModeEnabled) {
            options.extra['_devStartMs'] = DateTime.now().millisecondsSinceEpoch;
          }
          return handler.next(options);
        },
        onResponse: (response, handler) async {
          final setCookies = response.headers['set-cookie'];
          if (setCookies != null && setCookies.isNotEmpty) {
            await AuthProvider.updateCookiesFromSetCookie(setCookies);
          }

          // If 401 returned (e.g. when validateStatus allows 401) and not retried yet, refresh session
          final isAuthEndpoint = response.requestOptions.path.contains('/auth/v1/login') ||
              response.requestOptions.path.contains('/auth/v1/refresh') ||
              response.requestOptions.path.contains('/auth/v1/logout');
          if (!isAuthEndpoint && response.statusCode == 401 && response.requestOptions.extra['_retry'] != true) {
            debugPrint('[ApiClientHelper] Received 401 in onResponse on ${response.requestOptions.path}. Refreshing session...');
            response.requestOptions.extra['_retry'] = true;
            try {
              final renewed = await AuthProvider.refreshSession();
              if (renewed) {
                debugPrint('[ApiClientHelper] Session refresh succeeded! Retrying request ${response.requestOptions.path}');
                final newCookies = await AuthProvider.getStoredCookies();
                if (newCookies != null && newCookies.isNotEmpty) {
                  _applyFreshAuthHeaders(response.requestOptions, newCookies);
                }
                final retryRes = await dio.fetch(response.requestOptions);
                return handler.resolve(retryRes);
              }
            } catch (retryErr) {
              debugPrint('[ApiClientHelper] Session refresh failed from onResponse: $retryErr');
            }
          }

          if (DevToolkitAccess.canAccess() && DevToolkitController.instance.devModeEnabled) {
            final startMs = response.requestOptions.extra['_devStartMs'] as int?;
            final durationMs = startMs != null ? (DateTime.now().millisecondsSinceEpoch - startMs) : 0;
            DevToolkitController.instance.recordApiCall(
              DevApiLogEntry(
                id: '${DateTime.now().microsecondsSinceEpoch}',
                timestamp: DateTime.now(),
                method: response.requestOptions.method,
                path: response.requestOptions.path,
                statusCode: response.statusCode,
                durationMs: durationMs,
                requestHeaders: DevToolkitController.sanitizeHeaders(response.requestOptions.headers),
                requestBody: response.requestOptions.data,
                responseBody: response.data,
              ),
            );
          }

          return handler.next(response);
        },
        onError: (DioException err, handler) async {
          final errSetCookies = err.response?.headers['set-cookie'];
          if (errSetCookies != null && errSetCookies.isNotEmpty) {
            await AuthProvider.updateCookiesFromSetCookie(errSetCookies);
          }

          // If 401 and we haven't retried yet, attempt single-flight token refresh
          final isAuthEndpoint = err.requestOptions.path.contains('/auth/v1/login') ||
              err.requestOptions.path.contains('/auth/v1/refresh') ||
              err.requestOptions.path.contains('/auth/v1/logout');
          if (!isAuthEndpoint && err.response?.statusCode == 401 && err.requestOptions.extra['_retry'] != true) {
            debugPrint('[ApiClientHelper] Received 401 on ${err.requestOptions.path}. Refreshing session...');
            err.requestOptions.extra['_retry'] = true;
            try {
              final renewed = await AuthProvider.refreshSession();
              if (renewed) {
                debugPrint('[ApiClientHelper] Session refresh succeeded! Retrying request ${err.requestOptions.path}');
                final newCookies = await AuthProvider.getStoredCookies();
                if (newCookies != null && newCookies.isNotEmpty) {
                  _applyFreshAuthHeaders(err.requestOptions, newCookies);
                }
                final response = await dio.fetch(err.requestOptions);
                return handler.resolve(response);
              }
            } catch (retryErr) {
              debugPrint('[ApiClientHelper] Session refresh failed: $retryErr');
            }
          }
          if (DevToolkitAccess.canAccess() && DevToolkitController.instance.devModeEnabled) {
            final startMs = err.requestOptions.extra['_devStartMs'] as int?;
            final durationMs = startMs != null ? (DateTime.now().millisecondsSinceEpoch - startMs) : 0;
            DevToolkitController.instance.recordApiCall(
              DevApiLogEntry(
                id: '${DateTime.now().microsecondsSinceEpoch}',
                timestamp: DateTime.now(),
                method: err.requestOptions.method,
                path: err.requestOptions.path,
                statusCode: err.response?.statusCode,
                durationMs: durationMs,
                requestHeaders: DevToolkitController.sanitizeHeaders(err.requestOptions.headers),
                requestBody: err.requestOptions.data,
                responseBody: err.response?.data,
                errorMessage: err.message ?? err.toString(),
              ),
            );
          }
          return handler.next(err);
        },
      ),
    );
  }
}
