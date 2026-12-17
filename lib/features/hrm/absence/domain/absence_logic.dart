import '../../../../core/i18n/app_i18n.dart';
import 'absence_models.dart';

/// Hàm thuần của đơn vắng mặt, cùng quy tắc với web (`absence-model.ts`). Máy chủ kiểm tra lại mọi quy tắc;
/// ở đây chỉ báo sớm để người dùng sửa ngay.

final RegExp _timePattern = RegExp(r'^([01]\d|2[0-3]):([0-5]\d)$');
final RegExp _datePattern = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// "HH:mm" thành số phút từ 00:00; null nếu không hợp lệ.
int? absenceTimeToMinutes(String? time) {
  final m = _timePattern.firstMatch((time ?? '').trim());
  return m == null
      ? null
      : int.parse(m.group(1)!) * 60 + int.parse(m.group(2)!);
}

String absenceMinutesToTime(int minutes) {
  final m = ((minutes % 1440) + 1440) % 1440;
  return '${(m ~/ 60).toString().padLeft(2, '0')}:${(m % 60).toString().padLeft(2, '0')}';
}

/// Ca của ngày được chọn (HH:mm); thiếu `start` hoặc `end` là chưa biết ca.
class AbsenceShift {
  final String? start;
  final String? end;
  final String? breakStart;
  final String? breakEnd;

  const AbsenceShift({this.start, this.end, this.breakStart, this.breakEnd});

  bool get known =>
      absenceTimeToMinutes(start) != null && absenceTimeToMinutes(end) != null;
}

/// Phút làm việc của khoảng [from, to) nằm trong ca, đã trừ giờ nghỉ giữa ca. 0 khi khoảng ngoài ca.
int absenceShiftMinutes(String from, String to, AbsenceShift? shift) {
  final a = absenceTimeToMinutes(from);
  final b = absenceTimeToMinutes(to);
  final s = absenceTimeToMinutes(shift?.start);
  final e = absenceTimeToMinutes(shift?.end);
  if (a == null || b == null || b <= a) return 0;
  if (s == null || e == null || e <= s) return b - a;
  final start = a > s ? a : s;
  final end = b < e ? b : e;
  if (end <= start) return 0;
  final bs = absenceTimeToMinutes(shift?.breakStart);
  final be = absenceTimeToMinutes(shift?.breakEnd);
  var breakMinutes = 0;
  if (bs != null && be != null && be > bs) {
    final overlap = (end < be ? end : be) - (start > bs ? start : bs);
    breakMinutes = overlap > 0 ? overlap : 0;
  }
  final result = end - start - breakMinutes;
  return result > 0 ? result : 0;
}

/// Lỗi nhập khoảng vắng (tiếng Việt) hoặc null nếu hợp lệ. Ca chưa biết thì chỉ kiểm tra thứ tự giờ.
String? absenceWindowProblem(
  String date,
  String from,
  String to,
  AbsenceShift? shift,
) {
  if (!_datePattern.hasMatch(date)) return 'hrm_absence.err.pick_date'.tr();
  final a = absenceTimeToMinutes(from);
  final b = absenceTimeToMinutes(to);
  if (a == null) return 'hrm_absence.err.from_invalid'.tr();
  if (b == null) return 'hrm_absence.err.to_invalid'.tr();
  final s = absenceTimeToMinutes(shift?.start);
  final e = absenceTimeToMinutes(shift?.end);
  // Ca qua đêm (giờ kết thúc ca không sau giờ bắt đầu): giờ trước giờ bắt đầu ca là của sáng hôm sau; máy chủ kiểm đủ.
  if (s != null && e != null && e <= s) {
    return b == a ? 'hrm_absence.err.end_differs'.tr() : null;
  }
  if (b <= a) return 'hrm_absence.err.end_after_start'.tr();
  if (s != null && e != null && e > s) {
    if (a < s || b > e) {
      return 'hrm_absence.err.outside_shift'.tr(
        args: {'start': shift?.start, 'end': shift?.end},
      );
    }
    if (absenceShiftMinutes(from, to, shift) <= 0) {
      return 'hrm_absence.err.in_break'.tr();
    }
  }
  return null;
}

/// Lỗi cả biểu mẫu (thời gian, lý do, mô tả, lý do tạo hộ) hoặc null nếu hợp lệ.
String? absenceFormProblem({
  required String date,
  required String from,
  required String to,
  required AbsenceShift? shift,
  required AbsenceReason? reason,
  required String description,
  bool onBehalf = false,
  String onBehalfReason = '',
}) {
  final window = absenceWindowProblem(date, from, to, shift);
  if (window != null) return window;
  if (reason == null) return 'hrm_absence.err.pick_reason'.tr();
  if (reason.requiresDescription && description.trim().isEmpty) {
    return 'hrm_absence.err.desc_required'.tr();
  }
  if (onBehalf && onBehalfReason.trim().isEmpty) {
    return 'hrm_absence.err.on_behalf_required'.tr();
  }
  return null;
}

/// 60 thành "1 giờ", 90 thành "1 giờ 30 phút", 20 thành "20 phút".
String absenceRangeLength(int minutes) {
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  final parts = <String>[
    if (hours > 0) 'hrm_absence.len.hours'.tr(args: {'n': hours}),
    if (rest > 0) 'hrm_absence.len.minutes'.tr(args: {'n': rest}),
  ];
  return parts.isEmpty
      ? 'hrm_absence.len.minutes'.tr(args: {'n': 0})
      : parts.join(' ');
}

/// "07:30 – 08:30 (1 giờ)"; giờ sai thì chỉ ghép hai mốc. Khoảng qua nửa đêm tính tới 24:00 rồi cộng phần sang hôm sau.
String absenceRangeText(String from, String to) {
  final a = absenceTimeToMinutes(from);
  final b = absenceTimeToMinutes(to);
  if (a == null || b == null) return '$from – $to';
  final length = b > a ? b - a : b + 1440 - a;
  return '$from – $to (${absenceRangeLength(length)})';
}

/// Ngày của giờ kết thúc: cùng ngày công, hoặc ngày kế tiếp khi giờ kết thúc không sau giờ bắt đầu (ca qua đêm).
String absenceEndDate(String date, String from, String to) {
  final a = absenceTimeToMinutes(from);
  final b = absenceTimeToMinutes(to);
  if (a == null || b == null || b > a) return date;
  final parsed = DateTime.tryParse('${date}T00:00:00Z');
  if (parsed == null) return date;
  return _dateOf(parsed.add(const Duration(days: 1)));
}

String _dateOf(DateTime utc) =>
    '${utc.year.toString().padLeft(4, '0')}-${utc.month.toString().padLeft(2, '0')}-${utc.day.toString().padLeft(2, '0')}';

/// Thân gửi `POST /hrm/v1/absence-requests`: giờ địa phương theo múi giờ của tenant (máy chủ hiểu như vậy khi không có
/// múi giờ). `employeeId` bỏ trống là chính mình; tạo hộ thì truyền thêm `onBehalfReason`.
Map<String, dynamic> absencePayload({
  String? employeeId,
  required String date,
  required String from,
  required String to,
  required String reasonId,
  String description = '',
  String? onBehalfReason,
  String? draftId,
}) {
  final desc = description.trim();
  final behalf = onBehalfReason?.trim() ?? '';
  return {
    if (employeeId != null && employeeId.isNotEmpty) 'employeeId': employeeId,
    'fromAt': '${date}T$from',
    'toAt': '${absenceEndDate(date, from, to)}T$to',
    'reasonId': reasonId,
    if (desc.isNotEmpty) 'description': desc,
    if (behalf.isNotEmpty) 'onBehalfReason': behalf,
    if (draftId != null && draftId.isNotEmpty) 'draftId': draftId,
  };
}

/// Giờ Việt Nam (UTC+7, không đổi giờ) của một mốc ISO của máy chủ; null nếu không đọc được.
DateTime? absenceVietnamTime(String? iso) {
  if (iso == null || iso.trim().isEmpty) return null;
  final parsed = DateTime.tryParse(iso.trim());
  if (parsed == null) return null;
  final hasZone = RegExp(r'(Z|[+-]\d{2}:?\d{2})$').hasMatch(iso.trim());
  // Chuỗi không có múi giờ là giờ địa phương của tenant: đã là giờ Việt Nam.
  return hasZone ? parsed.toUtc().add(const Duration(hours: 7)) : parsed;
}

/// "HH:mm" theo giờ Việt Nam của mốc ISO; rỗng khi không đọc được.
String absenceTimeOf(String? iso) {
  final t = absenceVietnamTime(iso);
  if (t == null) return '';
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

/// "dd/MM/yyyy" theo giờ Việt Nam của mốc ISO; rỗng khi không đọc được.
String absenceDateTextOf(String? iso) {
  final t = absenceVietnamTime(iso);
  if (t == null) return '';
  return '${t.day.toString().padLeft(2, '0')}/${t.month.toString().padLeft(2, '0')}/${t.year}';
}

/// Nhãn ngắn trên thẻ lý do và trong danh sách: "Có lương" / "Không lương".
String absenceTreatmentBadge(AbsenceTreatment t) =>
    'hrm_absence.badge.${t.name}'.tr();

/// Nhãn ngắn của đơn vắng mặt ở ngày công: "Vắng 07:30–08:30 · Khám bệnh · có lương".
String absenceDayLabel({
  String? fromAt,
  String? toAt,
  String? reasonName,
  String? label,
  AbsenceTreatment? treatment,
}) {
  final from = absenceTimeOf(fromAt);
  final to = absenceTimeOf(toAt);
  final head =
      'hrm_absence.day.prefix'.tr() +
      (from.isNotEmpty && to.isNotEmpty ? ' $from–$to' : '');
  final suffix = treatment == null
      ? ''
      : 'hrm_absence.day.treat_${treatment.name}'.tr();
  final reason = (reasonName?.trim().isNotEmpty ?? false)
      ? reasonName!.trim()
      : (label?.trim() ?? '');
  return [head, reason, suffix].where((s) => s.isNotEmpty).join(' · ');
}

/// "đi trễ 07:30 – 08:30".
String absenceSuggestionLabel(AbsenceSuggestion s) =>
    '${'hrm_absence.suggestion.${s.kind.name}'.tr()} ${s.from} – ${s.to}';

/// Khoảng giờ điền sẵn vào biểu mẫu từ một gợi ý của ngày công.
class AbsencePreset {
  /// Ngày công `YYYY-MM-DD` (ngày bắt đầu ca).
  final String date;
  final String from;
  final String to;

  const AbsencePreset({
    required this.date,
    required this.from,
    required this.to,
  });

  factory AbsencePreset.fromSuggestion(String date, AbsenceSuggestion s) =>
      AbsencePreset(date: date, from: s.from, to: s.to);

  /// `fromAt` / `toAt` như gửi lên máy chủ; `to <= from` thì `toAt` sang ngày hôm sau.
  ({String fromAt, String toAt}) get window =>
      (fromAt: '${date}T$from', toAt: '${absenceEndDate(date, from, to)}T$to');

  @override
  bool operator ==(Object other) =>
      other is AbsencePreset &&
      other.date == date &&
      other.from == from &&
      other.to == to;

  @override
  int get hashCode => Object.hash(date, from, to);
}

/// Phút vắng không phép của ngày: trễ + sớm + khoảng trống giữa ca + ca vắng không chấm công.
int absenceUnauthorizedMinutes({
  int late = 0,
  int early = 0,
  int gap = 0,
  int absent = 0,
}) => late + early + gap + absent;

/// Thời gian của đơn: "03/11/2026 07:30 – 08:30"; qua nửa đêm thì ghi cả ngày kết thúc.
String absenceEffectiveText(String? fromAt, String? toAt) {
  final fromDate = absenceDateTextOf(fromAt);
  final from = absenceTimeOf(fromAt);
  final to = absenceTimeOf(toAt);
  if (fromDate.isEmpty || from.isEmpty) return '';
  final toDate = absenceDateTextOf(toAt);
  if (to.isEmpty) return '$fromDate $from';
  return toDate == fromDate
      ? '$fromDate $from – $to'
      : '$fromDate $from – $toDate $to';
}

/// Ngưỡng "trễ / sớm quá N phút tính vắng nửa ca" của công ty (`time-settings.lateEarly`); null là tắt hoặc chưa biết.
class AbsenceHalfDayThresholds {
  final int? lateAfter;
  final int? earlyAfter;

  const AbsenceHalfDayThresholds({this.lateAfter, this.earlyAfter});

  /// Đọc từ phản hồi `GET /time-settings` (có thể bọc trong `data`); thiếu thì null.
  static AbsenceHalfDayThresholds? fromTimeSettings(Object? raw) {
    var node = raw;
    if (node is Map && node['lateEarly'] == null && node['data'] is Map) node = node['data'];
    final lateEarly = node is Map ? node['lateEarly'] : null;
    if (lateEarly is! Map) return null;
    int? n(Object? v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');
    return AbsenceHalfDayThresholds(
      lateAfter: n(lateEarly['lateAsHalfDayAfterMinutes']),
      earlyAfter: n(lateEarly['earlyAsHalfDayAfterMinutes']),
    );
  }
}

/// "Trễ quá 30 phút: tính vắng nửa ca" / "Về sớm quá 30 phút: tính vắng nửa ca"; chưa biết ngưỡng thì ghi "quá ngưỡng".
List<String> absenceHalfDayNotes(AbsenceHalfDay? half, [AbsenceHalfDayThresholds? thresholds]) {
  if (half == null) return const [];
  String note(String key, int? n) =>
      n == null ? 'hrm_absence.half.$key.any'.tr() : 'hrm_absence.half.$key.n'.tr(args: {'n': n});
  return [
    if (half.late) note('late', thresholds?.lateAfter),
    if (half.early) note('early', thresholds?.earlyAfter),
  ];
}

/// Nhãn ngày vắng cả ca không có đơn.
String absenceFullDayLabel() => 'hrm_absence.day.full'.tr();
