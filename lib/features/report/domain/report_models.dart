/// Mô hình ứng dụng Báo cáo tuỳ biến (chỉ XEM trên mobile), theo hợp đồng web `contracts-report/report-contracts.ts`.
///
/// Báo cáo chỉ lưu CÁCH LẤY dữ liệu; số liệu luôn do phân hệ nguồn tính lại bằng quyền của người xem.
library;

/// Phân hệ dùng để xếp báo cáo (web `REPORT_CATEGORIES`).
const List<({String key, String label})> reportCategories = [
  (key: 'hrm', label: 'Nhân sự'),
  (key: 'requests', label: 'Đơn từ & Chấm công'),
  (key: 'payroll', label: 'Lương'),
  (key: 'workspace', label: 'Dự án & Công việc'),
  (key: 'finance', label: 'Tài chính'),
  (key: 'inventory', label: 'Kho'),
  (key: 'crm', label: 'CRM'),
  (key: 'maintenance', label: 'Bảo trì'),
];

String reportCategoryLabel(String key) {
  for (final c in reportCategories) {
    if (c.key == key) return c.label;
  }
  return key;
}

/// Nhãn kiểu khối (web `REPORT_BLOCK_KIND_LABELS`).
const Map<String, String> reportBlockKindLabels = {
  'kpi': 'Thẻ số',
  'table': 'Bảng',
  'bar': 'Biểu đồ cột',
  'donut': 'Biểu đồ tròn',
};

/// Kỳ chọn nhanh (web `REPORT_PERIOD_LABELS`). `custom` chỉ dùng khi báo cáo lưu sẵn kỳ tự chọn.
const Map<String, String> reportPeriodLabels = {
  'none': 'Mọi thời gian',
  'today': 'Hôm nay',
  'this_week': 'Tuần này',
  'this_month': 'Tháng này',
  'last_month': 'Tháng trước',
  'this_quarter': 'Quý này',
  'this_year': 'Năm nay',
  'custom': 'Tự chọn',
};

/// Thứ tự kỳ trên mobile (không có trình chọn ngày tự do).
const List<String> reportPeriodChoices = [
  'today',
  'this_week',
  'this_month',
  'last_month',
  'this_quarter',
  'this_year',
  'none',
];

String _str(dynamic v) => v == null ? '' : v.toString();
bool _bool(dynamic v) => v == true || v == 'true';
List<String> _strList(dynamic v) => v is List ? v.map((e) => e.toString()).toList() : const [];

/// Năng lực người xem trong ứng dụng Báo cáo (`GET /api/platform/v1/reports/capabilities`).
class ReportCapabilities {
  final bool canCreate;
  final bool canShare;
  final bool canExport;
  final bool canManage;
  final List<String> sourceModules;

  const ReportCapabilities({
    this.canCreate = false,
    this.canShare = false,
    this.canExport = false,
    this.canManage = false,
    this.sourceModules = const [],
  });

  factory ReportCapabilities.fromJson(Map<String, dynamic> json) => ReportCapabilities(
    canCreate: _bool(json['canCreate']),
    canShare: _bool(json['canShare']),
    canExport: _bool(json['canExport']),
    canManage: _bool(json['canManage']),
    sourceModules: _strList(json['sourceModules']),
  );
}

class ReportSummary {
  final String id;
  final String name;
  final String description;
  final String category;
  final String? ownerId;
  final String ownerName;
  final bool isTemplate;
  final bool mine;
  final bool pinned;
  final List<String> blockKinds;
  final String updatedAt;

  const ReportSummary({
    required this.id,
    required this.name,
    this.description = '',
    this.category = '',
    this.ownerId,
    this.ownerName = '',
    this.isTemplate = false,
    this.mine = false,
    this.pinned = false,
    this.blockKinds = const [],
    this.updatedAt = '',
  });

  /// Nhóm "Được chia sẻ": không phải của tôi, không phải mẫu hệ thống.
  bool get shared => !mine && !isTemplate;

  factory ReportSummary.fromJson(Map<String, dynamic> json) => ReportSummary(
    id: _str(json['id']),
    name: _str(json['name']),
    description: _str(json['description']),
    category: _str(json['category']),
    ownerId: json['ownerId']?.toString(),
    ownerName: _str(json['ownerName']),
    isTemplate: _bool(json['isTemplate']),
    mine: _bool(json['mine']),
    pinned: _bool(json['pinned']),
    blockKinds: _strList(json['blockKinds']),
    updatedAt: _str(json['updatedAt']),
  );

  ReportSummary copyWith({bool? pinned}) => ReportSummary(
    id: id,
    name: name,
    description: description,
    category: category,
    ownerId: ownerId,
    ownerName: ownerName,
    isTemplate: isTemplate,
    mine: mine,
    pinned: pinned ?? this.pinned,
    blockKinds: blockKinds,
    updatedAt: updatedAt,
  );
}

/// Một khối của báo cáo. [query] giữ nguyên dạng JSON máy chủ trả để gửi lại cho nguồn.
class ReportBlock {
  final String id;
  final String title;
  final String kind;
  final String source;
  final Map<String, dynamic> query;
  final String tone;

  const ReportBlock({
    required this.id,
    required this.title,
    required this.kind,
    required this.source,
    this.query = const {},
    this.tone = 'default',
  });

  factory ReportBlock.fromJson(Map<String, dynamic> json) => ReportBlock(
    id: _str(json['id']),
    title: _str(json['title']),
    kind: _str(json['kind']).isEmpty ? 'table' : _str(json['kind']),
    source: _str(json['source']),
    query: json['query'] is Map ? Map<String, dynamic>.from(json['query'] as Map) : const {},
    tone: _str(json['tone']).isEmpty ? 'default' : _str(json['tone']),
  );
}

class ReportDetail {
  final ReportSummary info;
  final List<ReportBlock> blocks;

  /// Kỳ mặc định khi mở báo cáo.
  final String period;
  final String? from;
  final String? to;

  const ReportDetail({required this.info, this.blocks = const [], this.period = 'none', this.from, this.to});

  factory ReportDetail.fromJson(Map<String, dynamic> json) {
    final body = json['body'] is Map ? Map<String, dynamic>.from(json['body'] as Map) : const <String, dynamic>{};
    final blocks = body['blocks'] is List ? body['blocks'] as List : const [];
    final period = _str(body['period']);
    return ReportDetail(
      info: ReportSummary.fromJson(json),
      blocks: [
        for (final b in blocks)
          if (b is Map) ReportBlock.fromJson(Map<String, dynamic>.from(b)),
      ],
      period: reportPeriodLabels.containsKey(period) ? period : 'none',
      from: body['from']?.toString(),
      to: body['to']?.toString(),
    );
  }
}

/// Bộ lọc chung của trang mà nguồn nhận (web `pageFilters`).
class ReportPageFilterSpec {
  final String? period;
  final bool unit;
  final String? person;

  const ReportPageFilterSpec({this.period, this.unit = false, this.person});

  factory ReportPageFilterSpec.fromJson(dynamic json) {
    if (json is! Map) return const ReportPageFilterSpec();
    final period = json['period'];
    final person = json['person'];
    return ReportPageFilterSpec(
      period: period == null || period.toString().isEmpty ? null : period.toString(),
      unit: json['unit'] == true,
      person: person == null || person.toString().isEmpty ? null : person.toString(),
    );
  }
}

class ReportSourceDescriptor {
  final String key;
  final String module;
  final String label;
  final ReportPageFilterSpec pageFilters;

  const ReportSourceDescriptor({
    required this.key,
    required this.module,
    this.label = '',
    this.pageFilters = const ReportPageFilterSpec(),
  });

  factory ReportSourceDescriptor.fromJson(Map<String, dynamic> json) => ReportSourceDescriptor(
    key: _str(json['key']),
    module: _str(json['module']),
    label: _str(json['label']),
    pageFilters: ReportPageFilterSpec.fromJson(json['pageFilters']),
  );
}

class ReportResultColumn {
  final String key;
  final String label;

  /// text | number | money | date | datetime | enum | bool
  final String type;
  final List<({String value, String label})> options;

  const ReportResultColumn({required this.key, required this.label, this.type = 'text', this.options = const []});

  bool get numeric => type == 'number' || type == 'money';

  factory ReportResultColumn.fromJson(Map<String, dynamic> json) {
    final opts = json['options'] is List ? json['options'] as List : const [];
    return ReportResultColumn(
      key: _str(json['key']),
      label: _str(json['label']),
      type: _str(json['type']).isEmpty ? 'text' : _str(json['type']),
      options: [
        for (final o in opts)
          if (o is Map) (value: _str(o['value']), label: _str(o['label'])),
      ],
    );
  }
}

class ReportResult {
  final List<ReportResultColumn> columns;
  final List<List<dynamic>> rows;

  /// Nhiều hơn giới hạn dòng: máy chủ đã cắt.
  final bool truncated;

  /// Phạm vi dữ liệu người xem nhận được, vd "Toàn công ty", "Nhánh: VPĐD miền Nam".
  final String scope;

  const ReportResult({this.columns = const [], this.rows = const [], this.truncated = false, this.scope = ''});

  factory ReportResult.fromJson(Map<String, dynamic> json) {
    final cols = json['columns'] is List ? json['columns'] as List : const [];
    final rows = json['rows'] is List ? json['rows'] as List : const [];
    return ReportResult(
      columns: [
        for (final c in cols)
          if (c is Map) ReportResultColumn.fromJson(Map<String, dynamic>.from(c)),
      ],
      rows: [
        for (final r in rows)
          if (r is List) List<dynamic>.from(r),
      ],
      truncated: _bool(json['truncated']),
      scope: _str(json['scope']),
    );
  }
}

class ReportUnitOption {
  final String id;
  final String name;
  final String? parentId;
  final String path;

  const ReportUnitOption({required this.id, required this.name, this.parentId, this.path = ''});

  factory ReportUnitOption.fromJson(Map<String, dynamic> json) {
    final parent = json['parentId']?.toString();
    return ReportUnitOption(
      id: _str(json['id']),
      name: _str(json['name']),
      parentId: parent == null || parent.isEmpty ? null : parent,
      path: _str(json['path']),
    );
  }
}

/// Danh mục bộ lọc trang (`GET /api/platform/v1/reports/options`). Mobile chỉ dùng đơn vị.
class ReportOptions {
  final List<ReportUnitOption> units;

  const ReportOptions({this.units = const []});

  factory ReportOptions.fromJson(Map<String, dynamic> json) {
    final units = json['units'] is List ? json['units'] as List : const [];
    return ReportOptions(
      units: [
        for (final u in units)
          if (u is Map) ReportUnitOption.fromJson(Map<String, dynamic>.from(u)),
      ],
    );
  }
}

/// Lát biểu đồ: nhãn (cột nhóm đã định dạng) và giá trị chỉ số đầu tiên.
class ReportSlice {
  final String label;
  final double value;
  final String display;

  const ReportSlice({required this.label, required this.value, required this.display});
}
