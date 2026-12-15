import 'package:flutter/material.dart';
import 'calendar_models.dart';

/// Đơn nghỉ/công tác CHƯA duyệt cho khối "Chờ duyệt" của Lịch biểu (`GET /api/platform/v1/calendar/pending`).
/// Chỉ người, loại đơn, ngày và người chờ duyệt; không có lý do, nơi đến hay nội dung chi tiết.
class CalendarPendingItem {
  final String key;
  final String kind; // LEAVE | TRIP
  final String requestId;
  final String? subjectUserId;
  final String? subjectName;
  final String title;

  /// Nơi đến của đơn công tác (như tiêu đề công tác đã duyệt); null với đơn nghỉ hoặc chưa khai.
  final String? destination;
  final DateTime fromDate; // 0 giờ địa phương
  final DateTime toDate;
  final bool halfDay;
  final List<String> approverNames;
  final Color color;
  final String? link;

  const CalendarPendingItem({
    required this.key,
    required this.kind,
    required this.requestId,
    this.subjectUserId,
    this.subjectName,
    required this.title,
    this.destination,
    required this.fromDate,
    required this.toDate,
    this.halfDay = false,
    this.approverNames = const [],
    required this.color,
    this.link,
  });

  static DateTime? _ymd(dynamic raw) {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw?.toString() ?? '');
    if (m == null) return null;
    return DateTime(int.parse(m.group(1)!), int.parse(m.group(2)!), int.parse(m.group(3)!));
  }

  /// Dòng sai hình dạng (thiếu mã đơn hoặc ngày) trả null để bỏ qua.
  static CalendarPendingItem? tryParse(Map<String, dynamic> json) {
    final kind = (json['kind'] ?? '').toString().toUpperCase();
    final requestId = (json['requestId'] ?? json['request_id'] ?? '').toString();
    final from = _ymd(json['fromDate'] ?? json['from_date']);
    final to = _ymd(json['toDate'] ?? json['to_date']) ?? from;
    if ((kind != 'LEAVE' && kind != 'TRIP') || requestId.isEmpty || from == null || to == null) return null;
    final names = (json['approverNames'] as List?)?.map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList() ?? const <String>[];
    return CalendarPendingItem(
      key: (json['key'] ?? '$kind:$requestId').toString(),
      kind: kind,
      requestId: requestId,
      subjectUserId: json['subjectUserId']?.toString(),
      subjectName: json['subjectName']?.toString(),
      title: (json['title'] ?? (kind == 'TRIP' ? 'Công tác' : 'Nghỉ phép')).toString(),
      fromDate: from,
      destination: (json['destination']?.toString().trim().isEmpty ?? true) ? null : json['destination'].toString().trim(),
      toDate: to.isBefore(from) ? from : to,
      halfDay: json['halfDay'] == true,
      approverNames: names,
      color: parseCalendarColor(json['color']?.toString(), source: kind),
      link: json['link']?.toString(),
    );
  }

  /// Đơn của chính mình mở ở "Đơn từ của tôi", đơn của người khác ở màn Duyệt đơn (như đơn đã duyệt trên lịch).
  bool isOwn(String? selfUserId) =>
      (selfUserId != null && selfUserId.isNotEmpty && subjectUserId == selfUserId) || (link?.contains('/modules/hrm/requests') == true);
}

class CalendarPendingGroup {
  final DateTime date;
  final List<CalendarPendingItem> items;
  const CalendarPendingGroup(this.date, this.items);
}

String _two(int v) => v.toString().padLeft(2, '0');
String _dm(DateTime d) => '${_two(d.day)}/${_two(d.month)}';

/// Nhóm theo ngày bắt đầu, tăng dần.
List<CalendarPendingGroup> groupPendingByStart(List<CalendarPendingItem> items) {
  final byDay = <DateTime, List<CalendarPendingItem>>{};
  for (final item in items) {
    byDay.putIfAbsent(item.fromDate, () => []).add(item);
  }
  final days = byDay.keys.toList()..sort();
  return [for (final d in days) CalendarPendingGroup(d, byDay[d]!)];
}

/// "T5 10/12" (T2..T7, CN).
String pendingGroupLabel(DateTime d) {
  const names = ['T2', 'T3', 'T4', 'T5', 'T6', 'T7', 'CN'];
  return '${names[d.weekday - 1]} ${_dm(d)}';
}

/// "Nửa ngày", "10/12 - 12/12 (3 ngày)", hoặc rỗng cho đơn một ngày.
String pendingRangeLabel(CalendarPendingItem item) {
  if (item.halfDay) return 'Nửa ngày';
  if (item.fromDate == item.toDate) return '';
  final days = DateTime.utc(item.toDate.year, item.toDate.month, item.toDate.day)
          .difference(DateTime.utc(item.fromDate.year, item.fromDate.month, item.fromDate.day))
          .inDays +
      1;
  return '${_dm(item.fromDate)} - ${_dm(item.toDate)} ($days ngày)';
}

/// Dòng phụ: "Công tác · Bình Phước" khi có nơi đến, không thì tên loại.
String pendingSubtitle(CalendarPendingItem item) =>
    (item.destination ?? '').isEmpty ? item.title : '${item.title} · ${item.destination}';

/// "Chờ A, B +2"; không biết người duyệt thì rỗng.
String pendingApproverLabel(List<String> names) {
  if (names.isEmpty) return '';
  final shown = names.take(2).join(', ');
  return 'Chờ $shown${names.length > 2 ? ' +${names.length - 2}' : ''}';
}

/// Đơn chờ duyệt CÓ GIAO với ngày [day] (đơn nhiều ngày hiện ở mọi ngày nó phủ).
List<CalendarPendingItem> pendingOnDay(List<CalendarPendingItem> items, DateTime day) {
  final d = DateTime(day.year, day.month, day.day);
  return items.where((i) => !i.fromDate.isAfter(d) && !i.toDate.isBefore(d)).toList();
}

/// Có hiện khối "Chờ duyệt" không: là quản lý (xem được người khác) hoặc đang có đơn chờ trong kỳ.
bool pendingEligible({required int peopleCount, required int pendingCount}) => peopleCount > 1 || pendingCount > 0;
