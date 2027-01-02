import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../core/security/tls_policy.dart';
import '../../domain/connect_models.dart';
import 'connect_http.dart';

/// Lỗi "chưa nối API thật": chức năng backend chưa có. Giao diện ẩn chức năng (qua `capabilities`) hoặc báo lỗi chung, không crash.
class ConnectApiNotReady implements Exception {
  const ConnectApiNotReady(this.operation);
  final String operation;
  @override
  String toString() => 'ConnectApiNotReady($operation)';
}

/// Cách [ConnectApiClient] lấy/làm mới thẻ doanh nghiệp (nối với `AuthProvider` ở `ConnectServices`).
abstract class ConnectSessionAccess {
  /// Thẻ doanh nghiệp đang mở (null khi chưa chọn).
  CustomerSession? get active;

  /// Làm mới thẻ hết hạn: trả thẻ mới đã lưu, hoặc null khi không làm mới được (thẻ bị bỏ khỏi ví).
  Future<CustomerSession?> refresh(CustomerSession expired);
}

/// Máy khách HTTP DUY NHẤT của kênh KHÁCH. Cố ý KHÔNG dùng `ApiClientHelper` của ERP:
/// - gốc là `AppEnvironment.connectBaseUrl` (subdomain riêng), không cookie ERP;
/// - xác thực `Authorization: Bearer <thẻ>` + `x-connect-client: mobile` (để máy chủ trả token trong thân phản hồi); Bearer miễn CSRF;
/// - gặp 401 thì làm mới thẻ MỘT lần (single-flight) rồi gọi lại; không làm mới được thì ném 401 cho tầng trên;
/// - kiểm chứng chỉ theo [TlsPolicy].
class ConnectApiClient {
  ConnectApiClient({String? baseUrl, required this.access, Dio? dio, Dio? uploadDio})
    : _uploadDio = uploadDio,
      dio = dio ??
          Dio(BaseOptions(
            baseUrl: baseUrl ?? AppEnvironment.connectBaseUrl,
            connectTimeout: const Duration(seconds: 10),
            receiveTimeout: const Duration(seconds: 25),
            validateStatus: (s) => s != null && s >= 200 && s < 300,
          )) {
    final adapter = this.dio.httpClientAdapter;
    if (adapter is IOHttpClientAdapter) {
      adapter.createHttpClient = () => TlsPolicy.apply(HttpClient());
    }
  }

  final Dio dio;
  final Dio? _uploadDio;
  final ConnectSessionAccess access;
  Future<CustomerSession?>? _refreshing;
  String? _failedToken;

  static const Map<String, String> clientHeader = {'x-connect-client': 'mobile'};

  /// Gọi API công khai (không thẻ): `portal`, `guest/start`, `auth/otp/*`, `pairing/start|claim`.
  Future<dynamic> publicCall(String method, String path, {Object? data, Map<String, dynamic>? query}) => connectGuard(() async {
    final r = await dio.request<dynamic>(path, data: data, queryParameters: query, options: Options(method: method, headers: clientHeader));
    return r.data;
  });

  /// Gọi bằng thẻ [bearer] tuỳ ý (thẻ danh tính `cid1`, hoặc thẻ doanh nghiệp cụ thể). Không tự làm mới.
  Future<dynamic> withToken(String method, String path, String bearer, {Object? data, Map<String, dynamic>? query}) => connectGuard(() async {
    final r = await dio.request<dynamic>(
      path,
      data: data,
      queryParameters: query,
      options: Options(method: method, headers: {...clientHeader, 'Authorization': 'Bearer $bearer'}),
    );
    return r.data;
  });

  /// Gọi bằng thẻ doanh nghiệp [session] (mặc định thẻ đang mở), tự làm mới khi 401.
  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query, CustomerSession? session}) async {
    var s = session ?? access.active;
    if (s == null) throw const ConnectApiException(status: 401, code: 'no-session', message: 'Chưa có phiên.');
    try {
      return await withToken(method, path, s.accessToken, data: data, query: query);
    } on ConnectApiException catch (e) {
      if (!e.unauthorized) rethrow;
      // Thẻ này vừa làm mới thất bại: không thử lại (tránh dồn lời gọi làm mới); tầng trên đã bỏ thẻ / yêu cầu đăng nhập lại.
      if (_failedToken == s.accessToken) rethrow;
      final fresh = await _refresh(s);
      if (fresh == null) {
        _failedToken = s.accessToken;
        rethrow;
      }
      // Thân multipart chỉ gửi được một lần: gửi lại bằng bản sao.
      return withToken(method, path, fresh.accessToken, data: data is FormData ? data.clone() : data, query: query);
    }
  }

  Future<CustomerSession?> _refresh(CustomerSession expired) {
    return _refreshing ??= access.refresh(expired).whenComplete(() => _refreshing = null);
  }

  /// Thẻ dùng được sau khi [expiredToken] bị từ chối ngoài HTTP (socket realtime bị máy chủ ngắt): thẻ đang mở đã khác (vừa làm mới ở nơi khác)
  /// thì trả luôn, không thì làm mới chung một lần với [call]. null = không làm mới được (thẻ đã bị bỏ); mất mạng thì ném lỗi để bên gọi thử lại.
  Future<String?> refreshAfterReject(String expiredToken) async {
    final s = access.active;
    if (s == null) return null;
    if (s.accessToken != expiredToken) return s.accessToken.isEmpty ? null : s.accessToken;
    if (_failedToken == expiredToken) return null;
    final fresh = await _refresh(s);
    if (fresh == null) {
      _failedToken = expiredToken;
      return null;
    }
    return fresh.accessToken;
  }

  /// Gửi nội dung lên URL ký sẵn của kho tệp (không kèm thẻ khách).
  Future<void> putSigned(String url, List<int> bytes, Map<String, String> headers) => connectGuard(() async {
    final d = _uploadDio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), sendTimeout: const Duration(minutes: 2), validateStatus: (s) => s != null && s >= 200 && s < 300));
    final adapter = d.httpClientAdapter;
    if (_uploadDio == null && adapter is IOHttpClientAdapter) adapter.createHttpClient = () => TlsPolicy.apply(HttpClient());
    await d.put<dynamic>(url, data: Stream.fromIterable([bytes]), options: Options(headers: {...headers, 'content-length': '${bytes.length}'}));
  });
}
