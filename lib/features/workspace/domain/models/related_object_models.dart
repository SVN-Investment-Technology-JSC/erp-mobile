import 'package:intl/intl.dart';

/// Đối tượng liên quan: hồ sơ ở module khác (báo giá, hợp đồng, đơn hàng...) gắn vào dự án hoặc công việc
/// (web `contracts-workspace` mục "ĐỐI TƯỢNG LIÊN QUAN", `related-objects.model.ts`, `tab-related.tsx`).
/// Thông tin đầy đủ đọc từ module gốc dưới quyền người xem; quyền gỡ/thêm do máy chủ trả (`canRemove`, `canAdd`).

String? _opt(dynamic raw) {
  final v = raw?.toString();
  return v == null || v.isEmpty ? null : v;
}

List<Map<String, dynamic>> _maps(dynamic raw) =>
    raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

class RelatedObjectField {
  final String key;
  final String label;
  final dynamic value;

  /// `text` | `money` | `date`.
  final String type;

  const RelatedObjectField({required this.key, required this.label, this.value, this.type = 'text'});

  factory RelatedObjectField.fromJson(Map<String, dynamic> json) => RelatedObjectField(
        key: json['key']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        value: json['value'],
        type: json['type']?.toString() ?? 'text',
      );
}

class RelatedObject {
  final String id;
  final String entityType;
  final String entityId;
  final String projectId;
  final String? entityLabel;
  final String kind;
  final String moduleKey;
  final String objectId;
  final String? code;
  final String label;
  final String? status;
  final String launchUrl;
  final String? kindLabel;
  final List<RelatedObjectField> fields;
  final String? unavailableReason;
  final bool canRemove;
  final String createdBy;
  final String? createdByName;
  final String createdAt;

  const RelatedObject({
    required this.id,
    this.entityType = 'project',
    this.entityId = '',
    this.projectId = '',
    this.entityLabel,
    required this.kind,
    this.moduleKey = '',
    this.objectId = '',
    this.code,
    required this.label,
    this.status,
    this.launchUrl = '',
    this.kindLabel,
    this.fields = const [],
    this.unavailableReason,
    this.canRemove = false,
    this.createdBy = '',
    this.createdByName,
    this.createdAt = '',
  });

  factory RelatedObject.fromJson(Map<String, dynamic> json) => RelatedObject(
        id: json['id']?.toString() ?? '',
        entityType: json['entityType']?.toString() ?? 'project',
        entityId: json['entityId']?.toString() ?? '',
        projectId: json['projectId']?.toString() ?? '',
        entityLabel: _opt(json['entityLabel']),
        kind: json['kind']?.toString() ?? '',
        moduleKey: json['moduleKey']?.toString() ?? '',
        objectId: json['objectId']?.toString() ?? '',
        code: _opt(json['code']),
        label: json['label']?.toString() ?? '',
        status: _opt(json['status']),
        launchUrl: json['launchUrl']?.toString() ?? '',
        kindLabel: _opt(json['kindLabel']),
        fields: _maps(json['fields']).map(RelatedObjectField.fromJson).toList(),
        unavailableReason: _opt(json['unavailableReason']),
        canRemove: json['canRemove'] == true,
        createdBy: json['createdBy']?.toString() ?? '',
        createdByName: _opt(json['createdByName']),
        createdAt: json['createdAt']?.toString() ?? '',
      );
}

class RelatedObjectList {
  final List<RelatedObject> items;
  final bool canAdd;
  final bool degraded;

  const RelatedObjectList({this.items = const [], this.canAdd = false, this.degraded = false});

  factory RelatedObjectList.fromJson(dynamic data) {
    final json = data is Map ? Map<String, dynamic>.from(data) : const <String, dynamic>{};
    return RelatedObjectList(
      items: _maps(json['items']).map(RelatedObject.fromJson).toList(),
      canAdd: json['canAdd'] == true,
      degraded: json['degraded'] == true,
    );
  }
}

class RelatedObjectKind {
  final String key;
  final String moduleKey;
  final String moduleLabel;
  final String label;

  /// Người xem tạo nhanh được hồ sơ loại này ngay trong hộp "Thêm liên kết" (module gốc vẫn kiểm quyền khi tạo).
  final bool create;

  const RelatedObjectKind({required this.key, this.moduleKey = '', this.moduleLabel = '', required this.label, this.create = false});

  factory RelatedObjectKind.fromJson(Map<String, dynamic> json) => RelatedObjectKind(
        key: json['key']?.toString() ?? '',
        moduleKey: json['moduleKey']?.toString() ?? '',
        moduleLabel: json['moduleLabel']?.toString() ?? '',
        label: json['label']?.toString() ?? '',
        create: json['create'] == true,
      );
}

class RelatedObjectCandidate {
  final String kind;
  final String id;
  final String? code;
  final String label;
  final String? status;
  final String? hint;

  const RelatedObjectCandidate({
    required this.kind,
    required this.id,
    this.code,
    required this.label,
    this.status,
    this.hint,
  });

  factory RelatedObjectCandidate.fromJson(Map<String, dynamic> json) => RelatedObjectCandidate(
        kind: json['kind']?.toString() ?? '',
        id: json['id']?.toString() ?? '',
        code: _opt(json['code']),
        label: json['label']?.toString() ?? '',
        status: _opt(json['status']),
        hint: _opt(json['hint']),
      );
}

/// Nhóm liên kết theo loại (tên nhóm = tên loại).
class RelatedObjectGroup {
  final String key;
  final String label;
  final List<RelatedObject> items;
  const RelatedObjectGroup(this.key, this.label, this.items);
}

/// Hàm thuần cùng logic với web `related-objects.model.ts`.
class RelatedObjectLogic {
  static const Map<String, String> unavailableNotes = {
    'module_unavailable': 'Không còn mở được hồ sơ này',
    'forbidden': 'Bạn không có quyền xem chi tiết',
    'not_found': 'Hồ sơ đã bị xoá',
    'unreachable': 'Tạm thời chưa tải được thông tin',
  };

  static final NumberFormat _vnd = NumberFormat('#,##0', 'vi');

  static String _fold(String s) => s.toLowerCase().trim();

  /// "Mã — Tên"; tên đã bắt đầu bằng mã thì giữ tên (web `relatedDisplayLabel`).
  static String displayLabel(String? code, String label) {
    final text = label.trim();
    final prefix = code?.trim() ?? '';
    if (prefix.isEmpty) return text;
    if (text.isEmpty) return prefix;
    return _fold(text).startsWith(_fold(prefix)) ? text : '$prefix — $text';
  }

  /// Dòng phụ của ứng viên: gợi ý phân biệt và trạng thái.
  static String? candidateDescription(String? hint, String? status) {
    final parts = [hint?.trim(), status?.trim()].whereType<String>().where((s) => s.isNotEmpty).toList();
    return parts.isEmpty ? null : parts.join(' · ');
  }

  /// Chỉ nhận đường dẫn nội bộ `/...` (không mở `javascript:` hay host lạ).
  static String? safeLaunchUrl(String? url) {
    final u = url?.trim() ?? '';
    if (!u.startsWith('/') || u.startsWith('//') || u.startsWith('/\\')) return null;
    return u;
  }

  static String? launchHref(RelatedObject item) {
    final reason = item.unavailableReason;
    if (reason != null && reason != 'unreachable') return null;
    return safeLaunchUrl(item.launchUrl);
  }

  /// Tiền "1.200.000 ₫", ngày "dd/mm/yyyy", trống "—".
  static String formatFieldValue(RelatedObjectField field) {
    final value = field.value;
    if (value == null || (value is String && value.trim().isEmpty)) return '—';
    if (field.type == 'money') {
      final amount = value is num ? value : num.tryParse(value.toString());
      return amount == null ? value.toString() : '${_vnd.format(amount.round())} ₫';
    }
    if (field.type == 'date') {
      final text = value.toString();
      if (RegExp(r'^\d{4}-\d{2}-\d{2}').hasMatch(text)) {
        final p = text.substring(0, 10).split('-');
        return '${p[2]}/${p[1]}/${p[0]}';
      }
      return text;
    }
    return value.toString();
  }

  static String groupLabel(RelatedObject item) {
    final label = item.kindLabel?.trim() ?? '';
    return label.isEmpty ? 'Hồ sơ khác' : label;
  }

  /// Gom theo loại, xếp theo tên nhóm.
  static List<RelatedObjectGroup> group(List<RelatedObject> items) {
    final groups = <String, RelatedObjectGroup>{};
    for (final item in items) {
      groups.putIfAbsent(item.kind, () => RelatedObjectGroup(item.kind, groupLabel(item), [])).items.add(item);
    }
    final list = groups.values.toList()..sort((a, b) => a.label.compareTo(b.label));
    return list;
  }

  /// "Gắn vào" của một liên kết trong danh sách dự án: dự án, hoặc mã + tên công việc.
  static String attachedToLabel(RelatedObject item, String? Function(String id) workItemLabel) {
    if (item.entityType == 'project') return 'Dự án';
    final label = item.entityLabel?.trim() ?? '';
    return label.isNotEmpty ? label : (workItemLabel(item.entityId) ?? 'Công việc');
  }
}

/// Một chỗ gắn của hồ sơ: dự án hoặc công việc đang gắn hồ sơ đó (tra ngược `GET /related-objects/by-object`, web
/// `RelatedProjectsList` của shared-ui).
class RelatedPlacement {
  final String id;
  final String entityType; // project | work_item
  final String entityId;
  final String? entityLabel;
  final String projectId;
  final String projectCode;
  final String projectName;

  const RelatedPlacement({
    required this.id,
    required this.entityType,
    required this.entityId,
    this.entityLabel,
    required this.projectId,
    required this.projectCode,
    required this.projectName,
  });

  bool get isWorkItem => entityType == 'work_item';

  /// Cùng dạng đường dẫn với web (`relatedProjectHref`), để mở bằng bộ điều hướng theo link của app.
  String get webLink {
    final project = Uri.encodeComponent(projectId);
    final hash = isWorkItem ? 'work-item/${Uri.encodeComponent(entityId)}' : 'project/$project';
    return '/modules/workspace?project=$project#projects/$hash';
  }

  factory RelatedPlacement.fromJson(Map<String, dynamic> json) => RelatedPlacement(
        id: (json['id'] ?? '').toString(),
        entityType: (json['entityType'] ?? 'project').toString(),
        entityId: (json['entityId'] ?? '').toString(),
        entityLabel: json['entityLabel']?.toString(),
        projectId: (json['projectId'] ?? '').toString(),
        projectCode: (json['projectCode'] ?? '').toString(),
        projectName: (json['projectName'] ?? '').toString(),
      );
}
