import 'hrm_attendance_timesheet_models.dart';

class HrmMonthCloseItem {
  final String employeeId;
  final String employeeCode;
  final String employeeName;
  final String date;
  final String reason;

  HrmMonthCloseItem({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    required this.date,
    required this.reason,
  });

  factory HrmMonthCloseItem.fromJson(Map<String, dynamic> json) {
    return HrmMonthCloseItem(
      employeeId: json['employeeId']?.toString() ?? json['employee_id']?.toString() ?? '',
      employeeCode: json['employeeCode']?.toString() ?? json['employee_code']?.toString() ?? '',
      employeeName: json['employeeName']?.toString() ?? json['employee_name']?.toString() ?? '',
      date: json['date']?.toString() ?? '',
      reason: json['reason']?.toString() ?? json['message']?.toString() ?? '',
    );
  }
}

class HrmMonthCloseBlocker {
  final String code;
  final String message;
  final int count;
  final List<HrmMonthCloseItem> items;

  HrmMonthCloseBlocker({required this.code, required this.message, required this.count, this.items = const []});

  /// Mã chặn khi còn ngày vắng cả ca chờ HR xác nhận (xác nhận ở web); lời máy chủ đã nêu số ngày.
  static const String absentDaysUnconfirmed = 'ABSENT_DAYS_UNCONFIRMED';

  /// Câu hiển thị: nguyên văn tiếng Việt của máy chủ; kèm số lượng trừ khi lời máy chủ đã nêu số.
  String get displayText => code == absentDaysUnconfirmed || count <= 0 ? message : '$message ($count)';

  factory HrmMonthCloseBlocker.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final List<HrmMonthCloseItem> itemsList = [];
    if (rawItems is List) {
      for (final it in rawItems) {
        if (it is Map<String, dynamic>) {
          itemsList.add(HrmMonthCloseItem.fromJson(it));
        }
      }
    }
    return HrmMonthCloseBlocker(
      code: json['code']?.toString() ?? '',
      message: json['message']?.toString() ?? '',
      count: (json['count'] as num?)?.toInt() ?? 0,
      items: itemsList,
    );
  }
}

class HrmMonthCloseState {
  final HrmBoardMonthInfo month;
  final List<HrmMonthCloseBlocker> blockersForRequests;
  final List<HrmMonthCloseBlocker> blockersForLock;

  HrmMonthCloseState({required this.month, this.blockersForRequests = const [], this.blockersForLock = const []});

  factory HrmMonthCloseState.fromJson(Map<String, dynamic> json) {
    final rawReq = json['blockersForRequests'] ?? json['blockers_for_requests'];
    final List<HrmMonthCloseBlocker> reqList = [];
    if (rawReq is List) {
      for (final b in rawReq) {
        if (b is Map<String, dynamic>) {
          reqList.add(HrmMonthCloseBlocker.fromJson(b));
        }
      }
    }

    final rawLock = json['blockersForLock'] ?? json['blockers_for_lock'];
    final List<HrmMonthCloseBlocker> lockList = [];
    if (rawLock is List) {
      for (final b in rawLock) {
        if (b is Map<String, dynamic>) {
          lockList.add(HrmMonthCloseBlocker.fromJson(b));
        }
      }
    }

    return HrmMonthCloseState(
      month: json['month'] is Map<String, dynamic>
          ? HrmBoardMonthInfo.fromJson(json['month'] as Map<String, dynamic>)
          : HrmBoardMonthInfo(month: '', from: '', to: '', state: 'OPEN'),
      blockersForRequests: reqList,
      blockersForLock: lockList,
    );
  }
}

class HrmTimesheetCalculateResult {
  final int count;
  final int abnormal;

  HrmTimesheetCalculateResult({required this.count, required this.abnormal});

  factory HrmTimesheetCalculateResult.fromJson(Map<String, dynamic> json) {
    final result = json['result'] is Map<String, dynamic> ? json['result'] as Map<String, dynamic> : json;
    return HrmTimesheetCalculateResult(
      count: (result['count'] as num?)?.toInt() ?? 0,
      abnormal: (result['abnormal'] as num?)?.toInt() ?? 0,
    );
  }
}

class HrmAttendanceDataRow {
  final String id;
  final String employeeId;
  final String employeeCode;
  final String employeeName;
  final String? departmentName;
  final String workDate;
  final String? checkInAt;
  final String? checkOutAt;
  final int workedMinutes;
  final int scheduledMinutes;
  final int lateMinutes;
  final int earlyMinutes;
  final String status;
  final String? source;

  HrmAttendanceDataRow({
    required this.id,
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    this.departmentName,
    required this.workDate,
    this.checkInAt,
    this.checkOutAt,
    this.workedMinutes = 0,
    this.scheduledMinutes = 0,
    this.lateMinutes = 0,
    this.earlyMinutes = 0,
    this.status = 'VALID',
    this.source,
  });

  factory HrmAttendanceDataRow.fromJson(Map<String, dynamic> json) {
    return HrmAttendanceDataRow(
      id: json['id']?.toString() ?? '',
      employeeId: json['employeeId']?.toString() ?? json['employee_id']?.toString() ?? '',
      employeeCode: json['employeeCode']?.toString() ?? json['employee_code']?.toString() ?? '',
      employeeName:
          json['employeeName']?.toString() ??
          json['employee_name']?.toString() ??
          json['fullName']?.toString() ??
          json['full_name']?.toString() ??
          '',
      departmentName: json['departmentName']?.toString() ?? json['department_name']?.toString(),
      workDate: json['workDate']?.toString() ?? json['work_date']?.toString() ?? '',
      checkInAt:
          json['checkInAt']?.toString() ??
          json['check_in_at']?.toString() ??
          json['firstCheckInAt']?.toString() ??
          json['first_check_in_at']?.toString(),
      checkOutAt:
          json['checkOutAt']?.toString() ??
          json['check_out_at']?.toString() ??
          json['lastCheckOutAt']?.toString() ??
          json['last_check_out_at']?.toString(),
      workedMinutes: (json['workedMinutes'] ?? json['worked_minutes'] as num?)?.toInt() ?? 0,
      scheduledMinutes: (json['scheduledMinutes'] ?? json['scheduled_minutes'] as num?)?.toInt() ?? 0,
      lateMinutes: (json['lateMinutes'] ?? json['late_minutes'] as num?)?.toInt() ?? 0,
      earlyMinutes: (json['earlyMinutes'] ?? json['early_minutes'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'VALID',
      source:
          json['source']?.toString() ?? json['attendance_source']?.toString() ?? json['attendanceSource']?.toString(),
    );
  }
}

class HrmAttendanceRawEvent {
  final String id;
  final String eventKind; // 'IN' | 'OUT'
  final String occurredAt;
  final String? source;
  final String? deviceId;
  final Map<String, dynamic>? gpsCoordinates;
  final String? voidedByCorrectionId;
  final String? voidedReasonName;

  HrmAttendanceRawEvent({
    required this.id,
    required this.eventKind,
    required this.occurredAt,
    this.source,
    this.deviceId,
    this.gpsCoordinates,
    this.voidedByCorrectionId,
    this.voidedReasonName,
  });

  factory HrmAttendanceRawEvent.fromJson(Map<String, dynamic> json) {
    return HrmAttendanceRawEvent(
      id: json['id']?.toString() ?? '',
      eventKind: json['event_kind']?.toString() ?? json['eventKind']?.toString() ?? json['kind']?.toString() ?? 'IN',
      occurredAt: json['occurred_at']?.toString() ?? json['occurredAt']?.toString() ?? '',
      source: json['source']?.toString(),
      deviceId: json['device_id']?.toString() ?? json['deviceId']?.toString(),
      gpsCoordinates: json['gps_coordinates'] is Map ? (json['gps_coordinates'] as Map<String, dynamic>) : null,
      voidedByCorrectionId: json['voided_by_correction_id']?.toString() ?? json['voidedByCorrectionId']?.toString(),
      voidedReasonName: json['voided_reason_name']?.toString() ?? json['voidedReasonName']?.toString(),
    );
  }
}

/// Lý do của đơn từ trong danh mục cấu hình (hrm_schema.request_reasons)
/// Đồng bộ 1:1 với Web React (OVERTIME, BUSINESS_TRIP, ATTENDANCE_CORRECTION, SHIFT_CHANGE)
class HrmRequestReason {
  final String id;
  final String kind;
  final String code;
  final String name;
  final String? description;
  final bool paid;
  final bool requiresDescription;
  final double? rateMultiplier;
  final bool active;
  final int sortOrder;

  const HrmRequestReason({
    required this.id,
    required this.kind,
    required this.code,
    required this.name,
    this.description,
    this.paid = true,
    this.requiresDescription = false,
    this.rateMultiplier,
    this.active = true,
    this.sortOrder = 0,
  });

  factory HrmRequestReason.fromJson(Map<String, dynamic> json) {
    final rawPaid = json['paid'] ?? json['is_paid'] ?? json['isPaid'] ?? json['has_pay'];
    final nameLower = (json['name'] ?? '').toString().toLowerCase();
    final codeUpper = (json['code'] ?? '').toString().toUpperCase();

    bool parsedPaid;
    if (nameLower.contains('không lương') || nameLower.contains('unpaid') || codeUpper.contains('UNPAID')) {
      parsedPaid = false;
    } else if (rawPaid != null) {
      if (rawPaid is bool) {
        parsedPaid = rawPaid;
      } else if (rawPaid is num) {
        parsedPaid = rawPaid != 0;
      } else {
        final str = rawPaid.toString().toLowerCase().trim();
        parsedPaid = str == 'true' || str == '1';
      }
    } else {
      parsedPaid = true;
    }

    return HrmRequestReason(
      id: json['id']?.toString() ?? '',
      kind: json['kind']?.toString() ?? '',
      code: json['code']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: json['description']?.toString(),
      paid: parsedPaid,
      requiresDescription: json['requiresDescription'] == true || json['requires_description'] == true,
      rateMultiplier: json['rateMultiplier'] != null ? (json['rateMultiplier'] as num).toDouble() : null,
      active: json['active'] != false,
      sortOrder: (json['sortOrder'] ?? json['sort_order'] ?? 0) is int
          ? (json['sortOrder'] ?? json['sort_order']) as int
          : int.tryParse(json['sortOrder']?.toString() ?? json['sort_order']?.toString() ?? '0') ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'kind': kind,
    'code': code,
    'name': name,
    'description': description,
    'paid': paid,
    'requiresDescription': requiresDescription,
    'rateMultiplier': rateMultiplier,
    'active': active,
    'sortOrder': sortOrder,
  };
}
