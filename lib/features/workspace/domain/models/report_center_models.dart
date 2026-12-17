import '../../../../core/i18n/app_i18n.dart';

/// Trung tâm báo cáo của Dự án & Công việc (Báo cáo → "Trung tâm báo cáo"), đồng bộ với web
/// `contracts-workspace/report-center.ts`, `report-center-format.ts`, `report-center-model.ts`.
///
/// Toàn bộ logic thuần (parse tài liệu, dựng tham số, kiểm kỳ, định dạng ô, sắp bảng, quyết định hiện mục) nằm ở đây để
/// kiểm thử không cần giao diện. Số trong tài liệu là SỐ THÔ (tiền: đồng; phần trăm 0-100; ngày `YYYY-MM-DD`).

const String reportCenterNoGroup = '__none__';

/// Số ngày tối đa của một kỳ (server `MAX_RANGE_DAYS`).
const int reportCenterMaxRangeDays = 800;

/// ------------------------------------------------------------------ màu nghĩa

enum ReportTone { normal, good, warn, bad, info, muted }

ReportTone? parseReportTone(dynamic raw) {
  switch (raw?.toString()) {
    case 'default':
      return ReportTone.normal;
    case 'good':
      return ReportTone.good;
    case 'warn':
      return ReportTone.warn;
    case 'bad':
      return ReportTone.bad;
    case 'info':
      return ReportTone.info;
    case 'muted':
      return ReportTone.muted;
    default:
      return null;
  }
}

/// ------------------------------------------------------------------ đối tượng xem, danh mục

enum ReportAudience { staff, manager, executive }

const List<ReportAudience> reportAudiences = ReportAudience.values;

ReportAudience parseReportAudience(dynamic raw) => switch (raw?.toString()) {
      'manager' => ReportAudience.manager,
      'executive' => ReportAudience.executive,
      _ => ReportAudience.staff,
    };

extension ReportAudienceText on ReportAudience {
  String get label => switch (this) {
        ReportAudience.staff => 'workspace.report_center.audience.staff'.tr(),
        ReportAudience.manager => 'workspace.report_center.audience.manager'.tr(),
        ReportAudience.executive => 'workspace.report_center.audience.executive'.tr(),
      };

  String get hint => switch (this) {
        ReportAudience.staff => 'workspace.report_center.audience.staff_hint'.tr(),
        ReportAudience.manager => 'workspace.report_center.audience.manager_hint'.tr(),
        ReportAudience.executive => 'workspace.report_center.audience.executive_hint'.tr(),
      };
}

/// Khoá tham số báo cáo khai báo (`REPORT_PARAM_KEYS`).
class ReportParam {
  static const String period = 'period';
  static const String project = 'project';
  static const String projects = 'projects';
  static const String unit = 'unit';
  static const String person = 'person';
  static const String projectStatus = 'projectStatus';
  static const String taskStatus = 'taskStatus';
  static const String projectType = 'projectType';
  static const String customer = 'customer';
  static const String granularity = 'granularity';
}

List<String> _stringList(dynamic raw) =>
    raw is List ? raw.map((e) => e?.toString() ?? '').where((e) => e.isNotEmpty).toList() : const [];

String? _optString(dynamic raw) {
  final value = raw?.toString();
  return value == null || value.isEmpty ? null : value;
}

Map<String, dynamic> _asMap(dynamic raw) => raw is Map ? Map<String, dynamic>.from(raw) : <String, dynamic>{};

class ReportCenterCatalogItem {
  final String key;
  final String name;
  final String description;
  final ReportAudience audience;
  final List<String> params;
  final List<String> required;
  final bool hasMoney;
  final List<String> formats;

  const ReportCenterCatalogItem({
    required this.key,
    required this.name,
    this.description = '',
    this.audience = ReportAudience.staff,
    this.params = const [],
    this.required = const [],
    this.hasMoney = false,
    this.formats = const ['xlsx', 'pdf', 'csv'],
  });

  factory ReportCenterCatalogItem.fromJson(Map<String, dynamic> json) => ReportCenterCatalogItem(
        key: json['key']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        audience: parseReportAudience(json['audience']),
        params: _stringList(json['params']),
        required: _stringList(json['required']),
        hasMoney: json['hasMoney'] == true,
        formats: json['formats'] is List ? _stringList(json['formats']) : const ['xlsx', 'pdf', 'csv'],
      );

  bool uses(String param) => params.contains(param);
  bool canExport(String format) => formats.isEmpty || formats.contains(format);
}

class ReportCenterCatalog {
  final List<ReportCenterCatalogItem> items;
  final bool canSeeMoney;

  const ReportCenterCatalog({this.items = const [], this.canSeeMoney = false});

  factory ReportCenterCatalog.fromJson(dynamic raw) {
    final json = _asMap(raw);
    final src = json['items'] is List ? json['items'] : (_asMap(json['data'])['items']);
    final canSeeMoney = json.containsKey('canSeeMoney') ? json['canSeeMoney'] : _asMap(json['data'])['canSeeMoney'];
    return ReportCenterCatalog(
      items: (src is List ? src : const [])
          .whereType<Map>()
          .map((e) => ReportCenterCatalogItem.fromJson(Map<String, dynamic>.from(e)))
          .where((e) => e.key.isNotEmpty)
          .toList(),
      canSeeMoney: canSeeMoney == true,
    );
  }

  /// Nhóm theo đối tượng, giữ thứ tự nhân viên, quản lý, lãnh đạo; nhóm rỗng bị bỏ.
  List<({ReportAudience audience, List<ReportCenterCatalogItem> items})> groups() => [
        for (final a in reportAudiences)
          if (items.any((i) => i.audience == a)) (audience: a, items: items.where((i) => i.audience == a).toList()),
      ];
}

/// Tình trạng của Trung tâm báo cáo trên máy chủ. API chưa triển khai (404) hay không được dùng (403) thì mục tự ẩn.
enum ReportCenterAvailability { available, unavailable, error }

ReportCenterAvailability availabilityOfStatus(int? status) {
  if (status != null && status >= 200 && status < 300) return ReportCenterAvailability.available;
  if (status == 404 || status == 403 || status == 401 || status == 405 || status == 501) {
    return ReportCenterAvailability.unavailable;
  }
  return ReportCenterAvailability.error;
}

/// Có hiện tab "Trung tâm báo cáo" không: ẩn khi API chưa có; khi lỗi mạng vẫn hiện để người dùng thử lại.
bool shouldShowReportCenter(ReportCenterAvailability availability) => availability != ReportCenterAvailability.unavailable;

/// ------------------------------------------------------------------ tài liệu báo cáo

class ReportColumn {
  final String key;
  final String label;
  final String format;
  final String? align;
  final num? width;
  final bool wrap;
  final bool bar;

  const ReportColumn({
    required this.key,
    required this.label,
    this.format = 'text',
    this.align,
    this.width,
    this.wrap = false,
    this.bar = false,
  });

  factory ReportColumn.fromJson(Map<String, dynamic> json) => ReportColumn(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        format: json['format']?.toString() ?? 'text',
        align: _optString(json['align']),
        width: json['width'] is num ? json['width'] as num : null,
        wrap: json['wrap'] == true,
        bar: json['bar'] == true,
      );

  /// Căn lề: theo cột, không thì số phải, ngày giữa, chữ trái.
  String get alignment {
    if (align != null) return align!;
    return switch (format) {
      'money' || 'number' || 'percent' || 'days' || 'hours' => 'right',
      'date' || 'datetime' => 'center',
      _ => 'left',
    };
  }
}

/// Ô bảng: giá trị thô, có thể kèm màu nghĩa (`{v, tone}`).
class ReportCell {
  final Object? value;
  final ReportTone? tone;

  const ReportCell(this.value, [this.tone]);

  factory ReportCell.parse(dynamic raw) {
    if (raw is Map) return ReportCell(_scalar(raw['v']), parseReportTone(raw['tone']));
    return ReportCell(_scalar(raw));
  }

  static Object? _scalar(dynamic raw) => raw is num ? raw : (raw?.toString());

  bool get isEmpty => value == null || value == '';
}

typedef ReportRow = Map<String, ReportCell>;

ReportRow _parseRow(dynamic raw) =>
    {for (final e in _asMap(raw).entries) e.key: ReportCell.parse(e.value)};

sealed class ReportBlock {
  final String? title;
  const ReportBlock(this.title);

  static ReportBlock? parse(dynamic raw) {
    final json = _asMap(raw);
    final title = _optString(json['title']);
    switch (json['type']?.toString()) {
      case 'kpis':
        return ReportKpisBlock(title, _list(json['items']).map(ReportKpi.fromJson).toList());
      case 'facts':
        return ReportFactsBlock(
          title,
          _list(json['items'])
              .map((e) => ReportFact(e['label']?.toString() ?? '', e['value'], e['format']?.toString() ?? 'text'))
              .toList(),
        );
      case 'table':
        return ReportTableBlock(
          title,
          note: _optString(json['note']),
          columns: _list(json['columns']).map(ReportColumn.fromJson).where((c) => c.key.isNotEmpty).toList(),
          rows: (json['rows'] is List ? json['rows'] as List : const []).map(_parseRow).toList(),
          totals: json['totals'] is Map ? _parseRow(json['totals']) : null,
          emptyText: _optString(json['emptyText']),
        );
      case 'chart':
        return ReportChartBlock(
          title,
          kind: json['kind']?.toString() ?? 'bar',
          labels: _stringList(json['labels']),
          series: _list(json['series']).map(ReportChartSeries.fromJson).toList(),
          format: json['format']?.toString() ?? 'number',
        );
      case 'gantt':
        return ReportGanttBlock(
          title,
          start: json['start']?.toString() ?? '',
          end: json['end']?.toString() ?? '',
          today: json['today']?.toString() ?? '',
          rows: _list(json['rows']).map(ReportGanttRow.fromJson).toList(),
        );
      case 'text':
        return ReportTextBlock(title, json['text']?.toString() ?? '');
      default:
        return null; // khối lạ của phiên bản server mới: bỏ qua, không làm hỏng cả báo cáo
    }
  }

  static List<Map<String, dynamic>> _list(dynamic raw) =>
      raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
}

class ReportKpi {
  final String label;
  final Object? value;
  final String format;
  final String? hint;
  final ReportTone tone;

  const ReportKpi({required this.label, this.value, this.format = 'number', this.hint, this.tone = ReportTone.normal});

  factory ReportKpi.fromJson(Map<String, dynamic> json) => ReportKpi(
        label: json['label']?.toString() ?? '',
        value: ReportCell._scalar(json['value']),
        format: json['format']?.toString() ?? 'number',
        hint: _optString(json['hint']),
        tone: parseReportTone(json['tone']) ?? ReportTone.normal,
      );

  /// Chữ của thẻ: tiền hiện gọn (21,1 tỷ đ), chữ nguyên văn, trống là "-".
  String get text {
    final v = value;
    if (v is num) return format == 'money' ? '${ReportFormat.moneyCompact(v)} đ' : ReportFormat.value(v, format);
    final s = v?.toString() ?? '';
    return s.isEmpty ? '-' : s;
  }
}

class ReportKpisBlock extends ReportBlock {
  final List<ReportKpi> items;
  const ReportKpisBlock(super.title, this.items);
}

class ReportFact {
  final String label;
  final Object? value;
  final String format;
  const ReportFact(this.label, this.value, this.format);
  String get text => ReportFormat.value(value is num ? value : value?.toString(), format);
}

class ReportFactsBlock extends ReportBlock {
  final List<ReportFact> items;
  const ReportFactsBlock(super.title, this.items);
}

class ReportTableBlock extends ReportBlock {
  final String? note;
  final List<ReportColumn> columns;
  final List<ReportRow> rows;
  final ReportRow? totals;
  final String? emptyText;
  const ReportTableBlock(super.title,
      {this.note, this.columns = const [], this.rows = const [], this.totals, this.emptyText});
}

class ReportChartSeries {
  final String name;
  final List<double> values;
  final ReportTone? tone;
  final List<ReportTone?> pointTones;

  const ReportChartSeries({required this.name, this.values = const [], this.tone, this.pointTones = const []});

  factory ReportChartSeries.fromJson(Map<String, dynamic> json) => ReportChartSeries(
        name: json['name']?.toString() ?? '',
        values: json['values'] is List
            ? (json['values'] as List).map((e) => e is num ? e.toDouble() : (double.tryParse('$e') ?? 0)).toList()
            : const [],
        tone: parseReportTone(json['tone']),
        pointTones: json['pointTones'] is List ? (json['pointTones'] as List).map(parseReportTone).toList() : const [],
      );
}

class ReportChartBlock extends ReportBlock {
  /// `bar | hbar | stacked | pie | line`
  final String kind;
  final List<String> labels;
  final List<ReportChartSeries> series;
  final String format;
  const ReportChartBlock(super.title,
      {this.kind = 'bar', this.labels = const [], this.series = const [], this.format = 'number'});
}

class ReportGanttRow {
  final String label;

  /// `phase | task | milestone`
  final String kind;
  final String start;
  final String end;
  final double percent;
  final ReportTone tone;
  final String? note;

  const ReportGanttRow({
    required this.label,
    required this.kind,
    required this.start,
    required this.end,
    this.percent = 0,
    this.tone = ReportTone.normal,
    this.note,
  });

  factory ReportGanttRow.fromJson(Map<String, dynamic> json) => ReportGanttRow(
        label: json['label']?.toString() ?? '',
        kind: json['kind']?.toString() ?? 'task',
        start: json['start']?.toString() ?? '',
        end: json['end']?.toString() ?? '',
        percent: json['percent'] is num ? (json['percent'] as num).toDouble() : 0,
        tone: parseReportTone(json['tone']) ?? ReportTone.normal,
        note: _optString(json['note']),
      );
}

class ReportGanttBlock extends ReportBlock {
  final String start;
  final String end;
  final String today;
  final List<ReportGanttRow> rows;
  const ReportGanttBlock(super.title, {this.start = '', this.end = '', this.today = '', this.rows = const []});
}

class ReportTextBlock extends ReportBlock {
  final String text;
  const ReportTextBlock(super.title, this.text);
}

class ReportHeader {
  final String? company;
  final String? periodText;
  final String scopeText;
  final List<({String label, String value})> filters;
  final String generatedBy;
  final String generatedAt;

  const ReportHeader({
    this.company,
    this.periodText,
    this.scopeText = '',
    this.filters = const [],
    this.generatedBy = '',
    this.generatedAt = '',
  });

  factory ReportHeader.fromJson(dynamic raw) {
    final json = _asMap(raw);
    return ReportHeader(
      company: _optString(json['company']),
      periodText: _optString(json['periodText']),
      scopeText: json['scopeText']?.toString() ?? '',
      filters: (json['filters'] is List ? json['filters'] as List : const [])
          .whereType<Map>()
          .map((e) => (label: e['label']?.toString() ?? '', value: e['value']?.toString() ?? ''))
          .toList(),
      generatedBy: json['generatedBy']?.toString() ?? '',
      generatedAt: json['generatedAt']?.toString() ?? '',
    );
  }
}

class ReportDocument {
  final String key;
  final String title;
  final String? subtitle;
  final ReportAudience audience;
  final ReportHeader header;
  final String fileName;
  final String orientation;
  final List<ReportBlock> blocks;
  final List<String> notices;
  final String generatedAt;

  const ReportDocument({
    required this.key,
    required this.title,
    this.subtitle,
    this.audience = ReportAudience.staff,
    this.header = const ReportHeader(),
    this.fileName = '',
    this.orientation = 'portrait',
    this.blocks = const [],
    this.notices = const [],
    this.generatedAt = '',
  });

  /// Nhận cả tài liệu trần lẫn bọc `{data: ...}`.
  factory ReportDocument.fromJson(dynamic raw) {
    var json = _asMap(raw);
    if (!json.containsKey('blocks') && json['data'] is Map) json = _asMap(json['data']);
    return ReportDocument(
      key: json['key']?.toString() ?? '',
      title: json['title']?.toString() ?? '',
      subtitle: _optString(json['subtitle']),
      audience: parseReportAudience(json['audience']),
      header: ReportHeader.fromJson(json['header']),
      fileName: json['fileName']?.toString() ?? '',
      orientation: json['orientation']?.toString() ?? 'portrait',
      blocks: (json['blocks'] is List ? json['blocks'] as List : const [])
          .map(ReportBlock.parse)
          .whereType<ReportBlock>()
          .toList(),
      notices: _stringList(json['notices']),
      generatedAt: json['generatedAt']?.toString() ?? '',
    );
  }
}

/// ------------------------------------------------------------------ định dạng

class ReportFormat {
  static String _group(String digits) {
    final out = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
      out.write(digits[i]);
    }
    return out.toString();
  }

  /// 10000 -> "10.000" (làm tròn, dấu chấm ngăn nghìn).
  static String integer(num value) {
    final rounded = value.round();
    return '${rounded < 0 ? '-' : ''}${_group(rounded.abs().toString())}';
  }

  /// 12.5 -> "12,5" (tối đa [maxDecimals] số lẻ, bỏ số 0 thừa).
  static String decimal(num value, [int maxDecimals = 1]) {
    final fixed = value.toStringAsFixed(maxDecimals);
    final negative = fixed.startsWith('-');
    final parts = (negative ? fixed.substring(1) : fixed).split('.');
    var fraction = parts.length > 1 ? parts[1] : '';
    fraction = fraction.replaceFirst(RegExp(r'0+$'), '');
    final isZero = parts[0].replaceAll('0', '').isEmpty && fraction.isEmpty;
    return '${negative && !isZero ? '-' : ''}${_group(parts[0])}${fraction.isEmpty ? '' : ',$fraction'}';
  }

  /// 21.100.000.000 -> "21,1 tỷ"; 8.330.000 -> "8,33 triệu".
  static String moneyCompact(num value) {
    final abs = value.abs();
    if (abs >= 1e9) return '${decimal(value / 1e9, 2)} tỷ';
    if (abs >= 1e6) return '${decimal(value / 1e6, 1)} triệu';
    return integer(value);
  }

  /// "2026-12-05" -> "05/12/2026".
  static String day(String value) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(value);
    return m == null ? value : '${m.group(3)}/${m.group(2)}/${m.group(1)}';
  }

  /// Mốc ISO -> "dd/MM/yyyy HH:mm" theo giờ máy.
  static String dateTime(String iso) {
    final date = DateTime.tryParse(iso)?.toLocal();
    if (date == null) return iso;
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(date.day)}/${p(date.month)}/${date.year} ${p(date.hour)}:${p(date.minute)}';
  }

  /// Giá trị thô -> chữ theo `format` của cột (khớp web `formatReportValue`).
  static String value(Object? value, [String format = 'text']) {
    if (value == null || value == '') return '';
    if (value is String) {
      if (format == 'date') return day(value);
      if (format == 'datetime') return dateTime(value);
      return value;
    }
    if (value is! num) return value.toString();
    switch (format) {
      case 'money':
        return integer(value);
      case 'percent':
        return '${decimal(value, 1)}%';
      case 'number':
        return value == value.roundToDouble() ? integer(value) : decimal(value, 2);
      case 'days':
        return '${integer(value)} ngày';
      case 'hours':
        return '${decimal(value, 1)} giờ';
      default:
        return value == value.roundToDouble() ? value.round().toString() : value.toString();
    }
  }

  static String cell(ReportCell? cell, ReportColumn column) => value(cell?.value, column.format);
}

/// ------------------------------------------------------------------ sắp xếp bảng

/// Sắp một bảng theo cột: số theo giá trị, ngày theo thời gian, chữ theo bảng chữ cái; ô trống luôn xuống cuối.
List<ReportRow> sortReportRows(List<ReportRow> rows, ReportColumn column, {required bool ascending}) {
  final sign = ascending ? 1 : -1;
  final sorted = [...rows];
  int compare(ReportRow a, ReportRow b) {
    final l = a[column.key]?.value;
    final r = b[column.key]?.value;
    final lEmpty = l == null || l == '';
    final rEmpty = r == null || r == '';
    if (lEmpty || rEmpty) return lEmpty == rEmpty ? 0 : (lEmpty ? 1 : -1);
    if (l is num && r is num) return (l - r).sign.toInt() * sign;
    return l.toString().toLowerCase().compareTo(r.toString().toLowerCase()) * sign;
  }

  sorted.sort(compare);
  return sorted;
}

/// ------------------------------------------------------------------ kỳ và tham số

enum ReportPeriodChoice { all, week, month, lastMonth, quarter, year, custom }

String periodChoiceLabel(ReportPeriodChoice choice) => switch (choice) {
      ReportPeriodChoice.all => 'workspace.report_center.period.all'.tr(),
      ReportPeriodChoice.week => 'workspace.report_center.period.week'.tr(),
      ReportPeriodChoice.month => 'workspace.report_center.period.month'.tr(),
      ReportPeriodChoice.lastMonth => 'workspace.report_center.period.last_month'.tr(),
      ReportPeriodChoice.quarter => 'workspace.report_center.period.quarter'.tr(),
      ReportPeriodChoice.year => 'workspace.report_center.period.year'.tr(),
      ReportPeriodChoice.custom => 'workspace.report_center.period.custom'.tr(),
    };

/// Kỳ mặc định khi mở từng báo cáo (web `DEFAULT_PERIOD`).
ReportPeriodChoice defaultPeriodFor(String reportKey) => switch (reportKey) {
      'my-tasks' || 'overdue-upcoming' => ReportPeriodChoice.all,
      'my-progress-log' || 'member-progress' => ReportPeriodChoice.month,
      'revenue-collection' => ReportPeriodChoice.year,
      _ => ReportPeriodChoice.all,
    };

/// Các nút chọn nhanh của một báo cáo: "Tất cả" chỉ có khi kỳ mặc định là tất cả.
List<ReportPeriodChoice> periodChoicesFor(String reportKey) => [
      if (defaultPeriodFor(reportKey) == ReportPeriodChoice.all) ReportPeriodChoice.all,
      ReportPeriodChoice.week,
      ReportPeriodChoice.month,
      ReportPeriodChoice.lastMonth,
      ReportPeriodChoice.quarter,
      ReportPeriodChoice.year,
      ReportPeriodChoice.custom,
    ];

String dayKey(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Ngày đầu và cuối (`YYYY-MM-DD`, giờ máy) của kỳ chứa [today]; tuần bắt đầu thứ Hai. Null với "Tất cả" và "Tuỳ chọn".
({String from, String to})? periodRange(ReportPeriodChoice choice, DateTime today) {
  final y = today.year;
  final m = today.month;
  switch (choice) {
    case ReportPeriodChoice.week:
      final monday = DateTime(y, m, today.day - (today.weekday - 1));
      return (from: dayKey(monday), to: dayKey(DateTime(monday.year, monday.month, monday.day + 6)));
    case ReportPeriodChoice.month:
      return (from: dayKey(DateTime(y, m, 1)), to: dayKey(DateTime(y, m + 1, 0)));
    case ReportPeriodChoice.lastMonth:
      return (from: dayKey(DateTime(y, m - 1, 1)), to: dayKey(DateTime(y, m, 0)));
    case ReportPeriodChoice.quarter:
      final first = m - ((m - 1) % 3);
      return (from: dayKey(DateTime(y, first, 1)), to: dayKey(DateTime(y, first + 3, 0)));
    case ReportPeriodChoice.year:
      return (from: '$y-01-01', to: '$y-12-31');
    case ReportPeriodChoice.all:
    case ReportPeriodChoice.custom:
      return null;
  }
}

const Map<String, String> reportProjectStatusLabels = {
  'planning': 'Lập kế hoạch',
  'active': 'Đang chạy',
  'on_hold': 'Tạm dừng',
  'completed': 'Hoàn thành',
};

const Map<String, String> reportTaskStatusLabels = {
  'todo': 'Chưa làm',
  'in_progress': 'Đang làm',
  'blocked': 'Vướng mắc',
  'review': 'Chờ duyệt',
  'done': 'Hoàn thành',
  'cancelled': 'Đã huỷ',
};

/// Trạng thái form tham số của một báo cáo.
class ReportCenterForm {
  final ReportPeriodChoice preset;
  final String customFrom;
  final String customTo;
  final String projectId;
  final List<String> projectIds;
  final List<String> unitIds;
  final String userId;
  final List<String> statuses;
  final List<String> taskStatuses;
  final List<String> groups;
  final List<String> customerIds;
  final String granularity;

  const ReportCenterForm({
    this.preset = ReportPeriodChoice.all,
    this.customFrom = '',
    this.customTo = '',
    this.projectId = '',
    this.projectIds = const [],
    this.unitIds = const [],
    this.userId = '',
    this.statuses = const [],
    this.taskStatuses = const [],
    this.groups = const [],
    this.customerIds = const [],
    this.granularity = 'month',
  });

  factory ReportCenterForm.initial(String reportKey, [DateTime? today]) {
    final range = periodRange(ReportPeriodChoice.month, today ?? DateTime.now())!;
    return ReportCenterForm(
      preset: defaultPeriodFor(reportKey),
      customFrom: range.from,
      customTo: range.to,
    );
  }

  ReportCenterForm copyWith({
    ReportPeriodChoice? preset,
    String? customFrom,
    String? customTo,
    String? projectId,
    List<String>? projectIds,
    List<String>? unitIds,
    String? userId,
    List<String>? statuses,
    List<String>? taskStatuses,
    List<String>? groups,
    List<String>? customerIds,
    String? granularity,
  }) =>
      ReportCenterForm(
        preset: preset ?? this.preset,
        customFrom: customFrom ?? this.customFrom,
        customTo: customTo ?? this.customTo,
        projectId: projectId ?? this.projectId,
        projectIds: projectIds ?? this.projectIds,
        unitIds: unitIds ?? this.unitIds,
        userId: userId ?? this.userId,
        statuses: statuses ?? this.statuses,
        taskStatuses: taskStatuses ?? this.taskStatuses,
        groups: groups ?? this.groups,
        customerIds: customerIds ?? this.customerIds,
        granularity: granularity ?? this.granularity,
      );

  /// Kỳ đang chọn (null khi "Tất cả" hoặc tuỳ chọn thiếu ngày).
  ({String from, String to})? range([DateTime? today]) {
    if (preset == ReportPeriodChoice.all) return null;
    if (preset == ReportPeriodChoice.custom) {
      if (customFrom.isEmpty && customTo.isEmpty) return null;
      return (from: customFrom, to: customTo);
    }
    return periodRange(preset, today ?? DateTime.now());
  }

  /// Query gửi server: chỉ những tham số báo cáo khai báo ([ReportCenterCatalogItem.params]); danh sách cách nhau dấu phẩy.
  Map<String, String> toQuery(ReportCenterCatalogItem item, [DateTime? today]) {
    String? list(List<String> v) => v.isEmpty ? null : v.join(',');
    final out = <String, String>{};
    void put(String key, String? value) {
      if (value != null && value.isNotEmpty) out[key] = value;
    }

    if (item.uses(ReportParam.period)) {
      final r = range(today);
      put('from', r?.from);
      put('to', r?.to);
    }
    if (item.uses(ReportParam.project)) put('projectId', projectId);
    if (item.uses(ReportParam.projects)) put('projectIds', list(projectIds));
    if (item.uses(ReportParam.unit)) put('unitIds', list(unitIds));
    if (item.uses(ReportParam.person)) put('userId', userId);
    if (item.uses(ReportParam.projectStatus)) put('statuses', list(statuses));
    if (item.uses(ReportParam.taskStatus)) put('taskStatuses', list(taskStatuses));
    if (item.uses(ReportParam.projectType)) put('groups', list(groups));
    if (item.uses(ReportParam.customer)) put('customerIds', list(customerIds));
    if (item.uses(ReportParam.granularity)) put('granularity', granularity);
    return out;
  }

  /// Lỗi chặn chạy báo cáo (chữ hiện cho người dùng) hoặc null khi đủ điều kiện.
  String? validate(ReportCenterCatalogItem item, [DateTime? today]) {
    if (item.required.contains(ReportParam.project) && projectId.isEmpty) {
      return 'workspace.report_center.err.project_required'.tr();
    }
    if (item.uses(ReportParam.period) && preset == ReportPeriodChoice.custom) {
      final from = DateTime.tryParse(customFrom);
      final to = DateTime.tryParse(customTo);
      if (customFrom.isNotEmpty && customTo.isNotEmpty && (from == null || to == null)) {
        return 'workspace.report_center.err.bad_date'.tr();
      }
      if (from != null && to != null) {
        if (to.isBefore(from)) return 'workspace.report_center.err.range_order'.tr();
        if (to.difference(from).inDays > reportCenterMaxRangeDays) {
          return 'workspace.report_center.err.range_max'.tr(args: {'days': reportCenterMaxRangeDays});
        }
      }
    }
    return null;
  }
}

/// ------------------------------------------------------------------ tệp xuất

/// Tên tệp từ `Content-Disposition` (hỗ trợ `filename*=UTF-8''...` và `filename="..."`); không có thì [fallback].
String fileNameFromDisposition(String? header, String fallback) {
  if (header == null || header.isEmpty) return fallback;
  final star = RegExp(r"filename\*\s*=\s*[^']*'[^']*'([^;]+)", caseSensitive: false).firstMatch(header);
  if (star != null) {
    try {
      final decoded = Uri.decodeComponent(star.group(1)!.trim());
      if (decoded.isNotEmpty) return sanitizeFileName(decoded);
    } catch (_) {}
  }
  final plain = RegExp(r'filename\s*=\s*"?([^";]+)"?', caseSensitive: false).firstMatch(header);
  final name = plain?.group(1)?.trim() ?? '';
  return name.isEmpty ? fallback : sanitizeFileName(name);
}

/// Bỏ ký tự đường dẫn khỏi tên tệp để ghi vào thư mục tạm an toàn.
String sanitizeFileName(String name) {
  final cleaned = name.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '_').trim();
  return cleaned.isEmpty ? 'bao-cao' : cleaned;
}

String mimeOfFormat(String format) => switch (format) {
      'pdf' => 'application/pdf',
      'csv' => 'text/csv',
      _ => 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    };

/// ------------------------------------------------------------------ cài đặt của tenant

class ReportCenterSetting {
  final String key;
  final bool enabled;

  /// `default` | `admins`
  final String viewers;

  const ReportCenterSetting({required this.key, this.enabled = true, this.viewers = 'default'});

  factory ReportCenterSetting.fromJson(Map<String, dynamic> json) => ReportCenterSetting(
        key: json['key']?.toString() ?? '',
        enabled: json['enabled'] != false,
        viewers: json['viewers']?.toString() == 'admins' ? 'admins' : 'default',
      );

  ReportCenterSetting copyWith({bool? enabled, String? viewers}) =>
      ReportCenterSetting(key: key, enabled: enabled ?? this.enabled, viewers: viewers ?? this.viewers);

  Map<String, dynamic> toJson() => {'key': key, 'enabled': enabled, 'viewers': viewers};
}

class ReportCenterSettingsView {
  final List<ReportCenterCatalogItem> catalog;
  final List<ReportCenterSetting> settings;
  final bool canEdit;

  const ReportCenterSettingsView({this.catalog = const [], this.settings = const [], this.canEdit = false});

  factory ReportCenterSettingsView.fromJson(dynamic raw) {
    var json = _asMap(raw);
    if (!json.containsKey('settings') && json['data'] is Map) json = _asMap(json['data']);
    List<Map<String, dynamic>> maps(dynamic v) =>
        v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
    return ReportCenterSettingsView(
      catalog: maps(json['catalog']).map(ReportCenterCatalogItem.fromJson).where((e) => e.key.isNotEmpty).toList(),
      settings: maps(json['settings']).map(ReportCenterSetting.fromJson).where((e) => e.key.isNotEmpty).toList(),
      canEdit: json['canEdit'] == true,
    );
  }

  /// Cài đặt của một báo cáo (chưa có bản ghi nghĩa là bật, theo nhóm).
  ReportCenterSetting settingOf(String key) =>
      settings.firstWhere((s) => s.key == key, orElse: () => ReportCenterSetting(key: key));
}

/// Có hiện nút Cài đặt Trung tâm báo cáo không: chỉ quản trị tenant hoặc người giữ `workspace.manage`
/// (server vẫn kiểm lại bằng `canEdit`).
bool canOpenReportCenterSettings({required bool isAdmin, required bool hasManagePermission}) =>
    isAdmin || hasManagePermission;
