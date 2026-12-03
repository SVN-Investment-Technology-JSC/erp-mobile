part of 'request_form_dialog.dart';

/// 4 loại đơn đồng bộ 1:1 với Web ESS Request Catalog & Tạo đơn nhanh
class RequestCategoryOption {
  final String key;
  final String label;
  final IconData icon;

  const RequestCategoryOption({
    required this.key,
    required this.label,
    required this.icon,
  });
}

const List<RequestCategoryOption> kRequestCategories = [
  RequestCategoryOption(
    key: 'leave',
    label: 'Đơn xin nghỉ',
    icon: Icons.event_note_outlined,
  ),
  RequestCategoryOption(
    key: 'ot',
    label: 'Đơn tăng ca',
    icon: Icons.access_time_filled_rounded,
  ),
  RequestCategoryOption(
    key: 'business_trip',
    label: 'Đơn công tác',
    icon: Icons.business_center_outlined,
  ),
  RequestCategoryOption(
    key: 'correction',
    label: 'Đơn giải trình chấm công',
    icon: Icons.edit_calendar_outlined,
  ),
];

/// Mục lý do nghỉ phép đồng bộ 1:1 với Web ESS (Badge Có lương / Không lương & Trừ quỹ phép năm)
class LeaveReasonItem {
  final String name;
  final bool isPaid;
  final bool isAnnualLeave;

  const LeaveReasonItem({
    required this.name,
    this.isPaid = true,
    this.isAnnualLeave = false,
  });
}

const List<LeaveReasonItem> kDefaultLeaveReasons = [
  LeaveReasonItem(
    name: 'Nghỉ bù do làm thêm / tăng ca',
    isPaid: true,
  ),
  LeaveReasonItem(
    name: 'Nghỉ không lương',
    isPaid: false,
  ),
  LeaveReasonItem(
    name: 'Nghỉ phép năm',
    isPaid: true,
    isAnnualLeave: true,
  ),
  LeaveReasonItem(
    name: 'Nghỉ ốm',
    isPaid: false,
  ),
];

/// Danh mục lý do mặc định cho Làm thêm giờ (Đồng bộ 1:1 với Web ESS & DEFAULT_REQUEST_REASONS)
const List<HrmRequestReason> kDefaultOtReasons = [
  HrmRequestReason(
    id: 'ot_work',
    kind: 'OVERTIME',
    code: 'OT_WORK',
    name: 'Theo yêu cầu công việc',
    description: 'Làm thêm để hoàn thành công việc được giao',
    paid: true,
    requiresDescription: false,
    sortOrder: 10,
  ),
  HrmRequestReason(
    id: 'ot_other',
    kind: 'OVERTIME',
    code: 'OT_OTHER',
    name: 'Khác',
    description: 'Lý do khác, cần mô tả cụ thể',
    paid: true,
    requiresDescription: true,
    sortOrder: 90,
  ),
];

/// Danh mục lý do mặc định cho Công tác (Đồng bộ 1:1 với Web ESS)
const List<HrmRequestReason> kDefaultTripReasons = [
  HrmRequestReason(
    id: 'trip_plan',
    kind: 'BUSINESS_TRIP',
    code: 'TRIP_PLAN',
    name: 'Công tác theo kế hoạch',
    description: 'Công tác theo kế hoạch đã được giao',
    paid: true,
    requiresDescription: false,
    sortOrder: 10,
  ),
  HrmRequestReason(
    id: 'trip_other',
    kind: 'BUSINESS_TRIP',
    code: 'TRIP_OTHER',
    name: 'Khác',
    description: 'Lý do khác, cần mô tả cụ thể',
    paid: true,
    requiresDescription: true,
    sortOrder: 90,
  ),
];

/// Danh mục lý do mặc định cho Giải trình công (Đồng bộ 1:1 với Web ESS)
const List<HrmRequestReason> kDefaultCorrectionReasons = [
  HrmRequestReason(
    id: 'cor_forgot',
    kind: 'ATTENDANCE_CORRECTION',
    code: 'COR_FORGOT',
    name: 'Quên chấm công',
    description: 'Quên chấm vào hoặc chấm ra',
    paid: true,
    requiresDescription: false,
    sortOrder: 10,
  ),
  HrmRequestReason(
    id: 'cor_device',
    kind: 'ATTENDANCE_CORRECTION',
    code: 'COR_DEVICE',
    name: 'Lỗi thiết bị hoặc mạng',
    description: 'Không chấm được do lỗi thiết bị hoặc mạng',
    paid: true,
    requiresDescription: false,
    sortOrder: 20,
  ),
  HrmRequestReason(
    id: 'cor_other',
    kind: 'ATTENDANCE_CORRECTION',
    code: 'COR_OTHER',
    name: 'Khác',
    description: 'Lý do khác, cần mô tả cụ thể',
    paid: true,
    requiresDescription: true,
    sortOrder: 90,
  ),
];

/// Khoảng thời gian nghỉ (hỗ trợ thêm nhiều khoảng nghỉ độc lập, chuẩn ca HC 1:1 Web ESS)
class TimeInterval {
  DateTime fromDate;
  DateTime toDate;
  TimeOfDay fromTime;
  TimeOfDay toTime;
  String kind; // 'leave', 'ot', 'business_trip'
  String nextDayRest; // 'NONE' (Làm việc bình thường), 'HALF' (Nghỉ nửa ngày), 'FULL' (Nghỉ cả ngày)

  TimeInterval({
    required this.fromDate,
    required this.toDate,
    this.fromTime = const TimeOfDay(hour: 7, minute: 30),
    this.toTime = const TimeOfDay(hour: 17, minute: 0),
    this.kind = 'leave',
    this.nextDayRest = 'NONE',
  });

  int get workingMinutes {
    final startMinutes = fromTime.hour * 60 + fromTime.minute;
    final endMinutes = toTime.hour * 60 + toTime.minute;
    final dayDiff = toDate.difference(fromDate).inDays;

    if (dayDiff < 0) return 0;
    if (dayDiff == 0) {
      if (endMinutes <= startMinutes) return 0;
      return calculateDayWorkingMinutes(startMinutes, endMinutes);
    } else {
      // Ngày đầu
      int total = calculateDayWorkingMinutes(startMinutes, 17 * 60);
      // Các ngày ở giữa (mỗi ngày trọn ca 480 phút)
      if (dayDiff > 1) {
        total += (dayDiff - 1) * 480;
      }
      // Ngày cuối
      total += calculateDayWorkingMinutes(7 * 60 + 30, endMinutes);
      return total;
    }
  }

  /// Đồng bộ ngày kết thúc cho đơn tăng ca qua đêm (1:1 với Web `overtime-time-range.tsx`):
  /// Giờ kết thúc < giờ bắt đầu (vd 17:30 -> 02:30) tự hiểu kết thúc vào sáng hôm sau.
  void syncOtOvernightDate() {
    if (kind != 'ot') return;
    final startMinutes = fromTime.hour * 60 + fromTime.minute;
    final endMinutes = toTime.hour * 60 + toTime.minute;
    final base = DateTime(fromDate.year, fromDate.month, fromDate.day);
    toDate = endMinutes < startMinutes ? base.add(const Duration(days: 1)) : base;
  }

  double get hours {
    final startMinutes = fromTime.hour * 60 + fromTime.minute;
    final endMinutes = toTime.hour * 60 + toTime.minute;
    final dFrom = DateTime(fromDate.year, fromDate.month, fromDate.day);
    final dTo = DateTime(toDate.year, toDate.month, toDate.day);
    final dayDiff = dTo.difference(dFrom).inDays;

    if (kind == 'ot') {
      if (dayDiff < 0) return 0.0;
      if (dayDiff == 0) {
        if (endMinutes == startMinutes) return 0.0;
        if (endMinutes < startMinutes) {
          return ((24 * 60 - startMinutes) + endMinutes) / 60.0;
        }
        return (endMinutes - startMinutes) / 60.0;
      } else {
        final d1 = (24 * 60 - startMinutes) / 60.0;
        final mid = (dayDiff - 1) * 24.0;
        final dN = endMinutes / 60.0;
        return d1 + (mid > 0 ? mid : 0) + dN;
      }
    }
    return workingMinutes / 60.0;
  }

  double get days {
    if (kind == 'ot') {
      return hours / 8.0;
    }

    final dFrom = DateTime(fromDate.year, fromDate.month, fromDate.day);
    final dTo = DateTime(toDate.year, toDate.month, toDate.day);
    final dayDiff = dTo.difference(dFrom).inDays;
    final startMinutes = fromTime.hour * 60 + fromTime.minute;
    final endMinutes = toTime.hour * 60 + toTime.minute;

    if (dayDiff < 0 || (dayDiff == 0 && endMinutes <= startMinutes)) return 0.0;

    if (dayDiff == 0) {
      final mins = calculateDayWorkingMinutes(startMinutes, endMinutes);
      if (mins >= 480 - 1) {
        return 1.0;
      } else if ((mins - 240).abs() <= 30) {
        return 0.5;
      } else {
        // Nghỉ/công tác thời gian lẻ quy về bước 0.5 gần nhất (khớp 1:1 với Web)
        return math.max(0.5, ((mins / 480.0) * 2).round() / 2.0);
      }
    } else {
      // Đơn nhiều ngày
      double d = 0.0;
      final d1Mins = calculateDayWorkingMinutes(startMinutes, 17 * 60);
      d += d1Mins >= 479 ? 1.0 : (d1Mins <= 0 ? 0.0 : math.min(1.0, math.max(0.5, ((d1Mins / 480.0) * 2).round() / 2.0)));
      if (dayDiff > 1) {
        d += (dayDiff - 1);
      }
      final dnMins = calculateDayWorkingMinutes(7 * 60 + 30, endMinutes);
      d += dnMins >= 479 ? 1.0 : (dnMins <= 0 ? 0.0 : math.min(1.0, math.max(0.5, ((dnMins / 480.0) * 2).round() / 2.0)));
      return d;
    }
  }

  String? get error {
    final dFrom = DateTime(fromDate.year, fromDate.month, fromDate.day);
    final dTo = DateTime(toDate.year, toDate.month, toDate.day);
    final dayDiff = dTo.difference(dFrom).inDays;
    final startMinutes = fromTime.hour * 60 + fromTime.minute;
    final endMinutes = toTime.hour * 60 + toTime.minute;

    if (kind == 'ot') {
      if (dayDiff == 0 && endMinutes == startMinutes) {
        return 'Giờ kết thúc phải khác giờ bắt đầu.';
      }
      if (dayDiff < 0) {
        return 'Thời điểm kết thúc phải sau thời điểm bắt đầu.';
      }
      return null;
    }

    if (dayDiff < 0 || (dayDiff == 0 && endMinutes <= startMinutes)) {
      return 'Thời điểm kết thúc phải sau thời điểm bắt đầu.';
    }

    if (kind == 'leave') {
      if (dayDiff == 0) {
        final mins = calculateDayWorkingMinutes(startMinutes, endMinutes);
        if (mins == 0) {
          return '${_isoDate(fromDate)}: khoảng đã chọn không nằm trong ca làm việc hoặc chỉ rơi vào giờ nghỉ giữa ca (11:30 - 13:00).';
        }
      }
    } else if (kind == 'business_trip') {
      if (dayDiff == 0) {
        final mins = calculateDayWorkingMinutes(startMinutes, endMinutes);
        // Nếu chọn trong khoảng giờ hành chính nhưng chỉ rơi vào giờ nghỉ trưa giữa ca
        if (mins == 0 && startMinutes >= 7 * 60 + 30 && endMinutes <= 17 * 60) {
          return '${_isoDate(fromDate)}: khoảng đã chọn chỉ rơi vào giờ nghỉ trưa giữa ca (11:30 - 13:00).';
        }
      }
    }
    return null;
  }
}

/// Tính số phút làm việc thực tế trong ngày theo ca Hành chính (HC) chuẩn 1:1 với Web ESS
int calculateDayWorkingMinutes(int startMinutes, int endMinutes) {
  const shiftStart = 7 * 60 + 30; // 450 (07:30)
  const breakStart = 11 * 60 + 30; // 690 (11:30)
  const breakEnd = 13 * 60; // 780 (13:00)
  const shiftEnd = 17 * 60; // 1020 (17:00)

  final effStart = math.max<int>(startMinutes, shiftStart);
  final effEnd = math.min<int>(endMinutes, shiftEnd);
  if (effEnd <= effStart) return 0;

  // Ca sáng: 07:30 - 11:30 (240 phút)
  final morning = math.max<int>(0, math.min<int>(effEnd, breakStart) - math.max<int>(effStart, shiftStart));
  // Ca chiều: 13:00 - 17:00 (240 phút)
  final afternoon = math.max<int>(0, math.min<int>(effEnd, shiftEnd) - math.max<int>(effStart, breakEnd));
  return morning + afternoon;
}

String _isoDate(DateTime d) {
  final y = d.year.toString().padLeft(4, '0');
  final m = d.month.toString().padLeft(2, '0');
  final day = d.day.toString().padLeft(2, '0');
  return '$y-$m-$day';
}

/// Chuyển mốc ngày & giờ Việt Nam (UTC+7) sang chuỗi chuẩn ISO 8601 UTC (.000Z) cho Backend ERP
String _toUtcIso(DateTime date, TimeOfDay time) {
  final vnLocal = DateTime(date.year, date.month, date.day, time.hour, time.minute);
  final utc = vnLocal.subtract(const Duration(hours: 7));
  final y = utc.year.toString().padLeft(4, '0');
  final m = utc.month.toString().padLeft(2, '0');
  final d = utc.day.toString().padLeft(2, '0');
  final h = utc.hour.toString().padLeft(2, '0');
  final min = utc.minute.toString().padLeft(2, '0');
  final s = utc.second.toString().padLeft(2, '0');
  return '$y-$m-${d}T$h:$min:$s.000Z';
}

double calculateWorkingHours(DateTime fromDate, TimeOfDay fromTime, DateTime toDate, TimeOfDay toTime) {
  return TimeInterval(fromDate: fromDate, toDate: toDate, fromTime: fromTime, toTime: toTime).hours;
}

double calculateWorkingDays(double hours) {
  return hours / 8.0;
}

String _normalizeRequestKey(String? raw) {
  if (raw == null || raw.isEmpty) return 'leave';
  final l = raw.toLowerCase();
  if (l.contains('tăng ca') || l.contains('làm thêm') || l.contains('overtime') || l == 'ot') {
    return 'ot';
  }
  if (l.contains('công tác') || l.contains('business_trip') || l.contains('trip')) {
    return 'business_trip';
  }
  if (l.contains('giải trình') || l.contains('bổ sung công') || l.contains('correction')) {
    return 'correction';
  }
  return 'leave';
}

/// Giá trị điền sẵn lúc mở form (bản nháp của Trợ lý Savina, web `RequestFormInitial`); ô null giữ mặc định của form.
/// Ngày giờ áp vào khoảng thời gian đầu của loại đơn đang mở; lý do, dự án chỉ chọn khi có trong danh mục tải về.
class RequestFormPrefill {
  final DateTime? fromDate;
  final DateTime? toDate;
  final TimeOfDay? fromTime;
  final TimeOfDay? toTime;
  final String? leaveTypeId;
  final String? reasonId;
  final String? description;
  final String? destination;

  /// DOMESTIC | OVERSEAS | INTERSITE.
  final String? businessTripType;
  final String? projectId;

  const RequestFormPrefill({
    this.fromDate,
    this.toDate,
    this.fromTime,
    this.toTime,
    this.leaveTypeId,
    this.reasonId,
    this.description,
    this.destination,
    this.businessTripType,
    this.projectId,
  });
}

