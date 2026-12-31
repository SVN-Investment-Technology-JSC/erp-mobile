import 'package:dio/dio.dart';
import '../../../core/network/api_client_helper.dart';
import '../../../core/utils/error_handler.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/audit_models.dart';

class AuditException implements Exception {
  AuditException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Gọi API nhật ký hoạt động — cùng đường dẫn như web (`/api/platform/v1/audit/me|events`).
class AuditService {
  AuditService() {
    ApiClientHelper.configureDio(_dio);
  }

  /// Thay được trong test (lớp giả kế thừa và ghi đè [page]/[users]).
  static AuditService instance = AuditService();

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
  ));

  /// `admin` = nhật ký của mọi người (chỉ quản trị doanh nghiệp), còn lại = lịch sử của chính mình.
  Future<AuditPage> page({required bool admin, required AuditFilters filters, String? cursor}) async {
    try {
      final res = await _dio.get(
        admin ? '/platform/v1/audit/events' : '/platform/v1/audit/me',
        queryParameters: {...filters.toQuery(admin: admin), 'limit': '50', 'cursor': ?cursor},
      );
      final d = res.data;
      return AuditPage.fromJson(d is Map ? Map<String, dynamic>.from(d) : const {});
    } catch (e) {
      throw AuditException(ApiErrorHandler.parse(e, defaultMessage: 'Không tải được nhật ký hoạt động.'));
    }
  }

  /// Các lần đăng nhập sai của một dòng nhật ký (chỉ quản trị doanh nghiệp): một lần, hoặc cả cửa sổ của cảnh báo.
  Future<AuditLoginTrace> loginTrace(int seq) async {
    try {
      final res = await _dio.get('/platform/v1/audit/events/$seq/login-trace');
      final d = res.data;
      return AuditLoginTrace.fromJson(d is Map ? Map<String, dynamic>.from(d) : const {});
    } catch (e) {
      throw AuditException(ApiErrorHandler.parse(e, defaultMessage: 'Không tải được chi tiết lần đăng nhập sai.'));
    }
  }

  Future<List<AuditUser>> users() async {
    try {
      final res = await _dio.get('/platform/v1/tenant-users');
      final list = (res.data is Map ? (res.data as Map)['users'] : null) as List? ?? const [];
      return [
        for (final u in list)
          if (u is Map) AuditUser((u['id'] ?? '').toString(), ((u['fullName'] ?? '').toString().trim().isNotEmpty ? u['fullName'] : u['email'] ?? '').toString()),
      ];
    } catch (e) {
      throw AuditException(ApiErrorHandler.parse(e, defaultMessage: 'Không tải được danh sách người dùng.'));
    }
  }
}
