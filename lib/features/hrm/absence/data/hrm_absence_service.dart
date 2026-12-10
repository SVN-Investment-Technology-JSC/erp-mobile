import 'package:dio/dio.dart';

import '../../../../core/network/api_client_helper.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../domain/absence_logic.dart';
import '../domain/absence_models.dart';

/// Lỗi có thông báo tiếng Việt của máy chủ (400 sai giờ / ngoài ca, 409 trùng khoảng giờ...).
class HrmAbsenceException implements Exception {
  final String message;
  const HrmAbsenceException(this.message);

  @override
  String toString() => message;
}

/// API đơn vắng mặt (`/hrm/v1/absence-requests`, `/hrm/v1/request-reasons?kind=ABSENCE`). Hợp đồng: web
/// `docs/hrm-don-vang-mat.md`. Duyệt / từ chối / huỷ đi chung đường của các loại đơn khác (`HrmService`,
/// `HrmAttendanceService.cancelCorrection`).
class HrmAbsenceService {
  /// Truyền [dio] khi kiểm thử; mặc định dùng cùng cấu hình (địa chỉ, cookie, CSRF) như các API HRM khác.
  HrmAbsenceService({Dio? dio}) : _dioOverride = dio;

  static final HrmAbsenceService instance = HrmAbsenceService();

  final Dio? _dioOverride;
  Dio? _defaultDio;

  Dio get _dio {
    final injected = _dioOverride;
    if (injected != null) return injected;
    return _defaultDio ??= () {
      final d = Dio(
        BaseOptions(
          baseUrl: AuthProvider.authBaseUrl,
          connectTimeout: const Duration(seconds: 10),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );
      ApiClientHelper.configureDio(d);
      return d;
    }();
  }

  static dynamic _data(dynamic body) =>
      body is Map ? (body['data'] ?? body['items'] ?? body) : body;

  /// Lý do vắng mặt đang dùng, theo thứ tự cấu hình. Chưa có lý do nào thì thử tạo lý do mặc định một lần
  /// (người không có quyền cấu hình sẽ bị từ chối và nhận danh sách rỗng).
  Future<List<AbsenceReason>> reasons() async {
    Future<List<AbsenceReason>> fetch() async {
      final res = await _dio.get<dynamic>(
        '/hrm/v1/request-reasons',
        queryParameters: {'kind': 'ABSENCE', 'active': 'true'},
      );
      final list = _data(res.data);
      if (list is! List) return const [];
      final out = list
          .whereType<Map>()
          .map((e) => AbsenceReason.fromJson(Map<String, dynamic>.from(e)))
          .where((r) => r.id.isNotEmpty && r.name.isNotEmpty)
          .toList();
      out.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      return out;
    }

    final first = await fetch();
    if (first.isNotEmpty) return first;
    try {
      await _dio.post<dynamic>('/hrm/v1/request-reasons/defaults');
      return await fetch();
    } catch (_) {
      return first;
    }
  }

  /// Ca của một ngày của CHÍNH người gọi (bảng công cá nhân). Không biết ca thì null (máy chủ vẫn kiểm khi gửi).
  Future<AbsenceShift?> myShiftOn(String date) async {
    if (date.length < 10) return null;
    try {
      final res = await _dio.get<dynamic>(
        '/hrm/v1/timesheet-board',
        queryParameters: {'month': date.substring(0, 7), 'self': '1'},
      );
      final data = _data(res.data);
      final employees = data is Map ? data['employees'] : null;
      if (employees is! List || employees.isEmpty || employees.first is! Map) {
        return null;
      }
      final days = (employees.first as Map)['days'];
      final day = days is Map ? days[date.substring(0, 10)] : null;
      if (day is! Map) return null;
      final start = day['shiftStart']?.toString();
      final end = day['shiftEnd']?.toString();
      if (start == null || end == null) return null;
      return AbsenceShift(
        start: start,
        end: end,
        breakStart: day['shiftBreakStart']?.toString(),
        breakEnd: day['shiftBreakEnd']?.toString(),
      );
    } catch (_) {
      return null;
    }
  }

  /// Tạo đơn. Lỗi nghiệp vụ ném [HrmAbsenceException] với thông báo tiếng Việt của máy chủ.
  Future<HrmAbsenceRequest> create(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post<dynamic>(
        '/hrm/v1/absence-requests',
        data: payload,
      );
      final data = _data(res.data);
      if (data is Map) {
        return HrmAbsenceRequest.fromJson(Map<String, dynamic>.from(data));
      }
      throw const HrmAbsenceException('Máy chủ trả về dữ liệu không đúng.');
    } on DioException catch (e) {
      throw HrmAbsenceException(ApiErrorHandler.parse(e));
    }
  }

  /// Danh sách đơn vắng mặt: của một nhân viên, theo trạng thái, hoặc đơn đến lượt người gọi duyệt.
  Future<List<HrmAbsenceRequest>> list({
    String? employeeId,
    String? status,
    bool forApproval = false,
  }) async {
    final res = await _dio.get<dynamic>(
      '/hrm/v1/absence-requests',
      queryParameters: {
        if (employeeId != null && employeeId.isNotEmpty)
          'employee_id': employeeId,
        if (status != null && status.isNotEmpty) 'status': status,
        if (forApproval) 'forApproval': '1',
      },
    );
    final list = _data(res.data);
    if (list is! List) return const [];
    return list
        .whereType<Map>()
        .map((e) => HrmAbsenceRequest.fromJson(Map<String, dynamic>.from(e)))
        .toList();
  }

  Future<HrmAbsenceRequest?> get(String id) async {
    try {
      final res = await _dio.get<dynamic>(
        '/hrm/v1/absence-requests/${Uri.encodeComponent(id)}',
      );
      final data = _data(res.data);
      return data is Map
          ? HrmAbsenceRequest.fromJson(Map<String, dynamic>.from(data))
          : null;
    } on DioException {
      return null;
    }
  }
}
