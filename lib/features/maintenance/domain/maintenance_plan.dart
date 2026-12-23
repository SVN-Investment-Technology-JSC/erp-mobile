/// Lịch bảo trì, ma trận, lịch sử phân trang và tiến độ quy trình của phiếu, theo web `contracts-maintenance`,
/// `schedule-rules.ts`, `matrix-draft.ts`, `occurrence-rules.ts`. Thuần Dart để kiểm thử: chữ hiển thị trả dạng khoá
/// dịch kèm tham số ([MaintText]), màn hình tự dịch.
library;

import 'maintenance_occurrence.dart' show MaintText, MaintProcedureSummary;

MaintText _t(String key, [Map<String, Object?> args = const {}]) => (key: key, args: args);

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty ? null : s;
}

int? _int(dynamic v) => v is num ? v.toInt() : int.tryParse(v?.toString() ?? '');

bool? _bool(dynamic v) => v is bool ? v : null;

Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(dynamic v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

// ---------------------------------------------------------------- Tần suất

/// Một tần suất của danh mục `catalog.frequency` (web `MaintenanceFrequencyOption`).
class MaintFrequency {
  final String code;
  final String label;

  /// `day` | `week` | `month` | `year`.
  final String intervalUnit;
  final int intervalCount;
  final int sortOrder;
  final bool isActive;

  const MaintFrequency({
    required this.code,
    required this.label,
    required this.intervalUnit,
    required this.intervalCount,
    required this.sortOrder,
    this.isActive = true,
  });

  factory MaintFrequency.fromJson(Map<String, dynamic> j) => MaintFrequency(
        code: _str(j['code']) ?? '',
        label: _str(j['label']) ?? _str(j['code']) ?? '',
        intervalUnit: _str(j['intervalUnit']) ?? 'month',
        intervalCount: _int(j['intervalCount']) ?? 1,
        sortOrder: _int(j['sortOrder']) ?? 0,
        isActive: _bool(j['isActive']) ?? true,
      );
}

/// Năm tần suất dựng sẵn của máy chủ; dùng khi chưa đọc được danh mục trong Cài đặt.
const List<MaintFrequency> defaultMaintFrequencies = [
  MaintFrequency(code: 'day', label: 'Ngày', intervalUnit: 'day', intervalCount: 1, sortOrder: 1),
  MaintFrequency(code: 'week', label: 'Tuần', intervalUnit: 'week', intervalCount: 1, sortOrder: 2),
  MaintFrequency(code: 'month', label: 'Tháng', intervalUnit: 'month', intervalCount: 1, sortOrder: 3),
  MaintFrequency(code: 'quarter', label: 'Quý', intervalUnit: 'month', intervalCount: 3, sortOrder: 4),
  MaintFrequency(code: 'year', label: 'Năm', intervalUnit: 'year', intervalCount: 1, sortOrder: 5),
];

/// Danh mục tần suất từ thân `GET /settings` (khoá `catalog.frequency`); thiếu thì rỗng.
List<MaintFrequency> parseFrequencyCatalog(Map<String, dynamic>? settings) {
  final entry = _map(settings?['catalog.frequency']);
  final value = _map(entry['value']);
  return _maps(value['options']).map(MaintFrequency.fromJson).where((f) => f.code.isNotEmpty).toList();
}

/// Tần suất chọn được cho lịch mới: đang bật, theo thứ tự trong Cài đặt; chưa đọc được danh mục thì dùng 5 mặc định.
List<MaintFrequency> selectableFrequencies(List<MaintFrequency> catalog) {
  final active = catalog.where((o) => o.isActive).toList();
  final list = active.isNotEmpty ? active : List<MaintFrequency>.of(defaultMaintFrequencies);
  list.sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  return list;
}

/// "Mỗi tuần", "Mỗi 3 tháng" (web `describeCycle`).
MaintText describeCycle(String unit, int count) {
  final u = const {'day', 'week', 'month', 'year'}.contains(unit) ? unit : 'month';
  return count == 1 ? _t('maintenance.plan.cycle_one_$u') : _t('maintenance.plan.cycle_many_$u', {'n': count});
}

const _daysPerUnit = {'day': 1, 'week': 7, 'month': 30, 'year': 365};

/// Độ dài chu kỳ xấp xỉ theo ngày, chỉ để sắp xếp "ngắn đến dài".
int cycleDays(String unit, int count) => (_daysPerUnit[unit] ?? 30) * count;

/// Thông tin một tần suất để hiển thị (web `FrequencyInfo`).
class MaintFrequencyInfo {
  final String code;
  final String label;
  final MaintText? cycle;
  final bool active;
  final bool known;
  final String? unit;
  final int? count;

  const MaintFrequencyInfo({
    required this.code,
    required this.label,
    required this.cycle,
    required this.active,
    required this.known,
    this.unit,
    this.count,
  });
}

/// Tra tần suất theo mã, kể cả tần suất đã tắt (lịch cũ vẫn dùng) và mã không còn trong danh mục (hiện nguyên mã).
MaintFrequencyInfo Function(String code) makeFrequencyLookup(List<MaintFrequency> options) {
  final byCode = <String, MaintFrequency>{
    for (final o in defaultMaintFrequencies) o.code: o,
    for (final o in options) o.code: o,
  };
  return (code) {
    final o = byCode[code];
    if (o == null) return MaintFrequencyInfo(code: code, label: code, cycle: null, active: false, known: false);
    return MaintFrequencyInfo(
      code: code,
      label: o.label,
      cycle: describeCycle(o.intervalUnit, o.intervalCount),
      active: o.isActive,
      known: true,
      unit: o.intervalUnit,
      count: o.intervalCount,
    );
  };
}

// ---------------------------------------------------------------- Ngày (giờ Việt Nam, UTC+7)

const _vnOffset = Duration(hours: 7);

String _two(int n) => n.toString().padLeft(2, '0');

/// Hôm nay theo giờ máy, `YYYY-MM-DD`.
String todayLocalISO([DateTime? now]) {
  final d = now ?? DateTime.now();
  return '${d.year.toString().padLeft(4, '0')}-${_two(d.month)}-${_two(d.day)}';
}

final _dayOnly = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Ngày `YYYY-MM-DD` hợp lệ (đúng lịch, không phải 31/02).
bool isValidDayISO(String? value) {
  if (value == null || !_dayOnly.hasMatch(value)) return false;
  final y = int.parse(value.substring(0, 4));
  final m = int.parse(value.substring(5, 7));
  final d = int.parse(value.substring(8, 10));
  final parsed = DateTime.utc(y, m, d);
  return parsed.year == y && parsed.month == m && parsed.day == d;
}

/// 00:00 giờ Việt Nam của ngày `YYYY-MM-DD` (hạn chuẩn máy chủ lưu), tính theo UTC.
DateTime _vnMidnight(String iso) => DateTime.parse('${iso}T00:00:00.000Z').subtract(_vnOffset);

String _vnDay(DateTime d) {
  final l = d.toUtc().add(_vnOffset);
  return '${l.year.toString().padLeft(4, '0')}-${_two(l.month)}-${_two(l.day)}';
}

/// Ngày neo của chu kỳ tháng/quý/năm: ngày trong tháng của ngày bắt đầu.
int? anchorDayOf(String? startIso) {
  final m = startIso == null ? null : RegExp(r'^\d{4}-\d{2}-(\d{2})').firstMatch(startIso);
  return m == null ? null : int.parse(m.group(1)!);
}

/// Cộng một chu kỳ vào ngày, sao y `addCycle` của máy chủ (`domain/next-due.ts`): tính theo lịch giờ Việt Nam, tháng
/// ngắn lấy ngày cuối tháng, tháng sau trở lại ngày neo.
DateTime addCycle(DateTime date, String unit, int count, [int? anchorDay]) {
  final step = count > 0 ? count : 1;
  final local = date.toUtc().add(_vnOffset);
  DateTime result;
  if (unit == 'day') {
    result = DateTime.utc(local.year, local.month, local.day + step, local.hour, local.minute, local.second);
  } else if (unit == 'week') {
    result = DateTime.utc(local.year, local.month, local.day + step * 7, local.hour, local.minute, local.second);
  } else {
    final months = unit == 'year' ? 12 * step : step;
    final anchor = (anchorDay != null && anchorDay >= 1 && anchorDay <= 31) ? anchorDay : local.day;
    final total = local.year * 12 + (local.month - 1) + months;
    final year = total ~/ 12;
    final month = total - year * 12;
    final lastDay = DateTime.utc(year, month + 2, 0).day;
    result = DateTime.utc(year, month + 1, anchor < lastDay ? anchor : lastDay, local.hour, local.minute, local.second);
  }
  return result.subtract(_vnOffset);
}

/// Vài ngày đến hạn đầu tiên kể từ ngày bắt đầu (kể cả chính ngày đó), `YYYY-MM-DD`.
List<String> upcomingDueDates(String startIso, String unit, int count, {int take = 3, int? anchorDay}) {
  if (!isValidDayISO(startIso)) return const [];
  final anchor = anchorDay ?? anchorDayOf(startIso);
  var cursor = _vnMidnight(startIso);
  final out = <String>[];
  for (var i = 0; i < take; i++) {
    out.add(_vnDay(cursor));
    cursor = addCycle(cursor, unit, count, anchor);
  }
  return out;
}

/// Mốc chu kỳ đầu tiên không sớm hơn [todayIso], tính từ ngày bắt đầu: máy chủ dời lịch có ngày bắt đầu đã qua tới mốc
/// này và bỏ qua các kỳ đã qua (không sinh phiếu bù).
String? firstDueOnOrAfter(String startIso, String unit, int count, String todayIso, {int? anchorDay}) {
  if (!isValidDayISO(startIso)) return null;
  final anchor = anchorDay ?? anchorDayOf(startIso);
  var cursor = _vnMidnight(startIso);
  for (var guard = 0; guard < 20000; guard++) {
    final iso = _vnDay(cursor);
    if (iso.compareTo(todayIso) >= 0) return iso;
    cursor = addCycle(cursor, unit, count, anchor);
  }
  return null;
}

// ---------------------------------------------------------------- Quy trình trong danh mục

/// Một quy trình trong danh mục của Bảo trì (web `MaintenanceProcedureCatalogEntry`).
class MaintProcedureEntry {
  final String definitionId;
  final String code;
  final String name;

  /// `published` | `archived`.
  final String status;

  const MaintProcedureEntry({required this.definitionId, required this.code, required this.name, required this.status});

  factory MaintProcedureEntry.fromJson(Map<String, dynamic> j) => MaintProcedureEntry(
        definitionId: _str(j['definitionId']) ?? '',
        code: _str(j['code']) ?? '',
        name: _str(j['name']) ?? '',
        status: _str(j['status']) ?? 'published',
      );

  bool get isPublished => status == 'published';

  String get label => name.isEmpty ? code : '$code — $name';
}

/// Quy trình đang công bố, chọn được cho lịch mới.
List<MaintProcedureEntry> publishedProcedures(List<MaintProcedureEntry> catalog) =>
    catalog.where((e) => e.isPublished).toList();

// ---------------------------------------------------------------- Lịch bảo trì

/// Lịch bảo trì định kỳ (web `MaintenanceSchedule`).
class MaintSchedule {
  final String id;
  final String code;
  final String title;
  final String assetCode;
  final String? procedureDefinitionId;
  final String? procedureDefinitionCode;
  final String? procedureDefinitionName;
  final String frequency;

  /// `High` | `Normal` | `Low`.
  final String priority;

  /// `draft` | `active` | `paused`.
  final String status;

  /// `MANUAL` | `PROCEDURE_ENTITLEMENT_DISABLED` | `PROCEDURE_DEFINITION_UNAVAILABLE` | `ASSET_DISPOSED` | `ASSET_RESTORED`.
  final String? pausedReason;
  final String startDate;
  final String? nextDueAt;
  final String? assigneeId;
  final String? assigneeName;

  const MaintSchedule({
    required this.id,
    required this.code,
    required this.title,
    required this.assetCode,
    required this.frequency,
    required this.priority,
    required this.status,
    required this.startDate,
    this.procedureDefinitionId,
    this.procedureDefinitionCode,
    this.procedureDefinitionName,
    this.pausedReason,
    this.nextDueAt,
    this.assigneeId,
    this.assigneeName,
  });

  factory MaintSchedule.fromJson(Map<String, dynamic> j) => MaintSchedule(
        id: _str(j['id']) ?? '',
        code: _str(j['code']) ?? '',
        title: _str(j['title']) ?? '',
        assetCode: _str(j['assetCode']) ?? '',
        procedureDefinitionId: _str(j['procedureDefinitionId']),
        procedureDefinitionCode: _str(j['procedureDefinitionCode']),
        procedureDefinitionName: _str(j['procedureDefinitionName']),
        frequency: _str(j['frequency']) ?? 'month',
        priority: _str(j['priority']) ?? 'Normal',
        status: _str(j['status']) ?? 'draft',
        pausedReason: _str(j['pausedReason']),
        startDate: _str(j['startDate']) ?? '',
        nextDueAt: _str(j['nextDueAt']),
        assigneeId: _str(j['assigneeId']),
        assigneeName: _str(j['assigneeName']),
      );

  bool get isActive => status == 'active';
}

/// Quyền, danh sách lịch, phiếu và danh mục quy trình từ `GET /workspace`.
class MaintWorkspace {
  final List<MaintSchedule> schedules;
  final List<MaintProcedureEntry> procedureCatalog;
  final bool canManageSchedules;
  final bool canDeleteSchedules;

  const MaintWorkspace({
    this.schedules = const [],
    this.procedureCatalog = const [],
    this.canManageSchedules = false,
    this.canDeleteSchedules = false,
  });

  factory MaintWorkspace.fromJson(Map<String, dynamic> j) {
    final p = _map(j['permissions']);
    return MaintWorkspace(
      schedules: _maps(j['schedules']).map(MaintSchedule.fromJson).toList(),
      procedureCatalog: _maps(j['procedureCatalog']).map(MaintProcedureEntry.fromJson).toList(),
      canManageSchedules: p['canManageSchedules'] == true,
      canDeleteSchedules: p['canDeleteSchedules'] == true,
    );
  }
}

/// Tình trạng quy trình gắn với lịch (web `ProcedureHealth`): `none`, `ok`, `archived`, `missing`, `module_off`.
String procedureHealth(MaintSchedule s, List<MaintProcedureEntry> catalog) {
  final id = s.procedureDefinitionId;
  if (id == null) return 'none';
  final entry = catalog.where((e) => e.definitionId == id).firstOrNull;
  if (entry == null) return 'missing';
  if (!entry.isPublished) return 'archived';
  if (s.status == 'paused' && s.pausedReason == 'PROCEDURE_ENTITLEMENT_DISABLED') return 'module_off';
  return 'ok';
}

/// Quy trình hỏng mà người dùng sửa được bằng cách chọn lại quy trình.
bool needsProcedureRepick(String health) => health == 'archived' || health == 'missing';

/// Lịch này có việc cần người dùng chú ý ở phần quy trình.
bool hasProcedureProblem(String health) => health != 'none' && health != 'ok';

MaintText? describeProcedureProblem(String health) => switch (health) {
      'archived' => _t('maintenance.plan.problem_archived'),
      'missing' => _t('maintenance.plan.problem_missing'),
      'module_off' => _t('maintenance.plan.problem_module_off'),
      _ => null,
    };

/// Quy trình được chọn mới: chỉ bản đang công bố; trả lời nói vì sao không dùng được, `null` khi dùng được.
MaintText? describeProcedureChoice(String? definitionId, List<MaintProcedureEntry> catalog) {
  if (definitionId == null || definitionId.isEmpty) return null;
  final entry = catalog.where((e) => e.definitionId == definitionId).firstOrNull;
  if (entry == null) return _t('maintenance.plan.choice_missing');
  if (!entry.isPublished) return _t('maintenance.plan.choice_archived', {'code': entry.code});
  return null;
}

/// Quy trình đang dùng được (có trong danh mục và đang công bố).
bool isProcedureUsable(String? definitionId, List<MaintProcedureEntry> catalog) =>
    definitionId != null && definitionId.isNotEmpty && describeProcedureChoice(definitionId, catalog) == null;

/// Trạng thái hiển thị của lịch: `running` | `paused` | `draft` kèm lời giải thích.
typedef MaintScheduleStatusInfo = ({String tone, MaintText label, MaintText? note});

MaintScheduleStatusInfo describeScheduleStatus(MaintSchedule s, String health) {
  if (s.status == 'active') return (tone: 'running', label: _t('maintenance.plan.status_running'), note: null);
  if (s.status == 'draft') {
    return (tone: 'draft', label: _t('maintenance.plan.status_draft'), note: _t('maintenance.plan.note_draft'));
  }
  final label = _t('maintenance.plan.status_paused');
  switch (s.pausedReason) {
    case 'PROCEDURE_DEFINITION_UNAVAILABLE':
      return (
        tone: 'paused',
        label: label,
        note: _t(health == 'ok' ? 'maintenance.plan.note_paused_def_ok' : 'maintenance.plan.note_paused_def'),
      );
    case 'PROCEDURE_ENTITLEMENT_DISABLED':
      return (tone: 'paused', label: label, note: _t('maintenance.plan.note_paused_module'));
    case 'ASSET_DISPOSED':
      return (tone: 'paused', label: label, note: _t('maintenance.plan.note_paused_disposed'));
    case 'ASSET_RESTORED':
      return (tone: 'paused', label: label, note: _t('maintenance.plan.note_paused_restored'));
    case 'MANUAL':
      return (tone: 'paused', label: label, note: _t('maintenance.plan.note_paused_manual'));
    default:
      return (tone: 'paused', label: label, note: null);
  }
}

/// Hạn sinh phiếu kế tiếp của lịch, bằng lời (web `describeScheduleDue`). `tone`: `late` | `soon` | `normal` | `muted`.
typedef MaintDueInfo = ({MaintText text, MaintText? detail, String? date, String tone});

MaintDueInfo describeScheduleDue(MaintSchedule s, DateTime now) {
  if (s.status == 'paused') {
    return (text: _t('maintenance.plan.due_untracked'), detail: _t('maintenance.plan.due_paused_hint'), date: null, tone: 'muted');
  }
  if (s.status == 'draft') {
    return (text: _t('maintenance.plan.due_untracked'), detail: _t('maintenance.plan.due_draft_hint'), date: null, tone: 'muted');
  }
  final due = s.nextDueAt == null ? null : DateTime.tryParse(s.nextDueAt!)?.toLocal();
  if (due == null) return (text: _t('maintenance.plan.due_unknown'), detail: null, date: null, tone: 'muted');
  final dueDay = DateTime(due.year, due.month, due.day);
  final today = DateTime(now.year, now.month, now.day);
  final days = (dueDay.difference(today).inHours / 24).round();
  final date = '${_two(due.day)}/${_two(due.month)}/${due.year}';
  if (days < 0) return (text: _t('maintenance.plan.due_overdue', {'n': -days}), detail: null, date: date, tone: 'late');
  if (days == 0) return (text: _t('maintenance.plan.due_today'), detail: null, date: date, tone: 'soon');
  if (days == 1) return (text: _t('maintenance.plan.due_tomorrow'), detail: null, date: date, tone: 'soon');
  return (text: _t('maintenance.plan.due_remaining', {'n': days}), detail: null, date: date, tone: days <= 7 ? 'soon' : 'normal');
}

/// Hạn đã đến hoặc quá hạn của lịch đang chạy (dùng ở tổng quan để đánh dấu `DUE`/`OVERDUE`).
String scheduleDueState(MaintSchedule s, DateTime now) {
  if (!s.isActive) return 'SCHEDULED';
  final due = s.nextDueAt == null ? null : DateTime.tryParse(s.nextDueAt!)?.toLocal();
  if (due == null) return 'SCHEDULED';
  final dueDay = DateTime(due.year, due.month, due.day);
  final today = DateTime(now.year, now.month, now.day);
  if (dueDay.isBefore(today)) return 'OVERDUE';
  if (dueDay == today) return 'DUE';
  return 'SCHEDULED';
}

/// Chuỗi để tìm theo mã lịch, mã thiết bị, tên thiết bị, quy trình, người phụ trách (web `scheduleSearchText`).
String scheduleSearchText(MaintSchedule s, String? assetName) => [
      s.code,
      s.assetCode,
      assetName,
      s.title,
      s.procedureDefinitionCode,
      s.procedureDefinitionName,
      s.assigneeName,
    ].whereType<String>().where((p) => p.isNotEmpty).join(' ').toLowerCase();

// ---------------------------------------------------------------- Kiểm biểu mẫu tạo lịch

/// Lịch đã có của thiết bị cho đúng tần suất đó: máy chủ chỉ cho MỘT lịch cho mỗi cặp thiết bị và tần suất.
MaintSchedule? findDuplicateSchedule(List<MaintSchedule> schedules, String assetCode, String frequency) =>
    schedules.where((s) => s.assetCode == assetCode && s.frequency == frequency).firstOrNull;

/// Lỗi từng ô của biểu mẫu tạo lịch; ô không lỗi vắng mặt.
typedef MaintScheduleErrors = Map<String, MaintText>;

MaintScheduleErrors validateScheduleDraft({
  required String assetCode,
  required String frequency,
  required String startDate,
  required String procedureDefinitionId,
  required Set<String> assetCodes,
  required Set<String> activeFrequencies,
  required String Function(String code) frequencyLabel,
  required List<MaintSchedule> schedules,
  required List<MaintProcedureEntry> procedureCatalog,
}) {
  final errors = <String, MaintText>{};
  final code = assetCode.trim();
  if (code.isEmpty) {
    errors['asset'] = _t('maintenance.plan.err_asset_required');
  } else if (!assetCodes.contains(code)) {
    errors['asset'] = _t('maintenance.plan.err_asset_unknown', {'code': code});
  }

  if (frequency.isEmpty || !activeFrequencies.contains(frequency)) {
    errors['frequency'] = _t('maintenance.plan.err_frequency_required');
  } else if (code.isNotEmpty) {
    final dup = findDuplicateSchedule(schedules, code, frequency);
    if (dup != null) {
      final label = frequencyLabel(frequency);
      errors['frequency'] = _t(
        dup.status == 'active'
            ? 'maintenance.plan.err_dup_active'
            : dup.status == 'paused'
                ? 'maintenance.plan.err_dup_paused'
                : 'maintenance.plan.err_dup_draft',
        {'label': label},
      );
    }
  }

  if (startDate.isEmpty) {
    errors['startDate'] = _t('maintenance.plan.err_start_required');
  } else if (!isValidDayISO(startDate)) {
    errors['startDate'] = _t('maintenance.plan.err_start_invalid');
  }

  final problem = describeProcedureChoice(procedureDefinitionId.isEmpty ? null : procedureDefinitionId, procedureCatalog);
  if (problem != null) errors['procedure'] = problem;
  return errors;
}

/// Nội dung `POST /schedules` (web `CreateMaintenanceScheduleRequest`).
Map<String, dynamic> buildCreateScheduleBody({
  required String assetCode,
  required String frequency,
  required String startDate,
  required String priority,
  required bool activate,
  String? procedureDefinitionId,
  String? assigneeId,
  String? assigneeName,
}) =>
    {
      'assetCode': assetCode,
      'frequency': frequency,
      'startDate': startDate,
      'priority': priority,
      'activate': activate,
      if (procedureDefinitionId != null && procedureDefinitionId.isNotEmpty) 'procedureDefinitionId': procedureDefinitionId,
      if (assigneeId != null && assigneeId.isNotEmpty) ...{
        'assigneeId': assigneeId,
        'assigneeName': ?assigneeName,
      },
    };

/// Yêu cầu cập nhật chỉ chứa phần thật sự đổi (web `buildSchedulePatch`). Người phụ trách: `null` là bỏ, vắng là giữ.
/// Bật lại lịch và đổi quy trình đi chung MỘT yêu cầu để lịch không có lúc chạy với quy trình hỏng.
Map<String, dynamic> buildSchedulePatch(
  MaintSchedule s, {
  required String priority,
  required String procedureDefinitionId,
  required String assigneeId,
  required bool resume,
  String? Function(String userId)? memberName,
}) {
  final patch = <String, dynamic>{};
  if (priority != s.priority) patch['priority'] = priority;
  final proc = procedureDefinitionId.isEmpty ? null : procedureDefinitionId;
  if (proc != s.procedureDefinitionId) patch['procedureDefinitionId'] = proc;
  final assignee = assigneeId.isEmpty ? null : assigneeId;
  if (assignee != s.assigneeId) {
    patch['assigneeId'] = assignee;
    patch['assigneeName'] = assignee == null ? null : memberName?.call(assignee);
  }
  if (resume && s.status != 'active') patch['status'] = 'active';
  return patch;
}

// ---------------------------------------------------------------- Ma trận

/// Thiết bị của Kho trong ma trận (web `MaintenanceMatrixAsset`).
class MaintMatrixAsset {
  final String code;
  final String name;
  final String? orgUnitId;
  final String? parentCode;
  final int? taskCount;

  const MaintMatrixAsset({required this.code, required this.name, this.orgUnitId, this.parentCode, this.taskCount});

  factory MaintMatrixAsset.fromJson(Map<String, dynamic> j) => MaintMatrixAsset(
        code: _str(j['code']) ?? '',
        name: _str(j['name']) ?? _str(j['code']) ?? '',
        orgUnitId: _str(j['orgUnitId']),
        parentCode: _str(j['parentCode']),
        taskCount: _int(j['taskCount']),
      );
}

/// Ô của một tần suất đang bật.
class MaintMatrixCell {
  final String scheduleId;
  final String status;
  final String? nextDueAt;

  const MaintMatrixCell({required this.scheduleId, required this.status, this.nextDueAt});

  factory MaintMatrixCell.fromJson(Map<String, dynamic> j) =>
      MaintMatrixCell(scheduleId: _str(j['scheduleId']) ?? '', status: _str(j['status']) ?? 'active', nextDueAt: _str(j['nextDueAt']));
}

class MaintMatrixRow {
  final MaintMatrixAsset asset;
  final String? assigneeId;
  final String? assigneeName;
  final String? pausedReason;
  final Map<String, MaintMatrixCell> cells;
  final String? procedureDefinitionId;
  final String priority;

  const MaintMatrixRow({
    required this.asset,
    required this.cells,
    required this.priority,
    this.assigneeId,
    this.assigneeName,
    this.pausedReason,
    this.procedureDefinitionId,
  });

  factory MaintMatrixRow.fromJson(Map<String, dynamic> j) {
    final cells = <String, MaintMatrixCell>{};
    _map(j['cells']).forEach((k, v) {
      if (v is Map) cells[k] = MaintMatrixCell.fromJson(Map<String, dynamic>.from(v));
    });
    return MaintMatrixRow(
      asset: MaintMatrixAsset.fromJson(_map(j['asset'])),
      cells: cells,
      priority: _str(j['priority']) ?? 'Normal',
      assigneeId: _str(j['assigneeId']),
      assigneeName: _str(j['assigneeName']),
      pausedReason: _str(j['pausedReason']),
      procedureDefinitionId: _str(j['procedureDefinitionId']),
    );
  }
}

class MaintMatrix {
  final List<MaintMatrixAsset> availableAssets;
  final List<MaintMatrixRow> rows;
  final List<MaintProcedureEntry> procedureCatalog;
  final bool assetDirectoryAvailable;

  const MaintMatrix({
    this.availableAssets = const [],
    this.rows = const [],
    this.procedureCatalog = const [],
    this.assetDirectoryAvailable = true,
  });

  factory MaintMatrix.fromJson(Map<String, dynamic> j) => MaintMatrix(
        availableAssets: _maps(j['availableAssets']).map(MaintMatrixAsset.fromJson).toList(),
        rows: _maps(j['rows']).map(MaintMatrixRow.fromJson).toList(),
        procedureCatalog: _maps(j['procedureCatalog']).map(MaintProcedureEntry.fromJson).toList(),
        assetDirectoryAvailable: j['assetDirectoryAvailable'] != false,
      );

  /// Thiết bị chọn được khi tạo lịch: mọi thiết bị của Kho cộng các thiết bị đã có lịch, xếp theo tên.
  List<MaintMatrixAsset> get scheduleAssets {
    final byCode = <String, MaintMatrixAsset>{
      for (final a in availableAssets) a.code: a,
      for (final r in rows) r.asset.code: r.asset,
    };
    final list = byCode.values.toList()..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return list;
  }

  Map<String, String> get assetNames => {for (final a in scheduleAssets) a.code: a.name};
}

/// Bản nháp đang sửa của một thiết bị trên ma trận (web `Draft`).
class MaintDraft {
  final Set<String> frequencies;

  /// Ngày bắt đầu cho từng tần suất VỪA BẬT (`YYYY-MM-DD`); chỉ có nghĩa cho ô mới bật.
  final Map<String, String> startDates;
  final String procedureDefinitionId;
  final String priority;
  final String assigneeId;

  const MaintDraft({
    required this.frequencies,
    required this.startDates,
    required this.procedureDefinitionId,
    required this.priority,
    required this.assigneeId,
  });

  /// Bản nháp ban đầu: giữ cả các chu kỳ đang chạy mà danh mục không còn (bỏ đi thì lần lưu sẽ tạm dừng lịch ấy).
  factory MaintDraft.fromRow(MaintMatrixRow row) => MaintDraft(
        frequencies: row.cells.keys.toSet(),
        startDates: const {},
        procedureDefinitionId: row.procedureDefinitionId ?? '',
        priority: row.priority,
        assigneeId: row.assigneeId ?? '',
      );

  MaintDraft copyWith({
    Set<String>? frequencies,
    Map<String, String>? startDates,
    String? procedureDefinitionId,
    String? priority,
    String? assigneeId,
  }) =>
      MaintDraft(
        frequencies: frequencies ?? this.frequencies,
        startDates: startDates ?? this.startDates,
        procedureDefinitionId: procedureDefinitionId ?? this.procedureDefinitionId,
        priority: priority ?? this.priority,
        assigneeId: assigneeId ?? this.assigneeId,
      );

  /// Hai bản nháp giống nhau về những thứ người dùng chỉnh được.
  bool sameAs(MaintDraft o) =>
      procedureDefinitionId == o.procedureDefinitionId &&
      priority == o.priority &&
      assigneeId == o.assigneeId &&
      frequencies.length == o.frequencies.length &&
      frequencies.every(o.frequencies.contains);

  /// Bật hoặc tắt một chu kỳ. Bật thì kèm ngày bắt đầu (mặc định hôm nay), tắt thì bỏ ngày đó.
  MaintDraft toggle(String frequency, String today) {
    final f = Set<String>.of(frequencies);
    final d = Map<String, String>.of(startDates);
    if (!f.remove(frequency)) {
      f.add(frequency);
      d[frequency] = today;
    } else {
      d.remove(frequency);
    }
    return copyWith(frequencies: f, startDates: d);
  }
}

/// Thiết bị chưa có chu kỳ nào đang bật.
bool isIdleDraft(MaintDraft d) => d.frequencies.isEmpty;

/// Nội dung một phần tử `entries[]` của `POST /matrix` (web `SaveMaintenanceMatrixRequest`).
Map<String, dynamic> buildMatrixEntry(String assetCode, MaintDraft d, {String? assigneeName}) => {
      'assetCode': assetCode,
      'frequencies': d.frequencies.toList(),
      'startDates': d.startDates,
      if (d.procedureDefinitionId.isNotEmpty) 'procedureDefinitionId': d.procedureDefinitionId,
      'priority': d.priority,
      'assigneeId': d.assigneeId.isEmpty ? null : d.assigneeId,
      'assigneeName': d.assigneeId.isEmpty ? null : assigneeName,
    };

/// Lý do hệ thống tự tạm dừng lịch của thiết bị, bằng lời (web `PAUSED_REASON_LABEL`).
MaintText? matrixPausedReasonText(String? reason) => switch (reason) {
      'PROCEDURE_ENTITLEMENT_DISABLED' => _t('maintenance.plan.mx_paused_module'),
      'PROCEDURE_DEFINITION_UNAVAILABLE' => _t('maintenance.plan.mx_paused_def'),
      'ASSET_DISPOSED' => _t('maintenance.plan.mx_paused_disposed'),
      'ASSET_RESTORED' => _t('maintenance.plan.mx_paused_restored'),
      _ => null,
    };

/// Thứ tự để sắp xếp giảm dần: gấp lên trước (Khẩn cấp của sự cố cao nhất, web `PRIORITY_RANK`).
int priorityRank(String p) => switch (p) { 'Low' => 1, 'High' => 3, 'Emergency' => 4, _ => 2 };

// ---------------------------------------------------------------- Lịch sử phân trang phía máy chủ

/// Bộ lọc lịch sử (web `MaintenanceHistoryFilter`); máy chủ lọc và phân trang theo con trỏ.
class MaintHistoryFilter {
  final String? assetCode;
  final String? kind;
  final String? status;
  final String? from;
  final String? to;
  final String? q;
  final int limit;

  const MaintHistoryFilter({this.assetCode, this.kind, this.status, this.from, this.to, this.q, this.limit = 30});

  MaintHistoryFilter copyWith({
    String? Function()? assetCode,
    String? Function()? kind,
    String? Function()? status,
    String? Function()? from,
    String? Function()? to,
    String? Function()? q,
  }) =>
      MaintHistoryFilter(
        assetCode: assetCode != null ? assetCode() : this.assetCode,
        kind: kind != null ? kind() : this.kind,
        status: status != null ? status() : this.status,
        from: from != null ? from() : this.from,
        to: to != null ? to() : this.to,
        q: q != null ? q() : this.q,
        limit: limit,
      );

  bool get isFiltering =>
      (assetCode ?? '').trim().isNotEmpty ||
      (q ?? '').trim().isNotEmpty ||
      kind != null ||
      status != null ||
      from != null ||
      to != null;

  /// Tham số truy vấn `GET /occurrences/history`; bỏ ô trống, `q` cắt khoảng trắng và tối đa 100 ký tự.
  Map<String, String> toQuery({String? cursor}) {
    final text = (q ?? '').trim();
    return {
      if ((assetCode ?? '').trim().isNotEmpty) 'assetCode': assetCode!.trim(),
      'kind': ?kind,
      'status': ?status,
      'from': ?from,
      'to': ?to,
      if (text.isNotEmpty) 'q': text.length > 100 ? text.substring(0, 100) : text,
      'limit': '$limit',
      'cursor': ?cursor,
    };
  }
}

/// Thống kê theo bộ lọc hiện tại.
class MaintHistoryStats {
  final int total;
  final int completed;
  final int onTimeRate;

  const MaintHistoryStats({this.total = 0, this.completed = 0, this.onTimeRate = 0});
}

class MaintHistoryPage {
  final List<Map<String, dynamic>> items;
  final String? nextCursor;
  final MaintHistoryStats stats;

  const MaintHistoryPage({this.items = const [], this.nextCursor, this.stats = const MaintHistoryStats()});

  factory MaintHistoryPage.fromJson(Map<String, dynamic> j) {
    final s = _map(j['stats']);
    final items = _maps(j['items']);
    return MaintHistoryPage(
      items: items,
      nextCursor: _str(j['nextCursor']),
      stats: MaintHistoryStats(
        total: _int(s['total']) ?? items.length,
        completed: _int(s['completed']) ?? 0,
        onTimeRate: _int(s['onTimeRate']) ?? 0,
      ),
    );
  }

  /// Nối trang kế tiếp vào sau trang này (nút "Tải thêm"); thống kê lấy của trang mới.
  MaintHistoryPage append(MaintHistoryPage next) =>
      MaintHistoryPage(items: [...items, ...next.items], nextCursor: next.nextCursor, stats: next.stats);
}

// ---------------------------------------------------------------- Tiến độ quy trình của phiếu

/// Một bước của hồ sơ Quy trình (web `OccurrenceProcedureStep`).
class MaintProcedureStep {
  final String id;
  final String name;
  final int order;

  /// `pending` | `ready` | `in_progress` | `completed` | `rejected` | `cancelled` | `skipped`.
  final String status;
  final String? roleTitle;
  final String? assigneeLabel;
  final String? completedAt;
  final String? completedByName;
  final String? slaDueAt;

  const MaintProcedureStep({
    required this.id,
    required this.name,
    required this.order,
    required this.status,
    this.roleTitle,
    this.assigneeLabel,
    this.completedAt,
    this.completedByName,
    this.slaDueAt,
  });

  factory MaintProcedureStep.fromJson(Map<String, dynamic> j) => MaintProcedureStep(
        id: _str(j['id']) ?? '',
        name: _str(j['name']) ?? '',
        order: _int(j['order']) ?? 0,
        status: _str(j['status']) ?? 'pending',
        roleTitle: _str(j['roleTitle']),
        assigneeLabel: _str(j['assigneeLabel']),
        completedAt: _str(j['completedAt']),
        completedByName: _str(j['completedByName']),
        slaDueAt: _str(j['slaDueAt']),
      );

  /// Bước đang chờ người xử lý.
  bool get isWaiting => status == 'ready' || status == 'in_progress';
}

/// Một đầu việc con của hồ sơ Quy trình (web `OccurrenceChecklistItem`).
class MaintChecklistItem {
  final String id;
  final String title;
  final bool done;
  final String? doneAt;
  final String? doneByName;

  /// `open` | `in_progress` | `completed` | `cancelled`; thiếu thì suy từ [done].
  final String? status;
  final String? assigneeName;
  final String? dueAt;
  final String? stepName;
  final int? evidenceCount;

  const MaintChecklistItem({
    required this.id,
    required this.title,
    required this.done,
    this.doneAt,
    this.doneByName,
    this.status,
    this.assigneeName,
    this.dueAt,
    this.stepName,
    this.evidenceCount,
  });

  factory MaintChecklistItem.fromJson(Map<String, dynamic> j) => MaintChecklistItem(
        id: _str(j['id']) ?? '',
        title: _str(j['title']) ?? '',
        done: j['done'] == true,
        doneAt: _str(j['doneAt']),
        doneByName: _str(j['doneByName']),
        status: _str(j['status']),
        assigneeName: _str(j['assigneeName']),
        dueAt: _str(j['dueAt']),
        stepName: _str(j['stepName']),
        evidenceCount: _int(j['evidenceCount']),
      );

  /// Trạng thái hiệu lực (Quy trình bản cũ không trả `status` thì suy từ `done`).
  String get effectiveStatus => status ?? (done ? 'completed' : 'open');
}

/// `GET occurrences/:id/procedure`: tiến độ đầy đủ đọc từ Quy trình (web `OccurrenceProcedureProgress`).
class MaintProcedureProgress {
  final MaintProcedureSummary? summary;
  final List<MaintProcedureStep> steps;
  final bool stepsEstimated;
  final List<MaintChecklistItem> checklist;
  final String? plannedStepName;
  final int plannedCount;

  /// `live` | `projection`.
  final String source;
  final String? fetchedAt;

  const MaintProcedureProgress({
    this.summary,
    this.steps = const [],
    this.stepsEstimated = false,
    this.checklist = const [],
    this.plannedStepName,
    this.plannedCount = 0,
    this.source = 'live',
    this.fetchedAt,
  });

  factory MaintProcedureProgress.fromJson(Map<String, dynamic> j) {
    final planned = _map(j['plannedTasks']);
    final summary = j['summary'];
    final steps = _maps(j['steps']).map(MaintProcedureStep.fromJson).toList()..sort((a, b) => a.order.compareTo(b.order));
    return MaintProcedureProgress(
      summary: summary is Map ? MaintProcedureSummary.fromJson(Map<String, dynamic>.from(summary)) : null,
      steps: steps,
      stepsEstimated: j['stepsEstimated'] == true,
      checklist: _maps(j['checklist']).map(MaintChecklistItem.fromJson).toList(),
      plannedStepName: _str(planned['stepName']),
      plannedCount: _int(planned['count']) ?? 0,
      source: _str(j['source']) ?? 'live',
      fetchedAt: _str(j['fetchedAt']),
    );
  }

  /// Số bước đã xong.
  int get stepsDone => steps.where((s) => s.status == 'completed').length;
}

/// Tóm tắt "x/y xong · n người tham gia"; việc đã huỷ không tính vào x/y và người tham gia (web `summarizeChecklist`).
typedef MaintChecklistStats = ({int total, int done, int cancelled, int people});

MaintChecklistStats summarizeChecklist(List<MaintChecklistItem> list) {
  final active = list.where((i) => i.effectiveStatus != 'cancelled').toList();
  final names = <String>{};
  for (final i in active) {
    final name = (i.assigneeName ?? i.doneByName)?.trim().toLowerCase();
    if (name != null && name.isNotEmpty) names.add(name);
  }
  return (
    total: active.length,
    done: active.where((i) => i.effectiveStatus == 'completed').length,
    cancelled: list.length - active.length,
    people: names.length,
  );
}

/// Hạn xử lý của bước bằng lời: "Còn 3 giờ" / "Quá hạn 2 ngày" (web `describeSla`); `null` khi không có hạn.
({MaintText text, bool late})? describeSla(String? slaDueAt, DateTime now) {
  if (slaDueAt == null) return null;
  final due = DateTime.tryParse(slaDueAt);
  if (due == null) return null;
  final diff = due.difference(now);
  final minutes = diff.inSeconds.abs() < 60 ? 1 : (diff.inSeconds.abs() / 60).round();
  final unit = minutes < 60 ? 'minutes' : (minutes < 48 * 60 ? 'hours' : 'days');
  final n = minutes < 60 ? minutes : (minutes < 48 * 60 ? (minutes / 60).round() : (minutes / 1440).round());
  final late = diff.isNegative;
  return (text: _t('maintenance.plan.sla_${late ? 'late' : 'left'}_$unit', {'n': n}), late: late);
}
