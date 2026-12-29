import '../../../shared/utils/search_match.dart' show foldSearchText;
import '../data/models/workspace_models.dart';
import 'project_involvement.dart';

/// Tab Danh sách dự án theo cấu hình của người dùng, giống web (`project-list-tabs.ts`, hợp đồng chung
/// `contracts-workspace/project-tab-config.ts`). Cấu hình lưu ở server (`GET/PUT /me/settings/project-tabs`), cùng khoá với
/// web nên tuỳ chỉnh ở app hay web đều thấy ở bên kia: hiện các tab đang bật theo đúng thứ tự, lọc và đếm cùng luật với web.

/// Khoá tuỳ chọn tab trong kho tuỳ chọn riêng của người dùng (web `PROJECT_TABS_SETTING_KEY`).
const String kProjectTabsSettingKey = 'project-tabs';

/// Tab luôn có, dùng khi tab đang chọn không còn (web `DEFAULT_PROJECT_TAB_ID`).
const String kDefaultProjectTabId = 'active';

const List<String> kProjectTabStatuses = ['any', 'open', 'archived', 'planning', 'active', 'on_hold', 'completed', 'cancelled'];
const List<String> _statusOnly = ['planning', 'active', 'on_hold', 'completed', 'cancelled'];

const Map<String, String> kProjectTabRoleLabels = {
  'any': 'Mọi vai trò',
  'manage': 'Bạn quản trị',
  'do': 'Bạn thực hiện',
  'follow': 'Bạn theo dõi',
  'dept': 'Phòng ban bạn',
  'pending': 'Chờ bạn thực hiện',
};

/// Nhãn trạng thái dự án như web (`PROJECT_STATUS_LABELS`).
const Map<String, String> kProjectTabStatusLabels = {
  'any': 'Tất cả',
  'open': 'Đang làm',
  'archived': 'Lưu trữ',
  'planning': 'Lập kế hoạch',
  'active': 'Đang chạy',
  'on_hold': 'Tạm dừng',
  'completed': 'Hoàn thành',
  'cancelled': 'Đã huỷ',
};

const int _maxCustomTabs = 20;
const int _maxTabName = 40;
const int _maxTabIds = 120;
const int _maxTabId = 64;
const int _maxGroups = 5;
const int _maxConditions = 10;
const int _maxValues = 200;
const int _maxText = 100;

/// Kiểu trường điều kiện (web `PROJECT_TAB_FIELDS`).
const Map<String, String> _fieldKinds = {
  'name': 'text',
  'code': 'text',
  'status': 'multi',
  'projectType': 'multi',
  'tag': 'multi',
  'customer': 'multi',
  'orgUnit': 'multi',
  'owner': 'multi',
  'createdBy': 'multi',
  'startDate': 'date',
  'endDate': 'date',
  'createdAt': 'date',
  'updatedAt': 'date',
  'progress': 'number',
  'contractValue': 'number',
  'totalItems': 'number',
  'overdueItems': 'number',
};

/// Một điều kiện của tab tự tạo: chữ (`text`, chứa, bỏ dấu), giá trị (`values`, thuộc một trong), ngày (`from`/`to`
/// YYYY-MM-DD, gồm hai đầu), số (`min`/`max`, gồm hai đầu).
class ProjectTabCondition {
  final String field;
  final String? text;
  final List<String>? values;
  final String? from;
  final String? to;
  final num? min;
  final num? max;

  const ProjectTabCondition({required this.field, this.text, this.values, this.from, this.to, this.min, this.max});

  String? get kind => _fieldKinds[field];

  /// Chưa nhập gì thì không lọc (web `conditionIsEmpty`).
  bool get isEmpty => switch (kind) {
        'text' => (text ?? '').trim().isEmpty,
        'multi' => (values ?? const []).isEmpty,
        'date' => from == null && to == null,
        'number' => min == null && max == null,
        _ => true,
      };
}

/// Tab người dùng tự tạo.
class ProjectTabCustom {
  final String id;
  final String name;
  final String role;
  final String status;
  final List<List<ProjectTabCondition>> groups;

  const ProjectTabCustom({required this.id, required this.name, required this.role, required this.status, this.groups = const []});
}

/// Cấu hình tab của người dùng (web `ProjectTabConfig`).
class ProjectTabConfig {
  final List<String> order;
  final List<String> enabled;
  final List<String> known;
  final List<ProjectTabCustom> custom;

  const ProjectTabConfig({required this.order, required this.enabled, required this.known, required this.custom});

  /// Đọc từ JSON lưu ở server; sai dạng thì `null` (dùng bộ tab mặc định), như web `parseProjectTabConfig`.
  static ProjectTabConfig? parse(dynamic raw) {
    if (raw is! Map) return null;
    final order = raw['order'];
    final enabled = raw['enabled'];
    if (order is! List || enabled is! List) return null;
    List<String> ids(dynamic input) => input is List
        ? input.whereType<String>().where((id) => id.isNotEmpty && id.length <= _maxTabId).take(_maxTabIds).toList()
        : <String>[];
    final custom = <ProjectTabCustom>[];
    final rawCustom = raw['custom'];
    if (rawCustom is List) {
      for (final entry in rawCustom) {
        if (entry is! Map) continue;
        final id = entry['id'];
        final name = entry['name'];
        final role = entry['role'];
        final status = entry['status'];
        if (id is String &&
            id.isNotEmpty &&
            id.length <= _maxTabId &&
            name is String &&
            kProjectRoleFilters.contains(role) &&
            kProjectTabStatuses.contains(status)) {
          custom.add(ProjectTabCustom(
            id: id,
            name: name.length > _maxTabName ? name.substring(0, _maxTabName) : name,
            role: role as String,
            status: status as String,
            groups: parseConditionGroups(entry['groups']),
          ));
        }
      }
    }
    return ProjectTabConfig(
      order: ids(order),
      enabled: ids(enabled),
      known: ids(raw['known']),
      custom: custom.take(_maxCustomTabs).toList(),
    );
  }
}

final RegExp _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');

/// Đọc nhóm điều kiện (web `parseConditionGroups`): bỏ phần hỏng, giới hạn số lượng, bỏ điều kiện / nhóm trống.
List<List<ProjectTabCondition>> parseConditionGroups(dynamic raw) {
  if (raw is! List) return const [];
  final groups = <List<ProjectTabCondition>>[];
  for (final rawGroup in raw.take(_maxGroups)) {
    if (rawGroup is! List) continue;
    final group = <ProjectTabCondition>[];
    for (final item in rawGroup.take(_maxConditions)) {
      if (item is! Map) continue;
      final field = item['field'];
      final kind = field is String ? _fieldKinds[field] : null;
      if (kind == null) continue;
      final text = item['text'];
      final values = item['values'];
      final from = item['from'];
      final to = item['to'];
      final min = item['min'];
      final max = item['max'];
      final condition = ProjectTabCondition(
        field: field as String,
        text: kind == 'text' && text is String ? (text.length > _maxText ? text.substring(0, _maxText) : text) : null,
        values: kind == 'multi' && values is List ? values.whereType<String>().take(_maxValues).toList() : null,
        from: kind == 'date' && from is String && _day.hasMatch(from) ? from : null,
        to: kind == 'date' && to is String && _day.hasMatch(to) ? to : null,
        min: kind == 'number' && min is num && min.isFinite ? min : null,
        max: kind == 'number' && max is num && max.isFinite ? max : null,
      );
      if (!condition.isEmpty) group.add(condition);
    }
    if (group.isNotEmpty) groups.add(group);
  }
  return groups;
}

/// Một tab đã ghép với cấu hình (web `ResolvedProjectTab`).
class ProjectTab {
  final String id;
  final String role;
  final String status;

  /// Tên cố định (tab cũ và tab tự tạo); vắng thì suy từ vai trò và trạng thái.
  final String? label;
  final bool builtin;
  final bool locked;
  final bool defaultOn;
  final List<List<ProjectTabCondition>> groups;
  final bool enabled;

  const ProjectTab({
    required this.id,
    required this.role,
    required this.status,
    this.label,
    this.builtin = true,
    this.locked = false,
    this.defaultOn = false,
    this.groups = const [],
    this.enabled = false,
  });

  ProjectTab withEnabled(bool value) => ProjectTab(
        id: id,
        role: role,
        status: status,
        label: label,
        builtin: builtin,
        locked: locked,
        defaultOn: defaultOn,
        groups: groups,
        enabled: value,
      );

  /// Tên hiện trên tab (web `projectTabLabel`).
  String get title {
    if (label != null && label!.isNotEmpty) return label!;
    final statusText = kProjectTabStatusLabels[status] ?? status;
    if (role == 'any') return statusText;
    final roleText = kProjectTabRoleLabels[role] ?? role;
    if (status == 'any') return roleText;
    return '$roleText - $statusText';
  }
}

ProjectTab _preset(String role, String status, {bool defaultOn = false}) => ProjectTab(
      id: role == 'any' ? 'status.$status' : (status == 'any' ? role : '$role.$status'),
      role: role,
      status: status,
      defaultOn: defaultOn,
    );

/// Bộ tab có sẵn, đúng thứ tự và id của web (`PROJECT_TAB_PRESETS`).
final List<ProjectTab> kProjectTabPresets = [
  const ProjectTab(id: 'active', role: 'any', status: 'open', label: 'Đang làm', defaultOn: true),
  const ProjectTab(id: 'archived', role: 'any', status: 'archived', label: 'Lưu trữ', defaultOn: true),
  const ProjectTab(id: 'all', role: 'any', status: 'any', label: 'Tất cả', defaultOn: true, locked: true),
  for (final status in _statusOnly) _preset('any', status),
  _preset('manage', 'any', defaultOn: true),
  _preset('do', 'any', defaultOn: true),
  _preset('follow', 'any'),
  _preset('dept', 'any'),
  _preset('pending', 'any'),
  for (final role in const ['manage', 'do', 'follow', 'dept'])
    for (final status in _statusOnly) _preset(role, status),
];

/// Ghép cấu hình đã lưu với bộ tab có sẵn (web `resolveProjectTabs`): bỏ id lạ / trùng, tab có sẵn mới (chưa có trong
/// `known`) nối cuối theo mặc định, tab cố định luôn bật. Không có cấu hình thì dùng bộ gọn mặc định.
List<ProjectTab> resolveProjectTabs(ProjectTabConfig? config) {
  final presetIds = {for (final p in kProjectTabPresets) p.id};
  final saved = config ??
      ProjectTabConfig(
        order: [for (final p in kProjectTabPresets) p.id],
        enabled: [for (final p in kProjectTabPresets) if (p.defaultOn || p.locked) p.id],
        known: [for (final p in kProjectTabPresets) p.id],
        custom: const [],
      );
  final defs = <String, ProjectTab>{for (final p in kProjectTabPresets) p.id: p};
  final seenCustom = <String>{};
  for (final entry in saved.custom) {
    if (entry.id.isEmpty || presetIds.contains(entry.id) || !seenCustom.add(entry.id) || entry.name.trim().isEmpty) continue;
    defs[entry.id] = ProjectTab(
      id: entry.id,
      role: entry.role,
      status: entry.status,
      label: entry.name,
      builtin: false,
      groups: entry.groups,
    );
  }
  final order = <String>[];
  final seen = <String>{};
  for (final id in saved.order) {
    if (defs.containsKey(id) && seen.add(id)) order.add(id);
  }
  for (final id in defs.keys) {
    if (seen.add(id)) order.add(id);
  }
  final known = saved.known.toSet();
  final enabled = saved.enabled.where(defs.containsKey).toSet();
  for (final p in kProjectTabPresets) {
    if (!known.contains(p.id) && p.defaultOn) enabled.add(p.id);
    if (p.locked) enabled.add(p.id);
  }
  return [for (final id in order) defs[id]!.withEnabled(enabled.contains(id))];
}

/// Dữ liệu về người xem để xét tab (web `ProjectTabContext`). `load` / `unitIds` là `null` khi chưa tải.
class ProjectTabViewer {
  final String? userId;
  final Map<String, ProjectWorkLoad>? load;
  final Set<String>? unitIds;

  /// Đơn vị đã chọn trong điều kiện "Phòng ban phụ trách" kèm đơn vị con; vắng thì so đúng đơn vị đã chọn.
  final Set<String> Function(List<String> ids)? expandUnits;

  const ProjectTabViewer({this.userId, this.load, this.unitIds, this.expandUnits});

  /// Bản nhớ kết quả mở rộng phòng ban theo bộ đã chọn, cho một lượt lọc / đếm.
  ProjectTabViewer memoized() {
    final expand = expandUnits;
    if (expand == null) return this;
    final cache = <String, Set<String>>{};
    return ProjectTabViewer(
      userId: userId,
      load: load,
      unitIds: unitIds,
      expandUnits: (ids) => cache.putIfAbsent(ids.join('\u0000'), () => expand(ids)),
    );
  }
}

/// Dữ liệu người xem đã đủ để tính tab với vai trò này chưa (web `tabReady`).
bool projectTabReady(String role, ProjectTabViewer viewer) {
  if (role == 'dept') return viewer.unitIds != null;
  if (role == 'pending') return viewer.load != null;
  return true;
}

bool matchesTabStatus(ProjectItem project, String status) => switch (status) {
      'any' => true,
      'open' => project.archivedAt == null,
      'archived' => project.archivedAt != null,
      _ => project.status == status,
    };

String _fold(String? value) => foldSearchText(value ?? '').replaceAll(RegExp(r'\s+'), ' ').trim();

String _two(int n) => n.toString().padLeft(2, '0');
String? _dayOf(DateTime? value) {
  if (value == null) return null;
  final local = value.isUtc ? value.toLocal() : value;
  return '${local.year.toString().padLeft(4, '0')}-${_two(local.month)}-${_two(local.day)}';
}

List<String> _valuesOf(ProjectItem p, String field) {
  String? one(String? v) => v == null || v.isEmpty ? null : v;
  final value = switch (field) {
    'status' => p.status,
    'projectType' => one(p.projectType),
    'customer' => one(p.customerId),
    'orgUnit' => one(p.orgUnitId),
    'owner' => one(p.ownerUserId),
    'createdBy' => one(p.createdBy),
    _ => null,
  };
  if (field == 'tag') return p.tagIds;
  return value == null ? const [] : [value];
}

DateTime? _dateOf(ProjectItem p, String field) => switch (field) {
      'startDate' => p.startDate,
      'endDate' => p.endDate,
      'createdAt' => p.createdAt,
      'updatedAt' => p.updatedAt,
      _ => null,
    };

num? _numberOf(ProjectItem p, String field) => switch (field) {
      'progress' => p.progressPercent,
      'contractValue' => p.contractValue,
      'totalItems' => p.totalItems,
      'overdueItems' => p.overdueItems,
      _ => null,
    };

/// Một điều kiện (web `matchesCondition`).
bool matchesCondition(ProjectItem p, ProjectTabCondition c, ProjectTabViewer viewer) {
  if (c.kind == null || c.isEmpty) return true;
  switch (c.kind) {
    case 'text':
      return _fold(c.field == 'code' ? p.code : p.name).contains(_fold(c.text));
    case 'multi':
      final selected = c.values ?? const <String>[];
      final wanted = c.field == 'orgUnit' && viewer.expandUnits != null ? viewer.expandUnits!(selected) : selected.toSet();
      return _valuesOf(p, c.field).any(wanted.contains);
    case 'date':
      final day = _dayOf(_dateOf(p, c.field));
      if (day == null) return false;
      if (c.from != null && day.compareTo(c.from!) < 0) return false;
      if (c.to != null && day.compareTo(c.to!) > 0) return false;
      return true;
    case 'number':
      final value = _numberOf(p, c.field);
      if (value == null) return false;
      if (c.min != null && value < c.min!) return false;
      if (c.max != null && value > c.max!) return false;
      return true;
  }
  return true;
}

/// Thoả một nhóm là đủ; trong nhóm phải thoả mọi điều kiện; không có nhóm thì mọi dự án đều thoả (web `matchesGroups`).
bool matchesConditionGroups(ProjectItem p, List<List<ProjectTabCondition>> groups, ProjectTabViewer viewer) {
  final active = [
    for (final g in groups)
      if (g.any((c) => !c.isEmpty)) g.where((c) => !c.isEmpty).toList(),
  ];
  if (active.isEmpty) return true;
  return active.any((g) => g.every((c) => matchesCondition(p, c, viewer)));
}

/// Dự án có thuộc tab không: trạng thái, vai trò của người xem, bộ lọc điều kiện (web `matchesProjectTab`).
bool matchesProjectTab(ProjectItem p, ProjectTab tab, ProjectTabViewer viewer) {
  if (!matchesTabStatus(p, tab.status)) return false;
  if (tab.role != 'any' &&
      !matchesProjectRole(p, tab.role, userId: viewer.userId, load: viewer.load, unitIds: viewer.unitIds)) {
    return false;
  }
  return matchesConditionGroups(p, tab.groups, viewer);
}

/// Số dự án của từng tab; tab chưa đủ dữ liệu người xem không có trong kết quả (web `countProjectTabs`).
Map<String, int> countProjectTabs(List<ProjectTab> tabs, List<ProjectItem> projects, ProjectTabViewer viewer) {
  final memo = viewer.memoized();
  final ready = tabs.where((t) => projectTabReady(t.role, viewer)).toList();
  final counts = {for (final t in ready) t.id: 0};
  for (final p in projects) {
    for (final t in ready) {
      if (matchesProjectTab(p, t, memo)) counts[t.id] = counts[t.id]! + 1;
    }
  }
  return counts;
}

// ---------------------------------------------------------------------------------------------------------------------
// Tuỳ chỉnh tab trên app (như web `project-tabs-dialog` + các hàm sửa của `project-list-tabs.ts`): thêm tab là ghim và lưu
// ngay (1Office), bật / tắt, đổi thứ tự, sửa, xoá tab tự tạo. Lưu cùng khoá `project-tabs` với web nên hai bên đồng bộ.

/// Một trường điều kiện (web `PROJECT_TAB_FIELDS`): nhãn, kiểu, nguồn lựa chọn (trường `multi`), chữ toán tử.
class ProjectTabFieldDef {
  final String key;
  final String label;
  final String kind;
  final String? source;
  final String op;
  const ProjectTabFieldDef(this.key, this.label, this.kind, this.op, {this.source});
}

const List<ProjectTabFieldDef> kProjectTabFields = [
  ProjectTabFieldDef('name', 'Tên dự án', 'text', 'chứa'),
  ProjectTabFieldDef('code', 'Mã dự án', 'text', 'chứa'),
  ProjectTabFieldDef('status', 'Trạng thái', 'multi', 'thuộc', source: 'status'),
  ProjectTabFieldDef('projectType', 'Nhóm dự án', 'multi', 'thuộc', source: 'type'),
  ProjectTabFieldDef('tag', 'Nhãn', 'multi', 'có một trong', source: 'tag'),
  ProjectTabFieldDef('customer', 'Khách hàng', 'multi', 'thuộc', source: 'customer'),
  ProjectTabFieldDef('orgUnit', 'Phòng ban phụ trách', 'multi', 'thuộc', source: 'unit'),
  ProjectTabFieldDef('owner', 'Chủ nhiệm', 'multi', 'thuộc', source: 'person'),
  ProjectTabFieldDef('createdBy', 'Người tạo', 'multi', 'thuộc', source: 'person'),
  ProjectTabFieldDef('startDate', 'Bắt đầu', 'date', 'trong khoảng'),
  ProjectTabFieldDef('endDate', 'Kết thúc', 'date', 'trong khoảng'),
  ProjectTabFieldDef('createdAt', 'Ngày tạo', 'date', 'trong khoảng'),
  ProjectTabFieldDef('updatedAt', 'Ngày cập nhật', 'date', 'trong khoảng'),
  ProjectTabFieldDef('progress', 'Tiến độ (%)', 'number', 'trong khoảng'),
  ProjectTabFieldDef('contractValue', 'Giá trị hợp đồng', 'number', 'trong khoảng'),
  ProjectTabFieldDef('totalItems', 'Số công việc', 'number', 'trong khoảng'),
  ProjectTabFieldDef('overdueItems', 'Việc quá hạn', 'number', 'trong khoảng'),
];

ProjectTabFieldDef? projectTabField(String key) => kProjectTabFields.where((f) => f.key == key).firstOrNull;

const int kMaxCustomProjectTabs = _maxCustomTabs;
const int kMaxCustomTabName = _maxTabName;
const int kMaxTabGroups = _maxGroups;
const int kMaxTabConditions = _maxConditions;

/// Lựa chọn của trường `multi` (giá trị lưu + nhãn hiện).
class ProjectTabOption {
  final String value;
  final String label;
  const ProjectTabOption(this.value, this.label);
}

extension ProjectTabConditionJson on ProjectTabCondition {
  /// Dạng JSON như web (chỉ khoá đúng kiểu trường).
  Map<String, dynamic> toJson() => {
        'field': field,
        if (kind == 'text' && text != null) 'text': text,
        if (kind == 'multi' && values != null) 'values': values,
        if (kind == 'date' && from != null) 'from': from,
        if (kind == 'date' && to != null) 'to': to,
        if (kind == 'number' && min != null) 'min': min,
        if (kind == 'number' && max != null) 'max': max,
      };
}

/// Bỏ điều kiện trống và nhóm trống (web `compactGroups`).
List<List<ProjectTabCondition>> compactConditionGroups(List<List<ProjectTabCondition>> groups) => [
      for (final g in groups)
        if (g.any((c) => !c.isEmpty)) [for (final c in g) if (!c.isEmpty) c],
    ];

/// Số điều kiện đang có hiệu lực (web `conditionCount`).
int conditionCount(List<List<ProjectTabCondition>> groups) =>
    compactConditionGroups(groups).fold(0, (sum, g) => sum + g.length);

/// Lỗi của bộ điều kiện, hoặc null (web `validateConditionGroups`).
String? validateConditionGroups(List<List<ProjectTabCondition>> groups) {
  if (groups.length > _maxGroups) return 'Tối đa $_maxGroups nhóm điều kiện.';
  for (final g in groups) {
    if (g.length > _maxConditions) return 'Mỗi nhóm tối đa $_maxConditions điều kiện.';
    for (final c in g) {
      final f = projectTabField(c.field);
      if (f == null) return 'Có điều kiện không hợp lệ.';
      if (f.kind == 'date' && c.from != null && c.to != null && c.from!.compareTo(c.to!) > 0) {
        return '${f.label}: ngày bắt đầu khoảng phải trước ngày kết thúc.';
      }
      if (f.kind == 'number' && c.min != null && c.max != null && c.min! > c.max!) {
        return '${f.label}: giá trị nhỏ nhất phải không lớn hơn giá trị lớn nhất.';
      }
    }
  }
  return null;
}

String _groupsKey(List<List<ProjectTabCondition>> groups) =>
    compactConditionGroups(groups).map((g) => g.map((c) => c.toJson().toString()).join('&')).join('|');

extension ProjectTabConfigJson on ProjectTabConfig {
  /// Dạng JSON lưu lên server (`PUT /me/settings/project-tabs`, thân `{ value }`), đúng dạng web đọc.
  Map<String, dynamic> toJson() => {
        'order': order,
        'enabled': enabled,
        'known': known,
        'custom': [
          for (final c in custom)
            {
              'id': c.id,
              'name': c.name,
              'role': c.role,
              'status': c.status,
              if (compactConditionGroups(c.groups).isNotEmpty)
                'groups': [
                  for (final g in compactConditionGroups(c.groups)) [for (final x in g) x.toJson()],
                ],
            },
        ],
      };
}

/// Cấu hình để lưu từ danh sách tab đã chỉnh (web `configFromTabs`).
ProjectTabConfig configFromTabs(List<ProjectTab> tabs) => ProjectTabConfig(
      order: [for (final t in tabs) t.id],
      enabled: [for (final t in tabs) if (t.enabled) t.id],
      known: [for (final p in kProjectTabPresets) p.id],
      custom: [
        for (final t in tabs)
          if (!t.builtin)
            ProjectTabCustom(
              id: t.id,
              name: t.label ?? '',
              role: t.role,
              status: t.status,
              groups: compactConditionGroups(t.groups),
            ),
      ],
    );

/// Bật / tắt (ghim / bỏ ghim) một tab; tab cố định không đổi (web `toggleTab`).
List<ProjectTab> toggleTab(List<ProjectTab> tabs, String id) =>
    [for (final t in tabs) t.id == id && !t.locked ? t.withEnabled(!t.enabled) : t];

/// Kéo thả trong danh sách (chỉ số kiểu `ReorderableListView`: `newIndex` tính trước khi bỏ phần tử cũ).
List<ProjectTab> reorderTab(List<ProjectTab> tabs, int oldIndex, int newIndex) {
  if (oldIndex < 0 || oldIndex >= tabs.length) return List.of(tabs);
  final next = List.of(tabs);
  final moved = next.removeAt(oldIndex);
  var target = newIndex > oldIndex ? newIndex - 1 : newIndex;
  target = target.clamp(0, next.length);
  next.insert(target, moved);
  return next;
}

/// Đẩy tab lên (-1) hoặc xuống (1) một bậc (web `shiftTab`).
List<ProjectTab> shiftTab(List<ProjectTab> tabs, String id, int direction) {
  final i = tabs.indexWhere((t) => t.id == id);
  final j = i + direction;
  if (i < 0 || j < 0 || j >= tabs.length) return List.of(tabs);
  final next = List.of(tabs);
  next[i] = tabs[j];
  next[j] = tabs[i];
  return next;
}

/// Dữ liệu form thêm / sửa tab tự tạo.
class CustomTabInput {
  final String name;
  final String role;
  final String status;
  final List<List<ProjectTabCondition>> groups;
  const CustomTabInput({required this.name, required this.role, required this.status, this.groups = const []});
}

/// Tên gợi ý khi chưa gõ tên (web `suggestTabName`).
String suggestTabName(String role, String status) => ProjectTab(id: '', role: role, status: status).title;

/// Lỗi (tiếng Việt) của tab tự tạo, hoặc null nếu hợp lệ (web `validateCustomTab`). [exceptId]: tab đang sửa.
String? validateCustomTab(CustomTabInput input, List<ProjectTab> tabs, {String? exceptId}) {
  final name = input.name.trim();
  if (name.isEmpty) return 'Nhập tên tab.';
  if (name.length > _maxTabName) return 'Tên tab tối đa $_maxTabName ký tự.';
  if (!kProjectRoleFilters.contains(input.role) || !kProjectTabStatuses.contains(input.status)) {
    return 'Chọn vai trò và trạng thái cho tab.';
  }
  final conditionProblem = validateConditionGroups(input.groups);
  if (conditionProblem != null) return conditionProblem;
  if (input.role == 'any' && input.status == 'any' && compactConditionGroups(input.groups).isEmpty) {
    return 'Tab này trùng với "Tất cả": hãy chọn vai trò, trạng thái hoặc thêm điều kiện.';
  }
  final customCount = tabs.where((t) => !t.builtin && t.id != exceptId).length;
  if (exceptId == null && customCount >= _maxCustomTabs) return 'Tối đa $_maxCustomTabs tab tự tạo.';
  return null;
}

/// Id mới cho tab tự tạo, không trùng tab đang có (web `newCustomTabId`).
String newCustomTabId(List<ProjectTab> tabs, {int? seed}) {
  final taken = {for (final t in tabs) t.id};
  final base = 'custom-${(seed ?? DateTime.now().millisecondsSinceEpoch).toRadixString(36)}';
  var id = base;
  var counter = 0;
  while (taken.contains(id)) {
    counter += 1;
    id = '$base-$counter';
  }
  return id;
}

ProjectTab _customTab(String id, CustomTabInput input, {required bool enabled}) => ProjectTab(
      id: id,
      role: input.role,
      status: input.status,
      label: input.name.trim(),
      builtin: false,
      groups: compactConditionGroups(input.groups),
      enabled: enabled,
    );

/// Thêm tab tự tạo và ghim luôn: đang bật, ngay sau tab đang bật cuối cùng (web `addCustomTab`, như 1Office).
List<ProjectTab> addCustomTab(List<ProjectTab> tabs, CustomTabInput input, String id) {
  final lastEnabled = tabs.lastIndexWhere((t) => t.enabled);
  return [
    ...tabs.take(lastEnabled + 1),
    _customTab(id, input, enabled: true),
    ...tabs.skip(lastEnabled + 1),
  ];
}

/// Sửa tab tự tạo (tên, vai trò, trạng thái, điều kiện); giữ trạng thái ghim (web `updateCustomTab`).
List<ProjectTab> updateCustomTab(List<ProjectTab> tabs, String id, CustomTabInput input) =>
    [for (final t in tabs) t.id == id && !t.builtin ? _customTab(id, input, enabled: t.enabled) : t];

/// Xoá tab tự tạo; tab có sẵn chỉ tắt được (web `removeCustomTab`).
List<ProjectTab> removeCustomTab(List<ProjectTab> tabs, String id) => [for (final t in tabs) if (t.id != id || t.builtin) t];

/// Hai danh sách có cùng nội dung, thứ tự, trạng thái ghim (web `sameTabs`).
bool sameTabs(List<ProjectTab> a, List<ProjectTab> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    final x = a[i];
    final y = b[i];
    if (x.id != y.id ||
        x.enabled != y.enabled ||
        x.role != y.role ||
        x.status != y.status ||
        x.label != y.label ||
        _groupsKey(x.groups) != _groupsKey(y.groups)) {
      return false;
    }
  }
  return true;
}

/// Tab có thể chứa dự án đã lưu trữ (mọi trạng thái trừ "Đang làm"): cần danh sách lưu trữ mới lọc / đếm đủ.
bool projectTabNeedsArchived(ProjectTab tab) => tab.status != 'open';

/// Tab chỉ theo trạng thái (mọi vai trò, không điều kiện): đếm được bằng tổng của máy chủ, khỏi tải cả danh sách lưu trữ.
bool projectTabCountableByServer(ProjectTab tab) =>
    tab.role == 'any' && compactConditionGroups(tab.groups).isEmpty && tab.status != 'open';

/// Số dự án của từng tab khi CHƯA tải dự án lưu trữ (chỉ có danh sách đang làm `openProjects`):
/// - tab "Đang làm" (trạng thái `open`): đếm trên danh sách đang làm (đủ);
/// - tab chỉ theo trạng thái: số đang làm khớp + tổng lưu trữ của máy chủ (`archivedTotals`: khoá `''` là mọi trạng thái,
///   còn lại theo trạng thái); thiếu tổng thì chưa có số;
/// - tab khác (vai trò / điều kiện có thể gồm dự án lưu trữ): chưa có số tới khi tải danh sách lưu trữ.
Map<String, int> countProjectTabsWithoutArchived(
  List<ProjectTab> tabs,
  List<ProjectItem> openProjects,
  ProjectTabViewer viewer,
  Map<String, int> archivedTotals,
) {
  final openTabs = tabs.where((t) => !projectTabNeedsArchived(t)).toList();
  final out = countProjectTabs(openTabs, openProjects, viewer);
  for (final t in tabs) {
    if (!projectTabCountableByServer(t)) continue;
    final key = t.status == 'any' || t.status == 'archived' ? '' : t.status;
    final archived = archivedTotals[key];
    if (archived == null) continue;
    final open = t.status == 'archived'
        ? 0
        : t.status == 'any'
            ? openProjects.length
            : openProjects.where((p) => p.status == t.status).length;
    out[t.id] = open + archived;
  }
  return out;
}
