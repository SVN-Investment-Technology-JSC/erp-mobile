import 'package:dio/dio.dart';

import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../domain/approval_progress_logic.dart';

/// Lỗi thao tác duyệt có thông điệp tiếng Việt lấy từ máy chủ (hiện nguyên văn cho người dùng).
class HrmApprovalException implements Exception {
  final String message;
  final ApprovalFailure? failure;

  const HrmApprovalException(this.message, {this.failure});

  @override
  String toString() => message;
}

/// API tiến độ duyệt đơn HRM: số ở bốn tab, người duyệt từng suất, rút lại duyệt. Máy chủ cũ chưa có
/// các đường dẫn này (404) thì trả rỗng / null để màn hình dự phòng, không ném lỗi.
class HrmApprovalProgressService {
  /// Truyền [dio] khi kiểm thử; mặc định dùng cùng cấu hình (địa chỉ, cookie, CSRF) như các API HRM khác.
  HrmApprovalProgressService({Dio? dio}) : _dioOverride = dio;

  static final HrmApprovalProgressService instance = HrmApprovalProgressService();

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

  /// `GET /hrm/v1/request-approval-counts`. Null khi máy chủ chưa hỗ trợ, lỗi mạng hay sai hình dạng.
  Future<ApprovalTabCounts?> fetchCounts({String? search, String? department, String? from, String? to, String? currentStep}) async {
    try {
      final res = await _dio.get<dynamic>(
        '/hrm/v1/request-approval-counts',
        queryParameters: {
          if ((search ?? '').trim().isNotEmpty) 'search': search!.trim(),
          if ((department ?? '').isNotEmpty) 'department': department,
          if ((from ?? '').isNotEmpty) 'from': from,
          if ((to ?? '').isNotEmpty) 'to': to,
          if ((currentStep ?? '').isNotEmpty) 'currentStep': currentStep,
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode != 200) return null;
      return parseApprovalTabCounts(res.data);
    } catch (_) {
      return null;
    }
  }

  /// `GET /hrm/v1/request-direct-approvals`: tóm tắt các đơn duyệt trực tiếp "tất cả phải duyệt". Rỗng khi lỗi / máy chủ cũ.
  Future<Map<String, DirectApprovalSummary>> fetchDirectApprovals() async {
    try {
      final res = await _dio.get<dynamic>(
        '/hrm/v1/request-direct-approvals',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode != 200) return const {};
      return parseDirectApprovals(res.data);
    } catch (_) {
      return const {};
    }
  }

  /// `POST /hrm/v1/requests/:kind/:id/withdraw-approval` `{reason}`. Ném [HrmApprovalException] kèm thông điệp máy chủ khi lỗi
  /// (409 `HRM_NO_MY_APPROVAL_TO_WITHDRAW`, `HRM_REQUEST_NOT_PENDING`...).
  Future<WithdrawResult> withdrawApproval(String kind, String id, String reason) async {
    final body = buildWithdrawBody(reason);
    if (body == null) throw const HrmApprovalException('Vui lòng nhập lý do rút lại duyệt.');
    final Response<dynamic> res;
    try {
      res = await _dio.post<dynamic>(
        '/hrm/v1/requests/${Uri.encodeComponent(normalizeRequestKind(kind))}/${Uri.encodeComponent(id)}/withdraw-approval',
        data: body,
        options: Options(validateStatus: (s) => s != null && s < 600),
      );
    } on DioException {
      throw const HrmApprovalException('Không kết nối được máy chủ. Kiểm tra mạng rồi thử lại.');
    }
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) return WithdrawResult.fromBody(res.data);
    final failure = parseApprovalFailure(status, res.data);
    if (status == 404 && failure == null) {
      throw const HrmApprovalException('Máy chủ chưa hỗ trợ rút lại duyệt. Vui lòng thử lại sau.');
    }
    throw HrmApprovalException(failure?.message ?? 'Không thể rút lại duyệt (HTTP $status).', failure: failure);
  }
}
