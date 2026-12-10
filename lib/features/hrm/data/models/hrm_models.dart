import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/user_resolver.dart';
import '../../../attendance/data/models/hrm_attendance_models.dart';
enum HrmRequestType {
  leave,
  overtime,
  advance,
  attendanceCorrection,
  shiftChange,
  businessTrip,
}

enum HrmRequestStatus {
  pending,
  approved,
  rejected,
  draft,
  cancelled,
  processing,
}

class HrmRequestItem {
  final String id;
  final HrmRequestType type;
  final String title;
  final String employeeId;
  final String employeeName;
  final String employeeCode;
  final String department;
  final DateTime requestDate;
  final DateTime? createdAt;
  final DateTime? startDate;
  final DateTime? endDate;
  final double? durationHours;
  final double? durationDays;
  final double? amount;
  final String reason;
  final HrmRequestStatus status;
  final String? approverName;
  final DateTime? approvedAt;
  final String? rejectionReason;
  final String? note;
  final String? rawStatus;
  final String? currentAssigneeName;
  final String? actingManagerUserId;
  final String? projectId;
  final String? projectCode;
  final String? projectName;
  final String? projectStatus;
  final String? projectLinkStatus;
  final String? projectLinkRejectionReason;
  final String? groupId;
  final List<HrmLeaveGroupRange>? groupRanges;
  final String? nextDayRest;
  final String? leaveUnit; // DAYS | HOURS
  final String? directApprovalMode; // ANY | ALL
  final List<String> procedureApprovalNotes;
  final String? updatedAt;

  /// Dữ liệu gốc của máy chủ (để điền sẵn form "Chỉnh sửa đơn đã duyệt": mã lý do, loại nghỉ, ca đề xuất, số tiền đề nghị...).
  final Map<String, dynamic>? raw;

  /// Mục 3.4: Khoảng ngày áp dụng của đơn (ưu tiên `groupRanges` / `startDate..endDate`, fallback `requestDate`/`createdAt`).
  ({DateTime start, DateTime end}) get appliedDateRange {
    DateTime? minD;
    DateTime? maxD;
    void include(DateTime? d) {
      if (d == null) return;
      final norm = DateTime(d.year, d.month, d.day);
      if (minD == null || norm.isBefore(minD!)) minD = norm;
      if (maxD == null || norm.isAfter(maxD!)) maxD = norm;
    }

    if (groupRanges != null && groupRanges!.isNotEmpty) {
      for (final r in groupRanges!) {
        include(DateTime.tryParse(r.fromAt ?? r.fromDate)?.toLocal());
        include(DateTime.tryParse(r.toAt ?? r.toDate)?.toLocal());
      }
    }
    include(startDate);
    include(endDate);
    if (minD == null || maxD == null) {
      final fallback = DateTime(requestDate.year, requestDate.month, requestDate.day);
      return (start: fallback, end: fallback);
    }
    return (start: minD!, end: maxD!);
  }

  bool overlapsDateRange(DateTime? from, DateTime? to) {
    final range = appliedDateRange;
    if (from != null) {
      final f = DateTime(from.year, from.month, from.day);
      if (range.end.isBefore(f)) return false;
    }
    if (to != null) {
      final t = DateTime(to.year, to.month, to.day);
      if (range.start.isAfter(t)) return false;
    }
    return true;
  }

  /// Tổng giờ OT (ưu tiên tổng `groupRanges` cho đơn nhiều khoảng).
  double? get totalOtHours {
    if (groupRanges != null && groupRanges!.length > 1) {
      return groupRanges!.fold<double>(0.0, (acc, r) => acc + r.hours);
    }
    return durationHours;
  }

  bool get hasActingManager => (actingManagerUserId ?? '').trim().isNotEmpty;

  /// Luật QLTT (Mục 2.1):
  /// - HCNS có quyền `hrm.request.approve.all` luôn duyệt được mọi đơn.
  /// - Nếu đơn có `actingManagerUserId` (QLTT) và user hiện tại KHÔNG phải QLTT đó (và không có `approve.all`)
  ///   thì quản lý cũ chỉ xem, KHÔNG có nút duyệt.
  bool canCurrentUserApprove({
    required String? currentUserId,
    required bool hasApproveAll,
    required bool hasApprove,
  }) {
    if (status != HrmRequestStatus.pending) return false;
    if (hasApproveAll) return true;
    if (!hasApprove) return false;
    final acting = (actingManagerUserId ?? '').trim().toLowerCase();
    if (acting.isEmpty) return true;
    final me = (currentUserId ?? '').trim().toLowerCase();
    if (me.isEmpty) return true;
    return me == acting;
  }

  const HrmRequestItem({
    required this.id,
    required this.type,
    required this.title,
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.department,
    required this.requestDate,
    this.createdAt,
    this.startDate,
    this.endDate,
    this.durationHours,
    this.durationDays,
    this.amount,
    required this.reason,
    required this.status,
    this.approverName,
    this.approvedAt,
    this.rejectionReason,
    this.note,
    this.rawStatus,
    this.currentAssigneeName,
    this.actingManagerUserId,
    this.projectId,
    this.projectCode,
    this.projectName,
    this.projectStatus,
    this.projectLinkStatus,
    this.projectLinkRejectionReason,
    this.groupId,
    this.groupRanges,
    this.nextDayRest,
    this.leaveUnit,
    this.directApprovalMode,
    this.procedureApprovalNotes = const [],
    this.updatedAt,
    this.raw,
  });

  HrmRequestItem copyWith({
    String? currentAssigneeName,
    String? actingManagerUserId,
    String? approverName,
    DateTime? approvedAt,
    HrmRequestStatus? status,
    String? groupId,
    List<HrmLeaveGroupRange>? groupRanges,
    String? nextDayRest,
  }) {
    return HrmRequestItem(
      id: id,
      type: type,
      title: title,
      employeeId: employeeId,
      employeeName: employeeName,
      employeeCode: employeeCode,
      department: department,
      requestDate: requestDate,
      createdAt: createdAt,
      startDate: startDate,
      endDate: endDate,
      durationHours: durationHours,
      durationDays: durationDays,
      amount: amount,
      reason: reason,
      status: status ?? this.status,
      approverName: approverName ?? this.approverName,
      approvedAt: approvedAt ?? this.approvedAt,
      rejectionReason: rejectionReason,
      note: note,
      rawStatus: rawStatus,
      currentAssigneeName: currentAssigneeName ?? this.currentAssigneeName,
      actingManagerUserId: actingManagerUserId ?? this.actingManagerUserId,
      projectId: projectId,
      projectCode: projectCode,
      projectName: projectName,
      projectStatus: projectStatus,
      projectLinkStatus: projectLinkStatus,
      projectLinkRejectionReason: projectLinkRejectionReason,
      groupId: groupId ?? this.groupId,
      groupRanges: groupRanges ?? this.groupRanges,
      nextDayRest: nextDayRest ?? this.nextDayRest,
      updatedAt: updatedAt,
      raw: raw,
    );
  }

  String get typeLabel {
    switch (type) {
      case HrmRequestType.leave:
        return 'models.request.leave'.tr();
      case HrmRequestType.overtime:
        return 'models.request.overtime_ot'.tr();
      case HrmRequestType.advance:
        return 'models.request.salary_advance'.tr();
      case HrmRequestType.attendanceCorrection:
        return 'models.request.attendance_explanation'.tr();
      case HrmRequestType.shiftChange:
        return 'models.request.change_shift'.tr();
      case HrmRequestType.businessTrip:
        return 'models.request.business_trip'.tr();
    }
  }

  String get apiKind {
    switch (type) {
      case HrmRequestType.leave:
        return 'leave';
      case HrmRequestType.overtime:
        return 'ot';
      case HrmRequestType.advance:
        return 'advance';
      case HrmRequestType.attendanceCorrection:
        return 'correction';
      case HrmRequestType.shiftChange:
        return 'shift_change';
      case HrmRequestType.businessTrip:
        return 'business_trip';
    }
  }

  String get statusLabel {
    switch (status) {
      case HrmRequestStatus.pending:
        return 'models.status.pending'.tr();
      case HrmRequestStatus.approved:
        return 'models.status.approved_full'.tr();
      case HrmRequestStatus.rejected:
        return 'common.reject'.tr();
      case HrmRequestStatus.draft:
        return 'models.status.draft'.tr();
      case HrmRequestStatus.cancelled:
        return 'models.status.withdrawn'.tr();
      case HrmRequestStatus.processing:
        return 'models.status.processing'.tr();
    }
  }

  /// Chuỗi hiển thị khoảng thời gian chuẩn UI: Giờ trước, ngày sau (HH:mm dd/MM/yyyy)
  String get displayPeriod {
    if (groupRanges != null && groupRanges!.isNotEmpty) {
      return groupRanges!.map((r) => r.displayPeriod).join('\n');
    }
    if (startDate != null && endDate != null) {
      final s = startDate!;
      final e = endDate!;
      final sH = s.hour.toString().padLeft(2, '0');
      final sM = s.minute.toString().padLeft(2, '0');
      final eH = e.hour.toString().padLeft(2, '0');
      final eM = e.minute.toString().padLeft(2, '0');
      final sDay = s.day.toString().padLeft(2, '0');
      final sMonth = s.month.toString().padLeft(2, '0');
      final sYear = s.year.toString();
      final eDay = e.day.toString().padLeft(2, '0');
      final eMonth = e.month.toString().padLeft(2, '0');
      final eYear = e.year.toString();

      return '$sH:$sM $sDay/$sMonth/$sYear -> $eH:$eM $eDay/$eMonth/$eYear';
    } else if (startDate != null) {
      final s = startDate!;
      final sH = s.hour.toString().padLeft(2, '0');
      final sM = s.minute.toString().padLeft(2, '0');
      final sDay = s.day.toString().padLeft(2, '0');
      final sMonth = s.month.toString().padLeft(2, '0');
      final sYear = s.year.toString();
      return '$sH:$sM $sDay/$sMonth/$sYear';
    }
    final r = requestDate;
    final rDay = r.day.toString().padLeft(2, '0');
    final rMonth = r.month.toString().padLeft(2, '0');
    final rYear = r.year.toString();
    return '$rDay/$rMonth/$rYear';
  }

  /// Chuỗi hiển thị rút gọn cho thẻ xem nhanh khi đơn có nhiều khoảng thời gian (> 2 khoản).
  String get displayPeriodCompact {
    if (groupRanges != null && groupRanges!.length > 2) {
      final first = groupRanges!.first;
      final last = groupRanges!.last;
      final startStr = (first.fromAt != null && first.fromAt!.isNotEmpty)
          ? AttendanceCorrection.formatDateTimeStr(first.fromAt!)
          : AttendanceCorrection.formatDateStr(first.fromDate);
      final endStr = (last.toAt != null && last.toAt!.isNotEmpty)
          ? AttendanceCorrection.formatDateTimeStr(last.toAt!)
          : AttendanceCorrection.formatDateStr(last.toDate);
      return '$startStr ... $endStr';
    }
    return displayPeriod;
  }


  factory HrmRequestItem.fromJson(
    Map<String, dynamic> json, {
    HrmRequestType? forcedType,
    String? employeeNameFallback,
    String? employeeCodeFallback,
    String? departmentFallback,
  }) {
    HrmRequestType resolveType(dynamic t) {
      if (forcedType != null) return forcedType;
      final typeStr = (t ?? '').toString().toUpperCase();
      switch (typeStr) {
        case 'LEAVE':
          return HrmRequestType.leave;
        case 'OVERTIME':
        case 'OT':
          return HrmRequestType.overtime;
        case 'ADVANCE':
        case 'SALARY_ADVANCE':
          return HrmRequestType.advance;
        case 'ATTENDANCE_CORRECTION':
        case 'CORRECTION':
          return HrmRequestType.attendanceCorrection;
        case 'SHIFT_CHANGE':
        case 'SHIFT_EXCHANGE':
          return HrmRequestType.shiftChange;
        case 'BUSINESS_TRIP':
        case 'TRIP':
          return HrmRequestType.businessTrip;
        default:
          if (json['otType'] != null || json['plannedMinutes'] != null) {
            return HrmRequestType.overtime;
          }
          if (json['businessTripType'] != null || json['destination'] != null) {
            return HrmRequestType.businessTrip;
          }
          if (json['correctedSessions'] != null || json['reasonName'] == 'Quên chấm công') {
            return HrmRequestType.attendanceCorrection;
          }
          if (json['leaveType'] != null || json['leave_type_id'] != null || json['leave_type'] != null || json['leaveTypeCode'] != null) {
            return HrmRequestType.leave;
          }
          return HrmRequestType.leave;
      }
    }

    final rawStat = (json['status'] ?? json['state'] ?? 'PENDING').toString().toUpperCase();

    HrmRequestStatus resolveStatus(String s) {
      switch (s) {
        case 'APPROVED':
          return HrmRequestStatus.approved;
        case 'REJECTED':
          return HrmRequestStatus.rejected;
        case 'DRAFT':
          return HrmRequestStatus.draft;
        case 'CANCELLED':
        case 'WITHDRAWN':
        case 'CANCEL':
          return HrmRequestStatus.cancelled;
        case 'PROCESSING':
        case 'IN_PROGRESS':
          return HrmRequestStatus.processing;
        case 'PENDING':
        case 'PENDING_APPROVAL':
        case 'SUBMITTED':
        default:
          return HrmRequestStatus.pending;
      }
    }

    String empName = json['employee_name'] ?? json['full_name'] ?? json['employeeName'] ?? '';
    String empCode = json['employee_code'] ?? json['employeeCode'] ?? '';
    String dept = json['department'] ?? json['departmentName'] ?? '';

    if (json['employee'] is Map) {
      final empMap = json['employee'] as Map<String, dynamic>;
      if (empName.isEmpty) empName = empMap['fullName']?.toString() ?? empMap['full_name']?.toString() ?? empMap['name']?.toString() ?? '';
      if (empCode.isEmpty) empCode = empMap['code']?.toString() ?? empMap['employeeCode']?.toString() ?? '';
      if (dept.isEmpty) {
        if (empMap['department'] is Map) {
          dept = empMap['department']['name']?.toString() ?? '';
        } else if (empMap['department'] is String) {
          dept = empMap['department'].toString();
        }
      }
    }

    if (empName.isEmpty && employeeNameFallback != null && employeeNameFallback.isNotEmpty) {
      empName = employeeNameFallback;
    }
    if (empCode.isEmpty && employeeCodeFallback != null && employeeCodeFallback.isNotEmpty) {
      empCode = employeeCodeFallback;
    }
    if (dept.isEmpty && departmentFallback != null && departmentFallback.isNotEmpty) {
      dept = departmentFallback;
    }

    if (empName.isEmpty) empName = json['employeeId']?.toString() ?? json['employee_id']?.toString() ?? '—';
    if (empCode.isEmpty) empCode = '';
    if (dept.isEmpty) dept = '';

    final leaveTypeMap = json['leaveType'] is Map ? json['leaveType'] as Map<String, dynamic> : (json['leave_type'] is Map ? json['leave_type'] as Map<String, dynamic> : null);
    final leaveTypeName = leaveTypeMap?['name']?.toString() ?? json['leave_type_name']?.toString() ?? json['leaveTypeName']?.toString() ?? '';

    String reasonStr = '';
    if (json['reason'] != null && json['reason'].toString().trim().isNotEmpty) {
      reasonStr = json['reason'].toString().trim();
    } else if (json['reasonName'] != null && json['reasonName'].toString().trim().isNotEmpty) {
      reasonStr = json['reasonName'].toString().trim();
    } else if (json['description'] != null && json['description'].toString().trim().isNotEmpty) {
      reasonStr = json['description'].toString().trim();
    } else if (json['note'] != null && json['note'].toString().trim().isNotEmpty) {
      reasonStr = json['note'].toString().trim();
    } else if (leaveTypeName.isNotEmpty) {
      reasonStr = leaveTypeName;
    } else {
      reasonStr = 'models.request.default_reason'.tr();
    }

    final titleStr = json['title']?.toString() ?? json['projectName']?.toString() ?? (leaveTypeName.isNotEmpty ? 'models.request.form_named'.tr(args: {'name': leaveTypeName}) : 'models.request.default_form'.tr());

    final startDateRaw = json['fromAt'] ?? json['start_date'] ?? json['startDate'] ?? json['fromDate'] ?? json['from_date'] ??
        (json['workDate'] != null ? '${json['workDate']}T${json['startTime'] ?? '00:00:00'}' : null);
    final endDateRaw = json['toAt'] ?? json['end_date'] ?? json['endDate'] ?? json['toDate'] ?? json['to_date'] ??
        (json['workDate'] != null ? '${json['workDate']}T${json['endTime'] ?? '00:00:00'}' : null);

    final durDays = (json['duration_days'] as num?)?.toDouble() ??
        (json['daysCount'] as num?)?.toDouble() ??
        (json['days'] as num?)?.toDouble() ??
        (json['duration'] as num?)?.toDouble();

    final durHours = (json['duration_hours'] as num?)?.toDouble() ??
        (json['hours'] as num?)?.toDouble() ??
        (json['plannedMinutes'] != null ? (json['plannedMinutes'] as num).toDouble() / 60.0 : null);

    final requestDateRaw = json['request_date'] ?? json['requestDate'] ?? json['created_at'] ?? json['createdAt'];

    DateTime? parseLocalDateTime(dynamic raw) {
      if (raw == null) return null;
      final dt = DateTime.tryParse(raw.toString());
      if (dt == null) return null;
      // Chuyển chuẩn về múi giờ địa phương của thiết bị (Malaysia UTC+8 -> 12:36, VN UTC+7 -> 11:36)
      return dt.isUtc || raw.toString().endsWith('Z') ? dt.toLocal() : dt;
    }

    return HrmRequestItem(
      id: json['id']?.toString() ?? '',
      type: resolveType(json['request_type'] ?? json['type'] ?? json['kind']),
      title: titleStr,
      employeeId: json['employee_id']?.toString() ?? json['employeeId']?.toString() ?? '',
      employeeName: empName,
      employeeCode: empCode,
      department: dept,
      requestDate: parseLocalDateTime(requestDateRaw) ?? DateTime.now(),
      createdAt: parseLocalDateTime(json['createdAt'] ?? json['created_at']),
      startDate: parseLocalDateTime(startDateRaw),
      endDate: parseLocalDateTime(endDateRaw),
      durationHours: durHours,
      durationDays: durDays,
      amount: (json['amount'] as num?)?.toDouble(),
      reason: reasonStr,
      status: resolveStatus(rawStat),
      approverName: () {
        final raw = json['approver_name'] ?? json['approverName'] ?? json['approvedBy'] ?? json['approved_by'];
        if (raw == null) return null;
        final rawStr = raw.toString().trim();
        final resolved = UserResolver.resolveName(rawStr);
        if (resolved.isNotEmpty &&
            resolved != '—' &&
            !RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$')
                .hasMatch(resolved)) {
          return resolved;
        }
        return rawStr;
      }(),
      approvedAt: parseLocalDateTime(json['approved_at'] ?? json['approvedAt']),
      rejectionReason: json['rejection_reason'] ?? json['rejectionReason'],
      note: json['note']?.toString(),
      rawStatus: rawStat,
      currentAssigneeName: json['currentAssigneeName']?.toString() ?? json['assigneeName']?.toString(),
      actingManagerUserId: json['actingManagerUserId']?.toString() ?? json['acting_manager_user_id']?.toString(),
      projectId: (json['projectLink'] is Map ? (json['projectLink'] as Map)['projectId']?.toString() : null) ?? json['projectId']?.toString() ?? (json['attributes'] is Map ? (json['attributes'] as Map)['projectId']?.toString() : null),
      projectCode: (json['projectLink'] is Map ? (json['projectLink'] as Map)['projectCode']?.toString() : null) ?? json['projectCode']?.toString() ?? (json['attributes'] is Map ? (json['attributes'] as Map)['projectCode']?.toString() : null),
      projectName: (json['projectLink'] is Map ? (json['projectLink'] as Map)['projectName']?.toString() : null) ?? json['projectName']?.toString() ?? (json['attributes'] is Map ? (json['attributes'] as Map)['projectName']?.toString() : null),
      projectStatus: (json['projectLink'] is Map ? (json['projectLink'] as Map)['projectStatus']?.toString() : null) ?? json['projectStatus']?.toString(),
      projectLinkStatus: json['projectLink'] is Map ? (json['projectLink'] as Map)['status']?.toString() : null,
      projectLinkRejectionReason: json['projectLink'] is Map ? (json['projectLink'] as Map)['rejectionReason']?.toString() : null,
      groupId: json['groupId']?.toString() ?? json['group_id']?.toString(),
      groupRanges: (json['groupRanges'] ?? json['group_ranges']) is List
          ? ((json['groupRanges'] ?? json['group_ranges']) as List)
              .whereType<Map<String, dynamic>>()
              .map((r) => HrmLeaveGroupRange.fromJson(r))
              .toList()
          : null,
      nextDayRest: json['nextDayRest']?.toString() ?? json['next_day_rest']?.toString(),
      leaveUnit: (json['leaveUnit'] ?? json['leave_unit'])?.toString().toUpperCase(),
      directApprovalMode: (json['directApprovalMode'] ?? json['direct_approval_mode'])?.toString().toUpperCase(),
      procedureApprovalNotes: ((json['procedureApprovalNotes'] ?? json['procedure_approval_notes']) as List? ?? const [])
          .map((e) => e.toString())
          .where((s) => s.trim().isNotEmpty)
          .toList(),
      updatedAt: (json['updatedAt'] ?? json['updated_at'])?.toString(),
      raw: json,
    );
  }
}

class HrmEmployeeItem {
  final String id;
  final String? userId;
  final String code;
  final String fullName;
  final String email;
  final String phone;
  final String department;
  final String position;
  final String status;
  final DateTime? joinDate;
  final String? avatarUrl;
  final double? baseSalary;
  final String? contractType;
  final int completionRate;
  final String? maritalStatus;
  final String? gender;
  final String? dateOfBirth;
  final String? identityCardNumber;
  final String? nationality;
  final String? ethnicity;
  final String? placeOfBirth;
  final String? hometown;
  final String? permanentAddress;
  final String? currentAddress;
  final String? emergencyContactName;
  final String? emergencyContactPhone;
  final String? emergencyContactRelationship;
  final String? taxCode;
  final String? bankAccountNumber;
  final String? bankName;

  const HrmEmployeeItem({
    required this.id,
    this.userId,
    required this.code,
    required this.fullName,
    required this.email,
    required this.phone,
    required this.department,
    required this.position,
    required this.status,
    this.joinDate,
    this.avatarUrl,
    this.baseSalary,
    this.contractType,
    this.completionRate = 20,
    this.maritalStatus,
    this.gender,
    this.dateOfBirth,
    this.identityCardNumber,
    this.nationality,
    this.ethnicity,
    this.placeOfBirth,
    this.hometown,
    this.permanentAddress,
    this.currentAddress,
    this.emergencyContactName,
    this.emergencyContactPhone,
    this.emergencyContactRelationship,
    this.taxCode,
    this.bankAccountNumber,
    this.bankName,
  });

  static String _extractName(dynamic val, [String fallback = '']) {
    if (val == null) return fallback;
    if (val is String) return val.trim().isNotEmpty ? val.trim() : fallback;
    if (val is Map) {
      final name = val['name'] ?? val['title'] ?? val['unitName'] ?? val['departmentName'] ?? val['positionName'] ?? val['label'];
      if (name != null && name.toString().trim().isNotEmpty) return name.toString().trim();
    }
    return val.toString().trim().isNotEmpty ? val.toString().trim() : fallback;
  }

  static int _parseInt(dynamic val, [int fallback = 0]) {
    if (val == null) return fallback;
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? fallback;
    return fallback;
  }

  static double _parseDouble(dynamic val, [double fallback = 0.0]) {
    if (val == null) return fallback;
    if (val is double) return val;
    if (val is num) return val.toDouble();
    if (val is String) return double.tryParse(val) ?? fallback;
    return fallback;
  }

  factory HrmEmployeeItem.fromJson(Map<String, dynamic> json) {
    final rawName = json['fullName'] ?? json['full_name'] ?? json['name'] ?? json['employeeName'];
    final rawCode = json['employeeCode'] ?? json['employee_code'] ?? json['code'];
    final rawEmail = json['email'] ?? json['workEmail'] ?? json['work_email'] ?? json['personalEmail'] ?? json['personal_email'];
    final rawDept = json['department'] ?? json['unit'] ?? json['organizationUnit'] ?? json['departmentName'] ?? json['department_name'] ?? json['division'];
    final rawPos = json['position'] ?? json['positionName'] ?? json['position_name'] ?? json['jobTitle'] ?? json['job_title'] ?? json['positionTitle'];
    final rawStatus = json['employmentStatus'] ?? json['employment_status'] ?? json['status'] ?? 'OFFICIAL';
    final rawJoin = json['hireDate'] ?? json['startDate'] ?? json['joinDate'] ?? json['join_date'] ?? json['created_at'];

    final rawBaseSalary = json['baseSalary'] ?? json['base_salary'];
    final rawCompletionRate = json['completionRate'] ?? json['completion_rate'] ?? json['profileCompletion'];

    return HrmEmployeeItem(
      id: json['id']?.toString() ?? json['employeeId']?.toString() ?? json['employee_id']?.toString() ?? '',
      userId: json['userId']?.toString() ?? json['user_id']?.toString(),
      code: rawCode?.toString() ?? 'EMP-000',
      fullName: _extractName(rawName, 'models.employee.unnamed'.tr()),
      email: rawEmail?.toString() ?? '',
      phone: json['phone']?.toString() ?? json['mobilePhone']?.toString() ?? json['mobile_phone']?.toString() ?? '',
      department: _extractName(rawDept, 'models.employee.default_block'.tr()),
      position: _extractName(rawPos, 'models.employee.default_position'.tr()),
      status: rawStatus?.toString() ?? 'OFFICIAL',
      joinDate: rawJoin != null ? DateTime.tryParse(rawJoin.toString()) : null,
      avatarUrl: json['avatarUrl']?.toString() ?? json['avatar_url']?.toString(),
      baseSalary: rawBaseSalary != null ? _parseDouble(rawBaseSalary) : null,
      contractType: json['contractType']?.toString() ?? json['contract_type']?.toString() ?? 'models.employee.contract_official'.tr(),
      completionRate: _parseInt(rawCompletionRate, 20),
      maritalStatus: json['maritalStatus']?.toString() ?? json['marital_status']?.toString(),
      gender: json['gender']?.toString(),
      dateOfBirth: json['dateOfBirth']?.toString() ?? json['date_of_birth']?.toString() ?? json['birthDate']?.toString(),
      identityCardNumber: json['identityCardNumber']?.toString() ?? json['identity_card_number']?.toString() ?? json['idCard']?.toString(),
      nationality: json['nationality']?.toString(),
      ethnicity: json['ethnicity']?.toString(),
      placeOfBirth: json['placeOfBirth']?.toString() ?? json['place_of_birth']?.toString(),
      hometown: json['hometown']?.toString(),
      permanentAddress: json['permanentAddress']?.toString() ?? json['permanent_address']?.toString(),
      currentAddress: json['currentAddress']?.toString() ?? json['current_address']?.toString(),
      emergencyContactName: json['emergencyContactName']?.toString() ?? json['emergency_contact_name']?.toString(),
      emergencyContactPhone: json['emergencyContactPhone']?.toString() ?? json['emergency_contact_phone']?.toString(),
      emergencyContactRelationship: json['emergencyContactRelationship']?.toString() ?? json['emergency_contact_relationship']?.toString(),
      taxCode: json['taxCode']?.toString() ?? json['tax_code']?.toString(),
      bankAccountNumber: json['bankAccountNumber']?.toString() ?? json['bank_account_number']?.toString(),
      bankName: json['bankName']?.toString() ?? json['bank_name']?.toString(),
    );
  }

  String get maritalStatusLabel {
    switch (maritalStatus?.toUpperCase()) {
      case 'SINGLE':
        return 'models.marital.single'.tr();
      case 'MARRIED':
        return 'models.marital.married'.tr();
      case 'DIVORCED':
        return 'models.marital.divorced'.tr();
      default:
        return maritalStatus?.isNotEmpty == true ? maritalStatus! : 'models.marital.single'.tr();
    }
  }

  String get genderLabel {
    switch (gender?.toUpperCase()) {
      case 'MALE':
        return 'models.gender.male'.tr();
      case 'FEMALE':
        return 'models.gender.female'.tr();
      default:
        return gender?.isNotEmpty == true ? gender! : 'models.gender.male'.tr();
    }
  }

  DateTime? get hireDate => joinDate;

  String get avatarInitials {
    final parts = fullName.trim().split(' ').where((s) => s.isNotEmpty).map((s) => s[0]).take(2).join().toUpperCase();
    return parts.isNotEmpty ? parts : 'NV';
  }
}

class HrmPositionItem {
  final String id;
  final String code;
  final String title;
  final String department;
  final String? salaryGrade;
  final bool isConfigured;
  final int activeEmployeeCount;
  final String? jobPurpose;

  const HrmPositionItem({
    required this.id,
    required this.code,
    required this.title,
    required this.department,
    this.salaryGrade,
    this.isConfigured = false,
    this.activeEmployeeCount = 0,
    this.jobPurpose,
  });

  bool get hasJd => isConfigured;
  String get positionName => title;
  String get positionCode => code;
  String get departmentName => department;

  static int _parseInt(dynamic val, [int fallback = 0]) {
    if (val == null) return fallback;
    if (val is int) return val;
    if (val is num) return val.toInt();
    if (val is String) return int.tryParse(val) ?? fallback;
    return fallback;
  }

  static String _extractUnit(dynamic json) {
    if (json == null) return 'models.org.unassigned'.tr();
    final unitObj = (json['unit'] is Map ? json['unit'] as Map<String, dynamic> : null) ??
        (json['organizationUnit'] is Map ? json['organizationUnit'] as Map<String, dynamic> : null) ??
        (json['orgUnit'] is Map ? json['orgUnit'] as Map<String, dynamic> : null) ??
        (json['department'] is Map ? json['department'] as Map<String, dynamic> : null);

    if (unitObj != null) {
      final name = unitObj['name'] ?? unitObj['unitName'] ?? unitObj['title'];
      if (name != null && name.toString().trim().isNotEmpty) return name.toString().trim();
    }

    final raw = json['unitName'] ??
        json['organizationUnitName'] ??
        json['orgUnitName'] ??
        (json['department'] is String ? json['department'] : null) ??
        json['departmentName'] ??
        json['department_name'] ??
        json['unit'];

    if (raw is String && raw.trim().isNotEmpty) return raw.trim();
    return 'models.org.unassigned'.tr();
  }

  factory HrmPositionItem.fromJson(Map<String, dynamic> json) {
    final unitName = _extractUnit(json);

    String? sg;
    if (json['salaryGrade'] is Map) {
      final sgMap = json['salaryGrade'] as Map<String, dynamic>;
      final code = sgMap['code']?.toString() ?? '';
      final name = sgMap['name']?.toString() ?? '';
      sg = code.isNotEmpty && name.isNotEmpty ? '$code - $name' : (name.isNotEmpty ? name : code);
    } else if (json['salaryGrade'] != null && json['salaryGrade'].toString().isNotEmpty && json['salaryGrade'].toString() != 'null') {
      sg = json['salaryGrade']?.toString();
    } else if (json['salaryGradeName'] != null && json['salaryGradeName'].toString().isNotEmpty) {
      sg = json['salaryGradeName']?.toString();
    }

    final status = json['jdStatus']?.toString() ?? json['jd_status']?.toString() ?? json['jobDescriptionStatus']?.toString();
    final isConfigured = json['hasJd'] == true ||
        json['has_jd'] == true ||
        status == 'CONFIGURED' ||
        status == 'ACTIVE' ||
        status == 'ESTABLISHED';

    final count = _parseInt(
      json['activeEmployeeCount'] ??
      json['employeeCount'] ??
      json['employee_count'] ??
      json['employeesCount'] ??
      json['totalEmployees'],
      0,
    );

    return HrmPositionItem(
      id: json['positionId']?.toString() ?? json['id']?.toString() ?? '',
      code: json['positionCode']?.toString() ?? json['code']?.toString() ?? '',
      title: json['positionName']?.toString() ?? json['title']?.toString() ?? json['name']?.toString() ?? 'models.position.default_title'.tr(),
      department: unitName,
      salaryGrade: (sg == null || sg.isEmpty || sg == 'null') ? 'models.position.no_grade'.tr() : sg,
      isConfigured: isConfigured,
      activeEmployeeCount: count,
      jobPurpose: json['jobPurpose']?.toString(),
    );
  }
}


class HrmPayslipItem {
  final String id;
  final String period; // e.g. "09/2026"
  final double baseSalary;
  final double allowances;
  final double overtimePay;
  final double bonuses;
  final double deductions;
  final double netSalary;
  final String status;
  final DateTime? paidDate;

  const HrmPayslipItem({
    required this.id,
    required this.period,
    required this.baseSalary,
    required this.allowances,
    required this.overtimePay,
    required this.bonuses,
    required this.deductions,
    required this.netSalary,
    required this.status,
    this.paidDate,
  });

  factory HrmPayslipItem.fromJson(Map<String, dynamic> json) {
    return HrmPayslipItem(
      id: json['id']?.toString() ?? '',
      period: json['period'] ?? '09/2026',
      baseSalary: (json['base_salary'] as num?)?.toDouble() ?? 15000000,
      allowances: (json['allowances'] as num?)?.toDouble() ?? 2500000,
      overtimePay: (json['overtime_pay'] as num?)?.toDouble() ?? 1200000,
      bonuses: (json['bonuses'] as num?)?.toDouble() ?? 1000000,
      deductions: (json['deductions'] as num?)?.toDouble() ?? 1850000,
      netSalary: (json['net_salary'] as num?)?.toDouble() ?? 17850000,
      status: json['status'] ?? 'PAID',
      paidDate: json['paid_date'] != null ? DateTime.tryParse(json['paid_date']) : null,
    );
  }
}

class HrmDashboardStats {
  final int totalEmployees;
  final int activeEmployees;
  final int workingToday;
  final int onLeaveToday;
  final int pendingRequests;
  final int lateArrivals;

  const HrmDashboardStats({
    required this.totalEmployees,
    required this.activeEmployees,
    required this.workingToday,
    required this.onLeaveToday,
    required this.pendingRequests,
    required this.lateArrivals,
  });

  factory HrmDashboardStats.fromJson(Map<String, dynamic> json) {
    return HrmDashboardStats(
      totalEmployees: json['total_employees'] ?? 48,
      activeEmployees: json['active_employees'] ?? 46,
      workingToday: json['working_today'] ?? 42,
      onLeaveToday: json['on_leave_today'] ?? 4,
      pendingRequests: json['pending_requests'] ?? 5,
      lateArrivals: json['late_arrivals'] ?? 2,
    );
  }
}

class HrmDependentItem {
  final String id;
  final String employeeId;
  final String employeeName;
  final String fullName;
  final String relationship; // Con ruột, Cha/Mẹ, Vợ/Chồng
  final DateTime dateOfBirth;
  final String idNumber;
  final String taxCode;
  final String status; // VERIFIED, PENDING
  final DateTime startDate;
  final DateTime? endDate;

  const HrmDependentItem({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.fullName,
    required this.relationship,
    required this.dateOfBirth,
    required this.idNumber,
    required this.taxCode,
    required this.status,
    required this.startDate,
    this.endDate,
  });
}

class HrmSalaryAdvanceItem {
  final String id;
  final String employeeId;
  final String employeeName;
  final double amount;
  final String reason;
  final DateTime requestDate;
  final String status; // PENDING, APPROVED, RECOVERING, COMPLETED, REJECTED
  final String repaymentPeriod; // e.g. "10/2026 - 12/2026"
  final double repaidAmount;
  final double monthlyDeduction;

  const HrmSalaryAdvanceItem({
    required this.id,
    required this.employeeId,
    required this.employeeName,
    required this.amount,
    required this.reason,
    required this.requestDate,
    required this.status,
    required this.repaymentPeriod,
    required this.repaidAmount,
    required this.monthlyDeduction,
  });
}

class HrmTimesheetSummaryItem {
  final String employeeId;
  final String employeeName;
  final String employeeCode;
  final String department;
  final double standardWorkdays;
  final double actualWorkdays;
  final double paidLeaveDays;
  final double overtimeHours;
  final int lateCount;
  final int missingPunchCount;
  final String status; // VALID, NEEDS_REVIEW, LOCKED

  const HrmTimesheetSummaryItem({
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.department,
    required this.standardWorkdays,
    required this.actualWorkdays,
    required this.paidLeaveDays,
    required this.overtimeHours,
    required this.lateCount,
    required this.missingPunchCount,
    required this.status,
  });
}

class HrmPolicyConfig {
  final int annualLeaves;
  final int lateGraceMinutes;
  final double otWeekdayRate;
  final double otWeekendRate;
  final double otHolidayRate;
  final double geofenceRadiusMeters;
  final bool requireWifiMatching;
  final bool autoApproveOt;

  const HrmPolicyConfig({
    this.annualLeaves = 12,
    this.lateGraceMinutes = 15,
    this.otWeekdayRate = 1.5,
    this.otWeekendRate = 2.0,
    this.otHolidayRate = 3.0,
    this.geofenceRadiusMeters = 100,
    this.requireWifiMatching = true,
    this.autoApproveOt = false,
  });
}

class HrmIntegrationDevice {
  final String id;
  final String name;
  final String type; // Biometric, FaceID, Cloud Sync, Webhook
  final String ipAddress;
  final String location;
  final String status; // ONLINE, OFFLINE
  final DateTime lastSync;

  const HrmIntegrationDevice({
    required this.id,
    required this.name,
    required this.type,
    required this.ipAddress,
    required this.location,
    required this.status,
    required this.lastSync,
  });
}

class HrmCommentMention {
  final String userId;
  final String name;

  const HrmCommentMention({
    required this.userId,
    required this.name,
  });

  factory HrmCommentMention.fromJson(Map<String, dynamic> json) {
    return HrmCommentMention(
      userId: json['userId']?.toString() ?? json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
    );
  }

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'name': name,
  };
}

class HrmMentionCandidate {
  final String userId;
  final String name;
  final String employeeCode;
  final String department;

  const HrmMentionCandidate({
    required this.userId,
    required this.name,
    this.employeeCode = '',
    this.department = '',
  });

  factory HrmMentionCandidate.fromJson(Map<String, dynamic> json) {
    return HrmMentionCandidate(
      userId: json['userId']?.toString() ?? json['user_id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      employeeCode: json['employeeCode']?.toString() ?? json['code']?.toString() ?? '',
      department: json['department']?.toString() ?? '',
    );
  }
}

class HrmRequestComment {
  final String id;
  final String requestKind;
  final String requestId;
  final String authorUserId;
  final String authorName;
  final String kind; // 'COMMENT' | 'DECISION'
  final String? decision;
  final String body;
  final List<HrmCommentMention> mentions;
  final DateTime createdAt;
  final DateTime? editedAt;
  final bool mine;

  const HrmRequestComment({
    required this.id,
    required this.requestKind,
    required this.requestId,
    required this.authorUserId,
    required this.authorName,
    required this.kind,
    this.decision,
    required this.body,
    this.mentions = const [],
    required this.createdAt,
    this.editedAt,
    this.mine = false,
  });

  factory HrmRequestComment.fromJson(Map<String, dynamic> json) {
    final mentionsRaw = json['mentions'];
    final List<HrmCommentMention> parsedMentions = [];
    if (mentionsRaw is List) {
      for (final m in mentionsRaw) {
        if (m is Map<String, dynamic>) {
          parsedMentions.add(HrmCommentMention.fromJson(m));
        }
      }
    }

    DateTime parseCreated(dynamic raw) {
      if (raw == null) return DateTime.now();
      final dt = DateTime.tryParse(raw.toString());
      if (dt == null) return DateTime.now();
      if (dt.isUtc || raw.toString().endsWith('Z')) {
        return dt.toLocal();
      }
      return dt;
    }

    final parsedCreated = parseCreated(json['createdAt'] ?? json['created_at']);

    return HrmRequestComment(
      id: json['id']?.toString() ?? '',
      requestKind: json['requestKind']?.toString() ?? json['kind']?.toString() ?? '',
      requestId: json['requestId']?.toString() ?? json['request_id']?.toString() ?? '',
      authorUserId: json['authorUserId']?.toString() ?? json['author_user_id']?.toString() ?? '',
      authorName: json['authorName']?.toString() ?? json['author_name']?.toString() ?? 'Người dùng',
      kind: (json['kind'] ?? json['commentKind'] ?? 'COMMENT').toString().toUpperCase(),
      decision: json['decision']?.toString(),
      body: json['body']?.toString() ?? '',
      mentions: parsedMentions,
      createdAt: parsedCreated,
      editedAt: json['editedAt'] == null ? null : DateTime.tryParse(json['editedAt'].toString())?.toLocal(),
      mine: json['mine'] == true,
    );
  }
}

class HrmRequestCommentsResult {
  final List<HrmRequestComment> comments;
  final bool closed;

  const HrmRequestCommentsResult({
    required this.comments,
    this.closed = false,
  });
}



