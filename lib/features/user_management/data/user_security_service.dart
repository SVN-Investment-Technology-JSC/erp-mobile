import 'package:dio/dio.dart';
import '../../../core/network/api_client_helper.dart';
import '../../../core/utils/error_handler.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/user_security_models.dart';

/// Gọi API bảo mật và phân quyền của một người dùng — cùng đường dẫn như web `tenant-api.ts`
/// (`/api/platform/v1/tenant-users/:id/...`). Lỗi trả thành câu tiếng Việt của máy chủ.
class UserSecurityService {
  UserSecurityService._() {
    ApiClientHelper.configureDio(_dio);
  }
  static final UserSecurityService instance = UserSecurityService._();

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
  ));

  String _enc(String v) => Uri.encodeComponent(v);

  Future<Map<String, dynamic>> _map(Future<Response<dynamic>> req, String fallback) async {
    try {
      final res = await req;
      final d = res.data;
      return d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
    } catch (e) {
      throw UserSecurityException(ApiErrorHandler.parse(e, defaultMessage: fallback));
    }
  }

  /// Trạng thái chặn đăng nhập (cần quyền sửa người dùng).
  Future<LoginLockStatus> loginLock(String userId) async =>
      LoginLockStatus.fromJson(await _map(_dio.get('/platform/v1/tenant-users/${_enc(userId)}/login-lock'), 'Không đọc được trạng thái đăng nhập.'));

  /// Mở khoá đăng nhập: xoá số lần nhập sai để người này đăng nhập lại ngay.
  Future<void> unlockLogin(String userId) async {
    await _map(_dio.post('/platform/v1/tenant-users/${_enc(userId)}/login-lock/unlock'), 'Không thể mở khoá đăng nhập.');
  }

  /// Danh mục action của tenant (nhãn tiếng Việt và nhóm) — nguồn chuẩn, giống web `TENANT_PERMISSION_ACTIONS`.
  Future<List<PermissionActionDef>> actionCatalog() async {
    final j = await _map(_dio.get('/platform/v1/tenant-permission-actions'), 'Không đọc được danh mục quyền.');
    return [
      for (final a in (j['actions'] as List? ?? const []))
        if (a is Map) PermissionActionDef.fromJson(Map<String, dynamic>.from(a)),
    ];
  }

  Future<UserGrants> grants(String userId) async =>
      UserGrants.fromJson(await _map(_dio.get('/platform/v1/tenant-users/${_enc(userId)}/permission-grants'), 'Không đọc được quyền bổ sung.'));

  /// Thay toàn bộ quyền bổ sung (ngoài vai trò) của người dùng.
  Future<UserGrants> saveGrants(String userId, List<String> actionKeys) async => UserGrants.fromJson(
        await _map(_dio.put('/platform/v1/tenant-users/${_enc(userId)}/permission-grants', data: {'actionKeys': actionKeys}), 'Không thể lưu quyền bổ sung.'),
      );

  Future<List<AuthAuditEntry>> history(String userId) async {
    final j = await _map(_dio.get('/platform/v1/tenant-users/${_enc(userId)}/authorization-history'), 'Không đọc được lịch sử quyền.');
    return [
      for (final e in (j['entries'] as List? ?? const []))
        if (e is Map) AuthAuditEntry.fromJson(Map<String, dynamic>.from(e)),
    ];
  }

  /// Đặt lại mật khẩu của người dùng khác (`PATCH tenant-users/:id {password}`), cần quyền sửa người dùng.
  Future<void> resetPassword(String userId, String password) async {
    await _map(_dio.patch('/platform/v1/tenant-users/${_enc(userId)}', data: {'password': password}), 'Không thể đặt lại mật khẩu.');
  }
}

class UserSecurityException implements Exception {
  final String message;
  const UserSecurityException(this.message);
  @override
  String toString() => message;
}
