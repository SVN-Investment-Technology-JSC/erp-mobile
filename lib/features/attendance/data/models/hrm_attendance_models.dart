import '../../../../core/i18n/app_i18n.dart';
import '../../../hrm/absence/domain/absence_logic.dart';
import '../../../hrm/absence/domain/absence_models.dart';
export 'hrm_attendance_month_close_models.dart';
export 'hrm_attendance_timesheet_models.dart';

class LeaveType {
  final String id;
  final String code;
  final String name;
  final double? daysAllowed;
  final bool isPaid;
  final String? description;
  final bool isAnnual;
  final bool isCompOff;
  final bool? compOffManaged;
  final bool? deductBalance;
  final double? negativeLimit;

  LeaveType({
    required this.id,
    required this.code,
    required this.name,
    this.daysAllowed,
    this.isPaid = true,
    this.description,
    this.isAnnual = false,
    this.isCompOff = false,
    this.compOffManaged,
    this.deductBalance,
    this.negativeLimit,
  });

  factory LeaveType.fromJson(Map<String, dynamic> json) {
    final rawPaid = json['paid'] ?? json['is_paid'] ?? json['isPaid'] ?? json['has_pay'];
    final nameLower = (json['name'] ?? json['title'] ?? json['code'] ?? '').toString().toLowerCase();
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

    final isAnnual =
        json['isAnnual'] == true ||
        json['is_annual'] == true ||
        nameLower.contains('phép năm') ||
        codeUpper.contains('ANNUAL');

    final isCompOff =
        json['isCompOff'] == true ||
        json['is_comp_off'] == true ||
        nameLower.contains('nghỉ bù') ||
        codeUpper.contains('COMP');

    return LeaveType(
      id: json['id']?.toString() ?? '',
      code: json['code']?.toString() ?? json['name']?.toString() ?? '',
      name:
          json['name']?.toString() ??
          json['title']?.toString() ??
          json['code']?.toString() ??
          'models.request.leave'.tr(),
      daysAllowed: (json['days_allowed'] ?? json['daysAllowed'] ?? json['quota']) != null
          ? double.tryParse(
              json['days_allowed']?.toString() ?? json['daysAllowed']?.toString() ?? json['quota']?.toString() ?? '',
            )
          : null,
      isPaid: parsedPaid,
      description: json['description']?.toString(),
      isAnnual: isAnnual,
      isCompOff: isCompOff,
      compOffManaged: (json['compOffManaged'] ?? json['comp_off_managed']) as bool?,
      deductBalance: (json['deductBalance'] ?? json['deduct_balance']) as bool?,
      negativeLimit: (json['negativeLimit'] ?? json['negative_limit'] as num?)?.toDouble(),
    );
  }
}

/// Một khoản nghỉ trong đơn nhiều khoản (khoản chính và các khoản bổ sung cùng lần gửi).
class HrmLeaveGroupRange {
  final String id;
  final String fromDate;
  final String toDate;
  final String? fromAt;
  final String? toAt;
  final double duration;
  final int? plannedMinutes;
  final String status;
  final String? nextDayRest;

  double get hours => plannedMinutes != null ? plannedMinutes! / 60.0 : duration;

  String get displayPeriod {
    if (fromAt != null && toAt != null && fromAt!.isNotEmpty && toAt!.isNotEmpty) {
      final fromStr = AttendanceCorrection.formatDateTimeStr(fromAt!);
      final toStr = AttendanceCorrection.formatDateTimeStr(toAt!);
      return '$fromStr -> $toStr';
    }
    final f = AttendanceCorrection.formatDateStr(fromDate);
    final t = AttendanceCorrection.formatDateStr(toDate);
    return (f != t && t.isNotEmpty) ? '$f -> $t' : f;
  }

  HrmLeaveGroupRange({
    required this.id,
    required this.fromDate,
    required this.toDate,
    this.fromAt,
    this.toAt,
    required this.duration,
    this.plannedMinutes,
    required this.status,
    this.nextDayRest,
  });

  factory HrmLeaveGroupRange.fromJson(Map<String, dynamic> json) {
    final pMin = (json['plannedMinutes'] ?? json['planned_minutes'] as num?)?.toInt();
    return HrmLeaveGroupRange(
      id: json['id']?.toString() ?? '',
      fromDate: json['fromDate']?.toString() ?? json['from_date']?.toString() ?? '',
      toDate: json['toDate']?.toString() ?? json['to_date']?.toString() ?? '',
      fromAt: json['fromAt']?.toString() ?? json['from_at']?.toString(),
      toAt: json['toAt']?.toString() ?? json['to_at']?.toString(),
      duration: (json['duration'] as num?)?.toDouble() ?? (pMin != null ? pMin / 60.0 : 1.0),
      plannedMinutes: pMin,
      status: json['status']?.toString() ?? 'PENDING',
      nextDayRest: json['nextDayRest']?.toString() ?? json['next_day_rest']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'fromDate': fromDate,
    'toDate': toDate,
    if (fromAt != null) 'fromAt': fromAt,
    if (toAt != null) 'toAt': toAt,
    'duration': duration,
    if (plannedMinutes != null) 'plannedMinutes': plannedMinutes,
    'status': status,
    if (nextDayRest != null) 'nextDayRest': nextDayRest,
  };
}

class HrmShift {
  final String id;
  final String code;
  final String name;
  final String startTime;
  final String endTime;
  final int breakMinutes;
  final int graceLateMinutes;
  final int graceEarlyMinutes;
  final int checkInBeforeMinutes;
  final int checkOutAfterMinutes;

  HrmShift({
    required this.id,
    required this.code,
    required this.name,
    required this.startTime,
    required this.endTime,
    this.breakMinutes = 90,
    this.graceLateMinutes = 10,
    this.graceEarlyMinutes = 5,
    this.checkInBeforeMinutes = 120,
    this.checkOutAfterMinutes = 240,
  });

  /// Server returns the shift as `{ window: { start, end, breakMinutes, ... } }` with ISO instants.
  static String? _clock(dynamic iso) {
    if (iso == null) return null;
    final dt = DateTime.tryParse(iso.toString());
    if (dt == null) return null;
    final l = (dt.isUtc || iso.toString().endsWith('Z')) ? dt.toLocal() : dt;
    return '${l.hour.toString().padLeft(2, '0')}:${l.minute.toString().padLeft(2, '0')}:00';
  }

  factory HrmShift.fromJson(Map<String, dynamic> json) {
    final window = json['window'];
    if (window is Map<String, dynamic>) {
      return HrmShift(
        id: json['id']?.toString() ?? '',
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        startTime: _clock(window['start']) ?? '',
        endTime: _clock(window['end']) ?? '',
        breakMinutes: (window['breakMinutes'] as num?)?.toInt() ?? 0,
        graceLateMinutes: (window['graceLateMinutes'] as num?)?.toInt() ?? 0,
        graceEarlyMinutes: (window['graceEarlyMinutes'] as num?)?.toInt() ?? 0,
        checkInBeforeMinutes: (window['checkInBeforeMinutes'] as num?)?.toInt() ?? 120,
        checkOutAfterMinutes: (window['checkOutAfterMinutes'] as num?)?.toInt() ?? 240,
      );
    }
    return HrmShift(
      id: json['id']?.toString() ?? 's-01',
      code: json['code']?.toString() ?? 'CA_HC',
      name: json['name']?.toString() ?? 'models.shift.office_hours'.tr(),
      startTime: json['start_time']?.toString() ?? json['startTime']?.toString() ?? '08:00:00',
      endTime: json['end_time']?.toString() ?? json['endTime']?.toString() ?? '17:30:00',
      breakMinutes: (json['break_minutes'] ?? json['breakMinutes'] as num?)?.toInt() ?? 90,
      graceLateMinutes: (json['grace_late_minutes'] ?? json['graceLateMinutes'] as num?)?.toInt() ?? 10,
      graceEarlyMinutes: (json['grace_early_minutes'] ?? json['graceEarlyMinutes'] as num?)?.toInt() ?? 5,
      checkInBeforeMinutes: (json['check_in_before_minutes'] ?? json['checkInBeforeMinutes'] as num?)?.toInt() ?? 120,
      checkOutAfterMinutes: (json['check_out_after_minutes'] ?? json['checkOutAfterMinutes'] as num?)?.toInt() ?? 240,
    );
  }
}

class HrmSite {
  final String id;
  final String name;
  final double latitude;
  final double longitude;
  final double radiusM;

  HrmSite({
    required this.id,
    required this.name,
    required this.latitude,
    required this.longitude,
    required this.radiusM,
  });

  factory HrmSite.fromJson(Map<String, dynamic> json) {
    return HrmSite(
      id: json['id']?.toString() ?? 'site-01',
      name: json['name']?.toString() ?? 'models.site.hq_savina'.tr(),
      latitude: (json['latitude'] as num?)?.toDouble() ?? 10.776889,
      longitude: (json['longitude'] as num?)?.toDouble() ?? 106.700806,
      radiusM: (json['radius_m'] ?? json['radiusM'] as num?)?.toDouble() ?? 100.0,
    );
  }
}

class AttendanceContext {
  final String serverTime;
  final String workDate;
  final String employeeId;
  final String employeeCode;
  final String fullName;
  final String? department;
  final HrmShift? shift;
  final bool requireGps;
  final List<String> allowedMethods;
  final List<HrmSite> sites;

  AttendanceContext({
    required this.serverTime,
    required this.workDate,
    required this.employeeId,
    required this.employeeCode,
    required this.fullName,
    this.department,
    this.shift,
    this.requireGps = false,
    required this.allowedMethods,
    required this.sites,
  });

  factory AttendanceContext.fromJson(Map<String, dynamic> json) {
    final emp =
        json['employee'] as Map<String, dynamic>? ??
        json['user'] as Map<String, dynamic>? ??
        json['profile'] as Map<String, dynamic>? ??
        {};
    final rawSites = json['sites'] as List<dynamic>? ?? [];
    final dept =
        emp['department_name']?.toString() ??
        emp['departmentName']?.toString() ??
        (emp['department'] is Map ? emp['department']['name']?.toString() : emp['department']?.toString()) ??
        json['department_name']?.toString() ??
        json['department']?.toString();

    return AttendanceContext(
      serverTime: json['serverTime']?.toString() ?? json['server_time']?.toString() ?? DateTime.now().toIso8601String(),
      workDate:
          json['workDate']?.toString() ??
          json['work_date']?.toString() ??
          DateTime.now().toIso8601String().substring(0, 10),
      employeeId: emp['id']?.toString() ?? json['employeeId']?.toString() ?? json['employee_id']?.toString() ?? '',
      employeeCode:
          emp['employee_code']?.toString() ??
          emp['employeeCode']?.toString() ??
          emp['code']?.toString() ??
          json['employee_code']?.toString() ??
          json['employeeCode']?.toString() ??
          '',
      fullName:
          emp['full_name']?.toString() ??
          emp['fullName']?.toString() ??
          emp['name']?.toString() ??
          json['full_name']?.toString() ??
          json['fullName']?.toString() ??
          '',
      department: dept,
      shift: json['shift'] is Map<String, dynamic> ? HrmShift.fromJson(json['shift'] as Map<String, dynamic>) : null,
      requireGps: (json['requireGps'] ?? json['require_gps']) == true,
      allowedMethods: (json['allowed_methods'] as List<dynamic>?)?.map((e) => e.toString()).toList() ?? const [],
      sites: rawSites.map((e) => HrmSite.fromJson(e as Map<String, dynamic>)).toList(),
    );
  }
}

class AttendancePunch {
  final String punchType; // 'IN' | 'OUT'
  final String occurredAt;
  final String? verificationMethod;
  final String? siteName;
  final String? deviceName;

  AttendancePunch({
    required this.punchType,
    required this.occurredAt,
    this.verificationMethod = 'GPS',
    this.siteName,
    this.deviceName,
  });

  factory AttendancePunch.fromJson(Map<String, dynamic> json) {
    return AttendancePunch(
      punchType: json['punch_type']?.toString() ?? json['punchType']?.toString() ?? 'IN',
      occurredAt: json['occurred_at']?.toString() ?? json['occurredAt']?.toString() ?? '',
      verificationMethod: json['verification_method']?.toString() ?? json['verificationMethod']?.toString() ?? 'GPS',
      siteName: json['site_name']?.toString() ?? json['siteName']?.toString(),
      deviceName: json['device_name']?.toString() ?? json['deviceName']?.toString(),
    );
  }
}

class AttendanceRecord {
  final String id;
  final String employeeId;
  final String workDate;
  final String? firstCheckInAt;
  final String? lastCheckOutAt;
  final int workedMinutes;
  final int lateMinutes;
  final int earlyLeaveMinutes;
  final String status; // 'VALID' | 'LATE' | 'EARLY_LEAVE' | 'ABNORMAL' | 'APPROVED_CORRECTION'
  final String attendanceSource;
  final String? matchedSiteName;
  final String? note;
  final List<AttendancePunch>? punches;

  List<AttendancePunch> get punchList => punches ?? const [];

  AttendanceRecord({
    required this.id,
    required this.employeeId,
    required this.workDate,
    this.firstCheckInAt,
    this.lastCheckOutAt,
    this.workedMinutes = 0,
    this.lateMinutes = 0,
    this.earlyLeaveMinutes = 0,
    required this.status,
    this.attendanceSource = 'MOBILE_APP',
    this.matchedSiteName,
    this.note,
    this.punches = const [],
  });

  factory AttendanceRecord.fromJson(Map<String, dynamic> json) {
    final rawPunches = json['punches'] as List<dynamic>? ?? [];
    final inTime =
        json['checkInAt']?.toString() ??
        json['check_in_at']?.toString() ??
        json['firstCheckInAt']?.toString() ??
        json['first_check_in_at']?.toString() ??
        json['checkIn']?.toString() ??
        json['check_in']?.toString();
    final outTime =
        json['checkOutAt']?.toString() ??
        json['check_out_at']?.toString() ??
        json['lastCheckOutAt']?.toString() ??
        json['last_check_out_at']?.toString() ??
        json['checkOut']?.toString() ??
        json['check_out']?.toString();

    return AttendanceRecord(
      id: json['id']?.toString() ?? 'att-0',
      employeeId: json['employee_id']?.toString() ?? json['employeeId']?.toString() ?? '',
      workDate: json['work_date']?.toString() ?? json['workDate']?.toString() ?? '',
      firstCheckInAt: inTime?.isNotEmpty == true ? inTime : null,
      lastCheckOutAt: outTime?.isNotEmpty == true ? outTime : null,
      workedMinutes: (json['worked_minutes'] ?? json['workedMinutes'] as num?)?.toInt() ?? 0,
      lateMinutes: (json['late_minutes'] ?? json['lateMinutes'] as num?)?.toInt() ?? 0,
      earlyLeaveMinutes: (json['early_leave_minutes'] ?? json['earlyLeaveMinutes'] as num?)?.toInt() ?? 0,
      status: json['status']?.toString() ?? 'VALID',
      attendanceSource: json['attendance_source']?.toString() ?? json['attendanceSource']?.toString() ?? 'MOBILE_APP',
      matchedSiteName:
          json['matched_site_name']?.toString() ?? json['matchedSiteName']?.toString() ?? 'models.site.hq'.tr(),
      note: json['note']?.toString(),
      punches: rawPunches.map((p) => AttendancePunch.fromJson(p as Map<String, dynamic>)).toList(),
    );
  }
}

class AttendanceCorrection {
  final String id;
  final String? code;
  final String? kind;
  final String? typeName;
  final String? category;
  final String employeeId;
  final String? employeeName;
  final String? employeeCode;
  final String? department;
  final String? attendanceId;
  final String requestDate;
  final String? fromDate;
  final String? toDate;
  final String? newCheckInAt;
  final String? newCheckOutAt;
  final String reason;
  final String description;
  final double? duration;
  final String? durationText;
  final String? effectiveDate;
  final String? approver;
  final String? leaveTypeName;
  final String status; // 'PENDING' | 'APPROVED' | 'REJECTED' | 'CANCELLED'
  final String createdAt;
  final String? rejectionReason;
  final Map<String, dynamic>? rawDetails;
  final String? groupId;
  final List<HrmLeaveGroupRange>? groupRanges;
  final String? nextDayRest;
  final String? leaveUnit; // DAYS | HOURS
  final String? directApprovalMode; // ANY | ALL
  final List<String> procedureApprovalNotes;
  final String? updatedAt;

  AttendanceCorrection({
    required this.id,
    this.code,
    this.kind,
    this.typeName,
    this.category,
    required this.employeeId,
    this.employeeName,
    this.employeeCode,
    this.department,
    this.attendanceId,
    required this.requestDate,
    this.fromDate,
    this.toDate,
    this.newCheckInAt,
    this.newCheckOutAt,
    required this.reason,
    this.description = '—',
    this.duration,
    this.durationText,
    this.effectiveDate,
    this.approver,
    this.leaveTypeName,
    required this.status,
    required this.createdAt,
    this.rejectionReason,
    this.rawDetails,
    this.groupId,
    this.groupRanges,
    this.nextDayRest,
    this.leaveUnit,
    this.directApprovalMode,
    this.procedureApprovalNotes = const [],
    this.updatedAt,
  });

  static String formatEffectiveDate(Map<String, dynamic> json, {String? defaultDate}) {
    final fromAt = json['fromAt']?.toString() ?? json['from_at']?.toString();
    final toAt = json['toAt']?.toString() ?? json['to_at']?.toString();
    if (fromAt != null && toAt != null && fromAt.isNotEmpty && toAt.isNotEmpty) {
      return '${_formatDateTimeStr(fromAt)} -> ${_formatDateTimeStr(toAt)}';
    }

    final workDate = json['workDate']?.toString() ?? json['work_date']?.toString();
    final startTime = json['startTime']?.toString() ?? json['start_time']?.toString();
    final endTime = json['endTime']?.toString() ?? json['end_time']?.toString();
    if (workDate != null && startTime != null && endTime != null && workDate.isNotEmpty) {
      final s = startTime.length >= 5 ? startTime.substring(0, 5) : startTime;
      final e = endTime.length >= 5 ? endTime.substring(0, 5) : endTime;
      return '${_formatDateStr(workDate)} ($s - $e)';
    }

    final requestDate = json['requestDate']?.toString() ?? json['request_date']?.toString() ?? defaultDate;
    final inTime = json['newCheckInAt']?.toString() ?? json['new_check_in_at']?.toString();
    final outTime = json['newCheckOutAt']?.toString() ?? json['new_check_out_at']?.toString();
    if (requestDate != null && (inTime != null || outTime != null)) {
      final inFormatted = inTime != null ? (inTime.length >= 5 ? inTime.substring(0, 5) : inTime) : '';
      final outFormatted = outTime != null ? (outTime.length >= 5 ? outTime.substring(0, 5) : outTime) : '';
      final range = (inFormatted.isNotEmpty && outFormatted.isNotEmpty)
          ? '$inFormatted - $outFormatted'
          : (inFormatted.isNotEmpty ? 'Vào: $inFormatted' : 'Ra: $outFormatted');
      return '${_formatDateStr(requestDate)} ($range)';
    }

    final fromDate = json['fromDate']?.toString() ?? json['from_date']?.toString() ?? json['start_date']?.toString();
    final toDate = json['toDate']?.toString() ?? json['to_date']?.toString() ?? json['end_date']?.toString();
    if (fromDate != null && fromDate.isNotEmpty) {
      if (toDate != null && toDate.isNotEmpty && toDate != fromDate) {
        return '${_formatDateStr(fromDate)} - ${_formatDateStr(toDate)}';
      }
      return _formatDateStr(fromDate);
    }

    return _formatDateStr(requestDate ?? DateTime.now().toIso8601String());
  }

  static String formatDateStr(String val) {
    if (val.length >= 10 && val.contains('-')) {
      final parts = val.substring(0, 10).split('-');
      if (parts.length == 3) {
        return '${parts[2]}/${parts[1]}/${parts[0]}';
      }
    }
    return val;
  }

  static String formatDateTimeStr(String iso) {
    final parsed = DateTime.tryParse(iso);
    if (parsed != null) {
      final dt = (parsed.isUtc || iso.endsWith('Z')) ? parsed.toLocal() : parsed;
      final d = dt.day.toString().padLeft(2, '0');
      final m = dt.month.toString().padLeft(2, '0');
      final y = dt.year.toString();
      final h = dt.hour.toString().padLeft(2, '0');
      final min = dt.minute.toString().padLeft(2, '0');
      return '$h:$min $d/$m/$y';
    }
    return iso;
  }

  static String _formatDateStr(String val) => formatDateStr(val);
  static String _formatDateTimeStr(String iso) => formatDateTimeStr(iso);

  factory AttendanceCorrection.fromJson(
    Map<String, dynamic> json, {
    String? defaultKind,
    String? defaultCodePrefix,
    String? directApproverName,
    Map<String, String>? nameLookup,
  }) {
    final rawDate =
        json['request_date']?.toString() ??
        json['requestDate']?.toString() ??
        json['work_date']?.toString() ??
        json['workDate']?.toString() ??
        json['start_date']?.toString() ??
        json['fromDate']?.toString() ??
        json['from_date']?.toString() ??
        json['fromAt']?.toString() ??
        json['from_at']?.toString() ??
        json['created_at']?.toString() ??
        json['createdAt']?.toString() ??
        DateTime.now().toIso8601String();
    final cleanDate = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;

    final id = json['id']?.toString() ?? '';
    final kind = json['kind']?.toString() ?? defaultKind ?? 'leave';

    // 1. Code mapping: exact match with Web (prefix + first 8 uppercase chars)
    String computedCode = json['code']?.toString() ?? '';
    if (computedCode.isEmpty && id.isNotEmpty) {
      final typeCode = (json['typeCode'] ?? json['type_code'])?.toString().trim().toUpperCase();
      final prefix = (kind == 'custom' && typeCode != null && typeCode.isNotEmpty)
          ? '$typeCode-'
          : (defaultCodePrefix ??
                (kind == 'ot'
                    ? 'OT-'
                    : kind == 'leave'
                    ? 'LEAVE-'
                    : kind == 'business_trip'
                    ? 'TRIP-'
                    : kind == 'shift_change'
                    ? 'SHIFT-'
                    : kind == 'correction'
                    ? 'CORR-'
                    : kind == 'advance'
                    ? 'ADV-'
                    : kind == 'profile_correction'
                    ? 'PRO-'
                    : kind == 'absence'
                    ? 'ABS-'
                    : 'REQ-'));
      final shortId = id.length >= 8 ? id.substring(0, 8).toUpperCase() : id.toUpperCase();
      computedCode = '$prefix$shortId';
    }

    // 2. TypeName mapping: exact match with Web
    String computedTypeName = json['typeName']?.toString() ?? json['title']?.toString() ?? '';
    if (computedTypeName.isEmpty) {
      if (kind == 'ot') {
        final otType = json['otType']?.toString() ?? json['ot_type']?.toString() ?? 'OT';
        computedTypeName = 'Làm thêm giờ ($otType)';
      } else if (kind == 'leave') {
        computedTypeName = 'Đơn xin nghỉ phép';
      } else if (kind == 'business_trip') {
        final dest = json['destination']?.toString() ?? '----';
        computedTypeName = 'Công tác ($dest)';
      } else if (kind == 'shift_change') {
        final chType = json['changeType']?.toString() ?? json['change_type']?.toString();
        computedTypeName = chType == 'SWAP' ? 'Đổi ca với đồng nghiệp' : 'Đề nghị chuyển ca';
      } else if (kind == 'correction') {
        computedTypeName = 'Giải trình / Bổ sung công';
      } else if (kind == 'advance') {
        computedTypeName = 'Đơn xin tạm ứng lương';
      } else if (kind == 'profile_correction') {
        computedTypeName = 'Điều chỉnh hồ sơ';
      } else if (kind == 'absence') {
        computedTypeName = 'hrm_absence.type_title'.tr();
      } else {
        computedTypeName = 'Đơn đề nghị';
      }
    }

    // 3. Reason mapping: category name from catalog
    String reasonCategory =
        json['reasonName']?.toString() ??
        json['reason_name']?.toString() ??
        json['leaveTypeName']?.toString() ??
        json['leave_type_name']?.toString() ??
        (json['leave_type'] is Map ? json['leave_type']['name']?.toString() : null) ??
        '';

    final rawReason = json['reason']?.toString() ?? '';
    if (reasonCategory.isEmpty) {
      final match = RegExp(r'^\[(.*?)\]').firstMatch(rawReason);
      if (match != null) {
        reasonCategory = match.group(1)!;
      } else if (rawReason.isNotEmpty) {
        reasonCategory = rawReason;
      } else {
        reasonCategory = '—';
      }
    }

    // 4. Description mapping: free-text description
    String freeTextDesc = json['description']?.toString() ?? json['notes']?.toString() ?? '';
    if (freeTextDesc.isEmpty) {
      final match = RegExp(r'^\[(.*?)\]').firstMatch(rawReason);
      if (match != null) {
        freeTextDesc = rawReason.substring(match.end).trim();
      } else if (rawReason.isNotEmpty && rawReason != reasonCategory) {
        freeTextDesc = rawReason;
      } else {
        freeTextDesc = '—';
      }
    }
    if (freeTextDesc.isEmpty) freeTextDesc = '—';

    String fmtDec(double v) {
      final rounded = (v * 100).round() / 100.0;
      String s = rounded == rounded.truncateToDouble() ? rounded.toInt().toString() : rounded.toStringAsFixed(2);
      if (s.contains('.')) {
        while (s.endsWith('0')) {
          s = s.substring(0, s.length - 1);
        }
        if (s.endsWith('.')) s = s.substring(0, s.length - 1);
      }
      return s.replaceAll('.', ',');
    }

    final leaveUnit = (json['leaveUnit'] ?? json['leave_unit'])?.toString().toUpperCase();
    final leaveUnitLabel = leaveUnit == 'HOURS' ? 'giờ' : 'ngày';

    // 5. Duration text: e.g. "1,5 giờ", "2,5 ngày"
    double? parsedDuration;
    if (json['duration'] != null) {
      parsedDuration = double.tryParse(json['duration'].toString());
    }
    String? durationText;
    if (kind == 'ot') {
      final plannedMinutes =
          json['plannedMinutes'] ?? json['planned_minutes'] ?? json['durationMinutes'] ?? json['duration_minutes'];
      if (plannedMinutes is num) {
        durationText = '${fmtDec(plannedMinutes / 60.0)} giờ';
      } else if (parsedDuration != null) {
        durationText = '${fmtDec(parsedDuration)} giờ';
      } else {
        durationText = null;
      }
    } else if (kind == 'leave') {
      durationText = '${fmtDec(parsedDuration ?? 1.0)} $leaveUnitLabel';
    } else if (kind == 'business_trip') {
      final days = json['daysCount'] ?? json['days_count'] ?? parsedDuration;
      durationText = days != null ? '${fmtDec(double.tryParse(days.toString()) ?? 1.0)} ngày' : null;
    } else if (kind == 'absence') {
      final absence = HrmAbsenceRequest.fromJson(json);
      durationText = '${absenceRangeLength(absence.durationMinutes)} · ${absenceTreatmentBadge(absence.treatment)}';
    } else {
      durationText = parsedDuration != null ? '${fmtDec(parsedDuration)} ngày' : null;
    }

    // 6. Approver:
    final uuidPattern = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);

    String? approverName = directApproverName;
    if (approverName == null || approverName.isEmpty || uuidPattern.hasMatch(approverName)) {
      final candidates = [
        json['currentAssigneeName']?.toString(),
        json['current_assignee_name']?.toString(),
        json['approvedByName']?.toString(),
        json['approved_by_name']?.toString(),
        json['approverName']?.toString(),
        json['approver_name']?.toString(),
      ];
      for (final c in candidates) {
        if (c != null && c.trim().isNotEmpty && !uuidPattern.hasMatch(c.trim())) {
          approverName = c.trim();
          break;
        }
      }
    }

    if (approverName == null || approverName.isEmpty || uuidPattern.hasMatch(approverName)) {
      final approvedBy = json['approvedBy']?.toString() ?? json['approved_by']?.toString();
      if (approvedBy != null && approvedBy.trim().isNotEmpty) {
        final text = approvedBy.trim();
        if (nameLookup != null && nameLookup.containsKey(text)) {
          approverName = nameLookup[text];
        } else if (!uuidPattern.hasMatch(text)) {
          approverName = text;
        }
      }
    }

    if (approverName == null || approverName.isEmpty || uuidPattern.hasMatch(approverName)) {
      approverName = 'Quản lý trực tiếp';
    }

    // 7. Employee info:
    final emp =
        (json['employee'] is Map ? json['employee'] as Map<String, dynamic> : null) ??
        (json['user'] is Map ? json['user'] as Map<String, dynamic> : null) ??
        (json['profile'] is Map ? json['profile'] as Map<String, dynamic> : null) ??
        {};

    final empName =
        json['employee_name']?.toString() ??
        json['employeeName']?.toString() ??
        emp['full_name']?.toString() ??
        emp['fullName']?.toString() ??
        emp['name']?.toString();

    final empCode =
        emp['employee_code']?.toString() ??
        emp['code']?.toString() ??
        json['employee_code']?.toString() ??
        json['employeeCode']?.toString();

    final deptName =
        emp['department_name']?.toString() ??
        emp['departmentName']?.toString() ??
        (emp['department'] is Map ? emp['department']['name']?.toString() : emp['department']?.toString()) ??
        json['department_name']?.toString() ??
        json['department']?.toString();

    // Đơn vắng mặt: `fromAt`/`toAt` là mốc ISO (UTC), ngày hiển thị lấy theo `workDate` (ngày bắt đầu ca).
    final absenceWorkDate = kind == 'absence' ? HrmAbsenceRequest.fromJson(json).workDate : '';
    final rawFrom = absenceWorkDate.isNotEmpty
        ? absenceWorkDate
        : json['from_date']?.toString() ??
        json['fromDate']?.toString() ??
        json['fromAt']?.toString() ??
        json['from_at']?.toString() ??
        json['start_date']?.toString() ??
        cleanDate;
    final rawTo = absenceWorkDate.isNotEmpty
        ? absenceWorkDate
        : json['to_date']?.toString() ??
        json['toDate']?.toString() ??
        json['toAt']?.toString() ??
        json['to_at']?.toString() ??
        json['end_date']?.toString() ??
        cleanDate;

    final rawRanges = json['groupRanges'] ?? json['group_ranges'];
    List<HrmLeaveGroupRange>? groupRanges;
    if (rawRanges is List) {
      groupRanges = rawRanges.whereType<Map<String, dynamic>>().map((r) => HrmLeaveGroupRange.fromJson(r)).toList();
    }

    if (groupRanges != null && groupRanges.length > 1) {
      if (kind == 'ot') {
        final totalHours = groupRanges.fold<double>(0.0, (acc, r) => acc + r.hours);
        durationText = '+${groupRanges.length - 1} khoảng · ${fmtDec(totalHours)} giờ';
      } else {
        final totalUnits = groupRanges.fold<double>(0.0, (acc, r) => acc + r.duration);
        durationText = '${fmtDec(totalUnits)} $leaveUnitLabel (${groupRanges.length} khoản)';
      }
    }

    final nextDayRest = json['nextDayRest']?.toString() ?? json['next_day_rest']?.toString();
    final groupId = json['groupId']?.toString() ?? json['group_id']?.toString();
    final directApprovalMode = (json['directApprovalMode'] ?? json['direct_approval_mode'])?.toString().toUpperCase();
    final rawProcNotes = (json['procedureApprovalNotes'] ?? json['procedure_approval_notes']) as List? ?? const [];
    final procNotes = rawProcNotes.map((e) => e.toString()).where((s) => s.trim().isNotEmpty).toList();
    final updatedAt = (json['updatedAt'] ?? json['updated_at'])?.toString();

    return AttendanceCorrection(
      id: id,
      code: computedCode,
      kind: kind,
      typeName: computedTypeName,
      category: json['category']?.toString(),
      employeeId: json['employee_id']?.toString() ?? json['employeeId']?.toString() ?? emp['id']?.toString() ?? '',
      employeeName: empName,
      employeeCode: empCode,
      department: deptName,
      attendanceId: json['attendance_id']?.toString() ?? json['attendanceId']?.toString(),
      requestDate: cleanDate,
      fromDate: rawFrom.length >= 10 ? rawFrom.substring(0, 10) : rawFrom,
      toDate: rawTo.length >= 10 ? rawTo.substring(0, 10) : rawTo,
      newCheckInAt:
          json['new_check_in_at']?.toString() ?? json['newCheckInAt']?.toString() ?? json['start_date']?.toString(),
      newCheckOutAt:
          json['new_check_out_at']?.toString() ?? json['newCheckOutAt']?.toString() ?? json['end_date']?.toString(),
      reason: reasonCategory,
      description: freeTextDesc,
      duration: parsedDuration,
      durationText: durationText,
      effectiveDate: kind == 'absence'
          ? absenceEffectiveText(json['fromAt']?.toString(), json['toAt']?.toString())
          : formatEffectiveDate(json, defaultDate: cleanDate),
      approver: approverName,
      leaveTypeName: computedTypeName,
      status: (json['status']?.toString() ?? 'PENDING').toUpperCase(),
      createdAt: json['created_at']?.toString() ?? json['createdAt']?.toString() ?? DateTime.now().toIso8601String(),
      rejectionReason: json['rejection_reason']?.toString() ?? json['rejectionReason']?.toString(),
      rawDetails: json,
      groupId: groupId,
      groupRanges: groupRanges,
      nextDayRest: nextDayRest,
      leaveUnit: leaveUnit,
      directApprovalMode: directApprovalMode,
      procedureApprovalNotes: procNotes,
      updatedAt: updatedAt,
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'code': code,
      'kind': kind,
      'type_name': typeName,
      'category': category,
      'employee_id': employeeId,
      'employee_name': employeeName,
      'employee_code': employeeCode,
      'department': department,
      'attendance_id': attendanceId,
      'request_date': requestDate,
      'from_date': fromDate,
      'to_date': toDate,
      'new_check_in_at': newCheckInAt,
      'new_check_out_at': newCheckOutAt,
      'reason': reason,
      'description': description,
      'duration': duration,
      'duration_text': durationText,
      'effective_date': effectiveDate,
      'approver': approver,
      'leave_type_name': leaveTypeName,
      'status': status,
      'created_at': createdAt,
      'rejection_reason': rejectionReason,
      if (rawDetails != null) 'raw_details': rawDetails,
    };
  }
}
