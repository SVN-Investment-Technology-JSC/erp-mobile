import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/hrm_models.dart';
import '../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../attendance_monitor/data/models/hrm_attendance_monitor_models.dart';
import '../models/hrm_work_schedule_models.dart';
import '../models/hrm_personnel_decision_model.dart';
import '../../../leave_balances/data/models/hrm_leave_balance_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../requests/domain/approval_progress_logic.dart';
import '../../../requests/domain/request_group_logic.dart';

part 'hrm_service_time_settings.dart';
part 'hrm_service_leaves.dart';
part 'hrm_service_work_schedule.dart';

class PolicyActionResult {
  final bool isSuccess;
  final String message;
  final int? statusCode;

  const PolicyActionResult({
    required this.isSuccess,
    required this.message,
    this.statusCode,
  });
}

/// Helper function to format GPS coordinates cleanly (stripping trailing zeros)
String formatCoordinate(dynamic val) => HrmService.formatCoordinate(val);

class HrmService {
  static final HrmService _instance = HrmService._internal();
  factory HrmService() => _instance;

  static String formatCoordinate(dynamic val) {
    if (val == null) return '0';
    final n = (val is num) ? val.toDouble() : double.tryParse(val.toString());
    if (n == null) return val.toString();
    if (n % 1 == 0) {
      return n.toInt().toString();
    }
    return n.toString().replaceAll(RegExp(r'\.?0+$'), '');
  }

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 20),
  ));

  HrmService._internal() {
    ApiClientHelper.configureDio(_dio);
  }

  // In-memory persistent caches for realistic state transitions
  List<HrmRequestItem>? _cachedRequests;
  final Map<String, List<HrmRequestItem>> _cachedRequestsByMonth = {};
  List<HrmEmployeeItem>? _cachedEmployees;

  List<HrmRequestItem>? getCachedRequestsForMonth(String monthKey) =>
      _cachedRequestsByMonth[monthKey];
  List<HrmPayslipItem>? _cachedPayslips;
  List<HrmShift>? _cachedShifts;
  Map<String, dynamic>? _cachedTimeSettings;
  DateTime? _lastTimeSettingsFetch;
  Future<Map<String, dynamic>?>? _pendingTimeSettingsFuture;

  // Single source of truth for all HRM Time Settings (Policy Versions, Sites, Calendar, Holidays)
  Future<Map<String, dynamic>?> getTimeSettings({bool forceRefresh = false}) async {
    if (!forceRefresh &&
        _cachedTimeSettings != null &&
        _lastTimeSettingsFetch != null &&
        DateTime.now().difference(_lastTimeSettingsFetch!).inSeconds < 15) {
      return _cachedTimeSettings;
    }

    if (_pendingTimeSettingsFuture != null) {
      return _pendingTimeSettingsFuture!;
    }

    final future = () async {
      try {
        final res = await _dio.get(
          '/api/hrm/v1/time-settings',
          options: Options(validateStatus: (status) => status != null && status < 500),
        );
        if (res.statusCode == 200 && res.data != null) {
          final data = (res.data is Map) ? (res.data['data'] ?? res.data) : res.data;
          if (data is Map<String, dynamic>) {
            _cachedTimeSettings = data;
            _lastTimeSettingsFetch = DateTime.now();
            return data;
          }
        }
      } catch (e) {
        debugPrint('[HrmService] getTimeSettings error: $e');
      }
      return _cachedTimeSettings;
    }();

    _pendingTimeSettingsFuture = future;
    try {
      return await future;
    } finally {
      _pendingTimeSettingsFuture = null;
    }
  }

  // 1. Dashboard Stats
  Future<HrmDashboardStats> getDashboardStats() async {
    try {
      final response = await _dio.get('/hrm/v1/dashboard/overview');
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data['data'] ?? response.data;
        return HrmDashboardStats.fromJson(data);
      }
    } catch (_) {}

    return const HrmDashboardStats(
      totalEmployees: 0,
      activeEmployees: 0,
      workingToday: 0,
      onLeaveToday: 0,
      pendingRequests: 0,
      lateArrivals: 0,
    );
  }

  // 2. Get Requests (ÄÆ¡n tá»« cáº§n xá»­ lÃ½ & YÃªu cáº§u)
  Future<List<HrmRequestItem>> getRequests({
    String? status,
    HrmRequestType? type,
    bool forApproval = true,
    bool forceRefresh = false,
    String? monthKey,
  }) async {
    if (!forceRefresh && monthKey != null && monthKey.isNotEmpty) {
      final cached = _cachedRequestsByMonth[monthKey];
      if (cached != null) {
        var filtered = List<HrmRequestItem>.from(cached);
        if (status != null && status != 'ALL') {
          filtered = filtered.where((r) => r.status.name.toUpperCase() == status.toUpperCase()).toList();
        }
        if (type != null) {
          filtered = filtered.where((r) => r.type == type).toList();
        }
        return filtered;
      }
    }

    final List<HrmRequestItem> all = [];
    final Set<String> seenIds = {};

    // Ensure employees are cached so we can map employeeId / userId -> Name / Code / Dept (1:1 Web)
    final Map<String, HrmEmployeeItem> empMap = {};
    try {
      final emps = await getEmployees();
      for (final e in emps) {
        if (e.id.isNotEmpty) empMap[e.id] = e;
        if (e.userId != null && e.userId!.isNotEmpty) empMap[e.userId!] = e;
      }
    } catch (_) {}
    if (empMap.isEmpty) {
      try {
        final optRes = await _dio.get(
          '/hrm/v1/employee-options',
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (optRes.statusCode == 200 && optRes.data != null) {
          final raw = optRes.data is Map ? (optRes.data['data'] ?? optRes.data) : optRes.data;
          if (raw is List) {
            for (final o in raw) {
              if (o is Map) {
                final val = (o['value'] ?? o['id'] ?? '').toString();
                final uid = o['userId']?.toString();
                final label = o['label']?.toString() ?? '';
                final idx = label.indexOf(' · ');
                final code = idx >= 0 ? label.substring(0, idx).trim() : '';
                final name = idx >= 0 ? label.substring(idx + 3).trim() : label.trim();
                final dept = o['department']?.toString() ?? '';
                if (val.isNotEmpty && name.isNotEmpty) {
                  final stub = HrmEmployeeItem(
                    id: val,
                    userId: uid,
                    code: code,
                    fullName: name,
                    email: '',
                    phone: '',
                    department: dept,
                    position: '',
                    status: 'ACTIVE',
                  );
                  empMap[val] = stub;
                  if (uid != null && uid.isNotEmpty) empMap[uid] = stub;
                }
              }
            }
          }
        }
      } catch (_) {}
    }

    // Web 1:1 - Approvals list always specifies ?forApproval=1 so the backend limits to user's approval scope
    final q = forApproval ? '?forApproval=1' : '';
    final endpoints = [
      {'path': '/hrm/v1/leave-requests$q', 'type': HrmRequestType.leave},
      {'path': '/hrm/v1/ot-requests$q', 'type': HrmRequestType.overtime},
      {'path': '/hrm/v1/attendance-corrections$q', 'type': HrmRequestType.attendanceCorrection},
      {'path': '/hrm/v1/business-trip-requests$q', 'type': HrmRequestType.businessTrip},
      {'path': '/hrm/v1/absence-requests$q', 'type': HrmRequestType.absence},
      if (!forApproval) {'path': '/hrm/v1/shift-change-requests$q', 'type': HrmRequestType.shiftChange},
      if (!forApproval) {'path': '/hrm/v1/salary-advance-requests$q', 'type': HrmRequestType.advance},
      {'path': '/hrm/v1/custom-requests$q', 'type': null},
    ];

    final approversFuture = getDirectApprovers().catchError(
      (_) => <String, ({String assigneeName, String? actingManagerUserId})>{},
    );
    final endpointResponses = await Future.wait(
      endpoints.map((ep) async {
        try {
          final res = await _dio.get(ep['path'] as String);
          return (ep: ep, res: res);
        } catch (_) {
          return (ep: ep, res: null);
        }
      }),
    );

    // `getEmployees` chỉ lấy 100 người đầu: người làm đơn nằm ngoài (hoặc đã nghỉ việc) thì tên trống và màn hiện mã.
    // Có đơn của người chưa tra được tên thì tra cả danh bạ (kể cả người đã nghỉ), như web.
    final unresolved = <String>{};
    for (final entry in endpointResponses) {
      final data = entry.res?.data;
      if (entry.res?.statusCode != 200 || data == null) continue;
      final raw = data['data'] ?? data['items'] ?? data;
      if (raw is! List) continue;
      for (final item in raw) {
        if (item is! Map) continue;
        final empId = (item['employeeId'] ?? item['employee_id'])?.toString() ?? '';
        final hasName = (item['employee_name'] ?? item['full_name'] ?? item['employeeName'] ?? (item['employee'] is Map ? item['employee']['fullName'] : null))?.toString().isNotEmpty ?? false;
        if (empId.isNotEmpty && !hasName && !empMap.containsKey(empId)) unresolved.add(empId);
      }
    }
    if (unresolved.isNotEmpty) {
      final directory = await _loadEmployeeDirectory();
      for (final e in directory) {
        if (e.id.isNotEmpty) empMap.putIfAbsent(e.id, () => e);
        if (e.userId != null && e.userId!.isNotEmpty) empMap.putIfAbsent(e.userId!, () => e);
      }
    }

    for (final entry in endpointResponses) {
      final res = entry.res;
      final ep = entry.ep;
      if (res != null && res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? res.data['items'] ?? res.data;
        if (raw is List) {
          for (final item in raw) {
            if (item is Map<String, dynamic>) {
              final id = item['id']?.toString() ?? '';
              final rawStatus = item['status']?.toString().toUpperCase() ?? '';

              // Web 1:1 - Đơn nhân viên đã rút/hủy (CANCELLED / DRAFT) không cần người quản lý xử lý
              if (forApproval && (rawStatus == 'CANCELLED' || rawStatus == 'DRAFT')) {
                continue;
              }

              // Đơn nghỉ nhiều khoản: không hiện khoản bổ sung thành dòng riêng
              if (ep['type'] == HrmRequestType.leave || ep['type'] == HrmRequestType.overtime) {
                if (isGroupFollower(id, item['groupId']?.toString() ?? item['group_id']?.toString())) {
                  continue;
                }
              }
              if (id.isNotEmpty && seenIds.add(id)) {
                final empId = item['employeeId']?.toString() ?? item['employee_id']?.toString() ?? '';
                final emp = empMap[empId];
                all.add(HrmRequestItem.fromJson(
                  item,
                  forcedType: ep['type'] as HrmRequestType?,
                  employeeNameFallback: emp?.fullName,
                  employeeCodeFallback: emp?.code,
                  departmentFallback: emp?.department,
                ));
              }
            }
          }
        }
      }
    }

    // Fetch direct approvers (kèm `actingManagerUserId` cho QLTT) to enrich pending requests
    try {
      final approvers = await approversFuture;
      if (approvers.isNotEmpty) {
        for (var i = 0; i < all.length; i++) {
          final req = all[i];
          final info = approvers[req.id];
          if (info != null && (info.assigneeName.isNotEmpty || (info.actingManagerUserId ?? '').isNotEmpty)) {
            all[i] = req.copyWith(
              currentAssigneeName: info.assigneeName.isNotEmpty ? info.assigneeName : req.currentAssigneeName,
              actingManagerUserId: info.actingManagerUserId,
              approverName: (req.approverName == null || req.approverName!.isEmpty || req.approverName == 'Cấp quản lý')
                  ? (info.assigneeName.isNotEmpty ? info.assigneeName : req.approverName)
                  : req.approverName,
            );
          }
        }
      }
    } catch (_) {}

    // Sắp xếp mới nhất theo ngày tạo đơn trước (1:1 với Web `approvals-screen.tsx`)
    all.sort((a, b) {
      final ta = (a.createdAt ?? a.requestDate).millisecondsSinceEpoch;
      final tb = (b.createdAt ?? b.requestDate).millisecondsSinceEpoch;
      return tb.compareTo(ta);
    });

    // Mục 3.4: Lọc theo tháng dựa trên giao khoảng ngày áp dụng (`appliedDateRange`).
    // Riêng màn Duyệt đơn (`forApproval`): luôn giữ các đơn đang `PENDING` của các tháng trước
    // (khớp 1:1 với Web "Chờ tôi duyệt" để không bị sót đơn tồn chưa duyệt sang tháng mới).
    List<HrmRequestItem> scoped = all;
    if (monthKey != null && monthKey.isNotEmpty) {
      final parts = monthKey.split('-');
      final y = int.tryParse(parts.first) ?? DateTime.now().year;
      final m = parts.length > 1 ? (int.tryParse(parts[1]) ?? DateTime.now().month) : DateTime.now().month;
      final monthStart = DateTime(y, m, 1);
      final monthEnd = DateTime(y, m + 1, 0);
      scoped = all.where((r) {
        if (forApproval && r.status == HrmRequestStatus.pending) return true;
        return r.overlapsDateRange(monthStart, monthEnd);
      }).toList();
      _cachedRequestsByMonth[monthKey] = scoped;
    } else {
      _cachedRequests = all;
    }

    var result = List<HrmRequestItem>.from(scoped);
    if (status != null && status != 'ALL') {
      result = result.where((r) => r.status.name.toUpperCase() == status.toUpperCase()).toList();
    }
    if (type != null) {
      result = result.where((r) => r.type == type).toList();
    }
    return result;
  }

  // 3. Create Request
  Future<HrmRequestItem> createRequest({
    required HrmRequestType type,
    required String title,
    required String reason,
    DateTime? startDate,
    DateTime? endDate,
    double? durationHours,
    double? amount,
    String? note,
    String? employeeId,
  }) async {
    final payload = {
      'type': type.name.toUpperCase(),
      'title': title,
      'reason': reason,
      'start_date': startDate?.toIso8601String(),
      'end_date': endDate?.toIso8601String(),
      if (employeeId != null && employeeId.isNotEmpty) 'employeeId': employeeId,
      if (employeeId != null && employeeId.isNotEmpty) 'employee_id': employeeId,
      'duration_hours': durationHours,
      'amount': amount,
      'note': note,
    };

    final response = await _dio.post(
      '/hrm/v1/requests',
      data: payload,
    );
    if (response.statusCode == 201 || response.statusCode == 200) {
      final newReq = HrmRequestItem.fromJson(response.data['data'] ?? response.data);
      _cachedRequests ??= [];
      _cachedRequests!.insert(0, newReq);
      return newReq;
    }
    throw Exception('svc_hrm.request_create_failed'.tr(args: {'code': response.statusCode}));
  }

  String? _endpointSegmentForType(HrmRequestType? type) {
    switch (type) {
      case HrmRequestType.leave:
        return 'leave-requests';
      case HrmRequestType.overtime:
        return 'ot-requests';
      case HrmRequestType.attendanceCorrection:
        return 'attendance-corrections';
      case HrmRequestType.businessTrip:
        return 'business-trip-requests';
      case HrmRequestType.absence:
        return 'absence-requests';
      case HrmRequestType.shiftChange:
        return 'shift-change-requests';
      case HrmRequestType.advance:
        return 'salary-advance-requests';
      case null:
        return null;
    }
  }

  String _apiKindForType(HrmRequestType? type) {
    switch (type) {
      case HrmRequestType.leave:
        return 'leave';
      case HrmRequestType.overtime:
        return 'ot';
      case HrmRequestType.attendanceCorrection:
        return 'correction';
      case HrmRequestType.businessTrip:
        return 'business_trip';
      case HrmRequestType.absence:
        return 'absence';
      case HrmRequestType.shiftChange:
        return 'shift_change';
      case HrmRequestType.advance:
        return 'advance';
      case null:
        return 'custom';
    }
  }

  /// Thực thi thao tác duyệt/từ chối qua Procedure Engine (`POST /hrm/v1/requests/:kind/:id/actions`)
  Future<bool> executeProcedureRequestAction({
    required HrmRequestType? type,
    required String id,
    required String action, // 'approve' | 'reject'
    String? note,
  }) async =>
      (await executeProcedureRequestActionDetailed(type: type, id: id, action: action, note: note)).ok;

  /// Như [executeProcedureRequestAction] nhưng phân biệt "đã duyệt xong" với "mới ghi lượt của mình, đơn còn chờ"
  /// (`newStatus: PENDING` + thông điệp) và trả kèm lỗi có cấu trúc của máy chủ.
  Future<ApproveOutcome> executeProcedureRequestActionDetailed({
    required HrmRequestType? type,
    required String id,
    required String action, // 'approve' | 'reject'
    String? note,
  }) async {
    final kind = _apiKindForType(type);
    final payload = <String, dynamic>{
      'action': action,
      'idempotencyKey': 'mob-$kind-$id-$action-${DateTime.now().millisecondsSinceEpoch}',
      if (note != null && note.trim().isNotEmpty) 'comment': note.trim(),
    };
    ApprovalFailure? firstFailure;
    for (final ep in ['/hrm/v1/requests/$kind/$id/actions', '/api/hrm/v1/requests/$kind/$id/actions']) {
      try {
        final res = await _dio.post(
          ep,
          data: payload,
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        final status = res.statusCode ?? 0;
        if (status == 200 || status == 201) {
          final body = res.data;
          final data = body is Map ? (body['data'] is Map ? body['data'] as Map : body) : null;
          if (action == 'approve' && data != null && data['newStatus']?.toString().toUpperCase() == 'PENDING') {
            final message = data['message']?.toString().trim() ?? '';
            return ApproveOutcome.partial(message.isNotEmpty ? message : 'hrm_approval.partial_recorded'.tr());
          }
          return const ApproveOutcome.success();
        }
        if (status >= 400 && status != 404) firstFailure ??= parseApprovalFailure(status, res.data);
      } catch (_) {}
    }
    return ApproveOutcome.failed(firstFailure);
  }

  /// Mục 3.1: Người duyệt sửa đơn đang chờ duyệt (`POST /api/hrm/v1/requests/:kind/:id/revise`)
  Future<Map<String, dynamic>> reviseRequest({
    required String kind,
    required String id,
    required Map<String, dynamic> payload,
  }) async {
    final res = await _dio.post(
      '/hrm/v1/requests/$kind/$id/revise',
      data: payload,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    final raw = res.data;
    if (res.statusCode == 200 || res.statusCode == 201) {
      if (raw is Map<String, dynamic>) {
        if (raw['data'] is Map) return Map<String, dynamic>.from(raw['data'] as Map);
        return raw;
      }
      return {};
    }
    final msg = (raw is Map ? (raw['message'] ?? raw['error']?['message']) : null)?.toString() ??
        'Không thể chỉnh sửa đơn (HTTP ${res.statusCode})';
    throw Exception(msg);
  }

  /// Mục 3.1: Người nộp sửa đơn đang chờ duyệt của chính mình (`POST /api/hrm/v1/requests/:kind/:id/edit`)
  Future<Map<String, dynamic>> editOwnRequest({
    required String kind,
    required String id,
    required Map<String, dynamic> payload,
  }) async {
    final res = await _dio.post(
      '/hrm/v1/requests/$kind/$id/edit',
      data: payload,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    final raw = res.data;
    if (res.statusCode == 200 || res.statusCode == 201) {
      if (raw is Map<String, dynamic>) {
        if (raw['data'] is Map) return Map<String, dynamic>.from(raw['data'] as Map);
        return raw;
      }
      return {};
    }
    final msg = (raw is Map ? (raw['message'] ?? raw['error']?['message']) : null)?.toString() ??
        'Không thể cập nhật đơn (HTTP ${res.statusCode})';
    throw Exception(msg);
  }

  /// Mục 3.3: Lấy danh sách người duyệt và trạng thái từng người (ANY/ALL)
  Future<({String? mode, List<Map<String, dynamic>> approvers})> getRequestDirectApprovals({
    required String kind,
    required String requestId,
  }) async {
    try {
      final res = await _dio.get(
        '/hrm/v1/request-direct-approvals',
        queryParameters: {'kind': kind, 'requestId': requestId},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is Map ? (res.data['data'] ?? res.data) : res.data;
        if (raw is List) {
          final list = raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
          final filtered = list.where((e) {
            final rid = (e['requestId'] ?? e['request_id'])?.toString();
            return rid == null || rid.isEmpty || rid == requestId;
          }).toList();
          final mode = filtered.isNotEmpty
              ? (filtered.first['directApprovalMode'] ?? filtered.first['mode'])?.toString().toUpperCase()
              : null;
          return (mode: mode, approvers: filtered);
        }
        if (raw is Map) {
          final mode = (raw['directApprovalMode'] ?? raw['mode'])?.toString().toUpperCase();
          final rawList = (raw['approvers'] ?? raw['items'] ?? raw['records']) as List? ?? const [];
          return (
            mode: mode,
            approvers: rawList.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList(),
          );
        }
      }
    } catch (_) {}
    return (mode: null, approvers: <Map<String, dynamic>>[]);
  }

  /// Mục 3.8: Lấy danh sách loại đơn người dùng được phép tạo hộ (`GET /api/hrm/v1/request-proxy/capabilities`)
  Future<List<String>> getRequestProxyCapabilities() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/request-proxy/capabilities',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data is Map ? (res.data['data'] ?? res.data) : res.data;
        if (data is Map && data['kinds'] is List) {
          return (data['kinds'] as List).map((e) => e.toString().toLowerCase()).where((s) => s.isNotEmpty).toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  /// Mục 3.8: Lấy danh sách nhân viên được phép tạo đơn hộ theo loại đơn (`GET /api/hrm/v1/request-proxy/candidates?kind=`)
  Future<List<Map<String, dynamic>>> getRequestProxyCandidates(String kind) async {
    final res = await _dio.get(
      '/hrm/v1/request-proxy/candidates',
      queryParameters: {'kind': kind},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    final raw = res.data;
    if (res.statusCode == 200 && raw != null) {
      final list = raw is Map ? (raw['data'] ?? raw['items'] ?? raw['candidates']) : raw;
      if (list is List) {
        return list.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      }
      return const [];
    }
    final errMsg = (raw is Map
            ? (raw['message'] ?? (raw['error'] is Map ? (raw['error'] as Map)['message'] : null))
            : null)
        ?.toString();
    throw Exception(errMsg ?? 'Không thể tải danh sách nhân viên tạo đơn hộ (HTTP ${res.statusCode})');
  }

  /// Mục 3.9: Lấy danh sách loại đơn tuỳ chỉnh (`GET /api/hrm/v1/request-types?engine=GENERIC`, gồm `REMOTE`).
  Future<List<Map<String, dynamic>>> getCustomRequestTypes() async {
    try {
      final res = await _dio.get(
        '/hrm/v1/request-types',
        queryParameters: {'engine': 'GENERIC'},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is Map ? (res.data['data'] ?? res.data['items']) : res.data;
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .where((e) => e['isActive'] != false && e['active'] != false)
              .toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  /// Mục 3.9: Lấy danh mục lý do theo loại đơn (`GET /api/hrm/v1/request-reasons?kind=REMOTE`).
  Future<List<Map<String, dynamic>>> getRequestReasons(String kind) async {
    try {
      final res = await _dio.get(
        '/hrm/v1/request-reasons',
        queryParameters: {'kind': kind, 'active': 'true'},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is Map ? (res.data['data'] ?? res.data['items']) : res.data;
        if (raw is List) {
          return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      }
    } catch (_) {}
    return const [];
  }

  /// Mục 3.9: Xem trước số ngày làm việc từ xa (`GET /api/hrm/v1/requests/time-preview?kind=remote`).
  Future<double?> getRemoteTimePreview({required DateTime fromAt, required DateTime toAt}) async {
    try {
      String fmt(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}T${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
      final res = await _dio.get(
        '/hrm/v1/requests/time-preview',
        queryParameters: {
          'kind': 'remote',
          'fromAt': fmt(fromAt),
          'toAt': fmt(toAt),
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data != null) {
        final data = res.data is Map ? (res.data['data'] ?? res.data) : null;
        if (data is Map) {
          final v = data['totalDays'] ?? data['total_days'] ?? data['days'];
          if (v is num) return v.toDouble();
          return double.tryParse('$v');
        }
      }
    } catch (_) {}
    return null;
  }

  /// Mục 3.9: Tạo đơn tuỳ chỉnh (`POST /api/hrm/v1/custom-requests`), hiển thị nguyên lỗi 409 khi trùng giờ.
  Future<void> createCustomRequest(Map<String, dynamic> payload) async {
    final res = await _dio.post(
      '/hrm/v1/custom-requests',
      data: payload,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    if (res.statusCode == 200 || res.statusCode == 201) return;
    final raw = res.data;
    final errMsg = (raw is Map
            ? (raw['message'] ?? (raw['error'] is Map ? (raw['error'] as Map)['message'] : null))
            : null)
        ?.toString();
    throw Exception(errMsg ?? 'Không thể gửi đơn (HTTP ${res.statusCode})');
  }

  /// Hủy phê duyệt đơn đã duyệt: quay về trạng thái "Chờ duyệt"
  /// Đồng bộ 1:1 với Web `approvals-screen.tsx`: `POST /hrm/v1/requests/:kind/:id/reverse` với `{ reason, expectedUpdatedAt }`.
  Future<({bool ok, String? errorMessage})> reverseApprovedRequest({
    required HrmRequestType? type,
    required String id,
    required String reason,
    String? expectedUpdatedAt,
  }) async {
    final kind = _apiKindForType(type);
    final payload = <String, dynamic>{
      'reason': reason.trim(),
      if (expectedUpdatedAt != null && expectedUpdatedAt.isNotEmpty)
        'expectedUpdatedAt': expectedUpdatedAt,
    };
    try {
      final res = await _dio.post(
        '/hrm/v1/requests/$kind/$id/reverse',
        data: payload,
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return (ok: true, errorMessage: null);
      }
      final raw = res.data;
      final msg = (raw is Map
              ? (raw['message'] ?? (raw['error'] is Map ? (raw['error'] as Map)['message'] : null))
              : null)
          ?.toString();
      return (ok: false, errorMessage: msg ?? 'Không thể hủy phê duyệt đơn (HTTP ${res.statusCode}).');
    } catch (e) {
      return (ok: false, errorMessage: e.toString().replaceFirst('Exception: ', ''));
    }
  }

  /// Tính lương cho 1 kỳ lương (tạo run nếu chưa có rồi gọi `/payroll-runs/:runId/calculate`)
  Future<bool> calculatePayrollPeriod(String periodId) async {
    try {
      String? runId;
      for (final ep in ['/hrm/v1/payroll-periods/$periodId/runs', '/api/hrm/v1/payroll-periods/$periodId/runs']) {
        try {
          final res = await _dio.post(ep, data: const {}, options: Options(validateStatus: (s) => s != null && s < 500));
          if (res.statusCode == 200 || res.statusCode == 201) {
            final data = res.data is Map ? (res.data['data'] ?? res.data) : null;
            runId = data is Map ? data['id']?.toString() : null;
            break;
          }
        } catch (_) {}
      }
      if (runId == null || runId.isEmpty) return false;
      for (final ep in ['/hrm/v1/payroll-runs/$runId/calculate', '/api/hrm/v1/payroll-runs/$runId/calculate']) {
        try {
          final res = await _dio.post(ep, data: const {}, options: Options(validateStatus: (s) => s != null && s < 500));
          if (res.statusCode == 200 || res.statusCode == 201) return true;
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[HrmService] calculatePayrollPeriod error: $e');
    }
    return false;
  }

  /// Chốt lương cho 1 kỳ lương (tìm run gần nhất rồi gọi `/payroll-runs/:runId/finalize`)
  Future<bool> finalizePayrollPeriod(String periodId) async {
    try {
      String? runId;
      for (final ep in ['/hrm/v1/payroll-periods/$periodId/runs', '/api/hrm/v1/payroll-periods/$periodId/runs']) {
        try {
          final res = await _dio.get(ep, options: Options(validateStatus: (s) => s != null && s < 500));
          if (res.statusCode == 200 && res.data != null) {
            final raw = res.data is Map ? (res.data['data'] ?? res.data['items'] ?? res.data) : res.data;
            if (raw is List && raw.isNotEmpty && raw.first is Map) {
              runId = raw.first['id']?.toString();
              break;
            }
          }
        } catch (_) {}
      }
      if (runId == null || runId.isEmpty) return false;
      for (final ep in ['/hrm/v1/payroll-runs/$runId/finalize', '/api/hrm/v1/payroll-runs/$runId/finalize']) {
        try {
          final res = await _dio.post(ep, data: const {}, options: Options(validateStatus: (s) => s != null && s < 500));
          if (res.statusCode == 200 || res.statusCode == 201) return true;
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[HrmService] finalizePayrollPeriod error: $e');
    }
    return false;
  }

  /// Lấy danh sách nhân sự rút gọn (`/hrm/v1/employee-options`) cho Tạo đơn hộ & Lịch xe
  Future<List<Map<String, String>>> getEmployeeOptions() async {
    for (final ep in ['/hrm/v1/employee-options?page=1&page_size=200', '/api/hrm/v1/employee-options?page=1&page_size=200']) {
      try {
        final res = await _dio.get(ep, options: Options(validateStatus: (s) => s != null && s < 500));
        if (res.statusCode == 200 && res.data != null) {
          final raw = res.data is Map ? (res.data['data'] ?? res.data['items'] ?? res.data) : res.data;
          if (raw is List) {
            return raw.whereType<Map>().map((e) {
              return {
                'id': (e['id'] ?? e['employeeId'] ?? '').toString(),
                'code': (e['employeeCode'] ?? e['code'] ?? '').toString(),
                'name': (e['fullName'] ?? e['name'] ?? '').toString(),
                'dept': (e['departmentName'] ?? e['department'] ?? '').toString(),
              };
            }).where((e) => e['id']!.isNotEmpty && e['name']!.isNotEmpty).toList();
          }
        }
      } catch (_) {}
    }
    return [];
  }

  // 4. Approve Request
  Future<bool> approveRequest(String id, {String? note, HrmRequestType? type}) async =>
      (await approveRequestDetailed(id, note: note, type: type)).ok;

  /// Như [approveRequest] nhưng trả kèm lỗi có cấu trúc của máy chủ: 409 `HRM_ALREADY_APPROVED_BY_ME` (người đã duyệt phần
  /// mình bấm duyệt lại) và các thông điệp nghiệp vụ khác để hiện đúng nội dung thay vì báo chung.
  Future<ApproveOutcome> approveRequestDetailed(String id, {String? note, HrmRequestType? type}) async {
    final preferred = _endpointSegmentForType(type);
    final endpoints = <String>{
      if (preferred != null) '/hrm/v1/$preferred/$id/approve',
      '/hrm/v1/leave-requests/$id/approve',
      '/hrm/v1/ot-requests/$id/approve',
      '/hrm/v1/attendance-corrections/$id/approve',
      '/hrm/v1/business-trip-requests/$id/approve',
      '/hrm/v1/absence-requests/$id/approve',
      '/hrm/v1/custom-requests/$id/approve',
      '/hrm/v1/shift-change-requests/$id/approve',
      '/hrm/v1/salary-advance-requests/$id/approve',
    };
    ApprovalFailure? firstFailure;
    for (final ep in endpoints) {
      try {
        final res = await _dio.post(
          ep,
          data: {'note': note ?? ''},
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        final status = res.statusCode ?? 0;
        if (status == 200 || status == 201) {
          final body = res.data;
          final data = body is Map ? body['data'] : null;
          if (data is Map && data['partial'] == true) {
            final message = data['message']?.toString().trim() ?? '';
            return ApproveOutcome.partial(message.isNotEmpty ? message : 'hrm_approval.partial_recorded'.tr());
          }
          return const ApproveOutcome.success();
        }
        if (status >= 400 && status != 404) {
          final failure = parseApprovalFailure(status, res.data);
          if (failure != null && failure.alreadyApprovedByMe) return ApproveOutcome.failed(failure);
          firstFailure ??= failure;
        }
      } catch (_) {}
    }
    return ApproveOutcome.failed(firstFailure);
  }

  // 5. Reject Request (Äá»“ng bá»™ React: cho phÃ©p bá» trá»‘ng lÃ½ do tá»« chá»‘i)
  Future<bool> rejectRequest(String id, {String? reason, HrmRequestType? type}) async {
    final preferred = _endpointSegmentForType(type);
    final endpoints = <String>{
      if (preferred != null) '/hrm/v1/$preferred/$id/reject',
      if (preferred == null) ...[
        '/hrm/v1/leave-requests/$id/reject',
        '/hrm/v1/ot-requests/$id/reject',
        '/hrm/v1/attendance-corrections/$id/reject',
        '/hrm/v1/business-trip-requests/$id/reject',
        '/hrm/v1/absence-requests/$id/reject',
        '/hrm/v1/custom-requests/$id/reject',
        '/hrm/v1/shift-change-requests/$id/reject',
        '/hrm/v1/salary-advance-requests/$id/reject',
      ],
    };
    final r = reason?.trim() ?? '';
    final payload = r.isNotEmpty
        ? <String, dynamic>{'reason': r, 'rejectionReason': r, 'note': r}
        : <String, dynamic>{};
    for (final ep in endpoints) {
      try {
        final res = await _dio.post(
          ep,
          data: payload,
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        if (res.statusCode == 200 || res.statusCode == 201) {
          return true;
        }
      } catch (_) {}
    }
    return false;
  }

  List<HrmPositionItem>? _cachedPositions;

  // 6. Get Employees Directory (NhÃ¢n sá»±)
  Future<List<HrmEmployeeItem>> getEmployees({String? search, String? department, bool forceRefresh = false}) async {
    if (_cachedEmployees == null || forceRefresh) {
      final endpoints = [
        '/api/hrm/v1/employees',
        '/hrm/v1/employees',
      ];
      for (final ep in endpoints) {
        try {
          final response = await _dio.get(
            ep,
            queryParameters: {'page_size': 100},
          );
          if (response.statusCode == 200 && response.data != null) {
            final list = (response.data['data'] ?? response.data) as List;
            _cachedEmployees = list.map((item) => HrmEmployeeItem.fromJson(item)).toList();
            if (_cachedEmployees!.isNotEmpty) break;
          }
        } catch (_) {}
      }

      _cachedEmployees ??= [];
    }

    var result = List<HrmEmployeeItem>.from(_cachedEmployees!);
    if (search != null && search.trim().isNotEmpty) {
      final q = search.toLowerCase();
      result = result.where((e) =>
        e.fullName.toLowerCase().contains(q) ||
        e.code.toLowerCase().contains(q) ||
        e.email.toLowerCase().contains(q) ||
        e.position.toLowerCase().contains(q)
      ).toList();
    }
    if (department != null && department != 'ALL') {
      result = result.where((e) => e.department == department).toList();
    }
    return result;
  }

  List<HrmEmployeeItem>? _employeeDirectory;

  /// Danh bạ đủ mọi người (kể cả đã nghỉ việc) từ `employee-options?include_inactive=1`, đọc hết các trang, nhớ lại cho lần sau.
  Future<List<HrmEmployeeItem>> _loadEmployeeDirectory() async {
    final cached = _employeeDirectory;
    if (cached != null) return cached;
    final out = <HrmEmployeeItem>[];
    try {
      for (var page = 1; page <= 50; page++) {
        final res = await _dio.get(
          '/hrm/v1/employee-options',
          queryParameters: {'page': page, 'page_size': 100, 'include_inactive': 1},
          options: Options(validateStatus: (s) => s != null && s < 500),
        );
        final data = res.data;
        if (res.statusCode != 200 || data == null) break;
        final raw = data is Map ? (data['data'] ?? data['items']) : data;
        if (raw is! List || raw.isEmpty) break;
        for (final o in raw) {
          if (o is! Map) continue;
          final id = (o['employeeId'] ?? o['value'] ?? o['id'] ?? '').toString();
          var name = (o['fullName'] ?? '').toString();
          var code = (o['employeeCode'] ?? '').toString();
          final label = o['label']?.toString() ?? '';
          if (name.isEmpty && label.isNotEmpty) {
            final idx = label.indexOf(' · ');
            code = idx >= 0 ? label.substring(0, idx).trim() : code;
            name = idx >= 0 ? label.substring(idx + 3).trim() : label.trim();
          }
          if (id.isEmpty || name.isEmpty) continue;
          out.add(HrmEmployeeItem(
            id: id,
            userId: o['userId']?.toString(),
            code: code,
            fullName: name,
            email: '',
            phone: '',
            department: (o['department'] ?? '').toString(),
            position: '',
            status: 'ACTIVE',
          ));
        }
        if (raw.length < 100) break;
      }
    } catch (_) {}
    if (out.isNotEmpty) _employeeDirectory = out;
    return out;
  }

  // 6.5 Get Positions & JD (Chá»©c danh & TiÃªu chuáº©n chá»©c danh)
  Future<List<HrmPositionItem>> getPositions({bool forceRefresh = false}) async {
    if (_cachedPositions == null || forceRefresh) {
      try {
        final response = await _dio.get('/hrm/v1/positions');
        if (response.statusCode == 200 && response.data != null) {
          final list = (response.data['data'] ?? response.data) as List;
          _cachedPositions = list.map((item) => HrmPositionItem.fromJson(item)).toList();
        }
      } catch (_) {}

      _cachedPositions ??= [];
    }
    return _cachedPositions!;
  }

  List<HrmPersonnelDecision>? _cachedPersonnelDecisions;

  // 6.6 Get Personnel Decisions (Quyáº¿t Ä‘á»‹nh nhÃ¢n sá»± - 1:1 Web)
  Future<List<HrmPersonnelDecision>> getPersonnelDecisions({
    String? status,
    String? type,
    String? employeeId,
    bool forceRefresh = false,
  }) async {
    if (_cachedPersonnelDecisions == null || forceRefresh) {
      try {
        final queryParams = <String, dynamic>{};
        if (status != null && status.isNotEmpty && status != 'ALL') queryParams['status'] = status;
        if (type != null && type.isNotEmpty && type != 'ALL') queryParams['type'] = type;
        if (employeeId != null && employeeId.isNotEmpty) queryParams['employeeId'] = employeeId;

        final response = await _dio.get('/hrm/v1/personnel-decisions', queryParameters: queryParams);
        if (response.statusCode == 200 && response.data != null) {
          final list = (response.data['data'] ?? response.data) as List;
          _cachedPersonnelDecisions = list.map((item) => HrmPersonnelDecision.fromJson(item as Map<String, dynamic>)).toList();
        }
      } catch (e) {
        debugPrint('[HrmService] getPersonnelDecisions error: $e');
      }

      _cachedPersonnelDecisions ??= [];
    }
    return _cachedPersonnelDecisions!;
  }

  Future<HrmPersonnelDecision> createPersonnelDecision(Map<String, dynamic> payload) async {
    final res = await _dio.post('/hrm/v1/personnel-decisions', data: payload);
    final data = res.data['data'] ?? res.data;
    final item = HrmPersonnelDecision.fromJson(data as Map<String, dynamic>);
    _cachedPersonnelDecisions?.insert(0, item);
    return item;
  }

  Future<HrmPersonnelDecision> updatePersonnelDecision(String id, Map<String, dynamic> payload) async {
    final res = await _dio.patch('/hrm/v1/personnel-decisions/$id', data: payload);
    final data = res.data['data'] ?? res.data;
    final item = HrmPersonnelDecision.fromJson(data as Map<String, dynamic>);
    if (_cachedPersonnelDecisions != null) {
      final idx = _cachedPersonnelDecisions!.indexWhere((d) => d.id == id);
      if (idx != -1) _cachedPersonnelDecisions![idx] = item;
    }
    return item;
  }

  Future<void> approvePersonnelDecision(String id) async {
    await _dio.post('/hrm/v1/personnel-decisions/$id/approve');
    await getPersonnelDecisions(forceRefresh: true);
  }

  Future<void> rejectPersonnelDecision(String id, String reason) async {
    await _dio.post('/hrm/v1/personnel-decisions/$id/reject', data: {'reason': reason});
    await getPersonnelDecisions(forceRefresh: true);
  }

  Future<void> cancelPersonnelDecision(String id) async {
    await _dio.post('/hrm/v1/personnel-decisions/$id/cancel');
    await getPersonnelDecisions(forceRefresh: true);
  }

  Future<void> retryApplyPersonnelDecision(String id) async {
    await _dio.post('/hrm/v1/personnel-decisions/$id/retry-apply');
    await getPersonnelDecisions(forceRefresh: true);
  }

  Future<Map<String, dynamic>?> getAppointmentContext(String employeeId) async {
    try {
      final res = await _dio.get('/hrm/v1/employees/$employeeId/appointment-context');
      if (res.statusCode == 200 && res.data != null) {
        return (res.data['data'] ?? res.data) as Map<String, dynamic>;
      }
    } catch (e) {
      debugPrint('[HrmService] getAppointmentContext error: $e');
    }
    return null;
  }


  // 7. Get Payslips (Phiáº¿u lÆ°Æ¡ng)
  Future<List<HrmPayslipItem>> getPayslips() async {
    if (_cachedPayslips == null) {
      try {
        final response = await _dio.get('/hrm/v1/payroll/payslips');
        if (response.statusCode == 200 && response.data != null) {
          final list = (response.data['data'] ?? response.data) as List;
          _cachedPayslips = list.map((item) => HrmPayslipItem.fromJson(item)).toList();
        }
      } catch (_) {}

      _cachedPayslips ??= [];
    }
    return _cachedPayslips!;
  }

  // 8. Get Shifts & Rosters (Ca lÃ m viá»‡c)
  Future<List<HrmShift>> getShifts() async {
    if (_cachedShifts == null) {
      try {
        final response = await _dio.get('/hrm/v1/shifts');
        if (response.statusCode == 200 && response.data != null) {
          final list = (response.data['data'] ?? response.data) as List;
          _cachedShifts = list.map((item) => HrmShift.fromJson(item)).toList();
        }
      } catch (_) {}

      _cachedShifts ??= [];
    }
    return _cachedShifts!;
  }

  /// Standard-workday policies (GET /hrm/v1/timesheet-standards). Returns null when the call fails.
  Future<({List<Map<String, dynamic>> policies, String? currentId})?> getTimesheetStandards() async {
    try {
      final response = await _dio.get('/hrm/v1/timesheet-standards');
      if (response.statusCode == 200 && response.data != null) {
        final data = response.data['data'] ?? response.data;
        if (data is Map<String, dynamic>) {
          final list = (data['policies'] as List?)?.whereType<Map<String, dynamic>>().toList() ?? <Map<String, dynamic>>[];
          return (policies: list, currentId: data['currentId']?.toString());
        }
      }
    } catch (e) {
      debugPrint('[HrmService] getTimesheetStandards error: $e');
    }
    return null;
  }

  // 9. Get Dependents (NgÆ°á»i phá»¥ thuá»™c)
  Future<List<HrmDependentItem>> getDependents() async {
    return [];
  }

  // 10. Get Salary Advances (á»¨ng vÃ  thu há»“i lÆ°Æ¡ng)
  Future<List<HrmSalaryAdvanceItem>> getSalaryAdvances() async {
    return [];
  }

  // 11. Get Timesheet Summary (Báº£ng cÃ´ng tá»•ng há»£p)
  Future<List<HrmTimesheetSummaryItem>> getTimesheetSummaries() async {
    return [];
  }

  // 12. Direct Approvers (Người duyệt trực tiếp theo luồng đơn — kèm `actingManagerUserId` cho QLTT)
  /// Web `GET /hrm/v1/approval-scope` → `{data: {noReportingLine, message}}`: cảnh báo khi người duyệt không có cấp dưới
  /// (thiếu "Báo cáo cho"/trưởng đơn vị). Trả rỗng khi không cần cảnh báo hoặc lỗi.
  Future<String> getApprovalScopeWarning() async {
    try {
      final res = await _dio.get('/hrm/v1/approval-scope');
      final data = res.data is Map ? res.data['data'] : null;
      if (data is Map && data['noReportingLine'] == true) return (data['message'] ?? '').toString().trim();
    } catch (_) {}
    return '';
  }

  Future<Map<String, ({String assigneeName, String? actingManagerUserId})>> getDirectApprovers() async {
    final Map<String, ({String assigneeName, String? actingManagerUserId})> map = {};
    try {
      final endpoints = [
        '/hrm/v1/request-direct-approvers',
        '/api/hrm/v1/request-direct-approvers',
        '/request-direct-approvers',
      ];
      for (final ep in endpoints) {
        try {
          final res = await _dio.get(ep);
          if (res.statusCode == 200 && res.data != null) {
            final list = res.data['data'] ?? (res.data is List ? res.data : null);
            if (list is List) {
              for (final item in list) {
                if (item is Map) {
                  final reqId = item['requestId']?.toString() ?? '';
                  final name = item['assigneeName']?.toString() ?? '';
                  final actingId = (item['actingManagerUserId'] ?? item['acting_manager_user_id'])?.toString().trim();
                  if (reqId.isNotEmpty && (name.isNotEmpty || (actingId != null && actingId.isNotEmpty))) {
                    map[reqId] = (
                      assigneeName: name,
                      actingManagerUserId: (actingId != null && actingId.isNotEmpty) ? actingId : null,
                    );
                  }
                }
              }
              if (map.isNotEmpty) break;
            }
          }
        } catch (_) {}
      }
    } catch (_) {}
    return map;
  }

  // 13. Employee Asset Custody (Vật tư & Tài sản cấp phát)
  Future<List<Map<String, dynamic>>> getEmployeeCustody(String employeeId) async {
    try {
      final res = await _dio.get('/hrm/v1/employees/${Uri.encodeComponent(employeeId)}/custody');
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? (res.data is List ? res.data : null);
        if (raw is List) {
          return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<bool> assignEmployeeCustody(String employeeId, String materialCode) async {
    try {
      final res = await _dio.post(
        '/hrm/v1/employees/${Uri.encodeComponent(employeeId)}/custody',
        data: {'materialCode': materialCode},
      );
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (_) {
      return false;
    }
  }

  Future<bool> revokeEmployeeCustody(String employeeId, String materialCode) async {
    try {
      final res = await _dio.post(
        '/hrm/v1/employees/${Uri.encodeComponent(employeeId)}/custody/${Uri.encodeComponent(materialCode)}/revoke',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (_) {
      return false;
    }
  }

  Future<List<Map<String, dynamic>>> getAssignableCustodyAssets() async {
    try {
      final res = await _dio.get('/hrm/v1/custody/assignable');
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['data'] ?? (res.data is List ? res.data : null);
        if (raw is List) {
          return raw.map((e) => Map<String, dynamic>.from(e as Map)).toList();
        }
      }
    } catch (_) {}
    return [];
  }
}
