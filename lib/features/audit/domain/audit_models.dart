/// Nhật ký hoạt động (hợp đồng `contracts-identity/audit.ts` của web, docs/nhat-ky-hoat-dong.md).
/// Chỉ quản trị doanh nghiệp (vai trò `tenant-admin`) xem nhật ký của mọi người; mỗi người xem lịch sử của chính mình.
library;

class AuditEvent {
  const AuditEvent({
    required this.id,
    required this.seq,
    required this.occurredAt,
    required this.actorId,
    required this.actorName,
    required this.actorEmail,
    required this.category,
    required this.categoryLabel,
    required this.label,
    required this.module,
    required this.moduleLabel,
    required this.method,
    required this.path,
    required this.targetType,
    required this.targetId,
    required this.outcome,
    required this.outcomeLabel,
    required this.status,
    required this.reason,
    required this.ip,
    required this.userAgent,
    required this.device,
    required this.fields,
  });

  final String id;
  final int seq;
  final DateTime occurredAt;
  final String? actorId;
  final String? actorName;
  final String? actorEmail;
  final String category;
  final String categoryLabel;
  final String label;
  final String? module;
  final String moduleLabel;
  final String? method;
  final String? path;
  final String? targetType;
  final String? targetId;
  final String outcome;
  final String outcomeLabel;
  final int? status;
  final String? reason;
  final String? ip;
  final String? userAgent;
  final String? device;
  final List<String> fields;

  String get actorDisplay => (actorName?.trim().isNotEmpty ?? false) ? actorName! : (actorEmail ?? 'Chưa xác định');

  static String? _s(dynamic v) => v is String && v.trim().isNotEmpty ? v : null;

  factory AuditEvent.fromJson(Map<String, dynamic> j) {
    final detail = j['detail'] is Map ? Map<String, dynamic>.from(j['detail'] as Map) : const <String, dynamic>{};
    return AuditEvent(
      id: (j['id'] ?? '').toString(),
      seq: (j['seq'] as num?)?.toInt() ?? 0,
      occurredAt: DateTime.tryParse((j['occurredAt'] ?? '').toString())?.toLocal() ?? DateTime.now(),
      actorId: _s(j['actorId']),
      actorName: _s(j['actorName']),
      actorEmail: _s(j['actorEmail']),
      category: (j['category'] ?? 'other').toString(),
      categoryLabel: (j['categoryLabel'] ?? '').toString(),
      label: (j['label'] ?? '').toString(),
      module: _s(j['module']),
      moduleLabel: (j['moduleLabel'] ?? '').toString(),
      method: _s(j['method']),
      path: _s(j['path']),
      targetType: _s(j['targetType']),
      targetId: _s(j['targetId']),
      outcome: (j['outcome'] ?? 'success').toString(),
      outcomeLabel: (j['outcomeLabel'] ?? '').toString(),
      status: (j['status'] as num?)?.toInt(),
      reason: _s(j['reason']),
      ip: _s(j['ip']),
      userAgent: _s(j['userAgent']),
      device: _s(j['device']),
      fields: [for (final f in (detail['fields'] as List? ?? const [])) f.toString()],
    );
  }
}

class AuditPage {
  const AuditPage({required this.items, required this.nextCursor});
  final List<AuditEvent> items;
  final String? nextCursor;

  factory AuditPage.fromJson(Map<String, dynamic> j) => AuditPage(
        items: [for (final e in (j['items'] as List? ?? const [])) if (e is Map) AuditEvent.fromJson(Map<String, dynamic>.from(e))],
        nextCursor: j['nextCursor'] is String ? j['nextCursor'] as String : null,
      );
}

/// Bộ lọc (rỗng = bỏ qua). `from`/`to` là ngày theo giờ máy.
class AuditFilters {
  const AuditFilters({this.from, this.to, this.actorId = '', this.category = '', this.outcome = '', this.q = ''});
  final DateTime? from;
  final DateTime? to;
  final String actorId;
  final String category;
  final String outcome;
  final String q;

  AuditFilters copyWith({DateTime? from, DateTime? to, bool clearRange = false, String? actorId, String? category, String? outcome, String? q}) => AuditFilters(
        from: clearRange ? null : (from ?? this.from),
        to: clearRange ? null : (to ?? this.to),
        actorId: actorId ?? this.actorId,
        category: category ?? this.category,
        outcome: outcome ?? this.outcome,
        q: q ?? this.q,
      );

  Map<String, String> toQuery({required bool admin}) => {
        if (from != null) 'from': DateTime(from!.year, from!.month, from!.day).toUtc().toIso8601String(),
        if (to != null) 'to': DateTime(to!.year, to!.month, to!.day, 23, 59, 59, 999).toUtc().toIso8601String(),
        if (admin && actorId.isNotEmpty) 'actorId': actorId,
        if (category.isNotEmpty) 'category': category,
        if (outcome.isNotEmpty) 'outcome': outcome,
        if (q.trim().isNotEmpty) 'q': q.trim(),
      };
}

/// Nhãn loại thao tác / kết quả (khớp `AUDIT_CATEGORY_LABELS`, `AUDIT_OUTCOME_LABELS` của web).
const auditCategoryLabels = <String, String>{
  'auth': 'Đăng nhập',
  'create': 'Tạo mới',
  'update': 'Cập nhật',
  'delete': 'Xoá',
  'view': 'Xem dữ liệu nhạy cảm',
  'export': 'Xuất dữ liệu',
  'download': 'Tải tệp',
  'admin': 'Quản trị',
  'security': 'Bảo mật',
};
const auditOutcomeLabels = <String, String>{
  'success': 'Thành công',
  'denied': 'Bị từ chối',
  'failed': 'Thất bại',
  'error': 'Lỗi hệ thống',
};

class AuditUser {
  const AuditUser(this.id, this.name);
  final String id;
  final String name;
}
