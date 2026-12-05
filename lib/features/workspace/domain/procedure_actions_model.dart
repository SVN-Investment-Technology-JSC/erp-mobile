import 'procedure_steps_model.dart';

/// Quy trình để chọn khi tạo / đổi / thử mở lại hồ sơ (web `ProcedureOption`).
class ProcedureOption {
  final String id;
  final String code;
  final String name;

  const ProcedureOption({required this.id, required this.code, required this.name});

  String get label => code.isEmpty ? name : '$code · $name';
}

/// Yêu cầu mở hồ sơ của công việc "Theo quy trình" (web `WorkItemProcedureRequest`).
class ProcedureRequestState {
  /// pending | started | rejected.
  final String status;
  final String definitionId;
  final String? error;

  const ProcedureRequestState({required this.status, required this.definitionId, this.error});

  factory ProcedureRequestState.fromJson(Map<String, dynamic> j) => ProcedureRequestState(
        status: j['status']?.toString() ?? 'pending',
        definitionId: j['definitionId']?.toString() ?? '',
        error: (j['error']?.toString() ?? '').isEmpty ? null : j['error'].toString(),
      );
}

/// Phần cài đặt "Công việc gắn quy trình" mà nút Tạo / Đổi quy trình cần đọc (web `ProcedureGateSettings`).
class ProcedureGateSettings {
  final bool startOpenOnly;
  final bool changeOpenOnly;
  final bool changeNever;

  const ProcedureGateSettings({this.startOpenOnly = false, this.changeOpenOnly = false, this.changeNever = false});

  factory ProcedureGateSettings.fromJson(dynamic data) {
    final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : const {};
    final link = map['procedureLink'] is Map ? map['procedureLink'] as Map : const {};
    return ProcedureGateSettings(
      startOpenOnly: link['startProcedureStatusGate'] == 'open_only',
      changeOpenOnly: link['changeProcedureStatusGate'] == 'open_only',
      changeNever: link['engineChangeEligibility'] == 'never',
    );
  }
}

bool _closed(String status) => status == 'done' || status == 'cancelled';

/// Lý do chưa cho tạo hồ sơ quy trình theo cài đặt trạng thái; `null` là cho phép (web `startProcedureGateReason`).
String? startProcedureGateReason(ProcedureGateSettings s, String status) {
  if (!s.startOpenOnly || !_closed(status)) return null;
  return 'Công việc đã đóng, không tạo hồ sơ quy trình được; hãy mở lại công việc trước.';
}

/// Như trên cho thao tác Đổi quy trình, kể cả khi tổ chức tắt hẳn việc đổi (web `changeProcedureGateReason`).
String? changeProcedureGateReason(ProcedureGateSettings s, String status) {
  if (s.changeNever) return 'Cài đặt của tổ chức không cho đổi quy trình của công việc.';
  if (!s.changeOpenOnly || !_closed(status)) return null;
  return 'Công việc đã đóng, không đổi quy trình được; hãy mở lại công việc trước.';
}

const _touchedSteps = {'completed', 'returned', 'rejected', 'skipped'};

/// Lý do chưa cho đổi quy trình vì hồ sơ đã được xử lý; chỉ để mờ nút, máy chủ mới quyết định (web `procedureChangeBlockReason`).
String? procedureChangeBlockReason(WorkItemProcedureSteps? view) {
  if (view == null || !view.linked || !view.available) return null;
  final status = view.status;
  if (status != null && status != 'running') return 'Hồ sơ đã kết thúc nên không đổi quy trình được.';
  const handled = 'Hồ sơ đã được xử lý nên không đổi quy trình được.';
  if (view.steps.any((s) => _touchedSteps.contains(s.status))) return handled;
  if ((view.progressCompleted ?? 0) > 0) return handled;
  final current = view.currentStepId;
  if (current != null) {
    final index = view.steps.indexWhere((s) => s.id == current);
    if (index > 0) return handled;
  }
  return null;
}

/// Nhãn hiện cạnh công việc "Theo quy trình" chưa có hồ sơ (web `pendingProcedureOf`).
({String status, String label, String hint}) pendingProcedureOf(ProcedureRequestState? request) {
  if (request?.status == 'pending') {
    return (
      status: 'pending',
      label: 'Đang mở quy trình…',
      hint: 'Module Quy trình đang mở hồ sơ cho công việc này; màn hình tự cập nhật sau ít giây.',
    );
  }
  if (request?.status == 'rejected') {
    return (
      status: 'rejected',
      label: 'Không mở được quy trình',
      hint: 'Quy trình từ chối: ${request?.error ?? 'lỗi không rõ'}. Bấm "Thử mở lại quy trình" để chọn lại.',
    );
  }
  return (
    status: 'missing',
    label: 'Chưa mở được quy trình',
    hint: 'Công việc đã tạo nhưng chưa có hồ sơ bên Quy trình. Bấm "Thử mở lại quy trình" để chọn lại.',
  );
}

/// Quy trình mà chính người này khởi tạo được: đã công bố và được phân vai S (hoặc quản trị được ghi đè)
/// ở một bước (web `loadStartableProceduresOrUnavailable`). [definitions] là danh sách thô `{id, code, name, status, steps}`.
List<ProcedureOption> startableProcedures(
  List<Map<String, dynamic>> definitions, {
  required String userId,
  required Iterable<String> orgNodeIds,
  required bool canOverride,
}) {
  final nodes = orgNodeIds.toSet();
  bool hasRoleS(Map<String, dynamic> def) {
    final steps = def['steps'];
    if (steps is! List) return false;
    for (final step in steps) {
      final assignments = step is Map ? step['assignments'] : null;
      if (assignments is! List) continue;
      for (final a in assignments) {
        if (a is! Map || a['role'] != 'S') continue;
        final subject = a['subjectId']?.toString() ?? '';
        if (a['subjectType'] == 'user' ? subject == userId : subject.isNotEmpty && nodes.contains(subject)) return true;
      }
    }
    return false;
  }

  return [
    for (final def in definitions)
      if (def['status'] == 'published' && (canOverride || hasRoleS(def)))
        ProcedureOption(id: def['id'].toString(), code: def['code']?.toString() ?? '', name: def['name']?.toString() ?? ''),
  ];
}

/// Mọi quy trình đã công bố (web `loadProcedureOptions`), cho hộp "Thử mở lại quy trình".
List<ProcedureOption> publishedProcedures(List<Map<String, dynamic>> definitions) => [
      for (final def in definitions)
        if (def['status'] == 'published')
          ProcedureOption(id: def['id'].toString(), code: def['code']?.toString() ?? '', name: def['name']?.toString() ?? ''),
    ];
