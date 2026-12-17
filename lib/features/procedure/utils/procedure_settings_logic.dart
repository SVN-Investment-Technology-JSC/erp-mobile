import '../data/models/procedure_models.dart';

/// Logic thuần của cài đặt module Quy trình (khớp `group-catalog-editor.tsx`, `approval-exception-model.ts` của web).

/// Chủ thể một ngoại lệ duyệt: chức danh hoặc người dùng trong sơ đồ tổ chức.
class ProcedureSubjectOption {
  final String type; // 'position' | 'user'
  final String id;
  final String label;
  final String description;

  const ProcedureSubjectOption({required this.type, required this.id, required this.label, required this.description});

  String get key => '$type:$id';
}

class ProcedureGroupOptionItem {
  final String code;
  final String label;
  final int sortOrder;
  final bool isActive;

  const ProcedureGroupOptionItem({required this.code, required this.label, this.sortOrder = 0, this.isActive = true});

  ProcedureGroupOptionItem copyWith({String? label, bool? isActive, int? sortOrder}) => ProcedureGroupOptionItem(
        code: code,
        label: label ?? this.label,
        sortOrder: sortOrder ?? this.sortOrder,
        isActive: isActive ?? this.isActive,
      );

  Map<String, dynamic> toJson() => {'code': code, 'label': label, 'sortOrder': sortOrder, 'isActive': isActive};
}

/// Danh mục nhóm quy trình (`catalog.group`); mã không đổi để các bản đã công bố vẫn truy vết được.
class ProcedureGroupCatalogDraft {
  final List<ProcedureGroupOptionItem> options;
  final bool autoAssignEnabled;

  const ProcedureGroupCatalogDraft({this.options = const [], this.autoAssignEnabled = false});

  factory ProcedureGroupCatalogDraft.empty() => const ProcedureGroupCatalogDraft();

  factory ProcedureGroupCatalogDraft.fromJson(Map<String, dynamic> json) {
    final raw = json['options'];
    final options = raw is List
        ? raw
            .whereType<Map>()
            .map((e) => ProcedureGroupOptionItem(
                  code: (e['code'] ?? '').toString(),
                  label: (e['label'] ?? '').toString(),
                  sortOrder: (e['sortOrder'] as num?)?.toInt() ?? 0,
                  isActive: e['isActive'] != false,
                ))
            .toList()
        : <ProcedureGroupOptionItem>[];
    return ProcedureGroupCatalogDraft(options: options, autoAssignEnabled: json['autoAssignEnabled'] == true);
  }

  Map<String, dynamic> toJson() => {
        'options': [for (var i = 0; i < options.length; i++) options[i].copyWith(sortOrder: i + 1).toJson()],
        'autoAssignEnabled': autoAssignEnabled,
      };

  ProcedureGroupCatalogDraft copyWith({List<ProcedureGroupOptionItem>? options, bool? autoAssignEnabled}) =>
      ProcedureGroupCatalogDraft(options: options ?? this.options, autoAssignEnabled: autoAssignEnabled ?? this.autoAssignEnabled);

  /// Báo lỗi khi tên nhóm trống hoặc trùng (so không phân biệt hoa thường, bỏ dấu cách thừa).
  String? validateNew(String label) {
    final name = label.trim();
    if (name.isEmpty) return 'Nhập tên nhóm quy trình.';
    if (options.any((o) => o.label.trim().toLowerCase() == name.toLowerCase())) return 'Tên nhóm đã tồn tại.';
    return null;
  }

  ProcedureGroupCatalogDraft withAdded(String label) {
    final name = label.trim();
    final stem = ProcedureSettingsLogic.toCode(name).isEmpty ? 'nhom' : ProcedureSettingsLogic.toCode(name);
    final taken = options.map((o) => o.code).toSet();
    var code = stem;
    var suffix = 2;
    while (taken.contains(code)) {
      code = '$stem-${suffix++}';
    }
    return copyWith(options: [...options, ProcedureGroupOptionItem(code: code, label: name, sortOrder: options.length + 1)]);
  }

  ProcedureGroupCatalogDraft withLabel(int index, String label) =>
      copyWith(options: [for (var i = 0; i < options.length; i++) i == index ? options[i].copyWith(label: label) : options[i]]);

  ProcedureGroupCatalogDraft withActive(int index, bool active) =>
      copyWith(options: [for (var i = 0; i < options.length; i++) i == index ? options[i].copyWith(isActive: active) : options[i]]);

  ProcedureGroupCatalogDraft withoutIndex(int index) =>
      copyWith(options: [for (var i = 0; i < options.length; i++) if (i != index) options[i]]);
}

class ProcedureExceptionItem {
  final String id;
  final String name;
  final String role; // 'R' | 'A' | 'C'
  final String subjectType;
  final String subjectId;
  final String subjectLabel;
  final bool isActive;
  final int sortOrder;
  final String? description;

  const ProcedureExceptionItem({
    required this.id,
    required this.name,
    required this.role,
    required this.subjectType,
    required this.subjectId,
    required this.subjectLabel,
    this.isActive = true,
    this.sortOrder = 0,
    this.description,
  });

  ProcedureExceptionItem copyWith({String? name, String? role, bool? isActive, int? sortOrder, ProcedureSubjectOption? subject}) =>
      ProcedureExceptionItem(
        id: id,
        name: name ?? this.name,
        role: role ?? this.role,
        subjectType: subject?.type ?? subjectType,
        subjectId: subject?.id ?? subjectId,
        subjectLabel: subject?.label ?? subjectLabel,
        isActive: isActive ?? this.isActive,
        sortOrder: sortOrder ?? this.sortOrder,
        description: description,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if ((description ?? '').isNotEmpty) 'description': description,
        'role': role,
        'subject': {'subjectType': subjectType, 'subjectId': subjectId, 'subjectLabel': subjectLabel},
        'isActive': isActive,
        'sortOrder': sortOrder,
      };
}

/// Danh mục duyệt ngoại lệ (`approval.exceptions`).
class ProcedureExceptionCatalogDraft {
  final List<ProcedureExceptionItem> items;

  const ProcedureExceptionCatalogDraft({this.items = const []});

  factory ProcedureExceptionCatalogDraft.empty() => const ProcedureExceptionCatalogDraft();

  factory ProcedureExceptionCatalogDraft.fromJson(Map<String, dynamic> json) {
    final raw = json['items'];
    final items = raw is List
        ? raw.whereType<Map>().map((e) {
            final subject = e['subject'] is Map ? Map<String, dynamic>.from(e['subject'] as Map) : <String, dynamic>{};
            return ProcedureExceptionItem(
              id: (e['id'] ?? '').toString(),
              name: (e['name'] ?? '').toString(),
              description: e['description']?.toString(),
              role: (e['role'] ?? 'R').toString(),
              subjectType: (subject['subjectType'] ?? 'user').toString(),
              subjectId: (subject['subjectId'] ?? '').toString(),
              subjectLabel: (subject['subjectLabel'] ?? '').toString(),
              isActive: e['isActive'] != false,
              sortOrder: (e['sortOrder'] as num?)?.toInt() ?? 0,
            );
          }).toList()
        : <ProcedureExceptionItem>[];
    return ProcedureExceptionCatalogDraft(items: items);
  }

  Map<String, dynamic> toJson() => {
        'items': [for (var i = 0; i < items.length; i++) items[i].copyWith(sortOrder: i + 1).toJson()],
      };

  /// Báo lỗi biểu mẫu thêm ngoại lệ (cùng câu chữ với web `validateNewException`).
  String? validateNew({required String name, String? role, String? subjectKey}) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'Nhập tên ngoại lệ.';
    if (items.any((i) => i.name.trim().toLowerCase() == trimmed.toLowerCase())) return 'Tên ngoại lệ đã tồn tại.';
    if (role == null || role.isEmpty) return 'Chọn vai của ngoại lệ.';
    if (subjectKey == null || subjectKey.isEmpty) return 'Chọn chức danh hoặc người dùng.';
    return null;
  }

  ProcedureExceptionCatalogDraft withAdded(ProcedureExceptionItem item) => ProcedureExceptionCatalogDraft(items: [...items, item]);

  ProcedureExceptionCatalogDraft _map(int index, ProcedureExceptionItem Function(ProcedureExceptionItem) f) =>
      ProcedureExceptionCatalogDraft(items: [for (var i = 0; i < items.length; i++) i == index ? f(items[i]) : items[i]]);

  ProcedureExceptionCatalogDraft withName(int index, String name) => _map(index, (e) => e.copyWith(name: name));
  ProcedureExceptionCatalogDraft withRole(int index, String role) => _map(index, (e) => e.copyWith(role: role));
  ProcedureExceptionCatalogDraft withActive(int index, bool active) => _map(index, (e) => e.copyWith(isActive: active));
  ProcedureExceptionCatalogDraft withSubject(int index, ProcedureSubjectOption subject) => _map(index, (e) => e.copyWith(subject: subject));

  ProcedureExceptionCatalogDraft withoutIndex(int index) =>
      ProcedureExceptionCatalogDraft(items: [for (var i = 0; i < items.length; i++) if (i != index) items[i]]);

  /// Đổi chỗ với mục kề; ngoài biên thì giữ nguyên.
  ProcedureExceptionCatalogDraft moved(int index, int direction) {
    final target = index + direction;
    if (index < 0 || index >= items.length || target < 0 || target >= items.length) return this;
    final next = [...items];
    final item = next.removeAt(index);
    next.insert(target, item);
    return ProcedureExceptionCatalogDraft(items: next);
  }
}

class ProcedureSettingsLogic {
  const ProcedureSettingsLogic._();

  /// Vai được phép trong ngoại lệ (web `EXCEPTION_ROLE_OPTIONS`).
  static const List<({String value, String label})> exceptionRoles = [
    (value: 'R', label: 'R — Thực hiện'),
    (value: 'A', label: 'A — Phê duyệt'),
    (value: 'C', label: 'C — Kiểm soát'),
  ];

  /// Mã nhóm từ tên: bỏ dấu, chữ thường, chỉ giữ chữ số và chữ cái nối bằng gạch ngang (web `toCode`).
  static String toCode(String label) {
    const from = 'àáạảãâầấậẩẫăằắặẳẵèéẹẻẽêềếệểễìíịỉĩòóọỏõôồốộổỗơờớợởỡùúụủũưừứựửữỳýỵỷỹđ';
    const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
    final buffer = StringBuffer();
    for (final rune in label.toLowerCase().runes) {
      final ch = String.fromCharCode(rune);
      final at = from.indexOf(ch);
      buffer.write(at >= 0 ? to[at] : ch);
    }
    return buffer.toString().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-|-$'), '');
  }

  /// Chức danh và người dùng của sơ đồ tổ chức (mỗi người một dòng) để chọn chủ thể ngoại lệ.
  static List<ProcedureSubjectOption> subjectOptions(Map<String, dynamic>? org) {
    if (org == null) return const [];
    final unitName = {
      for (final u in (org['units'] as List? ?? const []).whereType<Map>()) (u['id'] ?? '').toString(): (u['name'] ?? '').toString(),
    };
    final positions = (org['positions'] as List? ?? const []).whereType<Map>().map((p) => ProcedureSubjectOption(
          type: 'position',
          id: (p['id'] ?? '').toString(),
          label: (p['name'] ?? '').toString(),
          description: 'Chức danh · ${unitName[(p['unitId'] ?? '').toString()] ?? ''}',
        ));
    final seen = <String>{};
    final users = (org['members'] as List? ?? const [])
        .whereType<Map>()
        .where((m) => (m['userId'] ?? '').toString().isNotEmpty && seen.add((m['userId']).toString()))
        .map((m) => ProcedureSubjectOption(type: 'user', id: m['userId'].toString(), label: (m['displayName'] ?? '').toString(), description: 'Người dùng'));
    return [...positions, ...users].where((o) => o.id.isNotEmpty).toList();
  }

  /// Id ổn định cho ngoại lệ mới (UUID v4); không đổi khi đổi tên.
  static String newId() => generateProcedureUuidV4();
}
