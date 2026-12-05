// Mô hình "Trợ lý báo / gom nhóm / tóm tắt" trên màn hình phân hệ (web contracts-assistant: `AssistantReport`,
// `AssistantBriefResponse`, `AssistantSummaryResponse`; `module-shell/assistant-*.tsx`).

/// Một dòng của thẻ báo: việc đang chờ người dùng ở một chỗ.
class AssistantReportRow {
  final String label;
  final int count;
  final String unit;
  final String href;
  final String? note;
  const AssistantReportRow({required this.label, required this.count, required this.unit, required this.href, this.note});

  factory AssistantReportRow.fromJson(Map<String, dynamic> j) => AssistantReportRow(
        label: j['label']?.toString() ?? '',
        count: (j['count'] as num?)?.toInt() ?? 0,
        unit: j['unit']?.toString() ?? '',
        href: j['href']?.toString() ?? '',
        note: (j['note']?.toString() ?? '').isEmpty ? null : j['note'].toString(),
      );
}

/// `GET /api/assistant/v1/report` khi `status == 'ready'`.
class AssistantReportData {
  final List<AssistantReportRow> rows;
  final String? firstTitle;
  final String? firstDue;
  final String? firstHref;

  /// Mã từng việc trong thẻ: có mã chưa từng hiện thì mới báo lại.
  final List<String> marks;

  /// Trợ lý còn đang gom một phần: hỏi lại sau chừng này.
  final int? retryAfterMs;

  const AssistantReportData({required this.rows, required this.marks, this.firstTitle, this.firstDue, this.firstHref, this.retryAfterMs});

  static AssistantReportData? fromJson(Map<String, dynamic> j) {
    if (j['status'] != 'ready') return null;
    final first = j['first'] is Map ? Map<String, dynamic>.from(j['first'] as Map) : null;
    return AssistantReportData(
      rows: [
        for (final r in (j['rows'] as List? ?? const []))
          if (r is Map) AssistantReportRow.fromJson(Map<String, dynamic>.from(r)),
      ],
      marks: [for (final m in (j['marks'] as List? ?? const [])) m.toString()],
      firstTitle: first?['title']?.toString(),
      firstDue: first?['due']?.toString(),
      firstHref: first?['href']?.toString(),
      retryAfterMs: (j['retryAfterMs'] as num?)?.toInt(),
    );
  }

  /// Có việc chưa từng báo cho người này.
  bool hasNews(Set<String> seen) => marks.any((m) => !seen.contains(m));
}

/// `2026-12-04 17:00` → `hôm nay 17:00`, ngày khác → `03/12/2026` (web `dueLabel`).
String assistantDueLabel(String due, DateTime now) {
  final parts = due.split(' ');
  final day = parts.first;
  String two(int n) => n.toString().padLeft(2, '0');
  final today = '${now.year}-${two(now.month)}-${two(now.day)}';
  if (day == today) return ['hôm nay', if (parts.length > 1 && parts[1].isNotEmpty) parts[1]].join(' ');
  final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(day);
  return m == null ? day : '${m[3]}/${m[2]}/${m[1]}';
}

// ---------------------------------------------------------------- Gom nhóm danh sách (brief)

/// Một đơn màn hình đang tính là của người dùng; mọi số trong bảng tính từ đây.
class AssistantBriefRow {
  final String id;

  /// Danh sách không tính giờ thì bỏ trống: chỉ hiện số đơn.
  final int? minutes;

  /// Tên hiện ở phần đơn có cảnh báo, ví dụ người gửi.
  final String label;
  const AssistantBriefRow({required this.id, required this.label, this.minutes});
}

class AssistantBriefGroup {
  final String label;
  final List<String> ids;
  const AssistantBriefGroup(this.label, this.ids);
}

class AssistantBriefFlag {
  final String id;
  final String text;
  final num stated;
  final num actual;
  const AssistantBriefFlag({required this.id, required this.text, required this.stated, required this.actual});
}

/// Phản hồi `POST /api/assistant/v1/briefs/{key}` khi `ready`.
class AssistantBriefReady {
  final String title;
  final List<AssistantBriefGroup> groups;
  final List<AssistantBriefFlag> flags;
  const AssistantBriefReady({required this.title, required this.groups, required this.flags});

  static AssistantBriefReady? fromJson(Map<String, dynamic> j) {
    if (j['status'] != 'ready') return null;
    return AssistantBriefReady(
      title: j['title']?.toString() ?? '',
      groups: [
        for (final g in (j['groups'] as List? ?? const []))
          if (g is Map) AssistantBriefGroup(g['label']?.toString() ?? '', [for (final i in (g['ids'] as List? ?? const [])) i.toString()]),
      ],
      flags: [
        for (final f in (j['flags'] as List? ?? const []))
          if (f is Map)
            AssistantBriefFlag(
              id: f['id']?.toString() ?? '',
              text: f['text']?.toString() ?? '',
              stated: (f['stated'] as num?) ?? 0,
              actual: (f['actual'] as num?) ?? 0,
            ),
      ],
    );
  }
}

/// Một nhóm đã đối chiếu với danh sách hiện tại: đơn vừa duyệt xong tự rời nhóm (web `AssistantBrief`).
class AssistantBriefView {
  final String label;
  final List<AssistantBriefRow> rows;
  const AssistantBriefView(this.label, this.rows);
}

/// Nhóm hiển thị: các nhóm Trợ lý trả (chỉ giữ đơn còn trong [items]) và "Chưa xếp" cho đơn không thuộc nhóm nào.
List<AssistantBriefView> assistantBriefGroups(AssistantBriefReady brief, List<AssistantBriefRow> items) {
  final grouped = {for (final g in brief.groups) ...g.ids};
  return [
    for (final g in brief.groups) AssistantBriefView(g.label, [for (final i in items) if (g.ids.contains(i.id)) i]),
    AssistantBriefView('Chưa xếp', [for (final i in items) if (!grouped.contains(i.id)) i]),
  ].where((g) => g.rows.isNotEmpty).toList();
}

/// Cờ cảnh báo của các đơn còn trong danh sách.
List<({AssistantBriefFlag flag, AssistantBriefRow row})> assistantBriefFlags(AssistantBriefReady brief, List<AssistantBriefRow> items) => [
      for (final f in brief.flags)
        for (final r in items)
          if (r.id == f.id) (flag: f, row: r),
    ];

/// Đơn có cảnh báo không chọn chung theo nhóm: người dùng mở riêng từng đơn.
List<String> assistantSelectableIds(List<AssistantBriefRow> rows, List<({AssistantBriefFlag flag, AssistantBriefRow row})> flags) =>
    [for (final r in rows) if (!flags.any((f) => f.flag.id == r.id)) r.id];

/// "N đơn · X giờ" (web `totals`).
String assistantBriefTotals(List<AssistantBriefRow> rows) {
  if (rows.any((r) => r.minutes != null)) {
    final minutes = rows.fold<int>(0, (sum, r) => sum + (r.minutes ?? 0));
    return '${rows.length} đơn · ${assistantHours(minutes)}';
  }
  return '${rows.length} đơn';
}

/// Số giờ, tối đa 2 chữ số thập phân, dấu phẩy kiểu Việt Nam.
String assistantHours(num minutes) {
  var text = (minutes / 60).toStringAsFixed(2);
  text = text.replaceFirst(RegExp(r'\.?0+$'), '');
  return '${text.replaceAll('.', ',')} giờ';
}

// ---------------------------------------------------------------- Tóm tắt một hồ sơ (summary)

/// Một dòng trao đổi người xem đang thấy.
class AssistantSummaryNote {
  final DateTime at;
  final String by;
  final String text;
  const AssistantSummaryNote({required this.at, required this.by, required this.text});

  Map<String, dynamic> toJson() => {'at': at.toUtc().toIso8601String(), 'by': by, 'text': text};
}

/// Việc còn chờ; `note` là vị trí của dòng làm căn cứ trong `notes` đã gửi.
class AssistantSummaryPoint {
  final String text;
  final int note;
  const AssistantSummaryPoint(this.text, this.note);
}

class AssistantSummaryReady {
  final String text;
  final List<AssistantSummaryPoint> open;
  const AssistantSummaryReady(this.text, this.open);

  static AssistantSummaryReady? fromJson(Map<String, dynamic> j) {
    if (j['status'] != 'ready') return null;
    return AssistantSummaryReady(j['text']?.toString() ?? '', [
      for (final p in (j['open'] as List? ?? const []))
        if (p is Map) AssistantSummaryPoint(p['text']?.toString() ?? '', (p['note'] as num?)?.toInt() ?? -1),
    ]);
  }
}

/// Số dòng tối đa của một lời gọi tóm tắt (`AssistantSummaryRequest`).
const int assistantSummaryMaxNotes = 200;

/// Thân yêu cầu tóm tắt: bỏ dòng trống, lấy tối đa [assistantSummaryMaxNotes] dòng mới nhất.
Map<String, dynamic> assistantSummaryRequest(String subject, List<AssistantSummaryNote> notes) {
  final kept = [for (final n in notes) if (n.text.trim().isNotEmpty) n];
  final tail = kept.length > assistantSummaryMaxNotes ? kept.sublist(kept.length - assistantSummaryMaxNotes) : kept;
  return {'subject': subject, 'notes': [for (final n in tail) n.toJson()]};
}
