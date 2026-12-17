import 'package:dio/dio.dart';

import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import 'connect_http.dart';

/// Máy khách HTTP của NHÂN VIÊN cho `/api/platform/v1/connect/...`: đi qua `ApiClientHelper` của ERP (cookie, CSRF, làm mới phiên nhân viên).
/// Chỉ dùng khi là nhân viên; phiên khách bị `ApiClientHelper` chặn từ gốc nên không thể dùng nhầm.
/// Truyền [dio] riêng (không qua helper) khi test; đường dẫn luôn bắt đầu bằng `/api/`.
class StaffConnectApi {
  StaffConnectApi({Dio? dio}) : dio = dio ?? _defaultDio();

  final Dio dio;

  static Dio _defaultDio() {
    final d = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 25),
      validateStatus: (s) => s != null && s >= 200 && s < 300,
    ));
    ApiClientHelper.configureDio(d);
    return d;
  }

  static const String base = '/api/platform/v1/connect';

  Future<dynamic> call(String method, String path, {Object? data, Map<String, dynamic>? query}) => connectGuard(() async {
    final r = await dio.request<dynamic>('$base/$path', data: data, queryParameters: query, options: Options(method: method));
    return r.data;
  });
}
