import '../data/models/procedure_models.dart';

/// Logic thuần của phân rã công việc (WBS), xin vật tư, hồ sơ liên quan và xuất danh sách,
/// khớp `subtask-panel.tsx`, `linked-panel.tsx`, `workspace-board.tsx` của web.

/// Thiết bị trong danh mục Kho (`GET /asset-catalog`).
class ProcedureAssetOption {
  final String code;
  final String name;
  final int taskCount;

  const ProcedureAssetOption({required this.code, required this.name, this.taskCount = 0});

  factory ProcedureAssetOption.fromJson(Map<String, dynamic> json) => ProcedureAssetOption(
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        taskCount: (json['taskCount'] as num?)?.toInt() ?? 0,
      );
}

/// Một dòng danh mục vật tư (`GET /material-catalog`); `available` là tồn khả dụng, vắng khi Kho không đọc được.
class ProcedureMaterialOption {
  final String code;
  final String name;
  final String unit;
  final double? available;

  const ProcedureMaterialOption({required this.code, required this.name, this.unit = '', this.available});

  factory ProcedureMaterialOption.fromJson(Map<String, dynamic> json) => ProcedureMaterialOption(
        code: json['code']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        unit: json['unit']?.toString() ?? '',
        available: (json['available'] as num?)?.toDouble(),
      );
}

/// Người có thể nhận đầu việc (web `SubtaskAssigneeOption`).
class ProcedureAssigneeOption {
  final String userId;
  final String displayName;
  final String affiliation;
  final bool preferred;

  const ProcedureAssigneeOption({
    required this.userId,
    required this.displayName,
    this.affiliation = '',
    this.preferred = false,
  });
}

/// Một dòng nháp đầu việc đang sửa.
class ProcedureSubtaskDraft {
  String title;
  double weight;
  String? assigneeId;
  String? assigneeName;
  List<ProcedureStepMaterial> materials;

  ProcedureSubtaskDraft({
    this.title = '',
    this.weight = 0,
    this.assigneeId,
    this.assigneeName,
    List<ProcedureStepMaterial>? materials,
  }) : materials = materials ?? [];

  factory ProcedureSubtaskDraft.fromItem(ProcedureSubtaskItem item) => ProcedureSubtaskDraft(
        title: item.title,
        weight: item.weight,
        assigneeId: item.assigneeId,
        assigneeName: item.assigneeName,
        materials: List.of(item.materials),
      );

  /// Thân một phần tử của `POST /instances/:id/subtasks`: chỉ gửi mã và số lượng vật tư
  /// (tên, đơn vị do máy chủ tra lại từ Kho).
  Map<String, dynamic> toJson() {
    final lines = materials.where((m) => m.materialCode.trim().isNotEmpty && m.quantity > 0).toList();
    return {
      'title': title.trim(),
      'weight': weight,
      if ((assigneeId ?? '').isNotEmpty) 'assigneeId': assigneeId,
      if ((assigneeName ?? '').isNotEmpty) 'assigneeName': assigneeName,
      if (lines.isNotEmpty) 'materials': lines.map((m) => {'materialCode': m.materialCode, 'quantity': m.quantity}).toList(),
    };
  }
}

class ProcedureWbsLogic {
  const ProcedureWbsLogic._();

  /// Chia đều 100 rồi dồn phần dư vào phần tử cuối, tránh tổng lệch 99.99.
  static List<double> evenWeights(int count) {
    if (count <= 0) return const [];
    final base = 10000 ~/ count;
    final shares = List<int>.filled(count, base);
    shares[count - 1] += 10000 - base * count;
    return shares.map((s) => s / 100).toList();
  }

  /// Tổng trọng số hợp lệ khi đúng 100 (so theo phần trăm của 1%).
  static bool weightsValid(Iterable<double> weights) {
    final total = weights.fold<double>(0, (sum, w) => sum + (w.isNaN ? 0 : w));
    return (total * 100).round() == 10000;
  }

  static double totalWeight(Iterable<double> weights) =>
      weights.fold<double>(0, (sum, w) => sum + (w.isNaN ? 0 : w));

  /// Nhãn một đầu việc trong mẫu lấy từ Kho (mẫu không có kiểu chặt).
  static String templateLabel(Map<String, dynamic> entry, int index) {
    for (final key in const ['name', 'title', 'step', 'label']) {
      final value = entry[key];
      if (value is String && value.trim().isNotEmpty) return value.trim();
    }
    return 'Đầu việc ${index + 1}';
  }

  /// Nháp ban đầu của trình sửa: đầu việc đang có, không thì theo mẫu thiết bị, không nữa thì một dòng trống 100%.
  static List<ProcedureSubtaskDraft> initialDraft({
    required List<ProcedureSubtaskItem> existing,
    required List<Map<String, dynamic>> template,
  }) {
    if (existing.isNotEmpty) return existing.map(ProcedureSubtaskDraft.fromItem).toList();
    final weights = evenWeights(template.length);
    final base = <ProcedureSubtaskDraft>[
      for (var i = 0; i < template.length; i++) ProcedureSubtaskDraft(title: templateLabel(template[i], i), weight: weights[i]),
    ];
    return base.isEmpty ? [ProcedureSubtaskDraft(weight: 100)] : base;
  }

  /// Dòng lưu được: có tên và trọng số dương (như web lọc trước khi gửi).
  static List<Map<String, dynamic>> payloadOf(List<ProcedureSubtaskDraft> draft) => draft
      .where((d) => d.title.trim().isNotEmpty && d.weight > 0)
      .map((d) => d.toJson())
      .toList();

  /// Người nhận việc: mọi nhân viên trong sơ đồ tổ chức, mỗi người một dòng; người cùng đơn vị với vai E
  /// và đơn vị mà chính người xem phụ trách xếp lên đầu (web `subtaskAssigneeOptions`).
  static List<ProcedureAssigneeOption> assigneeOptions({
    required List<Map<String, dynamic>> units,
    required List<Map<String, dynamic>> members,
    String? eSubjectType,
    String? eSubjectId,
    String? actorId,
  }) {
    if (members.isEmpty) return const [];
    final unitName = {for (final u in units) (u['id'] ?? '').toString(): (u['name'] ?? '').toString()};
    final preferredUnits = <String>{};
    if (eSubjectType == 'organization_unit' && (eSubjectId ?? '').isNotEmpty) preferredUnits.add(eSubjectId!);
    for (final m in members) {
      final unitId = (m['unitId'] ?? '').toString();
      if (m['isHead'] == true && (m['userId'] ?? '').toString() == actorId && unitId.isNotEmpty) preferredUnits.add(unitId);
    }

    final byUser = <String, ({String name, Set<String> places, bool preferred})>{};
    for (final m in members) {
      final userId = (m['userId'] ?? '').toString();
      if (userId.isEmpty) continue;
      final unitId = (m['unitId'] ?? '').toString();
      final place = [unitId.isEmpty ? '' : (unitName[unitId] ?? ''), (m['positionName'] ?? '').toString().trim()]
          .where((s) => s.isNotEmpty)
          .join(' · ');
      final current = byUser[userId];
      final places = {...?current?.places, if (place.isNotEmpty) place};
      byUser[userId] = (
        name: current?.name ?? (m['displayName'] ?? userId).toString(),
        places: places,
        preferred: (current?.preferred ?? false) || (unitId.isNotEmpty && preferredUnits.contains(unitId)),
      );
    }
    final list = byUser.entries
        .map((e) => ProcedureAssigneeOption(
              userId: e.key,
              displayName: e.value.name,
              affiliation: e.value.places.join('; '),
              preferred: e.value.preferred,
            ))
        .toList()
      ..sort((a, b) {
        if (a.preferred != b.preferred) return a.preferred ? -1 : 1;
        return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
      });
    return list;
  }

  /// Dòng nhu cầu vật tư gộp của cả bước.
  static List<ProcedureMaterialDemand> pooledDemand(
    List<ProcedureSubtaskItem> subtasks,
    List<ProcedureMaterialOption> catalog,
  ) {
    final byCode = <String, ProcedureMaterialDemand>{};
    for (final subtask in subtasks) {
      if (subtask.isCancelled) continue;
      for (final line in subtask.materials) {
        final current = byCode[line.materialCode];
        if (current != null) {
          byCode[line.materialCode] = current.copyWith(quantity: current.quantity + line.quantity, from: [...current.from, subtask.title]);
        } else {
          byCode[line.materialCode] = ProcedureMaterialDemand(
            materialCode: line.materialCode,
            quantity: line.quantity,
            name: line.materialName,
            unit: line.unit,
            from: [subtask.title],
          );
        }
      }
    }
    return byCode.values.map((line) => _withStock(line, catalog)).toList();
  }

  static ProcedureMaterialDemand _withStock(ProcedureMaterialDemand line, List<ProcedureMaterialOption> catalog) {
    final stock = catalog.where((c) => c.code == line.materialCode).firstOrNull;
    // Kho không đọc được thì KHÔNG kết luận thiếu: `available` vắng mặt khác hẳn `available == 0`.
    final available = stock?.available;
    final short = available == null ? 0.0 : (line.quantity - available).clamp(0, double.infinity).toDouble();
    return line.copyWith(available: available, short: short, clearAvailable: available == null);
  }

  /// Phần còn lại phải đặt = nhu cầu gộp trừ những gì đã đặt (đặt bổ sung chỉ phần thêm).
  static List<ProcedureMaterialDemand> remainingDemand(
    List<ProcedureMaterialDemand> pooled,
    List<ProcedureMaterialOrder> orders,
    List<ProcedureMaterialOption> catalog,
  ) {
    final ordered = <String, double>{};
    for (final order in orders) {
      for (final line in order.lines) {
        ordered[line.materialCode] = (ordered[line.materialCode] ?? 0) + line.quantity;
      }
    }
    return pooled
        .map((line) => line.copyWith(quantity: line.quantity - (ordered[line.materialCode] ?? 0)))
        .where((line) => line.quantity > 0)
        .map((line) => _withStock(line, catalog))
        .toList();
  }

  /// Hồ sơ con của [instance] trong [all], tách nhánh rẽ (đơn vật tư) và nối tiếp (web `LinkedPanel`).
  /// Đơn vật tư nhận ra qua nhật ký hồ sơ mẹ: chỗ mở đơn đã ghi mã hồ sơ con, không dựa vào tên quy trình.
  static ProcedureLinkedGroups linkedGroups(ProcedureInstance instance, List<ProcedureInstance> all) {
    final children = all.where((c) => c.sourceId == instance.id && c.id != instance.id).toList();
    final codes = <String>{};
    final pattern = RegExp(r'PR-\d{8}-[A-Z0-9]+');
    for (final entry in instance.activity) {
      if (entry.summary.contains('mượn/xuất kho') || entry.summary.contains('mua sắm')) {
        codes.addAll(pattern.allMatches(entry.summary).map((m) => m.group(0)!));
      }
    }
    final branches = children.where((c) => codes.contains(c.code)).toList();
    final sequential = children.where((c) => !codes.contains(c.code)).toList()
      ..sort((a, b) => a.startedAt.compareTo(b.startedAt));
    final sourceId = instance.sourceId;
    final parent = sourceId == null ? null : all.where((c) => c.id == sourceId).firstOrNull;
    return ProcedureLinkedGroups(parent: parent, branches: branches, sequential: sequential);
  }

  /// Bảng xuất danh sách hồ sơ, cùng cột với web (`exportExcel` của workspace-board): dòng đầu là tiêu đề.
  static List<List<Object?>> exportTable(
    List<ProcedureExportRow> rows,
    String Function(String status) statusLabel,
    String Function(String iso) formatDate,
  ) =>
      [
        const ['Mã hồ sơ', 'Tiêu đề', 'Quy trình', 'Trạng thái', 'Ngày bắt đầu'],
        for (final row in rows) [row.code, row.title, row.definitionName, statusLabel(row.status), formatDate(row.startedAt)],
      ];
}

class ProcedureMaterialDemand {
  final String materialCode;
  final double quantity;
  final String? name;
  final String? unit;
  final List<String> from;
  final double? available;
  final double short;

  const ProcedureMaterialDemand({
    required this.materialCode,
    required this.quantity,
    this.name,
    this.unit,
    this.from = const [],
    this.available,
    this.short = 0,
  });

  String get displayName => (name ?? '').trim().isNotEmpty ? name!.trim() : materialCode;

  ProcedureMaterialDemand copyWith({
    double? quantity,
    List<String>? from,
    double? available,
    bool clearAvailable = false,
    double? short,
  }) =>
      ProcedureMaterialDemand(
        materialCode: materialCode,
        quantity: quantity ?? this.quantity,
        name: name,
        unit: unit,
        from: from ?? this.from,
        available: clearAvailable ? null : (available ?? this.available),
        short: short ?? this.short,
      );
}

class ProcedureLinkedGroups {
  final ProcedureInstance? parent;
  final List<ProcedureInstance> branches;
  final List<ProcedureInstance> sequential;

  const ProcedureLinkedGroups({this.parent, this.branches = const [], this.sequential = const []});

  bool get isEmpty => parent == null && branches.isEmpty && sequential.isEmpty;
}

/// Một dòng xuất danh sách (`POST /instances/export`).
class ProcedureExportRow {
  final String code;
  final String title;
  final String definitionName;
  final String status;
  final String startedAt;

  const ProcedureExportRow({
    required this.code,
    required this.title,
    required this.definitionName,
    required this.status,
    required this.startedAt,
  });

  factory ProcedureExportRow.fromJson(Map<String, dynamic> json) => ProcedureExportRow(
        code: json['code']?.toString() ?? '',
        title: json['title']?.toString() ?? '',
        definitionName: json['definitionName']?.toString() ?? '',
        status: json['status']?.toString() ?? '',
        startedAt: json['startedAt']?.toString() ?? '',
      );
}
