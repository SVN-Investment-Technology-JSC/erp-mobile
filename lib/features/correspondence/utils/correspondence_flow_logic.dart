import '../domain/models/correspondence_models.dart';

/// Phân loại một công văn dùng để chọn quy trình và bật / tắt bước có điều kiện.
class LetterFacts {
  final String kind;
  final String urgency;
  final String confidentiality;

  const LetterFacts({required this.kind, this.urgency = '', this.confidentiality = ''});
}

/// Bước kế tiếp sau thao tác người xem đang làm (web `UpcomingStep`).
class UpcomingStepInfo {
  /// `process` (phòng ban xử lý), `check` (văn thư kiểm tra) hoặc `approve` (lãnh đạo duyệt / chỉ đạo).
  final String type;
  final String name;
  /// Bước phòng ban xử lý: phòng ban cố định, và `lockUnits` là luôn giao đúng các phòng đó.
  final List<({String unitId, String role})> units;
  final bool lockUnits;

  const UpcomingStepInfo({required this.type, required this.name, this.units = const [], this.lockUnits = false});
}

/// Logic chọn quy trình, bước kế tiếp, phòng ban gợi ý cho văn thư giao / chuyển bước.
/// Khớp `plannedWorkflow`, `upcomingStep`, `stepApplies`, `catalogOptions`, `suggestedUnits` của web
/// (`correspondence.model.ts`, `units-picker.tsx`, `contracts-correspondence.ts`).
class CorrespondenceFlowLogic {
  const CorrespondenceFlowLogic._();

  static List<String> _list(dynamic value) =>
      value is List ? value.map((e) => e.toString()).toList() : const <String>[];

  /// Có đặt điều kiện nào không (loại văn bản, độ khẩn, độ mật).
  static bool conditionSet(Map<String, dynamic>? condition) {
    if (condition == null) return false;
    return _list(condition['kinds']).isNotEmpty || _list(condition['urgency']).isNotEmpty || _list(condition['confidentiality']).isNotEmpty;
  }

  /// Công văn khớp điều kiện; điều kiện trống là khớp.
  static bool matchesCondition(Map<String, dynamic>? condition, LetterFacts facts) {
    if (condition == null) return true;
    bool fits(List<String> values, String value) => values.isEmpty || values.contains(value);
    return fits(_list(condition['kinds']), facts.kind) &&
        fits(_list(condition['urgency']), facts.urgency) &&
        fits(_list(condition['confidentiality']), facts.confidentiality);
  }

  /// Bước áp dụng cho công văn: không điều kiện, chỉ chạy khi khớp, hay bỏ qua khi khớp (`skip`).
  static bool stepApplies(Map<String, dynamic>? condition, LetterFacts facts) {
    if (!conditionSet(condition)) return true;
    final matched = matchesCondition(condition, facts);
    return condition?['skip'] == true ? !matched : matched;
  }

  /// Loại bước; bước cũ không ghi loại là bước duyệt.
  static String stepType(String? type) => (type == null || type.isEmpty) ? 'approve' : type;

  /// Các mục danh mục đang dùng theo thứ tự, giữ cả mục [keep] (giá trị cũ đã ngừng dùng).
  static List<CatalogItem> catalogOptions(List<CatalogItem> catalog, String kind, {String? keep}) {
    return catalog.where((item) => item.kind == kind && (item.isActive || item.code == keep)).toList()
      ..sort((a, b) {
        final byOrder = a.sortOrder.compareTo(b.sortOrder);
        return byOrder != 0 ? byOrder : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
  }

  /// Quy trình sẽ áp dụng theo cấu hình: quy trình chọn riêng, rồi quy trình có điều kiện khớp (nhiều điều kiện
  /// hơn thì trước), rồi quy trình gắn với loại văn bản, rồi quy trình mặc định của luồng.
  static WorkflowModel? plannedWorkflow(
    CorrespondenceConfig config,
    String direction,
    String kind, {
    String urgency = '',
    String confidentiality = '',
    String? workflowId,
  }) {
    final usable = config.workflows.where((w) => w.isActive && w.direction == direction).toList();
    if (workflowId != null && workflowId.isNotEmpty) {
      final chosen = usable.where((w) => w.id == workflowId).firstOrNull;
      if (chosen != null) return chosen;
    }
    final type = config.catalog.where((c) => c.kind == 'letter_type' && c.code == kind).firstOrNull;
    final wantedId = direction == 'incoming' ? type?.workflowId : type?.outgoingWorkflowId;
    final facts = LetterFacts(kind: kind, urgency: urgency, confidentiality: confidentiality);
    int weight(WorkflowModel w) {
      final c = w.conditions;
      if (c == null) return 0;
      return [c['kinds'], c['urgency'], c['confidentiality']].where((v) => _list(v).isNotEmpty).length;
    }

    final conditional = usable.where((w) => conditionSet(w.conditions) && matchesCondition(w.conditions, facts)).toList()
      ..sort((a, b) => weight(b).compareTo(weight(a)));
    if (conditional.isNotEmpty) return conditional.first;
    if (wantedId != null && wantedId.isNotEmpty) {
      final byType = usable.where((w) => w.id == wantedId).firstOrNull;
      if (byType != null) return byType;
    }
    return usable.where((w) => w.isDefault).firstOrNull;
  }

  /// Các bước của quy trình áp dụng cho công văn (bỏ bước có điều kiện không khớp).
  static List<WorkflowStepModel> appliedSteps(WorkflowModel workflow, LetterFacts facts) =>
      workflow.steps.where((s) => stepApplies(s.condition, facts)).toList();

  static List<({String unitId, String role})> _fixedUnits(List<dynamic>? raw) {
    if (raw == null) return const [];
    return raw
        .whereType<Map>()
        .map((e) => (unitId: (e['unitId'] ?? '').toString(), role: (e['role'] ?? 'lead').toString()))
        .where((e) => e.unitId.isNotEmpty)
        .toList();
  }

  /// Bước kế tiếp sau thao tác đang làm. Còn ở ô đầu (đã tiếp nhận / đang soạn) thì là bước đầu của quy trình
  /// sẽ áp dụng theo phân loại đang chọn; đang ở một bước thì là ô sau nó trên thanh tiến trình; hết bước thì null.
  static UpcomingStepInfo? upcomingStep(
    LetterDetail letter,
    CorrespondenceConfig config, {
    String? kind,
    String? urgency,
    String? confidentiality,
    String? workflowId,
  }) {
    if (letter.stage == 'received' || letter.stage == 'drafting') {
      final facts = LetterFacts(
        kind: kind ?? letter.kind,
        urgency: urgency ?? letter.urgency,
        confidentiality: confidentiality ?? letter.confidentiality,
      );
      final workflow = plannedWorkflow(
        config,
        letter.direction,
        facts.kind,
        urgency: facts.urgency,
        confidentiality: facts.confidentiality,
        workflowId: (workflowId != null && workflowId.isNotEmpty) ? workflowId : letter.chosenWorkflowId,
      );
      final first = workflow?.steps.where((s) => stepApplies(s.condition, facts)).firstOrNull;
      if (first == null) return null;
      return UpcomingStepInfo(type: stepType(first.type), name: first.name, units: _fixedUnits(first.units), lockUnits: first.lockUnits);
    }
    final at = letter.flow.indexWhere((n) => n.state == 'current');
    final next = at >= 0 && at + 1 < letter.flow.length ? letter.flow[at + 1] : null;
    if (next == null || next.kind == 'start' || next.kind == 'end' || next.kind == 'revoke') return null;
    final active = letter.steps.where((s) => s.status == 'active').firstOrNull;
    LetterStep? following;
    if (active != null) {
      final later = letter.steps.where((s) => s.seq > active.seq).toList()..sort((a, b) => a.seq.compareTo(b.seq));
      following = later.firstOrNull;
    }
    return UpcomingStepInfo(
      type: next.kind,
      name: next.label,
      units: following?.units ?? const [],
      lockUnits: following?.lockUnits ?? false,
    );
  }

  /// Gợi ý phòng ban ban đầu: theo bút phê của lãnh đạo, không có thì phòng đã giao lượt trước, không có nữa thì
  /// phòng ban gợi ý của loại văn bản (phòng đầu chủ trì, các phòng sau phối hợp). Chỉ giữ phòng còn trong sơ đồ tổ chức.
  static List<UnitPick> suggestedUnits(
    CorrespondenceConfig config,
    CorrespondenceDirectory directory,
    String kind, {
    List<LetterAssignment> assignments = const [],
    LetterDirective? directive,
  }) {
    final byId = {for (final u in directory.units) u.id: u};
    List<UnitPick> build(Iterable<({String unitId, String handler, String role})> rows) {
      final picks = <UnitPick>[];
      for (final row in rows) {
        final unit = byId[row.unitId];
        if (unit == null || picks.any((p) => p.unitId == unit.id)) continue;
        picks.add(UnitPick(unitId: unit.id, unit: unit, handlerUserId: row.handler, role: row.role));
      }
      return picks;
    }

    if (directive != null && directive.units.isNotEmpty) {
      return build(directive.units.map((u) => (unitId: u.unitId, handler: u.handlerUserId ?? '', role: u.role)));
    }
    if (assignments.isNotEmpty) {
      return build(assignments.map((a) => (unitId: a.unitId, handler: a.handlerUserId ?? '', role: a.role)));
    }
    final defaults = config.catalog.where((c) => c.kind == 'letter_type' && c.code == kind).firstOrNull?.defaultUnitIds ?? const <String>[];
    return build([for (var i = 0; i < defaults.length; i++) (unitId: defaults[i], handler: '', role: i == 0 ? 'lead' : 'support')]);
  }

  /// Phòng ban cố định của bước (giao sẵn, hoặc khoá) thành danh sách chọn ban đầu.
  static List<UnitPick> fixedUnitPicks(UpcomingStepInfo step, CorrespondenceDirectory directory) {
    final byId = {for (final u in directory.units) u.id: u};
    return [
      for (final u in step.units)
        if (byId[u.unitId] != null) UnitPick(unitId: u.unitId, unit: byId[u.unitId]!, role: u.role),
    ];
  }

  /// Cấu hình yêu cầu chọn một người xử lý cho mỗi phòng mà còn phòng chưa chọn.
  static bool missingHandler(CorrespondenceConfig config, List<UnitPick> units) =>
      config.settings.dispatchMode == 'handler' && units.any((u) => u.handlerUserId.isEmpty);

  /// Mô tả ai làm một bước theo luật của quy trình (xem trước quy trình).
  static String stepWho(WorkflowStepModel step, CorrespondenceDirectory directory) => step.formatSubtitle(directory);
}

/// Kết quả tính toán bước kế tiếp cho một ô thao tác (giao / gửi văn thư / chuyển bước / duyệt).
class NextStepPlan {
  final UpcomingStepInfo? upcoming;
  /// Bước chỉ đạo (bút phê): chọn đơn vị chủ trì, phối hợp và thời hạn dù bước kế tiếp là gì.
  final bool directs;
  final bool locked;
  final bool needsUnits;
  final bool unitsRequired;

  const NextStepPlan({this.upcoming, this.directs = false, this.locked = false, this.needsUnits = false, this.unitsRequired = false});

  /// Tính từ công văn và cấu hình (web `useNextStep`).
  factory NextStepPlan.of(
    LetterDetail letter,
    CorrespondenceConfig config, {
    String? kind,
    String? urgency,
    String? confidentiality,
    String? workflowId,
  }) {
    final upcoming = CorrespondenceFlowLogic.upcomingStep(
      letter,
      config,
      kind: kind,
      urgency: urgency,
      confidentiality: confidentiality,
      workflowId: workflowId,
    );
    final fixed = upcoming != null && upcoming.type == 'process' && upcoming.units.isNotEmpty;
    final locked = fixed && upcoming.lockUnits;
    final active = letter.steps.where((s) => s.status == 'active').firstOrNull;
    final directs = letter.stage == 'reviewing' && active?.type == 'approve' && active?.directs == true;
    final current = letter.flow.indexWhere((n) => n.state == 'current');
    final laterProcess = current >= 0 && letter.flow.skip(current + 1).any((n) => n.kind == 'process');
    final needsUnits = (upcoming?.type == 'process' && !locked) || directs;
    final unitsRequired = (upcoming?.type == 'process' && !fixed) || (directs && laterProcess);
    return NextStepPlan(upcoming: upcoming, directs: directs, locked: locked, needsUnits: needsUnits, unitsRequired: unitsRequired);
  }

  bool get fixed => upcoming != null && upcoming!.type == 'process' && upcoming!.units.isNotEmpty;

  /// Nút bị chặn khi cần chọn phòng ban mà chưa chọn, chưa có đơn vị chủ trì, hoặc cấu hình bắt chọn người xử lý.
  bool unitsBlocked(CorrespondenceConfig config, List<UnitPick> units) {
    if (unitsRequired && units.isEmpty) return true;
    if (needsUnits && CorrespondenceFlowLogic.missingHandler(config, units)) return true;
    if (needsUnits && units.isNotEmpty && !units.any((u) => u.role == 'lead')) return true;
    return false;
  }
}
