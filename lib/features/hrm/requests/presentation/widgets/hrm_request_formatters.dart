import 'package:intl/intl.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';

/// Mục 3.6: Định dạng số giờ OT (làm tròn 2 chữ số thập phân, bỏ số 0 thừa, dấu phẩy).
/// Ví dụ: 42.0 -> "42 giờ", 1.5 -> "1,5 giờ", 0.75 -> "0,75 giờ".
String formatViDecimal(double value) {
  final rounded = (value * 100).round() / 100.0;
  String text;
  if (rounded == rounded.truncateToDouble()) {
    text = rounded.toInt().toString();
  } else {
    text = rounded.toStringAsFixed(2);
    while (text.endsWith('0')) {
      text = text.substring(0, text.length - 1);
    }
    if (text.endsWith('.')) {
      text = text.substring(0, text.length - 1);
    }
  }
  return text.replaceAll('.', ',');
}

String formatOtHours(double hours) => '${formatViDecimal(hours)} giờ';

String formatOtMinutes(int minutes) => formatOtHours(minutes / 60.0);

/// Mục 3.6: Định dạng thời lượng nghỉ phép theo `leaveUnit` (`DAYS` | `HOURS`, mặc định `DAYS`).
String formatLeaveDuration(double duration, String? leaveUnit) {
  final isHours = (leaveUnit ?? 'DAYS').toUpperCase() == 'HOURS';
  return '${formatViDecimal(duration)} ${isHours ? 'giờ' : 'ngày'}';
}

/// Kiểm tra khoảng OT có qua đêm hay không (kết thúc từ 00:00 ngày kế tiếp trở đi, kể cả đúng 00:00).
bool isOvernightDateRange(DateTime? start, DateTime? end) {
  if (start == null || end == null) return false;
  final s = start.toLocal();
  final e = end.toLocal();
  final sDay = DateTime(s.year, s.month, s.day);
  final eDay = DateTime(e.year, e.month, e.day);
  return eDay.isAfter(sDay);
}

bool isOvernightIsoRange(String? fromAt, String? toAt) {
  if (fromAt == null || toAt == null || fromAt.isEmpty || toAt.isEmpty) return false;
  final s = DateTime.tryParse(fromAt);
  final e = DateTime.tryParse(toAt);
  return isOvernightDateRange(s, e);
}

/// Mục 3.6: Nhãn "Sáng hôm sau" (`nextDayRest`: `NONE` | `HALF` | `FULL`).
/// Chỉ có nghĩa với khoảng qua đêm; nếu không qua đêm trả về `null`.
String? formatNextDayRestLabel(String? nextDayRest, {required bool isOvernight}) {
  if (!isOvernight) return null;
  final val = (nextDayRest ?? '').trim().toUpperCase();
  if (val.isEmpty) return 'Chưa khai báo (mặc định: đi làm)';
  switch (val) {
    case 'NONE':
      return 'Đi làm';
    case 'HALF':
      return 'Nghỉ nửa ngày';
    case 'FULL':
      return 'Nghỉ cả ngày';
    default:
      return val;
  }
}

/// Định dạng 1 dòng gọn cho khoảng OT trong đơn nhiều khoảng:
/// Ngày (thứ + dd/MM), Từ giờ - Đến giờ (+ "(hôm sau)" khi qua đêm), Số giờ, Sáng hôm sau.
({String dayLabel, String timeLabel, String hoursLabel, String? nextDayRestLabel}) formatCompactOtRange(
  HrmLeaveGroupRange range, {
  String? fallbackNextDayRest,
}) {
  final s = range.fromAt != null ? DateTime.tryParse(range.fromAt!)?.toLocal() : DateTime.tryParse(range.fromDate);
  final e = range.toAt != null ? DateTime.tryParse(range.toAt!)?.toLocal() : DateTime.tryParse(range.toDate);
  final overnight = isOvernightDateRange(s, e);

  final dayLabel = s != null ? _shortVietnameseWeekdayAndDate(s) : AttendanceCorrection.formatDateStr(range.fromDate);
  final tFmt = DateFormat('HH:mm');
  final timeLabel = (s != null && e != null && range.fromAt != null && range.toAt != null)
      ? '${tFmt.format(s)} - ${tFmt.format(e)}${overnight ? ' (hôm sau)' : ''}'
      : range.displayPeriod;

  final hours = range.plannedMinutes != null ? range.plannedMinutes! / 60.0 : range.duration;
  final restLabel = formatNextDayRestLabel(range.nextDayRest ?? fallbackNextDayRest, isOvernight: overnight);

  return (
    dayLabel: dayLabel,
    timeLabel: timeLabel,
    hoursLabel: formatOtHours(hours),
    nextDayRestLabel: restLabel,
  );
}

String _shortVietnameseWeekdayAndDate(DateTime dt) {
  const weekdays = {
    1: 'T2',
    2: 'T3',
    3: 'T4',
    4: 'T5',
    5: 'T6',
    6: 'T7',
    7: 'CN',
  };
  final wd = weekdays[dt.weekday] ?? '';
  final dd = dt.day.toString().padLeft(2, '0');
  final mm = dt.month.toString().padLeft(2, '0');
  return '$wd $dd/$mm';
}
