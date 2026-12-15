/// Liên kết "Quy trình nối tiếp" giữa hồ sơ cha và hồ sơ con (khớp `ProcedureLinkedInstanceRef` của contracts
/// procedure-engine). `instanceId`, `code`, `definitionName`, `stepName` ghi lúc mở hồ sơ con; `status` và `canView`
/// do server điền theo người xem khi đọc hồ sơ (không có quyền xem thì chỉ hiện mã).
class ProcedureLinkedRef {
  final String instanceId;
  final String code;
  final String? definitionName;
  /// Bước của hồ sơ cha đã mở hồ sơ nối tiếp.
  final String? stepName;
  final String? status;
  final bool? canView;

  const ProcedureLinkedRef({
    required this.instanceId,
    required this.code,
    this.definitionName,
    this.stepName,
    this.status,
    this.canView,
  });

  static String? _text(dynamic value) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty ? null : text;
  }

  static ProcedureLinkedRef? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = _text(raw['instanceId']);
    final code = _text(raw['code']);
    if (id == null || code == null) return null;
    return ProcedureLinkedRef(
      instanceId: id,
      code: code,
      definitionName: _text(raw['definitionName']),
      stepName: _text(raw['stepName']),
      status: _text(raw['status']),
      canView: raw['canView'] is bool ? raw['canView'] as bool : null,
    );
  }

  static List<ProcedureLinkedRef> listFrom(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map(ProcedureLinkedRef.fromJson).whereType<ProcedureLinkedRef>().toList();
  }

  /// Mở được hồ sơ kia không: theo server; server chưa ghi thì theo danh sách hồ sơ đang thấy; không rõ thì không mở.
  bool canOpen([Set<String>? visibleIds]) => canView ?? visibleIds?.contains(instanceId) ?? false;
}
