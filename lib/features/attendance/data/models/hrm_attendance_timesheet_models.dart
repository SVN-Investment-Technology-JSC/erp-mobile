import '../../../hrm/absence/domain/absence_models.dart';
import '../../../../core/i18n/app_i18n.dart';
import 'hrm_attendance_models.dart';

class MonthlyAttendanceSummary {
  final String monthYear;
  final int totalWorkDays;
  final int actualWorkDays;
  final int lateDays;
  final int earlyLeaveDays;
  final int leaveDays;
  final int unauthorizedAbsenceDays;
  final double totalWorkHours;
  final double totalOvertimeHours;

  const MonthlyAttendanceSummary({
    required this.monthYear,
    this.totalWorkDays = 22,
    this.actualWorkDays = 0,
    this.lateDays = 0,
    this.earlyLeaveDays = 0,
    this.leaveDays = 0,
    this.unauthorizedAbsenceDays = 0,
    this.totalWorkHours = 0.0,
    this.totalOvertimeHours = 0.0,
  });

  factory MonthlyAttendanceSummary.fromJson(Map<String, dynamic> json) {
    return MonthlyAttendanceSummary(
      monthYear: json['month_year']?.toString() ?? json['monthYear']?.toString() ?? 'T10/2026',
      totalWorkDays: (json['total_work_days'] ?? json['totalWorkDays'] as num?)?.toInt() ?? 22,
      actualWorkDays: (json['actual_work_days'] ?? json['actualWorkDays'] as num?)?.toInt() ?? 0,
      lateDays: (json['late_days'] ?? json['lateDays'] as num?)?.toInt() ?? 0,
      earlyLeaveDays: (json['early_leave_days'] ?? json['earlyLeaveDays'] as num?)?.toInt() ?? 0,
      leaveDays: (json['leave_days'] ?? json['leaveDays'] as num?)?.toInt() ?? 0,
      unauthorizedAbsenceDays:
          (json['unauthorized_absence_days'] ?? json['unauthorizedAbsenceDays'] as num?)?.toInt() ?? 0,
      totalWorkHours: (json['total_work_hours'] ?? json['totalWorkHours'] as num?)?.toDouble() ?? 0.0,
      totalOvertimeHours: (json['total_overtime_hours'] ?? json['totalOvertimeHours'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class ShiftAssignment {
  final String id;
  final String employeeId;
  final DateTime workDate;
  final String shiftId;
  final String? shiftName;
  final String status;

  const ShiftAssignment({
    required this.id,
    required this.employeeId,
    required this.workDate,
    required this.shiftId,
    this.shiftName,
    this.status = 'ASSIGNED',
  });

  factory ShiftAssignment.fromJson(Map<String, dynamic> json) {
    final rawDate = json['work_date'] ?? json['workDate'] ?? json['date'] ?? DateTime.now().toIso8601String();
    return ShiftAssignment(
      id: json['id']?.toString() ?? '',
      employeeId: json['employee_id']?.toString() ?? json['employeeId']?.toString() ?? '',
      workDate: DateTime.tryParse(rawDate.toString()) ?? DateTime.now(),
      shiftId: json['shift_id']?.toString() ?? json['shiftId']?.toString() ?? '',
      shiftName: json['shift_name']?.toString() ?? json['shiftName']?.toString(),
      status: json['status']?.toString() ?? 'ASSIGNED',
    );
  }
}

class HrmBoardMonthInfo {
  final String month; // e.g. "2026-10"
  final String from; // e.g. "2026-10-01"
  final String to; // e.g. "2026-10-31"
  final String state; // "OPEN" | "LOCKED" | "REVIEWING"
  final String? periodId;
  final String? requestsClosedAt;
  final String? lockedAt;
  final String? calculatedAt;

  HrmBoardMonthInfo({
    required this.month,
    required this.from,
    required this.to,
    required this.state,
    this.periodId,
    this.requestsClosedAt,
    this.lockedAt,
    this.calculatedAt,
  });

  String get stateLabel {
    switch (state) {
      case 'OPEN':
        return 'models.period.open'.tr();
      case 'LOCKED':
        return 'models.period.locked'.tr();
      case 'REQUESTS_CLOSED':
        return 'models.period.closed'.tr();
      default:
        return state;
    }
  }

  factory HrmBoardMonthInfo.fromJson(Map<String, dynamic> json) {
    return HrmBoardMonthInfo(
      month: json['month']?.toString() ?? '',
      from: json['from']?.toString() ?? '',
      to: json['to']?.toString() ?? '',
      state: (json['state']?.toString() ?? 'OPEN').toUpperCase(),
      periodId: json['periodId']?.toString() ?? json['period_id']?.toString(),
      requestsClosedAt: json['requestsClosedAt']?.toString() ?? json['requests_closed_at']?.toString(),
      lockedAt: json['lockedAt']?.toString() ?? json['locked_at']?.toString(),
      calculatedAt: json['calculatedAt']?.toString() ?? json['calculated_at']?.toString(),
    );
  }
}

class HrmBoardCalendarDay {
  final String date;
  final int weekday; // 0 = Sun, 1 = Mon ... 6 = Sat
  final String kind; // 'WORK' | 'OFF' | 'HOLIDAY'
  final String? holidayName;

  HrmBoardCalendarDay({required this.date, required this.weekday, required this.kind, this.holidayName});

  factory HrmBoardCalendarDay.fromJson(Map<String, dynamic> json) {
    return HrmBoardCalendarDay(
      date: json['date']?.toString() ?? '',
      weekday: (json['weekday'] as num?)?.toInt() ?? 0,
      kind: (json['kind']?.toString() ?? 'WORK').toUpperCase(),
      holidayName: json['holidayName']?.toString() ?? json['holiday_name']?.toString(),
    );
  }
}

class HrmDayRequest {
  final String id;
  final String kind; // 'LEAVE' | 'OT' | 'TRIP' | 'CORRECTION' | 'SHIFT_CHANGE' | 'CUSTOM' | 'ABSENCE'
  final String status; // 'APPROVED' | 'PENDING' | 'REJECTED'
  final String? code;
  final String? label;
  final String? reasonName;
  final String? description;
  final String? fromAt;
  final String? toAt;
  final int? minutes;
  final double? otRate;
  final String? punchIn;
  final String? punchOut;
  final String? createdAt;

  /// Đơn vắng mặt (`kind == 'ABSENCE'`): cách tính của lý do (tính công / có lương / không lương).
  final AbsenceTreatment? absenceTreatment;

  HrmDayRequest({
    required this.id,
    required this.kind,
    required this.status,
    this.code,
    this.label,
    this.reasonName,
    this.description,
    this.fromAt,
    this.toAt,
    this.minutes,
    this.otRate,
    this.punchIn,
    this.punchOut,
    this.createdAt,
    this.absenceTreatment,
  });

  factory HrmDayRequest.fromJson(Map<String, dynamic> json) {
    return HrmDayRequest(
      id: json['id']?.toString() ?? '',
      kind: (json['kind']?.toString() ?? 'LEAVE').toUpperCase(),
      status: (json['status']?.toString() ?? 'PENDING').toUpperCase(),
      code: json['code']?.toString(),
      label: json['label']?.toString(),
      reasonName: json['reasonName']?.toString() ?? json['reason_name']?.toString(),
      description: json['description']?.toString(),
      fromAt: json['fromAt']?.toString() ?? json['from_at']?.toString(),
      toAt: json['toAt']?.toString() ?? json['to_at']?.toString(),
      minutes: (json['minutes'] as num?)?.toInt(),
      otRate: (json['otRate'] ?? json['ot_rate'] as num?)?.toDouble(),
      punchIn: json['punchIn']?.toString() ?? json['punch_in']?.toString(),
      punchOut: json['punchOut']?.toString() ?? json['punch_out']?.toString(),
      createdAt: json['createdAt']?.toString() ?? json['created_at']?.toString(),
      absenceTreatment: absenceTreatmentFromCode(json['absenceTreatment'] ?? json['absence_treatment']),
    );
  }
}

class HrmDayLeaveInfo {
  final String? reasonName;
  final bool paid;
  final bool annual;
  final double days;

  HrmDayLeaveInfo({this.reasonName, this.paid = true, this.annual = false, this.days = 1.0});

  factory HrmDayLeaveInfo.fromJson(Map<String, dynamic> json) {
    return HrmDayLeaveInfo(
      reasonName: json['reasonName']?.toString() ?? json['reason_name']?.toString() ?? json['name']?.toString(),
      paid: json['paid'] == true || json['isPaid'] == true || json['is_paid'] == true,
      annual: json['annual'] == true || json['isAnnual'] == true || json['is_annual'] == true,
      days: (json['days'] as num?)?.toDouble() ?? 1.0,
    );
  }
}

class HrmBoardDay {
  final String date;
  final String kind; // 'WORK' | 'OFF' | 'HOLIDAY'
  final String
  status; // 'PRESENT' | 'LATE' | 'EARLY_LEAVE' | 'LATE_EARLY' | 'ABNORMAL' | 'ABSENT' | 'ANNUAL_LEAVE' | 'PAID_LEAVE' | 'UNPAID_LEAVE' | 'TRIP' | 'OFF' | 'HOLIDAY' | 'NO_SCHEDULE' | 'FUTURE'
  final String? shiftCode;
  final String? shiftName;
  final String? shiftStart;
  final String? shiftEnd;
  final String? shiftBreakStart;
  final String? shiftBreakEnd;
  final int shiftBreakMinutes;
  final String? checkIn;
  final String? checkOut;
  final int scheduledMinutes;
  final int workedMinutes;
  final int paidMinutes;
  final double workdayUnits;
  final int lateMinutes;
  final int earlyLeaveMinutes;

  /// Vắng có phép theo đơn vắng mặt đã duyệt; null khi ngày không có đơn.
  final HrmBoardAbsence? absence;

  /// Khoảng trống giữa ca khi chấm nhiều lần ra / vào mà không có đơn (phút).
  final int gapMinutes;

  /// Ngày có ca, không chấm công, không đơn phủ: phút ca vắng không phép.
  final int absentMinutes;

  /// Phần ngày vắng không phép cả ca (1 = cả ca, 0,5 = nửa ca).
  final double absentDays;

  /// Trễ / sớm quá ngưỡng công ty đặt: tính vắng nửa ca không phép (null khi tắt hoặc chưa vượt).
  final AbsenceHalfDay? halfDayAbsent;

  /// Khoảng giờ vắng chưa có đơn phủ: gợi ý nút "Tạo đơn vắng mặt".
  final List<AbsenceSuggestion> absenceSuggestions;
  final int otMinutes;
  final List<String> anomalies;
  final String? tripId;
  final String? holidayName;
  final bool adjusted;
  final List<HrmDayRequest> requests;
  final HrmDayLeaveInfo? leave;
  final bool remote;
  final double? remoteShare;

  /// Mục 3.9: Nhãn `ON` (cả ngày) hoặc `ON/2` (nửa ngày) khi `kind == 'WORK'` và `remote == true`.
  String? get remoteBadgeLabel {
    if (!remote || kind != 'WORK') return null;
    if (remoteShare != null && remoteShare! > 0 && remoteShare! < 1.0) return 'ON/2';
    return 'ON';
  }

  HrmBoardDay({
    required this.date,
    required this.kind,
    required this.status,
    this.shiftCode,
    this.shiftName,
    this.shiftStart,
    this.shiftEnd,
    this.shiftBreakStart,
    this.shiftBreakEnd,
    this.shiftBreakMinutes = 0,
    this.checkIn,
    this.checkOut,
    this.scheduledMinutes = 0,
    this.workedMinutes = 0,
    this.paidMinutes = 0,
    this.workdayUnits = 0.0,
    this.lateMinutes = 0,
    this.earlyLeaveMinutes = 0,
    this.absence,
    this.gapMinutes = 0,
    this.absentMinutes = 0,
    this.absentDays = 0,
    this.halfDayAbsent,
    this.absenceSuggestions = const [],
    this.otMinutes = 0,
    this.anomalies = const [],
    this.tripId,
    this.holidayName,
    this.adjusted = false,
    this.requests = const [],
    this.leave,
    this.remote = false,
    this.remoteShare,
  });

  bool get isLateOrEarly => lateMinutes > 0 || earlyLeaveMinutes > 0;

  /// Vắng KHÔNG phép của ngày = trễ + sớm + khoảng trống giữa ca + ca vắng không chấm công + phần vắng nửa ca.
  int get unauthorizedMinutes => lateMinutes + earlyLeaveMinutes + gapMinutes + absentMinutes + (halfDayAbsent?.extraMinutes ?? 0);
  int get earlyMinutes => earlyLeaveMinutes;
  bool get isAbsent => status == 'ABSENT';
  bool get isOff => kind == 'OFF' || status == 'OFF';
  bool get isHoliday => kind == 'HOLIDAY' || status == 'HOLIDAY';
  bool get isFuture => status == 'FUTURE';

  /// Công tác vào ngày nghỉ tuần / ngày lễ (đơn đã duyệt): máy chủ trả `status` TRIP, `kind` giữ OFF / HOLIDAY. Ô ngày hiện CT;
  /// ngày nghỉ 0 công, lễ có lương giữ công lễ; vẫn tính công tác phí và số ngày công tác (đồng bộ Web `isRestDayTrip`).
  bool get isRestDayTrip => status == 'TRIP' && (kind == 'OFF' || kind == 'HOLIDAY');

  /// Nhãn ô số của ngày công tác (đồng bộ Web `monthCellNumber`): ngày nghỉ / lễ không công là `CT`, lễ có lương `1CT`;
  /// ngày làm việc `<số công>CT` (chưa có số công thì 1). Ngày không phải công tác trả null.
  String? get tripCellLabel {
    if (status != 'TRIP') return null;
    final u = (workdayUnits * 100).round() / 100.0;
    if (isRestDayTrip) return u > 0 ? '${_fmtUnits(u)}CT' : 'CT';
    return '${_fmtUnits(u > 0 ? u : 1)}CT';
  }

  static String _fmtUnits(double v) {
    if (v == v.truncateToDouble()) return '${v.toInt()}';
    return v.toString().replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  factory HrmBoardDay.fromJson(Map<String, dynamic> json) {
    final anomaliesRaw = json['anomalies'];
    final List<String> anomaliesList = [];
    if (anomaliesRaw is List) {
      for (final a in anomaliesRaw) {
        if (a != null) anomaliesList.add(a.toString());
      }
    }

    final requestsRaw = json['requests'];
    final List<HrmDayRequest> requestsList = [];
    if (requestsRaw is List) {
      for (final r in requestsRaw) {
        if (r is Map<String, dynamic>) {
          requestsList.add(HrmDayRequest.fromJson(r));
        }
      }
    }

    return HrmBoardDay(
      date: json['date']?.toString() ?? '',
      kind: (json['kind']?.toString() ?? 'WORK').toUpperCase(),
      status: (json['status']?.toString() ?? 'NO_SCHEDULE').toUpperCase(),
      shiftCode: json['shiftCode']?.toString() ?? json['shift_code']?.toString(),
      shiftName: json['shiftName']?.toString() ?? json['shift_name']?.toString(),
      shiftStart: json['shiftStart']?.toString() ?? json['shift_start']?.toString(),
      shiftEnd: json['shiftEnd']?.toString() ?? json['shift_end']?.toString(),
      shiftBreakStart: json['shiftBreakStart']?.toString() ?? json['shift_break_start']?.toString(),
      shiftBreakEnd: json['shiftBreakEnd']?.toString() ?? json['shift_break_end']?.toString(),
      shiftBreakMinutes: (json['shiftBreakMinutes'] ?? json['shift_break_minutes'] as num?)?.toInt() ?? 0,
      checkIn: json['checkIn']?.toString() ?? json['check_in']?.toString(),
      checkOut: json['checkOut']?.toString() ?? json['check_out']?.toString(),
      scheduledMinutes: (json['scheduledMinutes'] ?? json['scheduled_minutes'] as num?)?.toInt() ?? 0,
      workedMinutes: (json['workedMinutes'] ?? json['worked_minutes'] as num?)?.toInt() ?? 0,
      paidMinutes: (json['paidMinutes'] ?? json['paid_minutes'] as num?)?.toInt() ?? 0,
      workdayUnits: (json['workdayUnits'] ?? json['workday_units'] as num?)?.toDouble() ?? 0.0,
      lateMinutes: (json['lateMinutes'] ?? json['late_minutes'] as num?)?.toInt() ?? 0,
      earlyLeaveMinutes: (json['earlyLeaveMinutes'] ?? json['early_leave_minutes'] as num?)?.toInt() ?? 0,
      absence: json['absence'] is Map ? HrmBoardAbsence.fromJson(Map<String, dynamic>.from(json['absence'] as Map)) : null,
      gapMinutes: (json['gapMinutes'] as num?)?.toInt() ?? 0,
      absentMinutes: (json['absentMinutes'] as num?)?.toInt() ?? 0,
      absentDays: (json['absentDays'] as num?)?.toDouble() ?? 0,
      halfDayAbsent: AbsenceHalfDay.tryParse(json['halfDayAbsent']),
      absenceSuggestions: AbsenceSuggestion.parseList(json['absenceSuggestions']),
      otMinutes: (json['otMinutes'] ?? json['ot_minutes'] as num?)?.toInt() ?? 0,
      anomalies: anomaliesList,
      tripId: json['tripId']?.toString() ?? json['trip_id']?.toString(),
      holidayName: json['holidayName']?.toString() ?? json['holiday_name']?.toString(),
      adjusted: json['adjusted'] == true,
      requests: requestsList,
      leave: json['leave'] is Map<String, dynamic>
          ? HrmDayLeaveInfo.fromJson(json['leave'] as Map<String, dynamic>)
          : null,
      remote: json['remote'] == true || json['isRemote'] == true || json['is_remote'] == true,
      remoteShare: (json['remoteShare'] ?? json['remote_share'] as num?)?.toDouble(),
    );
  }
}

class HrmBoardTotals {
  final double workdayUnits;
  final int workedMinutes;
  final int paidMinutes;
  final int lateMinutes;
  final int earlyLeaveMinutes;
  final int otMinutes;
  final int lateDays;
  final int earlyLeaveDays;

  /// Vắng có phép trong kỳ (phút): tính công / có lương / không lương / tổng.
  final int absenceWorkMinutes;
  final int absencePaidMinutes;
  final int absenceUnpaidMinutes;
  final int absenceAuthorizedMinutes;

  /// Vắng không phép trong kỳ (phút) và số ngày vắng không phép cả ca.
  final int absenceUnauthorizedMinutes;
  final double absentUnauthorizedDays;
  final int abnormalDays;
  final int unscheduledDays;
  final int absentDays;
  final int annualLeaveDays;
  final int paidLeaveDays;
  final int unpaidLeaveDays;
  final int tripDays;
  final int offDays;
  final int holidayDays;

  HrmBoardTotals({
    this.workdayUnits = 0.0,
    this.workedMinutes = 0,
    this.paidMinutes = 0,
    this.lateMinutes = 0,
    this.earlyLeaveMinutes = 0,
    this.otMinutes = 0,
    this.lateDays = 0,
    this.earlyLeaveDays = 0,
    this.absenceWorkMinutes = 0,
    this.absencePaidMinutes = 0,
    this.absenceUnpaidMinutes = 0,
    this.absenceAuthorizedMinutes = 0,
    this.absenceUnauthorizedMinutes = 0,
    this.absentUnauthorizedDays = 0,
    this.abnormalDays = 0,
    this.unscheduledDays = 0,
    this.absentDays = 0,
    this.annualLeaveDays = 0,
    this.paidLeaveDays = 0,
    this.unpaidLeaveDays = 0,
    this.tripDays = 0,
    this.offDays = 0,
    this.holidayDays = 0,
  });

  factory HrmBoardTotals.fromJson(Map<String, dynamic> json) {
    return HrmBoardTotals(
      workdayUnits: (json['workdayUnits'] ?? json['workday_units'] as num?)?.toDouble() ?? 0.0,
      workedMinutes: (json['workedMinutes'] ?? json['worked_minutes'] as num?)?.toInt() ?? 0,
      paidMinutes: (json['paidMinutes'] ?? json['paid_minutes'] as num?)?.toInt() ?? 0,
      lateMinutes: (json['lateMinutes'] ?? json['late_minutes'] as num?)?.toInt() ?? 0,
      earlyLeaveMinutes: (json['earlyLeaveMinutes'] ?? json['early_leave_minutes'] as num?)?.toInt() ?? 0,
      otMinutes: (json['otMinutes'] ?? json['ot_minutes'] as num?)?.toInt() ?? 0,
      lateDays: (json['lateDays'] ?? json['late_days'] as num?)?.toInt() ?? 0,
      earlyLeaveDays: (json['earlyLeaveDays'] ?? json['early_leave_days'] as num?)?.toInt() ?? 0,
      absenceWorkMinutes: (json['absenceWorkMinutes'] as num?)?.toInt() ?? 0,
      absencePaidMinutes: (json['absencePaidMinutes'] as num?)?.toInt() ?? 0,
      absenceUnpaidMinutes: (json['absenceUnpaidMinutes'] as num?)?.toInt() ?? 0,
      absenceAuthorizedMinutes: (json['absenceAuthorizedMinutes'] as num?)?.toInt() ?? 0,
      absenceUnauthorizedMinutes: (json['absenceUnauthorizedMinutes'] as num?)?.toInt() ?? 0,
      absentUnauthorizedDays: (json['absentUnauthorizedDays'] as num?)?.toDouble() ?? 0,
      abnormalDays: (json['abnormalDays'] ?? json['abnormal_days'] as num?)?.toInt() ?? 0,
      unscheduledDays: (json['unscheduledDays'] ?? json['unscheduled_days'] as num?)?.toInt() ?? 0,
      absentDays: (json['absentDays'] ?? json['absent_days'] as num?)?.toInt() ?? 0,
      annualLeaveDays: (json['annualLeaveDays'] ?? json['annual_leave_days'] as num?)?.toInt() ?? 0,
      paidLeaveDays: (json['paidLeaveDays'] ?? json['paid_leave_days'] as num?)?.toInt() ?? 0,
      unpaidLeaveDays: (json['unpaidLeaveDays'] ?? json['unpaid_leave_days'] as num?)?.toInt() ?? 0,
      tripDays: (json['tripDays'] ?? json['trip_days'] as num?)?.toInt() ?? 0,
      offDays: (json['offDays'] ?? json['off_days'] as num?)?.toInt() ?? 0,
      holidayDays: (json['holidayDays'] ?? json['holiday_days'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Sức chứa công của một ngày theo ca (đồng bộ máy chủ `dayCapacityUnits`): ca từ 7 giờ là 1 công, ca ngắn theo tỷ lệ 480 phút
/// (ca sáng thứ Bảy 4 giờ là 0,5), ngày không có ca là 0.
double dayCapacityUnits(int scheduledMinutes) {
  if (scheduledMinutes <= 0) return 0;
  if (scheduledMinutes >= 420) return 1;
  return (scheduledMinutes / 480 * 100).round() / 100.0;
}

/// Công chuẩn động của tháng (đồng bộ máy chủ `standardScheduledUnits`): CHỈ các ngày đã phân ca. Chủ nhật / ngày nghỉ, ngày chưa
/// phân ca và ngày nghỉ có công tác (không có ca) không được tính; ngày lễ còn giữ ca vẫn tính.
double standardScheduledUnits(Iterable<HrmBoardDay> days) {
  var total = 0.0;
  for (final d in days) {
    if (d.kind == 'OFF' || d.scheduledMinutes <= 0) continue;
    total += dayCapacityUnits(d.scheduledMinutes);
  }
  return (total * 100).round() / 100.0;
}

class HrmBoardStandard {
  final String mode; // 'DYNAMIC' | 'FIXED' | 'MINUTES'
  final double workdays;

  HrmBoardStandard({this.mode = 'DYNAMIC', this.workdays = 0.0});

  factory HrmBoardStandard.fromJson(Map<String, dynamic> json) {
    return HrmBoardStandard(
      mode: json['mode']?.toString() ?? 'DYNAMIC',
      workdays: (json['workdays'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

class HrmBoardEmployee {
  final String employeeId;
  final String employeeCode;
  final String employeeName;
  final String? departmentName;
  final String? positionName;
  final Map<String, HrmBoardDay> days;
  final HrmBoardTotals totals;
  final HrmBoardStandard? standard;

  HrmBoardEmployee({
    required this.employeeId,
    required this.employeeCode,
    required this.employeeName,
    this.departmentName,
    this.positionName,
    this.days = const {},
    required this.totals,
    this.standard,
  });

  factory HrmBoardEmployee.fromJson(Map<String, dynamic> json) {
    final Map<String, HrmBoardDay> daysMap = {};
    final rawDays = json['days'];
    if (rawDays is Map<String, dynamic>) {
      rawDays.forEach((k, v) {
        if (v is Map<String, dynamic>) {
          daysMap[k] = HrmBoardDay.fromJson(v);
        }
      });
    }

    return HrmBoardEmployee(
      employeeId: json['employeeId']?.toString() ?? json['employee_id']?.toString() ?? '',
      employeeCode: json['employeeCode']?.toString() ?? json['employee_code']?.toString() ?? '',
      employeeName: json['employeeName']?.toString() ?? json['employee_name']?.toString() ?? '',
      departmentName: json['departmentName']?.toString() ?? json['department_name']?.toString(),
      positionName: json['positionName']?.toString() ?? json['position_name']?.toString(),
      days: daysMap,
      totals: json['totals'] is Map<String, dynamic>
          ? HrmBoardTotals.fromJson(json['totals'] as Map<String, dynamic>)
          : HrmBoardTotals(),
      standard: json['standard'] is Map<String, dynamic>
          ? HrmBoardStandard.fromJson(json['standard'] as Map<String, dynamic>)
          : null,
    );
  }
}

class HrmTimesheetBoard {
  final HrmBoardMonthInfo month;
  final bool canViewAll;
  final List<HrmBoardCalendarDay> calendar;
  final List<HrmBoardEmployee> employees;
  final Map<String, dynamic> meta;

  HrmTimesheetBoard({
    required this.month,
    required this.canViewAll,
    this.calendar = const [],
    this.employees = const [],
    this.meta = const {},
  });

  HrmBoardEmployee? findEmployee(String? employeeId) {
    if (employeeId == null || employeeId.isEmpty) return null;
    for (final emp in employees) {
      if (emp.employeeId == employeeId) return emp;
    }
    return null;
  }

  HrmBoardEmployee? get myEmployee => employees.length == 1 ? employees.first : null;

  factory HrmTimesheetBoard.fromJson(Map<String, dynamic> json) {
    final calRaw = json['calendar'];
    final List<HrmBoardCalendarDay> calList = [];
    if (calRaw is List) {
      for (final c in calRaw) {
        if (c is Map<String, dynamic>) {
          calList.add(HrmBoardCalendarDay.fromJson(c));
        }
      }
    }

    final empRaw = json['employees'];
    final List<HrmBoardEmployee> empList = [];
    if (empRaw is List) {
      for (final e in empRaw) {
        if (e is Map<String, dynamic>) {
          empList.add(HrmBoardEmployee.fromJson(e));
        }
      }
    }

    return HrmTimesheetBoard(
      month: json['month'] is Map<String, dynamic>
          ? HrmBoardMonthInfo.fromJson(json['month'] as Map<String, dynamic>)
          : HrmBoardMonthInfo(month: '', from: '', to: '', state: 'OPEN'),
      canViewAll: json['canViewAll'] == true || json['can_view_all'] == true,
      calendar: calList,
      employees: empList,
      meta: json['meta'] is Map<String, dynamic> ? json['meta'] as Map<String, dynamic> : {},
    );
  }
}

class TimesheetCell {
  final int day;
  final String date;
  final String status;
  final String shiftCode;
  final String shiftName;
  final String? firstIn;
  final String? lastOut;
  final int lateMinutes;
  final int earlyMinutes;
  final double workUnits;
  final bool isLate;
  final bool isAbnormal;
  final bool isAbsent;
  final bool isLeave;
  final String? leaveType;
  final List<AttendancePunch> punches;
  final HrmBoardDay? rawBoardDay;

  TimesheetCell({
    required this.day,
    required this.date,
    this.status = 'PRESENT',
    this.shiftCode = 'CA_HC',
    String? shiftName,
    this.firstIn,
    this.lastOut,
    this.lateMinutes = 0,
    this.earlyMinutes = 0,
    this.workUnits = 1.0,
    this.isLate = false,
    this.isAbnormal = false,
    this.isAbsent = false,
    this.isLeave = false,
    this.leaveType,
    this.punches = const [],
    this.rawBoardDay,
  }) : shiftName = shiftName ?? 'models.shift.office_hours'.tr();

  factory TimesheetCell.fromBoardDay(int day, HrmBoardDay d) {
    final punches = <AttendancePunch>[];
    if (d.checkIn != null && d.checkIn!.isNotEmpty) {
      punches.add(AttendancePunch(punchType: 'IN', occurredAt: d.checkIn!));
    }
    if (d.checkOut != null && d.checkOut!.isNotEmpty) {
      punches.add(AttendancePunch(punchType: 'OUT', occurredAt: d.checkOut!));
    }
    final isLv = d.status.contains('LEAVE') || d.requests.any((r) => r.kind == 'LEAVE');
    final String? lvType =
        d.requests.where((r) => r.kind == 'LEAVE').firstOrNull?.label ?? (isLv ? 'models.request.leave'.tr() : null);
    final isAbs = d.status == 'ABSENT';
    final isAbn = d.status == 'ABNORMAL' || isAbs;
    final isLt =
        d.lateMinutes > 0 ||
        d.earlyLeaveMinutes > 0 ||
        d.status == 'LATE' ||
        d.status == 'LATE_EARLY' ||
        d.status == 'EARLY_LEAVE';

    return TimesheetCell(
      day: day,
      date: d.date,
      status: d.status,
      shiftCode: d.shiftCode ?? 'CA_HC',
      shiftName: d.shiftName ?? 'models.shift.office_hours'.tr(),
      firstIn: d.checkIn,
      lastOut: d.checkOut,
      lateMinutes: d.lateMinutes,
      earlyMinutes: d.earlyMinutes,
      workUnits: d.workdayUnits,
      isLate: isLt,
      isAbnormal: isAbn,
      isAbsent: isAbs,
      isLeave: isLv,
      leaveType: lvType,
      punches: punches,
      rawBoardDay: d,
    );
  }
}

class MonthlyTimesheetSummary {
  final double standardWorkDays;
  final String standardHint;
  final double actualWorkDays;
  final int lateDays;
  final int lateMinutes;
  final int earlyDays;
  final int earlyMinutes;

  /// Vắng có lương / không lương / không phép trong tháng (phút), từ tổng của bảng công.
  final int absenceWithPayMinutes;
  final int absenceUnpaidMinutes;
  final int absenceUnauthorizedMinutes;
  final double leaveDays;
  final int absentDays;
  final double otHours;
  final int abnormalDays;
  final int tripDays;
  final int unscheduledDays;
  final int missingPunchDays;
  final double paidLeaveDays;
  final double unpaidLeaveDays;
  final double holidayDays;
  final double totalWorkHours;
  final double completionRate;

  MonthlyTimesheetSummary({
    this.standardWorkDays = 22.0,
    String? standardHint,
    this.actualWorkDays = 0.0,
    this.lateDays = 0,
    this.lateMinutes = 0,
    this.earlyDays = 0,
    this.earlyMinutes = 0,
    this.absenceWithPayMinutes = 0,
    this.absenceUnpaidMinutes = 0,
    this.absenceUnauthorizedMinutes = 0,
    this.leaveDays = 0.0,
    this.absentDays = 0,
    this.otHours = 0.0,
    this.abnormalDays = 0,
    this.tripDays = 0,
    this.unscheduledDays = 0,
    this.missingPunchDays = 0,
    this.paidLeaveDays = 0.0,
    this.unpaidLeaveDays = 0.0,
    this.holidayDays = 0.0,
    this.totalWorkHours = 0.0,
    this.completionRate = 0.0,
  }) : standardHint = standardHint ?? 'models.standard.dynamic'.tr();
}

class MonthlyTimesheetRow {
  final String employeeCode;
  final String employeeName;
  final String departmentName;
  final String positionName;
  final bool isCurrentUser;
  final Map<int, TimesheetCell> cells;
  final MonthlyTimesheetSummary summary;

  MonthlyTimesheetRow({
    required this.employeeCode,
    required this.employeeName,
    this.departmentName = '',
    this.positionName = '',
    this.isCurrentUser = true,
    this.cells = const {},
    required this.summary,
  });

  factory MonthlyTimesheetRow.fromBoardEmployee(HrmBoardEmployee emp, [HrmBoardStandard? standard]) {
    final cellMap = <int, TimesheetCell>{};
    emp.days.forEach((dateStr, boardDay) {
      final parts = dateStr.split('-');
      if (parts.length >= 3) {
        final d = int.tryParse(parts[2]);
        if (d != null) {
          cellMap[d] = TimesheetCell.fromBoardDay(d, boardDay);
        }
      }
    });

    final totalAbsent = emp.totals.absentDays;
    final totalAbnormal = emp.totals.abnormalDays;
    final combinedMissing = totalAbsent > 0 ? (totalAbsent + totalAbnormal) : totalAbnormal;
    // Máy chủ luôn trả công chuẩn; thiếu (máy chủ cũ) thì tự tính như công chuẩn động: chỉ các ngày đã phân ca.
    final standardDays = standard?.workdays ?? standardScheduledUnits(emp.days.values);
    final isFixed = standard?.mode == 'FIXED' || standard?.mode == 'MINUTES';
    final stdHint = isFixed ? 'models.standard.fixed'.tr() : 'models.standard.dynamic'.tr();
    final totalLeaves = (emp.totals.annualLeaveDays + emp.totals.paidLeaveDays + emp.totals.unpaidLeaveDays).toDouble();
    final otHours = emp.totals.otMinutes / 60.0;
    final rate = standardDays > 0 ? ((emp.totals.workdayUnits / standardDays) * 100.0).clamp(0.0, 100.0) : 0.0;

    return MonthlyTimesheetRow(
      employeeCode: emp.employeeCode,
      employeeName: emp.employeeName,
      departmentName: emp.departmentName ?? '',
      positionName: emp.positionName ?? '',
      isCurrentUser: true,
      cells: cellMap,
      summary: MonthlyTimesheetSummary(
        standardWorkDays: standardDays,
        standardHint: stdHint,
        actualWorkDays: emp.totals.workdayUnits,
        lateDays: emp.totals.lateDays,
        lateMinutes: emp.totals.lateMinutes,
        earlyDays: emp.totals.earlyLeaveDays,
        earlyMinutes: emp.totals.earlyLeaveMinutes,
        absenceWithPayMinutes: emp.totals.absencePaidMinutes,
        absenceUnpaidMinutes: emp.totals.absenceUnpaidMinutes,
        absenceUnauthorizedMinutes: emp.totals.absenceUnauthorizedMinutes,
        leaveDays: totalLeaves,
        absentDays: totalAbsent,
        otHours: otHours,
        abnormalDays: totalAbnormal,
        tripDays: emp.totals.tripDays,
        unscheduledDays: emp.totals.unscheduledDays,
        missingPunchDays: combinedMissing,
        paidLeaveDays: emp.totals.paidLeaveDays.toDouble(),
        unpaidLeaveDays: emp.totals.unpaidLeaveDays.toDouble(),
        holidayDays: emp.totals.holidayDays.toDouble(),
        totalWorkHours: emp.totals.workedMinutes / 60.0,
        completionRate: rate,
      ),
    );
  }
}

// ==========================================
// THÁNG CÔNG & ĐIỀU KIỆN CHỐT CÔNG (WEB SYNCHRONIZED)
// ==========================================
