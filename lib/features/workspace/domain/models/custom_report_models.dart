import 'package:intl/intl.dart';

/// Báo cáo riêng theo tenant (Dự án & Công việc → Báo cáo), đồng bộ với web
/// `contracts-workspace/custom-reports.ts`, `custom-report-columns.ts`, `custom-report-export.ts`.
///
/// Máy chủ trả một "tài liệu dạng khối" (`kpis`, `table`, `bars`, `text`); app vẽ mọi khối bằng một bộ chung nên
/// báo cáo mới của công ty khác không cần sửa app. Phạm vi dữ liệu (kể cả quyền `workspace.report.all`) và cột
/// "Giá trị hợp đồng" đều do máy chủ quyết định: app chỉ hiển thị đúng những gì nhận được.

/// Các ô lọc ngoài kỳ mà một báo cáo riêng khai báo dùng (`CUSTOM_REPORT_FILTERS`).
class CustomReportFilters {
  static const String project = 'project';
  static const String projectPeriod = 'projectPeriod';
  static const String projectType = 'projectType';
  static const String projectStatus = 'projectStatus';
  static const String person = 'person';
  static const String latestOnly = 'latestOnly';
}

/// `REPORT_NO_GROUP` của contracts-workspace: "Chưa phân loại".
const String customReportNoGroup = '__none__';

/// Nhãn trạng thái dự án dùng cho ô lọc (web `PROJECT_STATUS_LABELS`).
const Map<String, String> customReportProjectStatusLabels = {
  'planning': 'Lập kế hoạch',
  'active': 'Đang chạy',
  'on_hold': 'Tạm dừng',
  'completed': 'Hoàn thành',
  'cancelled': 'Đã huỷ',
};

List<String> _strings(dynamic raw) =>
    raw is List ? raw.map((e) => e?.toString() ?? '').where((e) => e.isNotEmpty).toList() : const [];

String? _optString(dynamic raw) {
  final value = raw?.toString();
  return value == null || value.isEmpty ? null : value;
}

/// Một báo cáo riêng người đang đăng nhập được xem (`CustomReportListItem`).
class CustomReportListItem {
  final String key;
  final String name;
  final String description;
  final List<String> filters;
  final String? periodLabel;
  final String? defaultStatus;

  const CustomReportListItem({
    required this.key,
    required this.name,
    this.description = '',
    this.filters = const [],
    this.periodLabel,
    this.defaultStatus,
  });

  bool uses(String filter) => filters.contains(filter);

  factory CustomReportListItem.fromJson(Map<String, dynamic> json) => CustomReportListItem(
        key: json['key']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        description: json['description']?.toString() ?? '',
        filters: _strings(json['filters']),
        periodLabel: _optString(json['periodLabel']),
        defaultStatus: _optString(json['defaultStatus']),
      );
}

class CustomReportKpi {
  final String label;
  final String value;
  final String? hint;

  /// `default` | `good` | `warn` | `bad`.
  final String tone;

  const CustomReportKpi({required this.label, required this.value, this.hint, this.tone = 'default'});

  factory CustomReportKpi.fromJson(Map<String, dynamic> json) => CustomReportKpi(
        label: json['label']?.toString() ?? '',
        value: json['value']?.toString() ?? '',
        hint: _optString(json['hint']),
        tone: json['tone']?.toString() ?? 'default',
      );
}

class CustomReportColumn {
  final String key;
  final String label;

  /// `text` | `number` | `percent` | `money` | `date`.
  final String format;

  /// `left` | `right` | `center`.
  final String? align;

  /// Độ rộng gợi ý (số ký tự) cho tệp Excel.
  final double? width;

  /// Cột chữ dài: xuống dòng trong ô.
  final bool wrap;

  const CustomReportColumn({
    required this.key,
    required this.label,
    this.format = 'text',
    this.align,
    this.width,
    this.wrap = false,
  });

  factory CustomReportColumn.fromJson(Map<String, dynamic> json) => CustomReportColumn(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        format: json['format']?.toString() ?? 'text',
        align: _optString(json['align']),
        width: (json['width'] as num?)?.toDouble(),
        wrap: json['wrap'] == true,
      );
}

class CustomReportSeries {
  final String name;
  final List<double> values;

  const CustomReportSeries({required this.name, required this.values});

  factory CustomReportSeries.fromJson(Map<String, dynamic> json) => CustomReportSeries(
        name: json['name']?.toString() ?? '',
        values: json['values'] is List
            ? (json['values'] as List).map((e) => e is num ? e.toDouble() : double.tryParse('$e') ?? 0).toList()
            : const [],
      );
}

/// Một khối của tài liệu báo cáo. Loại lạ (máy chủ mới hơn app) bị bỏ qua khi đọc.
sealed class CustomReportBlock {
  final String? title;
  const CustomReportBlock(this.title);

  static CustomReportBlock? fromJson(Map<String, dynamic> json) {
    final title = _optString(json['title']);
    switch (json['type']) {
      case 'kpis':
        return CustomReportKpisBlock(
          title: title,
          screenOnly: json['screenOnly'] == true,
          items: _maps(json['items']).map(CustomReportKpi.fromJson).toList(),
        );
      case 'table':
        return CustomReportTableBlock(
          title: title,
          note: _optString(json['note']),
          columns: _maps(json['columns']).map(CustomReportColumn.fromJson).toList(),
          rows: _maps(json['rows']),
        );
      case 'bars':
        return CustomReportBarsBlock(
          title: title,
          labels: json['labels'] is List ? (json['labels'] as List).map((e) => '$e').toList() : const [],
          series: _maps(json['series']).map(CustomReportSeries.fromJson).toList(),
        );
      case 'text':
        return CustomReportTextBlock(title: title, text: json['text']?.toString() ?? '');
    }
    return null;
  }
}

class CustomReportKpisBlock extends CustomReportBlock {
  final List<CustomReportKpi> items;

  /// Chỉ hiện trên màn hình, không vào tệp Excel.
  final bool screenOnly;

  const CustomReportKpisBlock({String? title, required this.items, this.screenOnly = false}) : super(title);
}

class CustomReportTableBlock extends CustomReportBlock {
  final String? note;
  final List<CustomReportColumn> columns;
  final List<Map<String, dynamic>> rows;

  const CustomReportTableBlock({String? title, this.note, required this.columns, required this.rows}) : super(title);

  CustomReportTableBlock withColumns(List<CustomReportColumn> next) =>
      CustomReportTableBlock(title: title, note: note, columns: next, rows: rows);
}

class CustomReportBarsBlock extends CustomReportBlock {
  final List<String> labels;
  final List<CustomReportSeries> series;

  const CustomReportBarsBlock({String? title, required this.labels, required this.series}) : super(title);
}

class CustomReportTextBlock extends CustomReportBlock {
  final String text;

  const CustomReportTextBlock({String? title, required this.text}) : super(title);
}

List<Map<String, dynamic>> _maps(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

/// Tài liệu báo cáo (`CustomReportDocument`). `subtitle` chứa phần điều kiện, dòng đầu là "Phạm vi: ...".
class CustomReportDocument {
  final String key;
  final String title;
  final String? subtitle;
  final String generatedAt;
  final List<CustomReportBlock> blocks;

  const CustomReportDocument({
    required this.key,
    required this.title,
    this.subtitle,
    this.generatedAt = '',
    required this.blocks,
  });

  factory CustomReportDocument.fromJson(Map<String, dynamic> json) => CustomReportDocument(
        key: json['key']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        subtitle: _optString(json['subtitle']),
        generatedAt: json['generatedAt']?.toString() ?? '',
        blocks: _maps(json['blocks']).map(CustomReportBlock.fromJson).whereType<CustomReportBlock>().toList(),
      );
}

/// Một cột người dùng có thể bật/tắt.
class CustomReportColumnChoice {
  final String key;
  final String label;
  const CustomReportColumnChoice(this.key, this.label);
}

/// Tham số chạy báo cáo (`CustomReportParams`). Ngày `YYYY-MM-DD`; `from`/`to` của kỳ chính là ISO như web.
class CustomReportParams {
  final String? from;
  final String? to;
  final String? projectId;
  final String? group;
  final String? status;
  final String? userId;
  final bool latest;
  final String? projectFrom;
  final String? projectTo;

  const CustomReportParams({
    this.from,
    this.to,
    this.projectId,
    this.group,
    this.status,
    this.userId,
    this.latest = false,
    this.projectFrom,
    this.projectTo,
  });

  /// Query gửi `GET custom-reports/:key`, chỉ gồm tham số có giá trị (giống web).
  Map<String, String> toQuery() {
    final query = <String, String>{};
    void put(String key, String? value) {
      if (value != null && value.isNotEmpty) query[key] = value;
    }

    put('from', from);
    put('to', to);
    put('projectFrom', projectFrom);
    put('projectTo', projectTo);
    put('projectIds', projectId);
    put('groups', group);
    put('statuses', status);
    put('userId', userId);
    if (latest) query['latest'] = '1';
    return query;
  }
}

/// Các hàm thuần của báo cáo riêng (cùng logic với web), tách ra để kiểm thử.
class CustomReportLogic {
  static final NumberFormat _grouped = NumberFormat('#,##0', 'vi');
  static final NumberFormat _decimal = NumberFormat('#,##0.##', 'vi');

  /// Các cột của mọi bảng (gộp theo `key`, giữ thứ tự xuất hiện) — web `columnChoices`.
  static List<CustomReportColumnChoice> columnChoices(CustomReportDocument? doc) {
    final seen = <String, CustomReportColumnChoice>{};
    for (final block in doc?.blocks ?? const <CustomReportBlock>[]) {
      if (block is! CustomReportTableBlock) continue;
      for (final column in block.columns) {
        seen.putIfAbsent(column.key, () => CustomReportColumnChoice(column.key, column.label));
      }
    }
    return seen.values.toList();
  }

  /// Tài liệu chỉ còn các cột đang hiện — web `withVisibleColumns`. Bảng bị tắt hết cột thì giữ nguyên.
  static CustomReportDocument withVisibleColumns(CustomReportDocument doc, Set<String> hidden) {
    if (hidden.isEmpty) return doc;
    return CustomReportDocument(
      key: doc.key,
      title: doc.title,
      subtitle: doc.subtitle,
      generatedAt: doc.generatedAt,
      blocks: doc.blocks.map((block) {
        if (block is! CustomReportTableBlock) return block;
        final columns = block.columns.where((c) => !hidden.contains(c.key)).toList();
        return columns.isEmpty ? block : block.withColumns(columns);
      }).toList(),
    );
  }

  /// Bật/tắt một cột, luôn giữ ít nhất một cột hiện (web `ReportColumnPicker`).
  static Set<String> toggleColumn(Set<String> hidden, String key, List<CustomReportColumnChoice> choices) {
    final next = Set<String>.from(hidden);
    if (next.contains(key)) {
      next.remove(key);
      return next;
    }
    final visible = choices.where((c) => !next.contains(c.key)).length;
    if (visible <= 1) return hidden;
    next.add(key);
    return next;
  }

  /// Giá trị một ô như người đọc thấy — web `formatCustomCell` (màn hình). Tiền/ số theo kiểu `10.000`.
  static String formatCell(dynamic value, String format) {
    if (value == null || value == '') return '';
    if (value is num) {
      if (format == 'percent') return '${value.round()}%';
      if (format == 'money') return _grouped.format(value.round());
      if (format == 'number') return _decimal.format(value);
      return value % 1 == 0 ? value.toInt().toString() : value.toString();
    }
    final text = value.toString();
    if (format == 'date' && RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) {
      final parts = text.substring(0, 10).split('-');
      return '${parts[2]}/${parts[1]}/${parts[0]}';
    }
    return text;
  }

  /// Tên tệp Excel — web `customReportFileName`.
  static String fileName(CustomReportDocument doc, [DateTime? now]) {
    final d = now ?? DateTime.now();
    final stamp = '${d.year}${d.month.toString().padLeft(2, '0')}${d.day.toString().padLeft(2, '0')}';
    var slug = doc.key.replaceAll(RegExp(r'[^a-zA-Z0-9-]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
    if (slug.isEmpty) slug = 'bao-cao';
    return 'bao-cao-$slug-$stamp.xlsx';
  }

  /// Khoá lưu cột đã tắt, riêng từng báo cáo (web dùng `localStorage` cùng tên).
  static String hiddenColumnsStorageKey(String reportKey) => 'ep.workspace.customReport.hiddenColumns.$reportKey';
}
