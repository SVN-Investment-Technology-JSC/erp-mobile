import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';
import '../models/hrm_attendance_models.dart';
import '../models/workspace_models.dart';
import '../providers/auth_provider.dart';
import '../utils/error_handler.dart';
import 'api_client_helper.dart';
import 'workspace_service.dart';
import '../core/i18n/app_i18n.dart';

class HrmAttendanceService {
  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 15),
  ));

  HrmAttendanceService() {
    ApiClientHelper.configureDio(_dio);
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

  // 6.5. Get Leave Types (Loại nghỉ phép)
  Future<List<LeaveType>> getLeaveTypes() async {
    if (_cachedLeaveTypes.isNotEmpty) return _cachedLeaveTypes;
    final uuidRegex = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');

    // 1. Try multiple possible leave types endpoints
    final candidateEndpoints = [
      '/api/hrm/v1/leave-types?active=true',
      '/hrm/v1/leave-types?active=true',
      '/api/hrm/v1/leave-types',
      '/hrm/v1/leave-types',
      '/hrm/v1/leaves/types',
      '/hrm/v1/leave-policies',
      '/hrm/v1/leaves',
    ];

    for (final ep in candidateEndpoints) {
      try {
        final response = await _dio.get(ep);
        if (response.statusCode == 200 && response.data != null) {
          final dynamic raw = response.data['data'] ?? response.data['items'] ?? response.data;
          if (raw is List && raw.isNotEmpty) {
            for (final item in raw) {
              if (item is Map<String, dynamic>) {
                final lt = LeaveType.fromJson(item);
                if (lt.id.isNotEmpty && !_cachedLeaveTypes.any((t) => t.id == lt.id)) {
                  _cachedLeaveTypes.add(lt);
                }
              }
            }
            if (_cachedLeaveTypes.isNotEmpty) {
              debugPrint('[HrmAttendanceService] Loaded ${_cachedLeaveTypes.length} leave types from $ep');
              return _cachedLeaveTypes;
            }
          }
        }
      } catch (_) {}
    }

    // 2. Extract real leave type UUIDs from existing /hrm/v1/leave-requests
    try {
      final lrRes = await _dio.get('/hrm/v1/leave-requests');
      if (lrRes.statusCode == 200 && lrRes.data != null) {
        final dynamic raw = lrRes.data['data'] ?? lrRes.data['items'] ?? lrRes.data;
        if (raw is List) {
          for (final item in raw) {
            final lt = item['leave_type'] ?? item['leaveType'];
            if (lt is Map<String, dynamic> && lt['id'] != null && uuidRegex.hasMatch(lt['id'].toString())) {
              final parsed = LeaveType.fromJson(lt);
              if (!_cachedLeaveTypes.any((t) => t.id == parsed.id)) {
                _cachedLeaveTypes.add(parsed);
              }
            } else {
              final tid = item['leave_type_id']?.toString() ?? item['leaveTypeId']?.toString() ?? '';
              if (tid.isNotEmpty && uuidRegex.hasMatch(tid) && !_cachedLeaveTypes.any((t) => t.id == tid)) {
                _cachedLeaveTypes.add(LeaveType(
                  id: tid,
                  code: item['leave_type_code']?.toString() ?? 'ANNUAL',
                  name: item['leave_type_name']?.toString() ?? 'svc_hrm.lt_annual'.tr(),
                ));
              }
            }
          }
          if (_cachedLeaveTypes.isNotEmpty) {
            debugPrint('[HrmAttendanceService] Extracted ${_cachedLeaveTypes.length} real leave types from /hrm/v1/leave-requests');
            return _cachedLeaveTypes;
          }
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] Extract from leave-requests error: $e');
    }

    // 3. Auto-create standard leave types if tenant has none yet
    final defaultTypes = [
      {'code': 'ANNUAL', 'name': 'svc_hrm.lt_annual'.tr(), 'unit': 'DAYS', 'paid': true, 'active': true, 'deductBalance': true, 'negativeLimit': 2},
      {'code': 'SICK', 'name': 'svc_hrm.lt_sick'.tr(), 'unit': 'DAYS', 'paid': true, 'active': true, 'deductBalance': false, 'negativeLimit': 0},
      {'code': 'SPECIAL', 'name': 'svc_hrm.lt_special'.tr(), 'unit': 'DAYS', 'paid': true, 'active': true, 'deductBalance': false, 'negativeLimit': 0},
      {'code': 'UNPAID', 'name': 'svc_hrm.lt_unpaid'.tr(), 'unit': 'DAYS', 'paid': false, 'active': true, 'deductBalance': false, 'negativeLimit': 0},
    ];
    for (final dt in defaultTypes) {
      try {
        final seedRes = await _dio.post('/hrm/v1/leave-types', data: dt);
        if (seedRes.statusCode == 200 || seedRes.statusCode == 201) {
          final data = seedRes.data['data'] ?? seedRes.data;
          if (data is Map<String, dynamic> && data['id'] != null) {
            final parsed = LeaveType.fromJson(data);
            if (!_cachedLeaveTypes.any((t) => t.id == parsed.id)) {
              _cachedLeaveTypes.add(parsed);
            }
          }
        }
      } catch (_) {}
    }

    return _cachedLeaveTypes;
  }

  // 6.6. Resolve Request Reason ID by Kind (BUSINESS_TRIP, ATTENDANCE_CORRECTION, OVERTIME, SHIFT_CHANGE)
  Future<String?> _resolveReasonIdForKind(String kind) async {
    try {
      final res = await _dio.get('/hrm/v1/request-reasons', queryParameters: {'kind': kind, 'active': 'true'});
      final list = (res.data is Map ? res.data['data'] : res.data) as List?;
      if (list != null && list.isNotEmpty) {
        final firstId = list.first['id']?.toString();
        if (firstId != null && firstId.isNotEmpty) {
          return firstId;
        }
      }
      // If no reasons exist for this kind, try seeding default reasons
      try {
        await _dio.post('/hrm/v1/request-reasons/defaults');
        final retryRes = await _dio.get('/hrm/v1/request-reasons', queryParameters: {'kind': kind, 'active': 'true'});
        final retryList = (retryRes.data is Map ? retryRes.data['data'] : retryRes.data) as List?;
        if (retryList != null && retryList.isNotEmpty) {
          return retryList.first['id']?.toString();
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('[HrmAttendanceService] _resolveReasonIdForKind($kind) error: $e');
    }
    return null;
  }

  // 6.7. Get Request Reasons by Kind from backend (OVERTIME, BUSINESS_TRIP, ATTENDANCE_CORRECTION, SHIFT_CHANGE)
  Future<List<HrmRequestReason>> getRequestReasons(String kind) async {
    try {
      final res = await _dio.get('/hrm/v1/request-reasons', queryParameters: {'kind': kind, 'active': 'true'});
      final list = (res.data is Map ? res.data['data'] : res.data) as List?;
      if (list != null && list.isNotEmpty) {
        return list.map((json) => HrmRequestReason.fromJson(json as Map<String, dynamic>)).toList();
      }
      try {
        await _dio.post('/hrm/v1/request-reasons/defaults');
        final retryRes = await _dio.get('/hrm/v1/request-reasons', queryParameters: {'kind': kind, 'active': 'true'});
        final retryList = (retryRes.data is Map ? retryRes.data['data'] : retryRes.data) as List?;
        if (retryList != null && retryList.isNotEmpty) {
          return retryList.map((json) => HrmRequestReason.fromJson(json as Map<String, dynamic>)).toList();
        }
      } catch (_) {}
    } catch (e) {
      debugPrint('[HrmAttendanceService] getRequestReasons($kind) error: $e');
    }
    return [];
  }

  // 6.8. Get Linkable Projects from Workspace (Dự án liên quan - Đồng bộ 1:1 với Web ESS loadLinkableProjects)
  static List<ProjectItem>? _cachedLinkableProjects;
  static DateTime? _cachedLinkableProjectsAt;

  Future<List<ProjectItem>> getLinkableProjects({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedLinkableProjects != null &&
        _cachedLinkableProjectsAt != null &&
        DateTime.now().difference(_cachedLinkableProjectsAt!) < const Duration(minutes: 2)) {
      return _cachedLinkableProjects!;
    }

    final List<ProjectItem> allProjects = [];
    const maxPages = 20;
    const pageSize = 60;

    for (final baseEndpoint in ['/api/workspace/v1/projects', '/workspace/v1/projects']) {
      try {
        allProjects.clear();
        for (int page = 1; page <= maxPages; page++) {
          final res = await _dio.get(
            baseEndpoint,
            queryParameters: {
              'page': page,
              'pageSize': pageSize,
            },
            options: Options(validateStatus: (s) => s != null && s < 500),
          );
          if (res.statusCode != 200 || res.data == null) break;
          final raw = res.data;
          final list = (raw is Map ? (raw['items'] ?? raw['data']) : raw) as List?;
          if (list == null || list.isEmpty) break;

          final items = list
              .whereType<Map>()
              .map((e) => ProjectItem.fromJson(Map<String, dynamic>.from(e)))
              .toList();
          allProjects.addAll(items);

          final total = raw is Map ? (raw['total'] is num ? (raw['total'] as num).toInt() : 0) : 0;
          if (items.length < pageSize || (total > 0 && allProjects.length >= total)) break;
        }

        if (allProjects.isNotEmpty) {
          break;
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] getLinkableProjects $baseEndpoint error: $e');
      }
    }

    // Fallback via WorkspaceService if needed
    if (allProjects.isEmpty) {
      try {
        final ws = WorkspaceService();
        final list = await ws.getProjects();
        allProjects.addAll(list);
      } catch (e) {
        debugPrint('[HrmAttendanceService] WorkspaceService fallback error: $e');
      }
    }

    if (allProjects.isEmpty) return [];

    // Filter matching Web canSubmit:
    // Only projects where user participates (owner, manager, member) or has project update permission
    final canSubmitList = allProjects.where((p) => p.canSubmit).toList();
    final candidateList = canSubmitList.isNotEmpty ? canSubmitList : allProjects;

    // Filter out completed and cancelled projects
    final filtered = candidateList.where((p) => p.status != 'completed' && p.status != 'cancelled').toList()
      ..sort((a, b) => a.code.compareTo(b.code));
    _cachedLinkableProjects = filtered;
    _cachedLinkableProjectsAt = DateTime.now();
    return filtered;
  }

  /// Đảm bảo mốc thời gian gửi lên Backend ERP được chuyển về chuẩn UTC ISO 8601 (.000Z)
  /// khớp chính xác múi giờ Việt Nam (UTC+7 -> UTC)
  static String _ensureUtcIso(String dtStr, String fallbackDate, String fallbackTime) {
    if (dtStr.endsWith('Z')) return dtStr;
    try {
      DateTime dt;
      if (dtStr.contains('T')) {
        dt = DateTime.parse(dtStr);
      } else {
        dt = DateTime.parse('${dtStr.isNotEmpty ? dtStr : fallbackDate}T$fallbackTime');
      }
      // Trừ 7 tiếng từ giờ Việt Nam (UTC+7) để ra giờ UTC chuẩn cho backend
      final utc = dt.subtract(const Duration(hours: 7));
      final y = utc.year.toString().padLeft(4, '0');
      final m = utc.month.toString().padLeft(2, '0');
      final d = utc.day.toString().padLeft(2, '0');
      final h = utc.hour.toString().padLeft(2, '0');
      final min = utc.minute.toString().padLeft(2, '0');
      final s = utc.second.toString().padLeft(2, '0');
      return '$y-$m-${d}T$h:$min:$s.000Z';
    } catch (_) {
      return dtStr.endsWith('Z') ? dtStr : '$dtStr.000Z';
    }
  }

  // 7. Create Attendance Correction / ESS Request (Làm đơn & đồng bộ lên hệ thống)
  Future<AttendanceCorrection> createCorrection({
    String? employeeId,
    String? attendanceId,
    String? leaveTypeId,
    String? reasonId,
    String? projectId,
    String? projectCode,
    String? projectName,
    String? draftId,
    String? expectedUpdatedAt,
    required String requestDate,
    String? fromDate,
    String? toDate,
    required String newCheckInAt,
    required String newCheckOutAt,
    required String reason,
    double duration = 1.0,
    bool isNegativeLeave = false,
    String? requestKind,
    String? businessTripType,
    String? destination,
    String? workDepartment,
    String? vehicle,
    List<Map<String, dynamic>>? extraRanges,
    String? nextDayRest,
    String? attachmentFileId,
    String? onBehalfReason,
  }) async {
    debugPrint('[HrmAttendanceService] createCorrection START: $reason, date: $requestDate, leaveTypeId: $leaveTypeId, duration: $duration, draftId: $draftId, requestKind: $requestKind, extraRanges: ${extraRanges?.length}, nextDayRest: $nextDayRest');

    final cleanReason = reason.contains('] ') ? reason.substring(reason.indexOf('] ') + 2) : reason;
    final lowerReason = reason.toLowerCase();
    final fromDateClean = fromDate ?? (newCheckInAt.length >= 10 ? newCheckInAt.substring(0, 10) : requestDate);
    final toDateClean = toDate ?? (newCheckOutAt.length >= 10 ? newCheckOutAt.substring(0, 10) : requestDate);
    final inTimeClean = newCheckInAt.contains('T')
        ? newCheckInAt
        : (newCheckInAt.length >= 10 ? '${newCheckInAt.substring(0, 10)}T07:30:00' : '${requestDate}T07:30:00');

    final uuidRegex = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
    String? validUuidLeaveTypeId = (leaveTypeId != null && uuidRegex.hasMatch(leaveTypeId)) ? leaveTypeId : null;

    if (validUuidLeaveTypeId == null) {
      final types = await getLeaveTypes();
      for (final t in types) {
        if (uuidRegex.hasMatch(t.id)) {
          if (lowerReason.contains(t.name.toLowerCase()) || (t.code.isNotEmpty && reason.toUpperCase().contains(t.code.toUpperCase()))) {
            validUuidLeaveTypeId = t.id;
            break;
          }
        }
      }
      validUuidLeaveTypeId ??= types.where((t) => uuidRegex.hasMatch(t.id)).firstOrNull?.id;
    }

    // Determine ESS Request Category
    String requestType = requestKind ?? 'LEAVE';
    if (requestKind == null) {
      if (lowerReason.startsWith('[nghỉ') ||
          lowerReason.contains('nghỉ') ||
          lowerReason.contains('phép') ||
          validUuidLeaveTypeId != null) {
        requestType = 'LEAVE';
      } else if (lowerReason.contains('công tác') || lowerReason.contains('business')) {
        requestType = 'BUSINESS_TRIP';
      } else if (lowerReason.contains('thêm giờ') || lowerReason.contains('overtime') || lowerReason.contains('ot') || lowerReason.contains('tăng ca')) {
        requestType = 'OVERTIME';
      } else if (lowerReason.contains('tạm ứng') || lowerReason.contains('advance')) {
        requestType = 'SALARY_ADVANCE';
      } else if (lowerReason.contains('đổi ca') || lowerReason.contains('shift')) {
        requestType = 'SHIFT_CHANGE';
      } else if ((attendanceId != null && attendanceId.isNotEmpty) ||
          lowerReason.contains('giải trình') ||
          lowerReason.contains('điều chỉnh công') ||
          lowerReason.contains('quên') ||
          lowerReason.contains('bổ sung công')) {
        requestType = 'ATTENDANCE_CORRECTION';
      }
    }

    final isEmpUuid = employeeId != null && uuidRegex.hasMatch(employeeId);

    // 1. LEAVE REQUEST (Đơn xin nghỉ phép)
    if (requestType == 'LEAVE') {
      try {
        final Map<String, dynamic> leavePayload = {
          'leaveTypeId': ?validUuidLeaveTypeId,
          'leave_type_id': ?validUuidLeaveTypeId,
          'duration': duration > 0 ? duration : 1.0,
          'isNegativeLeave': isNegativeLeave,
          'is_negative_leave': isNegativeLeave,
          'reason': cleanReason.isNotEmpty ? cleanReason : reason,
          'description': cleanReason.isNotEmpty ? cleanReason : reason,
          'fromDate': fromDateClean,
          'toDate': toDateClean,
          'from_date': fromDateClean,
          'to_date': toDateClean,
          'fromAt': _ensureUtcIso(inTimeClean, fromDateClean, '07:30:00'),
          'toAt': _ensureUtcIso(newCheckOutAt, toDateClean, '17:00:00'),
          'requestDate': requestDate,
          'request_date': requestDate,
          if (attachmentFileId != null && attachmentFileId.isNotEmpty)
            'attachmentFileId': attachmentFileId,
          if (onBehalfReason != null && onBehalfReason.trim().isNotEmpty)
            'onBehalfReason': onBehalfReason.trim(),
          if (extraRanges != null && extraRanges.isNotEmpty)
            'extraRanges': extraRanges.map((r) => {
              ...r,
              if (r['fromAt'] != null) 'fromAt': _ensureUtcIso(r['fromAt'].toString(), r['fromDate']?.toString() ?? fromDateClean, '07:30:00'),
              if (r['toAt'] != null) 'toAt': _ensureUtcIso(r['toAt'].toString(), r['toDate']?.toString() ?? toDateClean, '17:00:00'),
            }).toList(),
        };

        // Step 1: Sync draft to backend first (matching Web persistRequest behavior)
        String? actualDraftId = draftId;
        String? actualExpectedUpdatedAt = expectedUpdatedAt;

        try {
          final savedDraft = await saveDraft(
            kind: 'leave',
            draftId: (draftId != null && !draftId.startsWith('DFT-')) ? draftId : null,
            employeeId: isEmpUuid ? employeeId : null,
            payload: leavePayload,
            expectedUpdatedAt: expectedUpdatedAt,
          );
          if (savedDraft != null) {
            actualDraftId = savedDraft.id;
            actualExpectedUpdatedAt = savedDraft.createdAt;
          }
        } catch (draftErr) {
          debugPrint('[HrmAttendanceService] sync draft before leave-requests error: $draftErr');
        }

        // Step 2: Submit leave request
        final Map<String, dynamic> payload = {
          if (isEmpUuid) 'employeeId': employeeId,
          if (isEmpUuid) 'employee_id': employeeId,
          'leaveTypeId': ?validUuidLeaveTypeId,
          'leave_type_id': ?validUuidLeaveTypeId,
          if (actualDraftId != null && !actualDraftId.startsWith('DFT-')) 'draftId': actualDraftId,
          'expectedUpdatedAt': ?actualExpectedUpdatedAt,
          ...leavePayload,
        };
        debugPrint('[HrmAttendanceService] /hrm/v1/leave-requests payload: $payload');
        final leaveResponse = await _dio.post(
          '/hrm/v1/leave-requests',
          data: payload,
        );
        if (leaveResponse.statusCode == 200 || leaveResponse.statusCode == 201) {
          final data = leaveResponse.data['data'] ?? leaveResponse.data;
          return AttendanceCorrection.fromJson(data as Map<String, dynamic>);
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/leave-requests ERROR status: ${e.response?.statusCode}, body: ${e.response?.data}');
        }
        final err = ApiErrorHandler.parse(e);
        throw Exception(err);
      }

      throw Exception('svc_hrm.leave_create_failed'.tr());
    }

    // 2. ATTENDANCE CORRECTION (Giải trình công)
    if (requestType == 'ATTENDANCE_CORRECTION') {
      try {
        final actualReasonId = reasonId ?? await _resolveReasonIdForKind('ATTENDANCE_CORRECTION');
        final isPunchOut = lowerReason.contains('giờ ra') || lowerReason.contains('checkout') || lowerReason.contains('ra ca');
        final punchIso = isPunchOut
            ? _ensureUtcIso(newCheckOutAt, toDateClean, '17:00:00')
            : _ensureUtcIso(inTimeClean, fromDateClean, '07:30:00');
        final punchKind = isPunchOut ? 'OUT' : 'IN';
        final response = await _dio.post(
          '/hrm/v1/attendance-corrections',
          data: {
            if (isEmpUuid) 'employeeId': employeeId,
            if (attendanceId != null && attendanceId.isNotEmpty) 'attendanceId': attendanceId,
            'reasonId': ?actualReasonId,
            'requestDate': requestDate,
            'punches': [
              {'kind': punchKind, 'at': punchIso}
            ],
            'reason': cleanReason.isNotEmpty ? cleanReason : reason,
            'description': cleanReason.isNotEmpty ? cleanReason : reason,
            if (attachmentFileId != null && attachmentFileId.isNotEmpty) ...{
              'attachmentFileId': attachmentFileId,
              'attributes': {'attachmentFileId': attachmentFileId},
            },
            if (onBehalfReason != null && onBehalfReason.trim().isNotEmpty)
              'onBehalfReason': onBehalfReason.trim(),
          },
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          final data = response.data['data'] ?? response.data;
          return AttendanceCorrection.fromJson(data as Map<String, dynamic>);
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/attendance-corrections ERROR: ${e.response?.statusCode} - ${e.response?.data}');
        }
        final err = ApiErrorHandler.parse(e);
        throw Exception(err);
      }
    }

    // 3. OVERTIME (Làm thêm giờ)
    if (requestType == 'OVERTIME') {
      try {
        final actualReasonId = reasonId ?? await _resolveReasonIdForKind('OVERTIME');
        String extractVnHm(String raw, String fallback) {
          if (!raw.contains('T')) return fallback;
          final parsed = DateTime.tryParse(raw);
          if (parsed != null) {
            final vn = (parsed.isUtc || raw.endsWith('Z'))
                ? parsed.add(const Duration(hours: 7))
                : parsed;
            return '${vn.hour.toString().padLeft(2, '0')}:${vn.minute.toString().padLeft(2, '0')}';
          }
          return raw.split('T').last.substring(0, 5);
        }
        final otStartTime = extractVnHm(newCheckInAt, '18:00');
        final otEndTime = extractVnHm(newCheckOutAt, '21:00');

        int plannedMinutes = (duration * 60).round();
        if (plannedMinutes <= 0) {
          try {
            final sParts = otStartTime.split(':').map(int.parse).toList();
            final eParts = otEndTime.split(':').map(int.parse).toList();
            final sMins = sParts[0] * 60 + sParts[1];
            final eMins = eParts[0] * 60 + eParts[1];
            plannedMinutes = eMins < sMins ? (24 * 60 - sMins) + eMins : eMins - sMins;
          } catch (_) {}
        }
        if (plannedMinutes <= 0) plannedMinutes = 180;

        // Loại OT (ngày thường, đêm, cuối tuần, lễ) do máy chủ suy ra theo chính sách OT từ fromAt/toAt (1:1 với Web)
        final otRes = await _dio.post(
          '/hrm/v1/ot-requests',
          data: {
            if (isEmpUuid) 'employeeId': employeeId,
            'reasonId': ?actualReasonId,
            if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
            if (projectCode != null && projectCode.isNotEmpty) 'projectCode': projectCode,
            if (projectName != null && projectName.isNotEmpty) 'projectName': projectName,
            'workDate': fromDateClean,
            'startTime': otStartTime,
            'endTime': otEndTime,
            'fromAt': _ensureUtcIso(newCheckInAt, fromDateClean, '18:00:00'),
            'toAt': _ensureUtcIso(newCheckOutAt, toDateClean, '21:00:00'),
            'plannedMinutes': plannedMinutes,
            'nextDayRest': nextDayRest ?? 'NONE',
            'reason': cleanReason.isNotEmpty ? cleanReason : reason,
            'description': cleanReason.isNotEmpty ? cleanReason : reason,
            if (attachmentFileId != null && attachmentFileId.isNotEmpty)
              'attachmentFileId': attachmentFileId,
            'attributes': {
              if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
              if (projectCode != null && projectCode.isNotEmpty) 'projectCode': projectCode,
              if (projectName != null && projectName.isNotEmpty) 'projectName': projectName,
              if (attachmentFileId != null && attachmentFileId.isNotEmpty)
                'attachmentFileId': attachmentFileId,
            },
          },
        );
        if (otRes.statusCode == 200 || otRes.statusCode == 201) {
          final data = otRes.data['data'] ?? otRes.data;
          return AttendanceCorrection.fromJson(data as Map<String, dynamic>);
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/ot-requests ERROR: ${e.response?.statusCode} - ${e.response?.data}');
        }
        final err = ApiErrorHandler.parse(e);
        throw Exception(err);
      }
    }

    // 4. BUSINESS TRIP (Công tác)
    if (requestType == 'BUSINESS_TRIP') {
      try {
        final actualReasonId = reasonId ?? await _resolveReasonIdForKind('BUSINESS_TRIP');
        final bType = (businessTripType != null && businessTripType.isNotEmpty) ? businessTripType : 'DOMESTIC';
        final dest = (destination != null && destination.trim().isNotEmpty)
            ? destination.trim()
            : (cleanReason.isNotEmpty ? cleanReason : 'Công tác theo kế hoạch');

        final tripFromAt = _ensureUtcIso(newCheckInAt, fromDateClean, '07:30:00');
        final tripToAt = _ensureUtcIso(newCheckOutAt, toDateClean, '17:00:00');

        final tripRes = await _dio.post(
          '/hrm/v1/business-trip-requests',
          data: {
            if (isEmpUuid) 'employeeId': employeeId,
            'reasonId': ?actualReasonId,
            if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
            if (projectCode != null && projectCode.isNotEmpty) 'projectCode': projectCode,
            if (projectName != null && projectName.isNotEmpty) 'projectName': projectName,
            'businessTripType': bType,
            if (onBehalfReason != null && onBehalfReason.trim().isNotEmpty)
              'onBehalfReason': onBehalfReason.trim(),
            'destination': dest,
            'fromDate': fromDateClean,
            'toDate': toDateClean,
            'fromAt': tripFromAt,
            'toAt': tripToAt,
            'daysCount': duration > 0 ? (duration < 1.0 ? 1 : duration.ceil()) : 1,
            'allowOt': false,
            'reason': cleanReason.isNotEmpty ? cleanReason : reason,
            'description': cleanReason.isNotEmpty ? cleanReason : reason,
            'attributes': {
              if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
              if (projectCode != null && projectCode.isNotEmpty) 'projectCode': projectCode,
              if (projectName != null && projectName.isNotEmpty) 'projectName': projectName,
              if (workDepartment != null && workDepartment.trim().isNotEmpty)
                'workDepartment': workDepartment.trim(),
              if (vehicle != null && vehicle.trim().isNotEmpty && vehicle != 'Không cần phương tiện')
                'vehicle': vehicle.trim(),
              if (attachmentFileId != null && attachmentFileId.isNotEmpty)
                'attachmentFileId': attachmentFileId,
            },
          },
        );
        if (tripRes.statusCode == 200 || tripRes.statusCode == 201) {
          final data = tripRes.data['data'] ?? tripRes.data;
          return AttendanceCorrection.fromJson(data as Map<String, dynamic>);
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/business-trip-requests ERROR: ${e.response?.statusCode} - ${e.response?.data}');
        }
        final err = ApiErrorHandler.parse(e);
        throw Exception(err);
      }
    }

    // 5. SALARY ADVANCE (Tạm ứng lương)
    if (requestType == 'SALARY_ADVANCE') {
      try {
        final advRes = await _dio.post(
          '/hrm/v1/salary-advance-requests',
          data: {
            if (isEmpUuid) 'employeeId': employeeId,
            'requestDate': fromDateClean,
            'requestedAmount': 5000000,
            'numberOfInstallments': 1,
            'reason': cleanReason.isNotEmpty ? cleanReason : reason,
            'description': cleanReason.isNotEmpty ? cleanReason : reason,
            if (attachmentFileId != null && attachmentFileId.isNotEmpty) ...{
              'attachmentFileId': attachmentFileId,
              'attributes': {'attachmentFileId': attachmentFileId},
            },
            if (onBehalfReason != null && onBehalfReason.trim().isNotEmpty)
              'onBehalfReason': onBehalfReason.trim(),
          },
        );
        if (advRes.statusCode == 200 || advRes.statusCode == 201) {
          final data = advRes.data['data'] ?? advRes.data;
          return AttendanceCorrection.fromJson(data as Map<String, dynamic>);
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/salary-advance-requests ERROR: ${e.response?.statusCode} - ${e.response?.data}');
        }
        final err = ApiErrorHandler.parse(e);
        throw Exception(err);
      }
    }

    // 6. SHIFT CHANGE (Đổi ca)
    if (requestType == 'SHIFT_CHANGE') {
      try {
        final reasonId = await _resolveReasonIdForKind('SHIFT_CHANGE');
        final shiftRes = await _dio.post(
          '/hrm/v1/shift-change-requests',
          data: {
            if (isEmpUuid) 'employeeId': employeeId,
            'reasonId': ?reasonId,
            'changeType': 'CHANGE',
            'fromDate': fromDateClean,
            'toDate': toDateClean,
            'reason': cleanReason.isNotEmpty ? cleanReason : reason,
            'description': cleanReason.isNotEmpty ? cleanReason : reason,
            if (attachmentFileId != null && attachmentFileId.isNotEmpty) ...{
              'attachmentFileId': attachmentFileId,
              'attributes': {'attachmentFileId': attachmentFileId},
            },
            if (onBehalfReason != null && onBehalfReason.trim().isNotEmpty)
              'onBehalfReason': onBehalfReason.trim(),
          },
        );
        if (shiftRes.statusCode == 200 || shiftRes.statusCode == 201) {
          final data = shiftRes.data['data'] ?? shiftRes.data;
          return AttendanceCorrection.fromJson(data as Map<String, dynamic>);
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/shift-change-requests ERROR: ${e.response?.statusCode} - ${e.response?.data}');
        }
        final err = ApiErrorHandler.parse(e);
        throw Exception(err);
      }
    }

    throw Exception('svc_hrm.proposal_create_failed'.tr());
  }

  // 8. Get Corrections & Requests (Synced from Web and Mobile for all 7 types)
  Future<List<AttendanceCorrection>> getCorrections({
    String? status,
    bool selfOnly = false,
    String? employeeId,
  }) async {
    final List<AttendanceCorrection> remoteCorrections = [];
    debugPrint('[HrmAttendanceService] getCorrections START with status: $status, selfOnly: $selfOnly');

    String? targetEmployeeId = employeeId?.trim();
    if (selfOnly && (targetEmployeeId == null || targetEmployeeId.isEmpty)) {
      final ctx = await getAttendanceContext();
      targetEmployeeId = ctx?.employeeId.trim();
    }
    // Tài khoản chưa liên kết hồ sơ nhân sự (vd: admin) -> "Đơn từ của tôi" luôn rỗng (1:1 với Web).
    if (selfOnly && (targetEmployeeId == null || targetEmployeeId.isEmpty)) {
      return [];
    }

    // 8.1 Fetch direct approvers index & employee options for name lookup (matching Web)
    final Map<String, String> directApprovers = {};
    final Map<String, String> peopleMap = {};

    await Future.wait([
      () async {
        try {
          final daRes = await _dio.get('/hrm/v1/request-direct-approvers');
          if (daRes.statusCode == 200 && daRes.data != null) {
            final list = (daRes.data['data'] as List<dynamic>?) ?? [];
            for (final item in list) {
              if (item is Map<String, dynamic>) {
                final rId = item['requestId']?.toString() ?? '';
                final aName = item['assigneeName']?.toString() ?? '';
                if (rId.isNotEmpty && aName.isNotEmpty) {
                  directApprovers[rId] = aName;
                }
              }
            }
          }
        } catch (e) {
          debugPrint('[HrmAttendanceService] get request-direct-approvers error: $e');
        }
      }(),
      () async {
        try {
          final endpoints = [
            '/hrm/v1/employee-options?page=1&page_size=100',
            '/api/hrm/v1/employee-options?page=1&page_size=100',
          ];
          for (final ep in endpoints) {
            try {
              final eoRes = await _dio.get(ep);
              if (eoRes.statusCode == 200 && eoRes.data != null) {
                final list = (eoRes.data['data'] as List<dynamic>?) ?? [];
                for (final item in list) {
                  if (item is Map<String, dynamic>) {
                    final eId = item['employeeId']?.toString() ?? '';
                    final uId = item['userId']?.toString() ?? '';
                    final fName = item['fullName']?.toString() ?? '';
                    if (fName.isNotEmpty) {
                      if (eId.isNotEmpty) peopleMap[eId] = fName;
                      if (uId.isNotEmpty) peopleMap[uId] = fName;
                    }
                  }
                }
                if (peopleMap.isNotEmpty) break;
              }
            } catch (_) {}
          }
        } catch (e) {
          debugPrint('[HrmAttendanceService] get employee-options error: $e');
        }
      }(),
    ]);

    final endpointConfigs = [
      {'ep': '/hrm/v1/ot-requests', 'kind': 'ot', 'prefix': 'OT-'},
      {'ep': '/hrm/v1/leave-requests', 'kind': 'leave', 'prefix': 'LEAVE-'},
      {'ep': '/hrm/v1/business-trip-requests', 'kind': 'business_trip', 'prefix': 'TRIP-'},
      {'ep': '/hrm/v1/shift-change-requests', 'kind': 'shift_change', 'prefix': 'SHIFT-'},
      {'ep': '/hrm/v1/attendance-corrections', 'kind': 'correction', 'prefix': 'CORR-'},
      {'ep': '/hrm/v1/salary-advance-requests', 'kind': 'advance', 'prefix': 'ADV-'},
      {'ep': '/hrm/v1/profile-corrections', 'kind': 'profile_correction', 'prefix': 'PRO-'},
      {'ep': '/hrm/v1/custom-requests', 'kind': 'custom', 'prefix': 'REQ-'},
    ];

    await Future.wait(endpointConfigs.map((cfg) async {
      final ep = cfg['ep']!;
      final kind = cfg['kind']!;
      final prefix = cfg['prefix']!;
      try {
        final res = await _dio.get(
          ep,
          queryParameters: {
            if (status != null && status != 'ALL') 'status': status,
            if (selfOnly) 'self': 'true',
            if (selfOnly && targetEmployeeId != null && targetEmployeeId.isNotEmpty) 'employeeId': targetEmployeeId,
            if (selfOnly && targetEmployeeId != null && targetEmployeeId.isNotEmpty) 'employee_id': targetEmployeeId,
          },
        );
        if (res.statusCode == 200 && res.data != null) {
          final dynamic raw = res.data['data'] ?? res.data['items'] ?? res.data;
          if (raw is List) {
            for (final item in raw) {
              if (item is Map<String, dynamic>) {
                final id = item['id']?.toString() ?? item['code']?.toString() ?? '';
                // Đơn nghỉ nhiều khoản: không hiện khoản bổ sung thành dòng riêng (khớp 1:1 với Web isLeaveGroupFollower)
                if (kind == 'leave') {
                  final grpId = item['groupId']?.toString() ?? item['group_id']?.toString();
                  if (grpId != null && grpId.isNotEmpty && grpId != id) {
                    continue;
                  }
                }
                if (id.isNotEmpty && !remoteCorrections.any((c) => c.id == id)) {
                  final approver = directApprovers[id];
                  final parsed = AttendanceCorrection.fromJson(
                    item,
                    defaultKind: kind,
                    defaultCodePrefix: prefix,
                    directApproverName: approver,
                    nameLookup: peopleMap,
                  );
                  if (selfOnly && targetEmployeeId != null && targetEmployeeId.isNotEmpty) {
                    if (parsed.employeeId.trim() != targetEmployeeId) continue;
                  }
                  remoteCorrections.add(parsed);
                }
              }
            }
          }
        }
      } catch (e) {
        debugPrint('[HrmAttendanceService] get $ep error: $e');
      }
    }));

    // 8.2 Sort newest first (createdAt descending) - matching Web 1:1
    remoteCorrections.sort((a, b) {
      final timeA = DateTime.tryParse(a.createdAt)?.millisecondsSinceEpoch ?? 0;
      final timeB = DateTime.tryParse(b.createdAt)?.millisecondsSinceEpoch ?? 0;
      return timeB.compareTo(timeA);
    });

    if (status != null && status != 'ALL') {
      return remoteCorrections.where((c) => c.status == status).toList();
    }
    return remoteCorrections;
  }

  // 7.5. Get Drafts (Bản nháp từ /hrm/v1/request-drafts — 1:1 với Backend hrm-operations.controller.ts)
  Future<List<AttendanceCorrection>> getDrafts({String? employeeId}) async {
    final List<AttendanceCorrection> drafts = [];
    final kindNames = <String, String>{
      'leave': 'svc_hrm.kind_leave'.tr(),
      'ot': 'svc_hrm.kind_ot'.tr(),
      'business_trip': 'svc_hrm.kind_business_trip'.tr(),
      'shift_change': 'svc_hrm.kind_shift_change'.tr(),
      'correction': 'svc_hrm.kind_correction'.tr(),
      'advance': 'svc_hrm.kind_advance'.tr(),
      'profile_correction': 'svc_hrm.kind_profile_correction'.tr(),
    };

    try {
      final res = await _dio.get(
        '/hrm/v1/request-drafts',
        queryParameters: (employeeId != null && employeeId.isNotEmpty)
            ? {'employee_id': employeeId}
            : null,
      );
      if (res.statusCode == 200 && res.data != null) {
        final dynamic raw = res.data['data'] ?? res.data['items'] ?? res.data;
        if (raw is List) {
          for (final item in raw) {
            if (item is Map<String, dynamic>) {
              if (item.containsKey('payload') && item['payload'] is Map) {
                final payload = item['payload'] as Map<String, dynamic>;
                final kind = item['kind']?.toString() ?? 'leave';
                final typeName = kindNames[kind] ?? 'svc_hrm.kind_leave'.tr();
                final reason = payload['reason']?.toString() ??
                    payload['notes']?.toString() ??
                    payload['description']?.toString() ??
                    '';
                final rawDate = payload['fromDate']?.toString() ??
                    payload['workDate']?.toString() ??
                    payload['requestDate']?.toString() ??
                    item['updatedAt']?.toString() ??
                    DateTime.now().toIso8601String();
                final cleanDate = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
                final rawFrom = payload['fromDate']?.toString() ?? cleanDate;
                final rawTo = payload['toDate']?.toString() ?? cleanDate;
                double? dur;
                if (payload['duration'] != null) {
                  dur = double.tryParse(payload['duration'].toString());
                }

                final draftObj = AttendanceCorrection(
                  id: item['id']?.toString() ?? '',
                  employeeId: item['employeeId']?.toString() ?? item['employee_id']?.toString() ?? '',
                  attendanceId: payload['attendanceId']?.toString(),
                  requestDate: cleanDate,
                  fromDate: rawFrom.length >= 10 ? rawFrom.substring(0, 10) : rawFrom,
                  toDate: rawTo.length >= 10 ? rawTo.substring(0, 10) : rawTo,
                  reason: reason.isNotEmpty ? '[$typeName] $reason' : '[$typeName]',
                  duration: dur,
                  leaveTypeName: typeName,
                  status: 'DRAFT',
                  createdAt: item['updatedAt']?.toString() ??
                      item['createdAt']?.toString() ??
                      DateTime.now().toIso8601String(),
                );
                if (draftObj.id.isNotEmpty && !drafts.any((d) => d.id == draftObj.id)) {
                  drafts.add(draftObj);
                }
              } else {
                final parsed = AttendanceCorrection.fromJson(item);
                if (parsed.id.isNotEmpty && !drafts.any((d) => d.id == parsed.id)) {
                  drafts.add(parsed);
                }
              }
            }
          }
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getDrafts error: $e');
    }
    return drafts;
  }

  // 7.6. Save Draft to Backend (/hrm/v1/request-drafts/:kind)
  Future<AttendanceCorrection?> saveDraft({
    required String kind,
    String? draftId,
    String? employeeId,
    required Map<String, dynamic> payload,
    String? expectedUpdatedAt,
  }) async {
    try {
      final isEdit = draftId != null && draftId.isNotEmpty && !draftId.startsWith('DFT-');
      final url = isEdit ? '/hrm/v1/request-drafts/$kind/$draftId' : '/hrm/v1/request-drafts/$kind';
      final cleanEmployeeId = (employeeId != null && employeeId.contains('-')) ? employeeId : null;

      String? versionToUse = expectedUpdatedAt;
      if (isEdit && (versionToUse == null || !versionToUse.contains('T'))) {
        try {
          final resList = await _dio.get('/hrm/v1/request-drafts');
          final raw = resList.data['data'] ?? resList.data['items'] ?? resList.data;
          if (raw is List) {
            for (final item in raw) {
              if (item is Map<String, dynamic> && item['id']?.toString() == draftId) {
                versionToUse = item['updatedAt']?.toString() ?? item['updated_at']?.toString();
                break;
              }
            }
          }
        } catch (_) {}
      }

      final body = {
        'employeeId': ?cleanEmployeeId,
        'payload': payload,
        'expectedUpdatedAt': ?versionToUse,
      };

      debugPrint('[HrmAttendanceService] saveDraft isEdit: $isEdit, url: $url, body: $body');
      Response<dynamic> response;
      if (isEdit) {
        response = await _dio.patch(
          url,
          data: body,
          options: Options(validateStatus: (s) => s != null && s < 500),
        );

        if (response.statusCode == 400 || response.statusCode == 409) {
          debugPrint('[HrmAttendanceService] saveDraft got ${response.statusCode}, re-fetching fresh expectedUpdatedAt...');
          try {
            final resList = await _dio.get('/hrm/v1/request-drafts');
            final raw = resList.data['data'] ?? resList.data['items'] ?? resList.data;
            if (raw is List) {
              for (final item in raw) {
                if (item is Map<String, dynamic> && item['id']?.toString() == draftId) {
                  final fresh = item['updatedAt']?.toString() ?? item['updated_at']?.toString();
                  if (fresh != null) {
                    response = await _dio.patch(url, data: {
                      'payload': payload,
                      'expectedUpdatedAt': fresh,
                    });
                    break;
                  }
                }
              }
            }
          } catch (e) {
            debugPrint('[HrmAttendanceService] retry saveDraft error: $e');
          }
        }
      } else {
        response = await _dio.post(url, data: body);
      }

      if (response.statusCode == 200 || response.statusCode == 201) {
        final data = response.data['data'] ?? response.data;
        if (data is Map<String, dynamic>) {
          final kindNames = <String, String>{
            'leave': 'svc_hrm.kind_leave'.tr(),
            'ot': 'svc_hrm.kind_ot'.tr(),
            'business_trip': 'svc_hrm.kind_business_trip'.tr(),
            'shift_change': 'svc_hrm.kind_shift_change'.tr(),
            'correction': 'svc_hrm.kind_correction'.tr(),
            'advance': 'svc_hrm.kind_advance'.tr(),
            'profile_correction': 'svc_hrm.kind_profile_correction'.tr(),
          };
          final typeName = kindNames[kind] ?? 'svc_hrm.kind_leave'.tr();
          final innerPayload = (data['payload'] is Map) ? (data['payload'] as Map<String, dynamic>) : payload;
          final reason = innerPayload['reason']?.toString() ?? 'svc_hrm.draft'.tr();
          final rawDate = innerPayload['fromDate']?.toString() ?? innerPayload['workDate']?.toString() ?? data['updatedAt']?.toString() ?? DateTime.now().toIso8601String();
          final cleanDate = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;

          return AttendanceCorrection(
            id: data['id']?.toString() ?? draftId ?? 'DFT-${DateTime.now().millisecondsSinceEpoch}',
            employeeId: data['employeeId']?.toString() ?? employeeId ?? '',
            requestDate: cleanDate,
            fromDate: innerPayload['fromDate']?.toString() ?? cleanDate,
            toDate: innerPayload['toDate']?.toString() ?? cleanDate,
            reason: '[$typeName] $reason',
            duration: double.tryParse(innerPayload['duration']?.toString() ?? '1.0'),
            leaveTypeName: typeName,
            status: 'DRAFT',
            createdAt: data['updatedAt']?.toString() ?? DateTime.now().toIso8601String(),
          );
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] saveDraft error: $e');
    }
    return null;
  }

  Future<bool> deleteDraft(String id, {String kind = 'leave', String? expectedUpdatedAt}) async {
    final kindsToTry = [kind, 'leave', 'ot', 'business_trip', 'correction', 'shift_change', 'advance', 'profile_correction'];
    for (final k in kindsToTry) {
      try {
        final res = await _dio.delete(
          '/hrm/v1/request-drafts/$k/$id',
          data: {
            'expectedUpdatedAt': ?expectedUpdatedAt,
          },
        );
        if (res.statusCode == 200 || res.statusCode == 204) return true;
      } catch (e) {
        debugPrint('[HrmAttendanceService] deleteDraft for kind $k error: $e');
      }
    }
    return false;
  }

  Future<bool> cancelCorrection(String id, {String? kind}) async {
    debugPrint('[HrmAttendanceService] cancelCorrection START for id: $id, kind: $kind');

    // 1. Primary canonical endpoint matching Web 1:1: POST /hrm/v1/requests/:kind/:id/withdraw
    final kindsToTry = [
      if (kind != null && kind.isNotEmpty) kind,
      'ot',
      'leave',
      'business_trip',
      'shift_change',
      'correction',
      'advance',
      'profile_correction',
      'custom',
    ];

    final Set<String> uniqueKinds = {};
    for (final k in kindsToTry) {
      if (uniqueKinds.contains(k)) continue;
      uniqueKinds.add(k);

      try {
        final res = await _dio.post('/hrm/v1/requests/$k/$id/withdraw');
        if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
          debugPrint('[HrmAttendanceService] cancelCorrection SUCCESS via /hrm/v1/requests/$k/$id/withdraw');
          return true;
        }
      } catch (e) {
        if (e is DioException) {
          debugPrint('[HrmAttendanceService] /hrm/v1/requests/$k/$id/withdraw attempt failed: ${e.response?.statusCode} ${e.response?.data}');
          if (e.response?.statusCode == 400 || e.response?.statusCode == 409) {
            final msg = ApiErrorHandler.parse(e);
            throw Exception(msg);
          }
        }
      }
    }

    // 2. Fallback endpoints for older APIs
    final fallbackEndpoints = [
      '/hrm/v1/leave-requests/$id/cancel',
      '/hrm/v1/ot-requests/$id/cancel',
      '/hrm/v1/attendance-corrections/$id/cancel',
      '/hrm/v1/requests/$id/cancel',
      '/hrm/v1/leave-requests/$id/withdraw',
      '/hrm/v1/ot-requests/$id/withdraw',
    ];

    for (final ep in fallbackEndpoints) {
      try {
        final res = await _dio.post(ep);
        if (res.statusCode != null && res.statusCode! >= 200 && res.statusCode! < 300) {
          return true;
        }
      } catch (_) {}
    }

    return false;
  }

  // ==========================================
  // 8. MY PROFILE & INCOME (HỒ SƠ & PHIẾU LƯƠNG CỦA TÔI)
  // ==========================================
  Future<Map<String, dynamic>?> getMyProfile() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-profile',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? res.data;
        if (data is Map<String, dynamic>) return data;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getMyProfile error: $e');
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> getCareerHistory() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-profile/career-history',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getCareerHistory error: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getCareerEvents() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-profile/career-events',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getCareerEvents error: $e');
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getMyPayslips() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/my-payslips',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getMyPayslips error: $e');
    }
    return [];
  }

  Future<bool> updateMyProfile(Map<String, dynamic> updateData) async {
    final endpoints = [
      '/hrm/v1/my-profile',
      '/hrm/v1/profile',
    ];

    for (int attempt = 0; attempt < 2; attempt++) {
      for (final ep in endpoints) {
        try {
          final res = await _dio.patch(
            ep,
            data: updateData,
            options: Options(
              headers: {'Content-Type': 'application/json'},
              validateStatus: (status) => status != null && status < 500,
            ),
          );
          debugPrint('[HrmAttendanceService] updateMyProfile ($ep) status: ${res.statusCode}, response: ${res.data}');
          if (res.statusCode == 200 || res.statusCode == 204) {
            return true;
          }
          if (res.statusCode == 401 && attempt == 0) {
            debugPrint('[HrmAttendanceService] 401 received on updateMyProfile. Triggering silent relogin...');
            final renewed = await AuthProvider.silentRelogin();
            if (renewed) {
              break; // Break inner loop to retry outer loop with renewed token
            }
          }
        } catch (e) {
          debugPrint('[HrmAttendanceService] updateMyProfile ($ep) error: $e');
        }
      }
    }
    return false;
  }

  Future<Map<String, dynamic>?> getProfileDocuments(String employeeId) async {
    try {
      final res = await _dio.get(
        '/hrm/v1/employees/$employeeId/profile-documents',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? res.data;
        if (data is Map<String, dynamic>) return data;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getProfileDocuments error: $e');
    }
    return null;
  }

  static const int maxAttachmentBytes = 10 * 1024 * 1024;

  static const Map<String, String> _attachmentContentTypes = {
    'pdf': 'application/pdf',
    'png': 'image/png',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'jfif': 'image/jpeg',
    'webp': 'image/webp',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'txt': 'text/plain',
  };

  /// Tải tệp từ bytes lên kho đính kèm HRM (1:1 với Web `uploadHrmAttachment`):
  /// POST /hrm/v1/attachments -> PUT presigned URL -> POST /hrm/v1/attachments/:id/complete.
  Future<String> uploadHrmAttachmentBytes({
    required Uint8List bytes,
    required String fileName,
    String? documentType,
    String? employeeId,
  }) async {
    if (bytes.isEmpty) {
      throw Exception('Tệp rỗng, vui lòng chọn tệp hợp lệ.');
    }
    if (bytes.length > maxAttachmentBytes) {
      throw Exception('Tệp vượt quá dung lượng tối đa 10 MB.');
    }

    final dotIdx = fileName.lastIndexOf('.');
    final ext = dotIdx >= 0 ? fileName.substring(dotIdx + 1).toLowerCase() : '';
    final contentType = _attachmentContentTypes[ext] ?? 'application/octet-stream';

    // Step 1: Create attachment record
    final createRes = await _dio.post(
      '/hrm/v1/attachments',
      data: {
        if (employeeId != null && employeeId.isNotEmpty && employeeId.length > 30) 'employeeId': employeeId,
        'fileName': fileName,
        'contentType': contentType,
        'sizeBytes': bytes.length,
        'documentType': ?documentType,
      },
      options: Options(validateStatus: (s) => s != null && s < 500),
    );

    if (createRes.statusCode != 200 && createRes.statusCode != 201) {
      debugPrint('[HrmAttendanceService] Attachment create failed: ${createRes.data}');
      final rawMsg = createRes.data is Map ? createRes.data['message'] : null;
      final serverMsg = rawMsg is List
          ? rawMsg.map((e) => e.toString()).join(', ')
          : rawMsg?.toString();
      throw Exception(
        (serverMsg != null && serverMsg.trim().isNotEmpty)
            ? serverMsg.trim()
            : ApiErrorHandler.parse(createRes.data, defaultMessage: 'Không khởi tạo được tệp đính kèm.'),
      );
    }

    final attachData = createRes.data is Map ? (createRes.data['data'] ?? createRes.data) : null;
    final attachmentId = attachData is Map ? attachData['id']?.toString() : null;
    final uploadUrl = attachData is Map ? attachData['uploadUrl']?.toString() : null;
    final resolvedContentType =
        (attachData is Map ? attachData['contentType']?.toString() : null) ?? contentType;

    if (attachmentId == null || attachmentId.isEmpty || uploadUrl == null || uploadUrl.isEmpty) {
      throw Exception('Hệ thống không trả về đường dẫn tải tệp.');
    }

    // Step 2: PUT binary bytes to presigned URL
    final putRes = await Dio(BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 60),
      receiveTimeout: const Duration(seconds: 30),
    )).put(
      uploadUrl,
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {
          'Content-Type': resolvedContentType,
          'Content-Length': bytes.length,
        },
        validateStatus: (s) => s != null && s < 500,
      ),
    );

    if (putRes.statusCode != 200 && putRes.statusCode != 204) {
      debugPrint('[HrmAttendanceService] Attachment PUT failed: ${putRes.statusCode}');
      throw Exception('Không tải được tệp lên kho lưu trữ.');
    }

    // Step 3: Complete attachment
    final completeRes = await _dio.post(
      '/hrm/v1/attachments/$attachmentId/complete',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    if (completeRes.statusCode != 200 && completeRes.statusCode != 201 && completeRes.statusCode != 204) {
      debugPrint('[HrmAttendanceService] Attachment complete failed: ${completeRes.statusCode} ${completeRes.data}');
      throw Exception('Không xác nhận được tệp đính kèm sau khi tải lên.');
    }
    return attachmentId;
  }

  Future<String?> uploadHrmAttachment({
    required String filePath,
    required String fileName,
    String? documentType,
    String? employeeId,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) return null;
      final bytes = await file.readAsBytes();
      return await uploadHrmAttachmentBytes(
        bytes: bytes,
        fileName: fileName,
        documentType: documentType,
        employeeId: employeeId,
      );
    } catch (e) {
      debugPrint('[HrmAttendanceService] uploadHrmAttachment error: $e');
      return null;
    }
  }

  Future<bool> submitProfileDocumentChanges({
    required List<Map<String, dynamic>> documentChanges,
    String? reason,
    String? identityCardExpiryDate,
    String? employeeId,
  }) async {
    try {
      // 1. First try direct profile-documents if employeeId is provided
      if (employeeId != null && employeeId.isNotEmpty && employeeId.length > 30) {
        final docRes = await _dio.post(
          '/hrm/v1/employees/$employeeId/profile-documents',
          data: {
            'documentChanges': documentChanges,
            'identityCardExpiryDate': ?identityCardExpiryDate,
          },
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (docRes.statusCode == 200 || docRes.statusCode == 201) {
          return true;
        }
      }

      // 2. Self-service profile correction request
      final corrRes = await _dio.post(
        '/hrm/v1/profile-corrections',
        data: {
          'documentChanges': documentChanges,
          'changes': identityCardExpiryDate != null ? {'identityCardExpiryDate': identityCardExpiryDate} : {},
          'reason': (reason != null && reason.trim().length >= 3) ? reason.trim() : 'svc_hrm.profile_updated_mobile'.tr(),
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );

      return corrRes.statusCode == 200 || corrRes.statusCode == 201;
    } catch (e) {
      debugPrint('[HrmAttendanceService] submitProfileDocumentChanges error: $e');
    }
    return false;
  }

  // ==========================================
  // SELF-SERVICE DEPENDENTS (NGƯỜI THÂN CÁ NHÂN)
  // ==========================================
  Future<List<Map<String, dynamic>>> getDependents() async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/my-dependents',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getDependents error: $e');
    }
    return [];
  }

  Future<bool> createDependent(Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/my-dependents',
        data: data,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[HrmAttendanceService] createDependent error: $e');
      return false;
    }
  }

  Future<bool> deleteDependent(String id) async {
    try {
      final res = await _dio.delete(
        '/api/hrm/v1/my-dependents/$id',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[HrmAttendanceService] deleteDependent error: $e');
      return false;
    }
  }

  // ==========================================
  // EMPLOYEE DEPENDENTS (QUẢN LÝ NGƯỜI THÂN THEO NHÂN VIÊN)
  // ==========================================
  Future<List<Map<String, dynamic>>> getEmployeeDependents(String employeeId) async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/dependents',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeDependents error: $e');
    }
    return [];
  }

  Future<bool> createEmployeeDependent(String employeeId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/employees/$employeeId/dependents',
        data: data,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[HrmAttendanceService] createEmployeeDependent error: $e');
      return false;
    }
  }

  Future<bool> deleteEmployeeDependent(String employeeId, String id) async {
    try {
      final res = await _dio.delete(
        '/api/hrm/v1/employees/$employeeId/dependents/$id',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[HrmAttendanceService] deleteEmployeeDependent error: $e');
      return false;
    }
  }

  // ==========================================
  // EMPLOYEE CONTRACTS (HỢP ĐỒNG LAO ĐỘNG)
  // ==========================================
  Future<List<Map<String, dynamic>>> getEmployeeContracts(String employeeId) async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/contracts',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeContracts error: $e');
    }
    return [];
  }

  Future<Map<String, dynamic>> createEmployeeDraftContract(String employeeId, Map<String, dynamic> data) async {
    try {
      debugPrint('[HrmAttendanceService] createEmployeeDraftContract employeeId: $employeeId, data: $data');
      final res = await _dio.post(
        '/api/hrm/v1/employees/$employeeId/contracts',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      debugPrint('[HrmAttendanceService] createEmployeeDraftContract response: ${res.statusCode} ${res.data}');

      if (res.statusCode == 200 || res.statusCode == 201) {
        final resData = res.data is Map ? (res.data['data'] ?? res.data) : null;
        return {
          'success': true,
          'data': resData is Map<String, dynamic> ? resData : data,
        };
      } else {
        String msg = 'svc_hrm.contract_create_failed'.tr(args: {'code': res.statusCode});
        if (res.data is Map) {
          final m = res.data['message'] ?? res.data['error'] ?? res.data['detail'];
          if (m != null) msg = m is List ? m.join(', ') : m.toString();
        } else if (res.data is String && (res.data as String).isNotEmpty) {
          msg = res.data.toString();
        }
        return {'success': false, 'message': msg};
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] createEmployeeDraftContract exception: $e');
      String msg = e.toString();
      if (e is DioException && e.response?.data != null) {
        final d = e.response!.data;
        if (d is Map) {
          final m = d['message'] ?? d['error'] ?? d['detail'];
          if (m != null) msg = m is List ? m.join(', ') : m.toString();
        } else if (d is String && d.isNotEmpty) {
          msg = d;
        }
      }
      return {'success': false, 'message': msg};
    }
  }

  Future<bool> deleteEmployeeContract(String contractId, {String? expectedUpdatedAt}) async {
    try {
      final res = await _dio.delete(
        '/api/hrm/v1/contracts/$contractId',
        data: expectedUpdatedAt != null ? {'expectedUpdatedAt': expectedUpdatedAt} : null,
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[HrmAttendanceService] deleteEmployeeContract error: $e');
      return false;
    }
  }

  /// Ban hành hợp đồng theo chứng từ đã ký (DRAFT -> ACTIVE)
  Future<Map<String, dynamic>> activateEmployeeContract(String contractId, {required String expectedUpdatedAt}) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/contracts/$contractId/activate',
        data: {'expectedUpdatedAt': expectedUpdatedAt},
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.contract_issue_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] activateEmployeeContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Lập phụ lục / gia hạn từ hợp đồng gốc đang ACTIVE
  Future<Map<String, dynamic>> amendEmployeeContract(String contractId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/contracts/$contractId/amendments',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.appendix_create_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] amendEmployeeContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Ghi nhận chấm dứt hợp đồng ACTIVE
  Future<Map<String, dynamic>> terminateEmployeeContract(String contractId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.post(
        '/api/hrm/v1/contracts/$contractId/terminate',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.termination_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] terminateEmployeeContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Sửa thông tin hợp đồng nháp
  Future<Map<String, dynamic>> updateEmployeeDraftContract(String contractId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.patch(
        '/api/hrm/v1/contracts/$contractId',
        data: data,
        options: Options(validateStatus: (status) => true),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return {'success': true, 'data': res.data};
      }
      String msg = 'svc_hrm.contract_update_failed'.tr(args: {'code': res.statusCode});
      if (res.data is Map) {
        final m = res.data['message'] ?? res.data['error'];
        if (m != null) msg = m is List ? m.join(', ') : m.toString();
      }
      return {'success': false, 'message': msg};
    } catch (e) {
      debugPrint('[HrmAttendanceService] updateEmployeeDraftContract error: $e');
      return {'success': false, 'message': e.toString()};
    }
  }

  /// Lấy tuyến quản lý trực tiếp & lịch sử báo cáo chuẩn Core
  Future<Map<String, dynamic>?> getEmployeeReportingLines(String employeeId) async {
    try {
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/reporting-lines',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data['data'] ?? res.data;
        if (data is Map<String, dynamic>) {
          return data;
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeReportingLines error: $e');
    }
    return null;
  }

  /// Lấy quỹ phép & thâm niên theo chính sách HĐLĐ mới
  Future<List<Map<String, dynamic>>> getEmployeeLeaveBalances(String employeeId, {int? year}) async {
    try {
      final query = year != null ? '?year=$year' : '';
      final res = await _dio.get(
        '/api/hrm/v1/employees/$employeeId/leave-balances$query',
        options: Options(validateStatus: (status) => status != null && status < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data;
        if (raw is List) {
          return raw.whereType<Map<String, dynamic>>().toList();
        }
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getEmployeeLeaveBalances error: $e');
    }
    return [];
  }

  /// Lấy số dư quỹ nghỉ bù khả dụng của nhân viên (khớp 1:1 với compOffApi.availability trên Web)
  Future<Map<String, dynamic>?> getCompOffAvailability(String employeeId, {String? date}) async {
    try {
      final query = <String, dynamic>{'employeeId': employeeId};
      if (date != null && date.isNotEmpty) query['date'] = date;
      final res = await _dio.get('/comp-off/availability', queryParameters: query);
      if (res.statusCode == 200 && res.data != null) {
        return (res.data['data'] ?? res.data) as Map<String, dynamic>?;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] getCompOffAvailability error: $e');
    }
    return null;
  }

  /// Dự đoán phân loại giờ làm thêm / ca đêm và hỏi ngày nghỉ sau ca đêm (khớp 1:1 với Web classifyPreview)
  Future<Map<String, dynamic>?> classifyOtPreview({
    required String employeeId,
    required String fromAt,
    required String toAt,
    String? nextDayRest,
  }) async {
    try {
      final res = await _dio.post(
        '/overtime-comp/classify-preview',
        data: {
          'employeeId': employeeId,
          'fromAt': fromAt,
          'toAt': toAt,
          'nextDayRest': nextDayRest ?? 'NONE',
        },
      );
      if (res.statusCode == 200 && res.data != null) {
        return (res.data['data'] ?? res.data) as Map<String, dynamic>?;
      }
    } catch (e) {
      debugPrint('[HrmAttendanceService] classifyOtPreview error: $e');
    }
    return null;
  }
}

