import 'mail_models.dart';

/// Phần thuần của Mail (nhóm theo ngày, trả lời/chuyển tiếp, kiểm địa chỉ), cùng luật với web `mail-model.ts` và `mail-rules.ts`.

final RegExp _email = RegExp(r'^[^\s@<>()\[\],;:"\\]+@[a-z0-9]([a-z0-9-]*[a-z0-9])?(\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$', caseSensitive: false);

bool isMailAddress(String value) => value.trim().length <= 254 && _email.hasMatch(value.trim());

/// Tách chuỗi nhiều địa chỉ (`,` `;` xuống dòng), bỏ trống và trùng, nhận `Tên <địa chỉ>`.
List<String> splitMailAddresses(String text) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in text.split(RegExp(r'[,;\n]+'))) {
    final match = RegExp(r'<([^<>]+)>\s*$').firstMatch(part.trim());
    final address = (match?.group(1) ?? part).trim();
    if (address.isEmpty || !seen.add(address.toLowerCase())) continue;
    out.add(address);
  }
  return out;
}

String escapeHtml(String text) => text.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');

/// Văn bản người dùng gõ → HTML (mỗi dòng một đoạn, dòng trống giữ khoảng cách).
String textToHtml(String text) => text.split('\n').map((line) => line.isEmpty ? '<p><br></p>' : '<p>${escapeHtml(line)}</p>').join();

DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

/// Nhãn nhóm ngày kiểu Outlook: Hôm nay, Hôm qua, Tuần này, Tuần trước, Tháng này, Cũ hơn.
String dateGroupLabel(DateTime? date, DateTime now) {
  if (date == null) return 'Không rõ ngày';
  final today = _day(now);
  final day = _day(date);
  if (!day.isBefore(today)) return 'Hôm nay';
  if (!day.isBefore(today.subtract(const Duration(days: 1)))) return 'Hôm qua';
  final weekStart = today.subtract(Duration(days: (now.weekday + 6) % 7));
  if (!day.isBefore(weekStart)) return 'Tuần này';
  if (!day.isBefore(weekStart.subtract(const Duration(days: 7)))) return 'Tuần trước';
  if (date.year == now.year && date.month == now.month) return 'Tháng này';
  return 'Cũ hơn';
}

class MailDateGroup {
  final String label;
  final List<MailListItem> items;
  MailDateGroup(this.label, this.items);
}

List<MailDateGroup> groupByDate(List<MailListItem> items, DateTime now) {
  final groups = <MailDateGroup>[];
  for (final item in items) {
    final label = dateGroupLabel(item.date, now);
    if (groups.isNotEmpty && groups.last.label == label) {
      groups.last.items.add(item);
    } else {
      groups.add(MailDateGroup(label, [item]));
    }
  }
  return groups;
}

String _two(int v) => v.toString().padLeft(2, '0');

/// Ngày ở danh sách: hôm nay là giờ, trong năm là ngày/tháng, khác năm đủ ngày.
String listDate(DateTime? date, DateTime now) {
  if (date == null) return '';
  if (!_day(date).isBefore(_day(now))) return '${_two(date.hour)}:${_two(date.minute)}';
  if (date.year == now.year) return '${_two(date.day)}/${_two(date.month)}';
  return '${_two(date.day)}/${_two(date.month)}/${date.year}';
}

String fullDate(DateTime? date) => date == null ? '' : '${_two(date.hour)}:${_two(date.minute)} ${_two(date.day)}/${_two(date.month)}/${date.year}';

String sizeLabel(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).round()} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

String normalizeSubject(String subject, String prefix) {
  final text = subject.trim();
  final pattern = prefix == 'Re' ? RegExp(r'^(re|trả lời)\s*:', caseSensitive: false) : RegExp(r'^(fwd?|chuyển tiếp)\s*:', caseSensitive: false);
  return pattern.hasMatch(text) ? text : '$prefix: $text'.trim();
}

/// Chủ đề chuẩn hoá để gom hội thoại (bỏ Re:/Fwd: lặp lại).
String conversationKey(String subject) {
  var text = subject.trim();
  final prefix = RegExp(r'^(re|fwd?|fw|trả lời|chuyển tiếp)\s*(\[\d+\])?\s*:\s*', caseSensitive: false);
  for (var i = 0; i < 6; i++) {
    final next = text.replaceFirst(prefix, '');
    if (next == text) break;
    text = next;
  }
  return text.replaceAll(RegExp(r'\s+'), ' ').toLowerCase();
}

/// Điền sẵn thư soạn: người nhận, chủ đề, phần trích dẫn thư gốc (HTML).
class MailSeed {
  final List<String> to;
  final List<String> cc;
  final String subject;
  final String quotedHtml;
  final Map<String, Object?>? replyTo;
  final Map<String, Object?>? forwardOf;

  const MailSeed({this.to = const [], this.cc = const [], this.subject = '', this.quotedHtml = '', this.replyTo, this.forwardOf});
}

String _quoted(MailMessage m, bool reply) {
  final body = m.html.isNotEmpty ? m.html : '<p>${escapeHtml(m.text).replaceAll('\n', '<br>')}</p>';
  final from = m.from == null ? '' : (m.from!.name.isEmpty ? escapeHtml(m.from!.address) : '${escapeHtml(m.from!.name)} &lt;${escapeHtml(m.from!.address)}&gt;');
  if (reply) return '<p>Vào ${escapeHtml(fullDate(m.date))}, $from đã viết:</p><blockquote>$body</blockquote>';
  return '<p>---------- Thư được chuyển tiếp ----------<br>Từ: $from<br>Ngày: ${escapeHtml(fullDate(m.date))}<br>Chủ đề: ${escapeHtml(m.subject)}</p>$body';
}

MailSeed replySeed(MailMessage m, String me, {bool all = false}) {
  final mine = me.toLowerCase();
  final target = m.replyTo.isNotEmpty ? m.replyTo.first : m.from;
  final to = <String>[if (target != null && target.address.toLowerCase() != mine) target.address];
  var cc = <String>[];
  if (all) {
    final known = {mine, ...to.map((e) => e.toLowerCase())};
    cc = {
      for (final a in [...m.to, ...m.cc])
        if (!known.contains(a.address.toLowerCase())) a.address,
    }.toList();
    if (to.isEmpty && m.to.isNotEmpty) to.add(m.to.first.address);
  }
  return MailSeed(
    to: to,
    cc: cc,
    subject: normalizeSubject(m.subject, 'Re'),
    quotedHtml: _quoted(m, true),
    replyTo: {'folder': m.folder, 'uid': m.uid, if (all) 'all': true},
  );
}

MailSeed forwardSeed(MailMessage m) => MailSeed(
  subject: normalizeSubject(m.subject, 'Fwd'),
  quotedHtml: _quoted(m, false),
  forwardOf: {'folder': m.folder, 'uid': m.uid, 'includeAttachments': m.files.isNotEmpty},
);

/// Thư mục hệ thống trước, thư mục tuỳ chỉnh sau (theo tên).
List<MailFolder> sortFolders(List<MailFolder> folders) {
  const order = {'inbox': 0, 'drafts': 1, 'sent': 2, 'archive': 3, 'junk': 4, 'trash': 5, 'other': 6};
  final copy = [...folders];
  copy.sort((a, b) {
    final c = (order[a.role] ?? 6).compareTo(order[b.role] ?? 6);
    return c != 0 ? c : a.name.toLowerCase().compareTo(b.name.toLowerCase());
  });
  return copy;
}
