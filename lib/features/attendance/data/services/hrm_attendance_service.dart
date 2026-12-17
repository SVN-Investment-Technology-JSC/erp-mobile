import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import '../models/hrm_attendance_models.dart';
import '../../../workspace/data/models/workspace_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../workspace/data/services/workspace_service.dart';
import 'linkable_projects.dart';
import '../../../../core/i18n/app_i18n.dart';

import '../../../requests/domain/request_group_logic.dart';
part 'hrm_attendance_service_requests.dart';
part 'hrm_attendance_service_profile.dart';

class HrmAttendanceService {
  final Dio _dio;

  /// `dio` chỉ dùng cho kiểm thử (truyền Dio giả); mặc định tự dựng như trước.
  HrmAttendanceService({Dio? dio})
      : _dio = dio ??
            Dio(BaseOptions(
              baseUrl: AuthProvider.authBaseUrl,
              connectTimeout: const Duration(seconds: 8),
              receiveTimeout: const Duration(seconds: 15),
            )) {
    if (dio == null) ApiClientHelper.configureDio(_dio);
  }

  // Local state cache for seamless mobile experience
  AttendanceRecord? _todayRecord;

  // 1. Get Attendance Context (Shift, Rules, Sites)
  Future<AttendanceContext?> getAttendanceContext() async {
    final endpoints = [
      '/hrm/v1/my-attendance-context',
      '/hrm/v1/attendance/context',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(
          ep,
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 && response.data != null) {
          final data = response.data['data'] ?? response.data;
          if (data is Map<String, dynamic>) {
            return AttendanceContext.fromJson(data);
          }
        }
      } catch (_) {}
    }
    return null;
  }

  // 3. Check-In (Quẹt thẻ Vào ca)
  Future<AttendanceRecord> checkIn({
    String? employeeId,
    String verificationMethod = 'GPS',
    double? latitude,
    double? longitude,
    double? accuracy,
    String deviceId = 'mobile-device-savina',
  }) async {
    final now = DateTime.now();
    final idempotencyKey = 'checkin-${now.millisecondsSinceEpoch}';

    try {
      final response = await _dio.post(
        '/hrm/v1/attendance/check-in',
        options: Options(headers: {
          'Idempotency-Key': idempotencyKey,
          'X-Device-Id': deviceId,
        }),
        // Same payload as the web portal: the server uses its own clock and validates GPS against the sites.
        data: {
          'employeeId': ?employeeId,
          'externalEventId': idempotencyKey,
          'verificationMethod': verificationMethod,
          'deviceId': deviceId,
          'latitude': ?latitude,
          'longitude': ?longitude,
          'accuracy': ?accuracy,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = response.data['data'] ?? response.data;
        _todayRecord = AttendanceRecord.fromJson(data as Map<String, dynamic>);
        return _todayRecord!;
      }
      throw Exception('svc_hrm.checkin_failed'.tr(args: {'code': response.statusCode}));
    } catch (e) {
      if (e is DioException) {
        debugPrint('[HrmAttendanceService] checkIn error status: ${e.response?.statusCode}, data: ${e.response?.data}');
      } else {
        debugPrint('[HrmAttendanceService] checkIn error: $e');
      }
      rethrow;
    }
  }

  // 4. Check-Out (Quẹt thẻ Ra ca)
  Future<AttendanceRecord> checkOut({
    String? employeeId,
    String verificationMethod = 'GPS',
    double? latitude,
    double? longitude,
    double? accuracy,
    String deviceId = 'mobile-device-savina',
  }) async {
    final now = DateTime.now();
    final idempotencyKey = 'checkout-${now.millisecondsSinceEpoch}';

    try {
      final response = await _dio.post(
        '/hrm/v1/attendance/check-out',
        options: Options(headers: {
          'Idempotency-Key': idempotencyKey,
          'X-Device-Id': deviceId,
        }),
        data: {
          'employeeId': ?employeeId,
          'externalEventId': idempotencyKey,
          'verificationMethod': verificationMethod,
          'deviceId': deviceId,
          'latitude': ?latitude,
          'longitude': ?longitude,
          'accuracy': ?accuracy,
        },
      );
      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = response.data['data'] ?? response.data;
        _todayRecord = AttendanceRecord.fromJson(data as Map<String, dynamic>);
        return _todayRecord!;
      }
      throw Exception('svc_hrm.checkout_failed'.tr(args: {'code': response.statusCode}));
    } catch (e) {
      if (e is DioException) {
        debugPrint('[HrmAttendanceService] checkOut error status: ${e.response?.statusCode}, data: ${e.response?.data}');
      } else {
        debugPrint('[HrmAttendanceService] checkOut error: $e');
      }
      rethrow;
    }
  }

  // 5. Get Today Status (Chỉ lấy bản ghi của CHÍNH nhân viên hiện tại)
  Future<AttendanceRecord?> getTodayAttendance({String? targetWorkDate, String? employeeId}) async {
    final now = DateTime.now();
    final todayStr = targetWorkDate ?? '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    try {
      // 1:1 với Web: Ưu tiên gọi /hrm/v1/my-attendance (chỉ trả về dữ liệu của chính người đang đăng nhập)
      final response = await _dio.get(
        '/hrm/v1/my-attendance',
        options: Options(validateStatus: (status) => true),
      );
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data['data'] ?? response.data['items'] ?? response.data;
        if (data is List && data.isNotEmpty) {
          for (final item in data) {
            if (item is Map<String, dynamic>) {
              final rec = AttendanceRecord.fromJson(item);
              if (rec.workDate == todayStr) {
                if (employeeId == null || employeeId.isEmpty || rec.employeeId == employeeId) {
                  _todayRecord = rec;
                  return _todayRecord;
                }
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getTodayAttendance my-attendance info: $e');
    }

    // Nếu có employeeId cụ thể và my-attendance không có, gọi endpoint scoped với employee_id
    if (employeeId != null && employeeId.isNotEmpty) {
      try {
        final response = await _dio.get(
          '/hrm/v1/attendance',
          queryParameters: {'employee_id': employeeId, 'from': todayStr, 'to': todayStr},
          options: Options(validateStatus: (status) => true),
        );
        if (response.statusCode == 200 && response.data != null) {
          final data = response.data['data'] ?? response.data['items'] ?? response.data;
          if (data is List && data.isNotEmpty) {
            for (final item in data) {
              if (item is Map<String, dynamic>) {
                final rec = AttendanceRecord.fromJson(item);
                if (rec.workDate == todayStr && rec.employeeId == employeeId) {
                  _todayRecord = rec;
                  return _todayRecord;
                }
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] getTodayAttendance scoped attendance info: $e');
      }
    }

    _todayRecord = null;
    return null;
  }

  // 6. Get Attendance History (Sổ chấm công cá nhân - 1:1 Web /my-attendance)
  Future<List<AttendanceRecord>> getAttendanceHistory({String? employeeId, String? from, String? to, String? status}) async {
    try {
      // 1:1 với Web: Chấm công cá nhân gọi /hrm/v1/my-attendance để chỉ lấy dữ liệu của chính mình
      if (employeeId == null) {
        try {
          final myResp = await _dio.get(
            '/hrm/v1/my-attendance',
            options: Options(validateStatus: (s) => s != null && s < 500),
          );
          if (myResp.statusCode == 200 && myResp.data != null) {
            final dynamic raw = myResp.data['data'] ?? myResp.data['items'] ?? myResp.data;
            if (raw is List) {
              var list = raw.map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>)).toList();
              if (from != null) list = list.where((r) => r.workDate.compareTo(from) >= 0).toList();
              if (to != null) list = list.where((r) => r.workDate.compareTo(to) <= 0).toList();
              if (status != null && status != 'ALL') list = list.where((r) => r.status == status).toList();
              return list;
            }
          }
        } catch (_) {}
      }

      // Khi có employee_id cụ thể hoặc fallback
      final response = await _dio.get(
        '/hrm/v1/attendance',
        queryParameters: {
          'employee_id': ?employeeId,
          'from': ?from,
          'to': ?to,
          if (status != null && status != 'ALL') 'status': status,
        },
      );
      if (response.statusCode == 200 && response.data != null) {
        final dynamic raw = response.data['data'] ?? response.data['items'] ?? response.data;
        if (raw is List) {
          return raw.map((e) => AttendanceRecord.fromJson(e as Map<String, dynamic>)).toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getAttendanceHistory error: $e');
    }
    return [];
  }

  // 6.0. Get Attendance Data (Dữ liệu chấm công toàn hệ thống 1:1 Web)
  Future<Map<String, dynamic>> getAttendanceData({
    required String from,
    required String to,
    String? q,
    String? status,
    String? employeeId,
    int page = 1,
    int pageSize = 50,
  }) async {
    final endpoints = [
      '/hrm/v1/attendance-data',
      '/attendance-data',
      '/hrm/v1/attendance',
      '/attendance',
    ];
    for (final ep in endpoints) {
      try {
        final res = await _dio.get(
          ep,
          queryParameters: {
            'from': from,
            'to': to,
            'page': page,
            'page_size': pageSize,
            if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
            if (status != null && status != 'ALL' && status.isNotEmpty) 'status': status,
            if (employeeId != null && employeeId.isNotEmpty) 'employee_id': employeeId,
          },
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (res.statusCode == 200 && res.data != null) {
          final dynamic raw = res.data['data'] ?? res.data['items'] ?? res.data;
          final dynamic meta = res.data['meta'] ?? {};
          final List<HrmAttendanceDataRow> rows = [];
          if (raw is List) {
            for (final item in raw) {
              if (item is Map<String, dynamic>) {
                rows.add(HrmAttendanceDataRow.fromJson(item));
              }
            }
          }
          return {
            'data': rows,
            'meta': meta is Map ? meta : {},
            'total': meta is Map ? (meta['total'] ?? rows.length) : rows.length,
          };
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] getAttendanceData error on $ep: $e');
      }
    }
    return {'data': <HrmAttendanceDataRow>[], 'meta': {}, 'total': 0};
  }

  /// Điều chỉnh số phút công thủ công cho 1 ngày (`POST /hrm/v1/timesheet-months/:month/adjust`, quyền `hrm.timesheet.adjust`)
  Future<bool> adjustTimesheetDay({
    required String monthKey,
    required String employeeId,
    required String workDate,
    required int paidMinutes,
    required String reason,
  }) async {
    final payload = {
      'employeeId': employeeId,
      'date': workDate,
      'paidMinutes': paidMinutes,
      'reason': reason.trim(),
    };
    for (final ep in [
      '/hrm/v1/timesheet-months/$monthKey/adjust',
      '/api/hrm/v1/timesheet-months/$monthKey/adjust',
    ]) {
      try {
        final res = await _dio.post(
          ep,
          data: payload,
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (res.statusCode == 200 || res.statusCode == 201) return true;
      } catch (e) {
        debugPrint('[HrmAttendanceService] adjustTimesheetDay error on $ep: $e');
      }
    }
    return false;
  }

  // 6.0.1 Get Attendance Events (Lượt quẹt gốc theo nhân viên và ngày 1:1 Web)
  Future<List<HrmAttendanceRawEvent>> getAttendanceEvents({
    required String employeeId,
    required String workDate,
  }) async {
    final day = workDate.length >= 10 ? workDate.substring(0, 10) : workDate;
    final endpoints = [
      '/hrm/v1/attendance-events',
      '/attendance-events',
    ];
    for (final ep in endpoints) {
      try {
        final res = await _dio.get(
          ep,
          queryParameters: {
            'employee_id': employeeId,
            'from': day,
            'to': day,
            'page': '1',
            'page_size': '100',
          },
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (res.statusCode == 200 && res.data != null) {
          final dynamic raw = res.data['data'] ?? res.data['items'] ?? res.data;
          if (raw is List) {
            final List<HrmAttendanceRawEvent> events = [];
            for (final item in raw) {
              if (item is Map<String, dynamic>) {
                events.add(HrmAttendanceRawEvent.fromJson(item));
              }
            }
            events.sort((a, b) => a.occurredAt.compareTo(b.occurredAt));
            return events;
          }
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] getAttendanceEvents error on $ep: $e');
      }
    }
    return [];
  }

  // 6.0.2 HR Adjust Attendance Events (POST /hrm/v1/attendance-events/adjust — 1:1 Web)
  Future<Map<String, dynamic>> adjustAttendanceEvents({
    required String employeeId,
    required String workDate,
    required String reason,
    List<String> voidEventIds = const [],
    List<Map<String, String>> addPunches = const [],
  }) async {
    final day = workDate.length >= 10 ? workDate.substring(0, 10) : workDate;
    final payload = <String, dynamic>{
      'employeeId': employeeId,
      'workDate': day,
      'reason': reason.trim(),
      if (voidEventIds.isNotEmpty) 'voidEventIds': voidEventIds,
      if (addPunches.isNotEmpty) 'addPunches': addPunches,
    };
    try {
      final res = await _dio.post(
        '/hrm/v1/attendance-events/adjust',
        data: payload,
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'ok': true, 'data': res.data is Map ? res.data['data'] : res.data};
      }
      final msg = (res.data is Map ? (res.data['message'] ?? res.data['error']) : null)?.toString() ??
          'Không điều chỉnh được dữ liệu chấm công (HTTP ${res.statusCode}).';
      return {'ok': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] adjustAttendanceEvents error: $e');
      return {'ok': false, 'message': 'Lỗi kết nối khi điều chỉnh dữ liệu chấm công.'};
    }
  }

  // 6.1. Get Timesheet Board (Bảng công ma trận & Bảng công của tôi đồng bộ Web)
  Future<HrmTimesheetBoard?> getTimesheetBoard({
    required String month,
    bool self = true,
    int page = 1,
    int pageSize = 100,
    String? query,
  }) async {
    final endpoints = [
      '/hrm/v1/timesheet-board',
      '/timesheet-board',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(
          ep,
          queryParameters: {
            'month': month,
            if (self) 'self': '1',
            if (!self) 'page': '$page',
            if (!self) 'page_size': '$pageSize',
            if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
          },
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 && response.data != null) {
          final data = response.data['data'] ?? response.data;
          if (data is Map<String, dynamic>) {
            return HrmTimesheetBoard.fromJson(data);
          }
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] getTimesheetBoard error on $ep: $e');
      }
    }
    return null;
  }

  // 6.2. Tính công toàn bộ nhân sự tháng (Calculate Timesheet - Web synchronized)
  Future<HrmTimesheetCalculateResult?> calculateTimesheet({required String month}) async {
    final endpoints = [
      '/hrm/v1/timesheet-months/$month/calculate',
      '/timesheet-months/$month/calculate',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.post(
          ep,
          data: {},
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 && response.data != null) {
          final data = response.data['data'] ?? response.data;
          if (data is Map<String, dynamic>) {
            return HrmTimesheetCalculateResult.fromJson(data);
          }
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] calculateTimesheet error on $ep: $e');
      }
    }
    return null;
  }

  // 6.3. Lấy điều kiện chốt kỳ công / đơn từ (Get Close State & Blockers - Web synchronized)
  Future<HrmMonthCloseState?> getTimesheetCloseState({required String month}) async {
    final endpoints = [
      '/hrm/v1/timesheet-months/$month/close-state',
      '/timesheet-months/$month/close-state',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(
          ep,
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 && response.data != null) {
          final data = response.data['data'] ?? response.data;
          if (data is Map<String, dynamic>) {
            return HrmMonthCloseState.fromJson(data);
          }
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] getTimesheetCloseState error on $ep: $e');
      }
    }
    return null;
  }

  // 6.4. Chốt đơn từ trong tháng (Close Requests - Web synchronized)
  Future<Map<String, dynamic>> closeRequests({required String month}) async {
    final endpoints = [
      '/hrm/v1/timesheet-months/$month/close-requests',
      '/timesheet-months/$month/close-requests',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.post(
          ep,
          data: {},
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          return {'success': true};
        }
        final msg = response.data?['message'] ?? response.data?['error'] ?? 'svc_hrm.close_requests_failed'.tr(args: {'code': response.statusCode});
        return {'success': false, 'message': msg.toString()};
      } catch (e) {
        debugPrint('[HrmAttendanceService] closeRequests error on $ep: $e');
      }
    }
    return {'success': false, 'message': 'svc_hrm.cannot_connect'.tr()};
  }

  // 6.5. Chốt bảng công của tháng (Close / Lock Timesheet - Web synchronized)
  Future<Map<String, dynamic>> closeTimesheet({required String month}) async {
    final endpoints = [
      '/hrm/v1/timesheet-months/$month/close',
      '/timesheet-months/$month/close',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.post(
          ep,
          data: {},
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          return {'success': true};
        }
        final msg = response.data?['message'] ?? response.data?['error'] ?? 'svc_hrm.close_timesheet_failed'.tr(args: {'code': response.statusCode});
        return {'success': false, 'message': msg.toString()};
      } catch (e) {
        debugPrint('[HrmAttendanceService] closeTimesheet error on $ep: $e');
      }
    }
    return {'success': false, 'message': 'svc_hrm.cannot_connect'.tr()};
  }

  // 6.6. Mở lại kỳ công (Reopen Timesheet - Web synchronized)
  Future<Map<String, dynamic>> reopenTimesheet({required String month, String reason = ''}) async {
    final endpoints = [
      '/hrm/v1/timesheet-months/$month/reopen',
      '/timesheet-months/$month/reopen',
    ];
    for (final ep in endpoints) {
      try {
        final response = await _dio.post(
          ep,
          data: {'reason': reason.trim()},
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          return {'success': true};
        }
        final msg = response.data?['message'] ?? response.data?['error'] ?? 'svc_hrm.reopen_failed'.tr(args: {'code': response.statusCode});
        return {'success': false, 'message': msg.toString()};
      } catch (e) {
        debugPrint('[HrmAttendanceService] reopenTimesheet error on $ep: $e');
      }
    }
    return {'success': false, 'message': 'svc_hrm.cannot_connect'.tr()};
  }

  final List<LeaveType> _cachedLeaveTypes = [];

  static const int maxAttachmentBytes = 10 * 1024 * 1024;
}
