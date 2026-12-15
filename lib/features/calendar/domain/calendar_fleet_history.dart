import 'package:intl/intl.dart';

/// Lịch sử điều chỉnh một chuyến điều xe (`GET /fleet/dispatches/:id/history`; web `CalendarDispatchHistory`): ai làm gì lúc nào, trường nào
/// đổi từ giá trị cũ sang mới (đã là tên dễ đọc), lý do, đăng ký gốc. Chưa có bảng ở máy chủ thì [available] = false.

String fleetHistoryActionLabel(String action) {
  switch (action) {
    case 'APPROVED':
      return 'Duyệt đăng ký, tạo chuyến';
    case 'UPDATED':
      return 'Điều chỉnh';
    case 'CANCELLED':
      return 'Huỷ chuyến';
    case 'RESTORED':
      return 'Khôi phục chuyến';
    default:
      return 'Xếp chuyến';
  }
}

class CalendarDispatchHistoryChange {
  final String field;
  final String label;
  final String? from;
  final String? to;

  const CalendarDispatchHistoryChange({required this.field, required this.label, this.from, this.to});

  factory CalendarDispatchHistoryChange.fromJson(Map<String, dynamic> json) => CalendarDispatchHistoryChange(
        field: (json['field'] ?? '').toString(),
        label: (json['label'] ?? json['field'] ?? '').toString(),
        from: json['from']?.toString(),
        to: json['to']?.toString(),
      );

  /// "Xe: 51A-1 (Innova) → 51B-2 (Transit)"; giá trị rỗng là "Trống".
  String get text => '$label: ${from ?? 'Trống'} → ${to ?? 'Trống'}';
}

class CalendarDispatchHistoryEntry {
  final String id;
  final String action;
  final DateTime createdAt;
  final String? actorName;
  final String? reason;
  final List<CalendarDispatchHistoryChange> changes;

  const CalendarDispatchHistoryEntry({
    required this.id,
    required this.action,
    required this.createdAt,
    this.actorName,
    this.reason,
    this.changes = const [],
  });

  factory CalendarDispatchHistoryEntry.fromJson(Map<String, dynamic> json) => CalendarDispatchHistoryEntry(
        id: (json['id'] ?? '').toString(),
        action: (json['action'] ?? 'CREATED').toString(),
        createdAt: DateTime.tryParse((json['createdAt'] ?? '').toString())?.toLocal() ?? DateTime.now(),
        actorName: json['actorName']?.toString(),
        reason: json['reason']?.toString(),
        changes: ((json['changes'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => CalendarDispatchHistoryChange.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );

  /// "10:00 21/12/2026 · Chị Hà" (tài xế, mức cơ bản, không có người làm).
  String get whenText => '${DateFormat('HH:mm dd/MM/yyyy').format(createdAt)}${(actorName ?? '').isNotEmpty ? ' · $actorName' : ''}';
}

class CalendarDispatchHistory {
  final bool available;
  final String level; // full | basic
  final String? requestId;
  final List<CalendarDispatchHistoryEntry> entries;

  const CalendarDispatchHistory({this.available = false, this.level = 'full', this.requestId, this.entries = const []});

  factory CalendarDispatchHistory.fromJson(Map<String, dynamic> json) => CalendarDispatchHistory(
        available: json['available'] == true,
        level: (json['level'] ?? 'full').toString(),
        requestId: json['requestId']?.toString(),
        entries: ((json['entries'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => CalendarDispatchHistoryEntry.fromJson(Map<String, dynamic>.from(e)))
            .toList(),
      );

  /// Chuyến đã duyệt từ đăng ký xe (và đã có bảng lịch sử): điều chỉnh, huỷ phải nêu lý do.
  bool get reasonRequired => available && (requestId ?? '').isNotEmpty;
}

/// Lỗi tiếng Việt của ô "Lý do điều chỉnh" (3 đến 500 ký tự), hoặc null khi hợp lệ. Bắt buộc khi [required]; không bắt buộc thì để trống được
/// nhưng đã nhập thì phải đủ độ dài.
String? fleetAdjustReasonError(String reason, {required bool required}) {
  final text = reason.trim();
  if (text.isEmpty) return required ? 'Nhập lý do điều chỉnh (3 đến 500 ký tự): chuyến này đã được duyệt từ đăng ký xe.' : null;
  if (text.length < 3) return 'Lý do điều chỉnh tối thiểu 3 ký tự.';
  if (text.length > 500) return 'Lý do điều chỉnh tối đa 500 ký tự.';
  return null;
}
