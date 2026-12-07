import 'package:dio/dio.dart';

import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../domain/post_approval_edit_logic.dart';
import '../domain/post_approval_edit_models.dart';

/// API sửa đơn HRM SAU KHI đã duyệt (`/api/hrm/v1/requests/:kind/:id/edit-approved/...`). Hợp đồng: web
/// `docs/hrm-sua-don-sau-duyet.md`. `:kind` nhận khoá API (`leave|ot|business_trip|correction|shift_change|advance`).
///
/// Mọi lỗi được đổi thành [HrmPostApprovalException] có thông báo tiếng Việt (409 `HRM_STALE_VERSION` đã nạp lại,
/// 409 `HRM_PERIOD_LOCKED` kỳ đã chốt, các mã còn lại lấy nội dung từ máy chủ).
class HrmPostApprovalService {
  /// Truyền [dio] khi kiểm thử; mặc định dùng cùng cấu hình (địa chỉ, cookie, CSRF) như các API HRM khác.
  HrmPostApprovalService({Dio? dio}) : _dioOverride = dio;

  static final HrmPostApprovalService instance = HrmPostApprovalService();

  final Dio? _dioOverride;
  Dio? _defaultDio;

  Dio get _dio {
    final injected = _dioOverride;
    if (injected != null) return injected;
    return _defaultDio ??= () {
      final d = Dio(BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
      ));
      ApiClientHelper.configureDio(d);
      return d;
    }();
  }

  static String _base(String kind, String id) =>
      '/hrm/v1/requests/${Uri.encodeComponent(kind)}/${Uri.encodeComponent(id)}/edit-approved';

  /// Gọi và trả phần `data`; ném [HrmPostApprovalException] khi lỗi.
  Future<Map<String, dynamic>> _call(String method, String path, {Object? body}) async {
    final Response<dynamic> res;
    try {
      res = await _dio.request<dynamic>(
        path,
        data: body,
        options: Options(method: method, validateStatus: (s) => s != null && s < 600),
      );
    } on DioException catch (e) {
      final r = e.response;
      if (r != null) throw postApprovalErrorFrom(statusCode: r.statusCode, body: r.data);
      throw const HrmPostApprovalException(message: 'Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.');
    }
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) return unwrapPostApprovalData(res.data);
    throw postApprovalErrorFrom(statusCode: status, body: res.data);
  }

  /// Người gọi có sửa được đơn này không (hiện/ẩn nút "Chỉnh sửa"). Quyền `hrm.read`.
  Future<HrmPostApprovalCapability> capability(String kind, String id) async =>
      HrmPostApprovalCapability.fromJson(await _call('GET', '${_base(kind, id)}/capability'));

  /// Chạy thử (rollback, không ghi): thay đổi và hậu quả dự kiến.
  Future<HrmPostApprovalPreview> preview(
    String kind,
    String id, {
    required String reason,
    required String expectedUpdatedAt,
    required Map<String, dynamic> changes,
  }) async =>
      HrmPostApprovalPreview.fromJson(await _call(
        'POST',
        '${_base(kind, id)}/preview',
        body: _body(reason, expectedUpdatedAt, changes),
      ));

  /// Sửa thật. [idempotencyKey] mặc định sinh mới; gửi lại cùng khoá thì máy chủ trả kết quả lần đã ghi.
  Future<HrmPostApprovalResult> edit(
    String kind,
    String id, {
    required String reason,
    required String expectedUpdatedAt,
    required Map<String, dynamic> changes,
    String? idempotencyKey,
  }) async =>
      HrmPostApprovalResult.fromJson(await _call(
        'POST',
        _base(kind, id),
        body: {
          ..._body(reason, expectedUpdatedAt, changes),
          'idempotencyKey': idempotencyKey ?? newIdempotencyKey(),
        },
      ));

  /// Lịch sử điều chỉnh (mới nhất trước; đơn thuộc nhóm trả cả nhóm). Quyền `hrm.self.read`.
  Future<HrmPostApprovalHistory> history(String kind, String id) async =>
      HrmPostApprovalHistory.fromJson(await _call('GET', '${_base(kind, id)}/history'));

  static Map<String, dynamic> _body(String reason, String expectedUpdatedAt, Map<String, dynamic> changes) => {
        'reason': normalizeEditReason(reason),
        'expectedUpdatedAt': expectedUpdatedAt,
        'changes': changes,
      };
}
