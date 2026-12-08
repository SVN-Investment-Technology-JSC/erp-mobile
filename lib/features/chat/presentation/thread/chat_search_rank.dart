// Xếp hạng kết quả tìm theo tên trong chat (cùng luật với web): ưu tiên TÊN GỌI, tức từ cuối của họ tên tiếng Việt.
// Gõ "tuyển" thì "Nguyễn Văn Tuyển" lên trước "Tuyển Dụng ..." hay người có "Tuyển" ở họ/đệm.

const Map<String, String> _foldGroups = {
  'a': 'àáạảãâầấậẩẫăằắặẳẵ',
  'e': 'èéẹẻẽêềếệểễ',
  'i': 'ìíịỉĩ',
  'o': 'òóọỏõôồốộổỗơờớợởỡ',
  'u': 'ùúụủũưừứựửữ',
  'y': 'ỳýỵỷỹ',
  'd': 'đ',
};
final Map<String, String> _foldMap = {
  for (final e in _foldGroups.entries)
    for (final ch in e.value.split('')) ch: e.key,
};

/// Chữ thường, bỏ dấu tiếng Việt.
String foldVietnamese(String s) {
  final buf = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    buf.write(_foldMap[ch] ?? ch);
  }
  return buf.toString();
}

List<String> _words(String s) => s.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();

/// Hạng của [name] với từ khoá [query]: số nhỏ = tốt hơn; null = không khớp.
/// (a) từ cuối của tên (tên gọi) bằng / bắt đầu bằng từ khoá, (b) từ khác trong tên khớp đầu từ, (c) khớp ở giữa.
/// Trong mỗi nhóm, khớp đúng dấu cao hơn khớp đã bỏ dấu.
int? nameMatchRank(String name, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return null;
  final qf = foldVietnamese(q);
  final lower = name.toLowerCase();
  final folded = foldVietnamese(name);
  final words = _words(lower);
  final foldedWords = _words(folded);
  if (words.isEmpty) return null;

  // Từ khoá nhiều từ ("văn tuyển"): khớp ở CUỐI tên thì cũng là tên gọi.
  final multi = q.contains(RegExp(r'\s'));
  bool lastMatches(String last, String lastQuery, String whole, String wholeQuery) =>
      multi ? whole.endsWith(wholeQuery) : last.startsWith(lastQuery);

  if (lastMatches(words.last, q, lower, _squash(q))) return 0;
  if (lastMatches(foldedWords.last, qf, folded, _squash(qf))) return 1;
  final other = multi ? lower.contains(_squash(q)) : words.any((w) => w.startsWith(q));
  if (other) return 2;
  final otherFolded = multi ? folded.contains(_squash(qf)) : foldedWords.any((w) => w.startsWith(qf));
  if (otherFolded) return 3;
  if (lower.contains(q)) return 4;
  if (folded.contains(qf)) return 5;
  return null;
}

String _squash(String s) => _words(s).join(' ');

/// Hạng của một mục có nhiều chuỗi tìm: lấy hạng tốt nhất trong các tên; nội dung khác chỉ khớp thì xếp sau mọi khớp tên (hạng 6).
int? searchRank(Iterable<String> names, String query, {Iterable<String> otherTexts = const []}) {
  int? best;
  for (final n in names) {
    final r = nameMatchRank(n, query);
    if (r != null && (best == null || r < best)) best = r;
  }
  if (best != null) return best;
  final qf = foldVietnamese(query.trim());
  if (qf.isEmpty) return null;
  for (final t in otherTexts) {
    if (foldVietnamese(t).contains(qf)) return 6;
  }
  return null;
}

/// Lọc theo từ khoá và sắp theo hạng; cùng hạng giữ nguyên thứ tự đầu vào (đang là tin mới nhất trước). Từ khoá rỗng: giữ nguyên.
List<T> rankedSearch<T>(
  Iterable<T> items,
  String query, {
  required Iterable<String> Function(T item) names,
  Iterable<String> Function(T item)? others,
}) {
  if (query.trim().isEmpty) return items.toList();
  final scored = <({T item, int rank, int index})>[];
  var i = 0;
  for (final item in items) {
    final r = searchRank(names(item), query, otherTexts: others?.call(item) ?? const []);
    if (r != null) scored.add((item: item, rank: r, index: i));
    i++;
  }
  scored.sort((a, b) => a.rank != b.rank ? a.rank.compareTo(b.rank) : a.index.compareTo(b.index));
  return [for (final s in scored) s.item];
}
