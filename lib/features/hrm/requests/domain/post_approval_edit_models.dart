// Mô hình dữ liệu "sửa đơn từ sau khi đã duyệt" (HRM). Khớp hợp đồng web `contracts-hrm-post-approval-edit.ts`.
// Chỉ là dữ liệu thuần (không phụ thuộc Flutter) để kiểm thử được.

String _s(Object? v) => v == null ? '' : v.toString();

String? _sn(Object? v) {
  if (v == null) return null;
  final t = v.toString();
  return t.isEmpty ? null : t;
}

Map<String, dynamic> _map(Object? v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

List<Map<String, dynamic>> _maps(Object? v) =>
    v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : <Map<String, dynamic>>[];

/// Máy chủ bọc kết quả trong `{ data }`; chấp nhận cả dạng không bọc.
Map<String, dynamic> unwrapPostApprovalData(Object? body) {
  if (body is Map) {
    final data = body['data'];
    if (data is Map) return Map<String, dynamic>.from(data);
    return Map<String, dynamic>.from(body);
  }
  return <String, dynamic>{};
}

/// Một trường đổi: nhãn, giá trị cũ và mới (đã định dạng để hiển thị).
class HrmPostApprovalChange {
  final String field;
  final String label;
  final String before;
  final String after;

  const HrmPostApprovalChange({required this.field, required this.label, required this.before, required this.after});

  factory HrmPostApprovalChange.fromJson(Map<String, dynamic> json) => HrmPostApprovalChange(
        field: _s(json['field']),
        label: _s(json['label']).isNotEmpty ? _s(json['label']) : _s(json['field']),
        before: _s(json['before']),
        after: _s(json['after']),
      );
}

/// Hậu quả đã (hoặc sẽ) tính lại: quỹ phép, giờ OT, công, ca...
class HrmPostApprovalConsequence {
  final String code;
  final String label;
  final String detail;
  final Map<String, dynamic> data;

  const HrmPostApprovalConsequence({
    required this.code,
    required this.label,
    required this.detail,
    this.data = const {},
  });

  factory HrmPostApprovalConsequence.fromJson(Map<String, dynamic> json) => HrmPostApprovalConsequence(
        code: _s(json['code']),
        label: _s(json['label']),
        detail: _s(json['detail']),
        data: _map(json['data']),
      );
}

List<HrmPostApprovalChange> _changes(Object? v) => _maps(v).map(HrmPostApprovalChange.fromJson).toList();

List<HrmPostApprovalConsequence> _consequences(Object? v) =>
    _maps(v).map(HrmPostApprovalConsequence.fromJson).toList();

Map<String, String> _strMap(Object? v) => _map(v).map((k, value) => MapEntry(k, _s(value)));

/// Một lần chỉnh sửa sau duyệt (một dòng lịch sử, bất biến).
class HrmPostApprovalEditRecord {
  final String id;
  final String requestKind;
  final String requestId;
  final String? groupId;
  final String batchId;
  final int editNo;
  final String employeeId;
  final String actorId;
  final String actorName;

  /// APPROVE_ALL | MANAGER_SCOPE | APPROVER_OF_RECORD.
  final String actorBasis;
  final String actorBasisLabel;
  final String reason;
  final List<HrmPostApprovalChange> changes;
  final List<HrmPostApprovalConsequence> consequences;
  final Map<String, String> before;
  final Map<String, String> after;
  final String createdAt;

  const HrmPostApprovalEditRecord({
    required this.id,
    required this.requestKind,
    required this.requestId,
    this.groupId,
    this.batchId = '',
    this.editNo = 0,
    this.employeeId = '',
    this.actorId = '',
    this.actorName = '',
    this.actorBasis = '',
    this.actorBasisLabel = '',
    this.reason = '',
    this.changes = const [],
    this.consequences = const [],
    this.before = const {},
    this.after = const {},
    this.createdAt = '',
  });

  factory HrmPostApprovalEditRecord.fromJson(Map<String, dynamic> json) => HrmPostApprovalEditRecord(
        id: _s(json['id']),
        requestKind: _s(json['requestKind']),
        requestId: _s(json['requestId']),
        groupId: _sn(json['groupId']),
        batchId: _s(json['batchId']),
        editNo: (json['editNo'] is num) ? (json['editNo'] as num).toInt() : int.tryParse(_s(json['editNo'])) ?? 0,
        employeeId: _s(json['employeeId']),
        actorId: _s(json['actorId']),
        actorName: _s(json['actorName']),
        actorBasis: _s(json['actorBasis']),
        actorBasisLabel: _s(json['actorBasisLabel']),
        reason: _s(json['reason']),
        changes: _changes(json['changes']),
        consequences: _consequences(json['consequences']),
        before: _strMap(json['before']),
        after: _strMap(json['after']),
        createdAt: _s(json['createdAt']),
      );
}

/// `GET .../edit-approved/capability`: người gọi có sửa được đơn này không.
class HrmPostApprovalCapability {
  final String requestKind;
  final String requestId;
  final bool canEdit;
  final String? reason;

  /// NOT_APPROVED, UNSUPPORTED_KIND, SELF_EDIT, NOT_AUTHORIZED, APPROVERS_DISABLED, PROXY_CREATOR, PERIOD_LOCKED,
  /// PROCEDURE_NOT_SETTLED, NOT_MIGRATED.
  final String? reasonCode;
  final List<String> editableFields;
  final List<String> groupMemberIds;
  final int editCount;
  final String? updatedAt;

  const HrmPostApprovalCapability({
    this.requestKind = '',
    this.requestId = '',
    this.canEdit = false,
    this.reason,
    this.reasonCode,
    this.editableFields = const [],
    this.groupMemberIds = const [],
    this.editCount = 0,
    this.updatedAt,
  });

  /// Capability "không sửa được" dùng khi không gọi được máy chủ.
  static const HrmPostApprovalCapability none = HrmPostApprovalCapability();

  /// Trường [field] có được gửi trong `changes` không. Danh sách rỗng (máy chủ cũ) coi như cho phép theo loại đơn.
  bool allows(String field) => editableFields.isEmpty || editableFields.contains(field);

  /// Có ít nhất một trong các trường [fields] được phép.
  bool allowsAny(Iterable<String> fields) => editableFields.isEmpty || fields.any(editableFields.contains);

  factory HrmPostApprovalCapability.fromJson(Map<String, dynamic> json) => HrmPostApprovalCapability(
        requestKind: _s(json['requestKind']),
        requestId: _s(json['requestId']),
        canEdit: json['canEdit'] == true,
        reason: _sn(json['reason']),
        reasonCode: _sn(json['reasonCode']),
        editableFields: json['editableFields'] is List ? (json['editableFields'] as List).map(_s).toList() : const [],
        groupMemberIds: json['groupMemberIds'] is List ? (json['groupMemberIds'] as List).map(_s).toList() : const [],
        editCount: (json['editCount'] is num) ? (json['editCount'] as num).toInt() : 0,
        updatedAt: _sn(json['updatedAt']),
      );
}

/// Một khoản trong kết quả xem trước.
class HrmPostApprovalPreviewItem {
  final String requestId;
  final List<HrmPostApprovalChange> changes;
  final List<HrmPostApprovalConsequence> consequences;

  const HrmPostApprovalPreviewItem({required this.requestId, this.changes = const [], this.consequences = const []});

  factory HrmPostApprovalPreviewItem.fromJson(Map<String, dynamic> json) => HrmPostApprovalPreviewItem(
        requestId: _s(json['requestId']),
        changes: _changes(json['changes']),
        consequences: _consequences(json['consequences']),
      );
}

/// `POST .../edit-approved/preview`: chạy thử rồi huỷ giao dịch, không ghi gì.
class HrmPostApprovalPreview {
  final String requestKind;
  final String requestId;
  final List<HrmPostApprovalPreviewItem> items;

  const HrmPostApprovalPreview({this.requestKind = '', this.requestId = '', this.items = const []});

  /// Mọi thay đổi (gộp các khoản) theo thứ tự máy chủ trả.
  List<HrmPostApprovalChange> get allChanges => [for (final i in items) ...i.changes];

  List<HrmPostApprovalConsequence> get allConsequences => [for (final i in items) ...i.consequences];

  factory HrmPostApprovalPreview.fromJson(Map<String, dynamic> json) => HrmPostApprovalPreview(
        requestKind: _s(json['requestKind']),
        requestId: _s(json['requestId']),
        items: _maps(json['items']).map(HrmPostApprovalPreviewItem.fromJson).toList(),
      );
}

/// `POST .../edit-approved`: các lần sửa vừa ghi và phiên bản mới.
class HrmPostApprovalResult {
  final String requestKind;
  final String requestId;
  final List<HrmPostApprovalEditRecord> edits;

  /// `updatedAt` mới của từng đơn đã sửa (mã đơn -> thời điểm).
  final Map<String, String> versions;
  final bool replayed;

  const HrmPostApprovalResult({
    this.requestKind = '',
    this.requestId = '',
    this.edits = const [],
    this.versions = const {},
    this.replayed = false,
  });

  factory HrmPostApprovalResult.fromJson(Map<String, dynamic> json) => HrmPostApprovalResult(
        requestKind: _s(json['requestKind']),
        requestId: _s(json['requestId']),
        edits: _maps(json['edits']).map(HrmPostApprovalEditRecord.fromJson).toList(),
        versions: _strMap(json['versions']),
        replayed: json['replayed'] == true,
      );
}

/// `GET .../edit-approved/history`: mới nhất trước.
class HrmPostApprovalHistory {
  final String requestKind;
  final String requestId;
  final List<HrmPostApprovalEditRecord> edits;

  const HrmPostApprovalHistory({this.requestKind = '', this.requestId = '', this.edits = const []});

  factory HrmPostApprovalHistory.fromJson(Map<String, dynamic> json) => HrmPostApprovalHistory(
        requestKind: _s(json['requestKind']),
        requestId: _s(json['requestId']),
        edits: _maps(json['edits']).map(HrmPostApprovalEditRecord.fromJson).toList(),
      );
}
