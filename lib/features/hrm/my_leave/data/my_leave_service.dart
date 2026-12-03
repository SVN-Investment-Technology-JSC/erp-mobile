import 'package:dio/dio.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';
import '../domain/my_leave_models.dart';

class MyLeaveService {
  late final Dio _dio;

  MyLeaveService() {
    _dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 20),
    ));
    ApiClientHelper.configureDio(_dio);
  }

  Map<String, dynamic> _unwrap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw['data'] is Map) return Map<String, dynamic>.from(raw['data'] as Map);
      return raw;
    }
    return {};
  }

  String _extractErrorMessage(dynamic raw, int? statusCode) {
    if (raw is Map) {
      final msg = raw['message'] ?? (raw['error'] is Map ? (raw['error'] as Map)['message'] : null);
      if (msg != null && msg.toString().trim().isNotEmpty) return msg.toString();
    }
    return 'Không thể tải dữ liệu phép (HTTP ${statusCode ?? 'err'})';
  }

  /// `GET /api/hrm/v1/me/leave-balances?year=` (không nhận `employeeId`)
  Future<HrmMyLeaveBalances> getMyLeaveBalances({required int year}) async {
    final res = await _dio.get(
      '/hrm/v1/me/leave-balances',
      queryParameters: {'year': year},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    if (res.statusCode == 200) {
      return HrmMyLeaveBalances.fromJson(_unwrap(res.data));
    }
    final msg = _extractErrorMessage(res.data, res.statusCode);
    if (res.statusCode == 403) throw MyLeaveForbiddenException(msg);
    throw Exception(msg);
  }

  /// `GET /api/hrm/v1/me/comp-off?page=&pageSize=` (không nhận `employeeId`)
  Future<HrmMyCompOff> getMyCompOff({int page = 1, int pageSize = 20}) async {
    final res = await _dio.get(
      '/hrm/v1/me/comp-off',
      queryParameters: {'page': page, 'pageSize': pageSize},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    if (res.statusCode == 200) {
      return HrmMyCompOff.fromJson(_unwrap(res.data));
    }
    final msg = _extractErrorMessage(res.data, res.statusCode);
    if (res.statusCode == 403) throw MyLeaveForbiddenException(msg);
    throw Exception(msg);
  }
}
