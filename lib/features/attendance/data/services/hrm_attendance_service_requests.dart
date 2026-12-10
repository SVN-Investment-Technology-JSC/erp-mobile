part of 'hrm_attendance_service.dart';

extension HrmAttendanceServiceRequests on HrmAttendanceService {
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

    // Web `loadLinkableProjects` (2026-12-05): chỉ dự án người dùng tham gia (`canSubmit`), KHÔNG xét trạng thái dự án
    // (lập kế hoạch, đang thực hiện, tạm dừng, hoàn thành, huỷ đều chọn được); chỉ bỏ dự án đã lưu trữ (Workspace từ chối
    // gắn đơn vào dự án lưu trữ).
    final filtered = filterLinkableProjects(allProjects);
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
            // Đơn nhiều khoảng: MỘT yêu cầu kèm các khoảng bổ sung (1:1 web); máy chủ tạo cả nhóm trong một giao dịch.
            if (extraRanges != null && extraRanges.isNotEmpty)
              'extraRanges': extraRanges.map((r) => {
                    'fromAt': _ensureUtcIso(r['fromAt'].toString(), fromDateClean, '18:00:00'),
                    'toAt': _ensureUtcIso(r['toAt'].toString(), toDateClean, '21:00:00'),
                    'nextDayRest': r['nextDayRest']?.toString() ?? 'NONE',
                  }).toList(),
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
      {'ep': '/hrm/v1/absence-requests', 'kind': 'absence', 'prefix': 'ABS-'},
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
                if (kind == 'leave' || kind == 'ot') {
                  // Khoản bổ sung của đơn nhiều khoản (cả nghỉ lẫn làm thêm giờ) đi theo khoản chính.
                  if (isGroupFollower(id, item['groupId']?.toString() ?? item['group_id']?.toString())) {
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
}
