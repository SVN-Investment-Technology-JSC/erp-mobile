/// Bỏ dấu (tiếng Việt và vài chữ Latin hay gặp) thành chữ trơn.
const Map<String, String> _foldGroups = {
  'a': 'àáảãạăằắẳẵặâầấẩẫậäå',
  'c': 'ç',
  'd': 'đ',
  'e': 'èéẻẽẹêềếểễệë',
  'i': 'ìíỉĩịîï',
  'n': 'ñ',
  'o': 'òóỏõọôồốổỗộơờớởỡợö',
  'u': 'ùúủũụưừứửữựûü',
  'y': 'ỳýỷỹỵÿ',
};

final Map<int, String> _foldMap = {
  for (final group in _foldGroups.entries)
    for (final rune in group.value.runes) rune: group.key,
};

bool _isCombiningMark(int rune) => rune >= 0x0300 && rune <= 0x036F;

/// Bỏ dấu tiếng Việt và chữ hoa (so khớp không phân biệt dấu): "Dự Án" → "du an". Dấu gõ dạng tổ hợp (NFD) cũng bỏ.
String foldSearchText(String input) {
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    if (_isCombiningMark(r)) continue;
    b.write(_foldMap[r] ?? String.fromCharCode(r));
  }
  return b.toString();
}

/// Khớp dạng `%từ%` (chứa chữ ở BẤT KỲ vị trí nào, không chỉ đầu chuỗi), không phân biệt hoa thường và dấu. Nhiều từ cách nhau bằng dấu cách thì
/// mọi từ đều phải có mặt (thứ tự tuỳ ý), nên gõ "phù mỹ dự án" vẫn ra "Dự án EVN Phù Mỹ". Ô tìm trống thì khớp tất cả.
/// Ô tìm Dự án / Công việc KHÔNG dùng hàm này mà dùng [compileSearch] + [searchScore] (khớp đầu từ, gõ có dấu thì so dấu).
bool matchesSearch(String query, Iterable<String?> fields) {
  final tokens = foldSearchText(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return true;
  final haystack = foldSearchText(fields.whereType<String>().join(' '));
  return tokens.every(haystack.contains);
}

// ---------------------------------------------------------------------------------------------------------------------
// Luật khớp chung của ô tìm Dự án và Công việc — port y hệt web `contracts-workspace/src/lib/search-match.ts`.
//
// Trước đây mỗi từ khớp như `%từ%` trên chuỗi đã bỏ dấu, nên gõ "hồng phong" thì "hong" khớp cả trong "pHÒNG", "kHÔNG" và gần như
// mọi dự án có chữ "Phòng ..." đều hiện ra. Luật mới:
// - Mỗi từ phải khớp ĐẦU một từ trong dữ liệu (không khớp giữa từ): "hong" khớp "Hồng", "hông", không khớp "phòng", "không".
// - Từ gõ CÓ DẤU thì so cả dấu: "hồng" chỉ khớp "Hồng...", không khớp "Hòng", "hông". Gõ không dấu thì không phân biệt dấu như cũ.
// - Trường mã (mã dự án, mã việc) vẫn khớp bất kỳ đoạn nào: gõ "024" vẫn ra "DA-2024-01".
// - Phải có ĐỦ mọi từ (ở trường nào cũng được trong các trường đã chọn), như cũ.
// Điểm liên quan để xếp kết quả: cả cụm từ đứng liền nhau đúng thứ tự (vd "Hồng Phong") lên đầu, rồi tới khớp ở trường chính (tên).
// ---------------------------------------------------------------------------------------------------------------------

/// Một từ của chữ tìm.
class SearchTerm {
  /// Chữ thường, giữ dấu (NFC).
  final String raw;

  /// Chữ thường, bỏ dấu, đ thành d.
  final String folded;

  /// Người gõ có dấu: so cả dấu.
  final bool accented;

  const SearchTerm({required this.raw, required this.folded, required this.accented});
}

/// Chữ tìm đã tách từ; luôn có ít nhất một từ.
class CompiledSearch {
  final List<SearchTerm> terms;
  const CompiledSearch(this.terms);
}

/// Một trường dữ liệu để so khớp.
class SearchField {
  final String? text;

  /// Trường mã: khớp bất kỳ đoạn nào, không cần đầu từ.
  final bool substring;

  /// Trường chính (tên dự án, tiêu đề việc): khớp ở đây được xếp cao hơn.
  final bool primary;

  const SearchField(this.text, {this.substring = false, this.primary = false});
}

final RegExp _tokenSplit = RegExp(r'[^\p{L}\p{M}\p{N}]+', unicode: true);

// Dart không có `String.normalize('NFC')`: dựng lại chữ tiếng Việt gõ dạng tổ hợp (chữ gốc + dấu mũ/móc/trăng + dấu thanh) thành chữ
// dựng sẵn, để "ồ" gõ kiểu tổ hợp hay dựng sẵn đều như nhau. Chữ không phải tiếng Việt giữ nguyên.

/// Dấu thanh tổ hợp → vị trí trong [_toned] (huyền, sắc, hỏi, ngã, nặng).
const Map<int, int> _toneSlot = {0x0300: 0, 0x0301: 1, 0x0309: 2, 0x0303: 3, 0x0323: 4};

/// Dấu mũ (U+0302), trăng (U+0306), móc (U+031B) tổ hợp: chữ gốc → chữ có dấu đó.
const Map<int, Map<String, String>> _shapeOf = {
  0x0302: {'a': 'â', 'e': 'ê', 'o': 'ô'},
  0x0306: {'a': 'ă'},
  0x031B: {'o': 'ơ', 'u': 'ư'},
};

/// Nguyên âm (đã có mũ/móc/trăng) → 5 dạng có thanh: huyền, sắc, hỏi, ngã, nặng.
const Map<String, String> _toned = {
  'a': 'àáảãạ',
  'ă': 'ằắẳẵặ',
  'â': 'ầấẩẫậ',
  'e': 'èéẻẽẹ',
  'ê': 'ềếểễệ',
  'i': 'ìíỉĩị',
  'o': 'òóỏõọ',
  'ô': 'ồốổỗộ',
  'ơ': 'ờớởỡợ',
  'u': 'ùúủũụ',
  'ư': 'ừứửữự',
  'y': 'ỳýỷỹỵ',
};

/// Chữ có mũ/móc/trăng → (chữ gốc, dấu tổ hợp).
const Map<String, (String, int)> _unshape = {
  'â': ('a', 0x0302),
  'ê': ('e', 0x0302),
  'ô': ('o', 0x0302),
  'ă': ('a', 0x0306),
  'ơ': ('o', 0x031B),
  'ư': ('u', 0x031B),
};

/// Chữ có thanh dựng sẵn → (nguyên âm đã có mũ/móc/trăng, vị trí thanh).
final Map<String, (String, int)> _untone = {
  for (final entry in _toned.entries)
    for (var slot = 0; slot < 5; slot += 1) entry.value[slot]: (entry.key, slot),
};

/// Nguyên âm tiếng Việt đang dựng: chữ gốc trơn, dấu mũ/móc/trăng, thanh; [rest] là dấu tổ hợp không gộp được (giữ nguyên).
class _Letter {
  _Letter(this.base, this.shape, this.tone);
  final String base;
  int? shape;
  int? tone;
  final StringBuffer rest = StringBuffer();

  /// Dấu tổ hợp [rune] gộp được vào chữ này không (thanh khi chưa có thanh, mũ/móc/trăng hợp chữ gốc khi chưa có).
  bool absorb(int rune) {
    final slot = _toneSlot[rune];
    if (slot != null && tone == null) {
      tone = slot;
      return true;
    }
    if (shape == null && (_shapeOf[rune]?.containsKey(base) ?? false)) {
      shape = rune;
      return true;
    }
    return false;
  }

  String compose() {
    final shaped = shape == null ? base : _shapeOf[shape]![base]!;
    final toned = tone == null ? shaped : _toned[shaped]![tone!];
    return '$toned$rest';
  }
}

_Letter? _letterOf(String char) {
  var shaped = char;
  int? tone;
  final untoned = _untone[char];
  if (untoned != null) {
    shaped = untoned.$1;
    tone = untoned.$2;
  }
  final unshaped = _unshape[shaped];
  if (unshaped != null) return _Letter(unshaped.$1, unshaped.$2, tone);
  if (_toned.containsKey(shaped)) return _Letter(shaped, null, tone);
  return null;
}

/// Chữ thường giữ dấu, chữ tiếng Việt về dạng dựng sẵn (như `normalize('NFC').toLowerCase()` của web).
String lowerAccented(String text) {
  final out = StringBuffer();
  _Letter? letter;
  for (final rune in text.toLowerCase().runes) {
    if (_isCombiningMark(rune) && letter != null) {
      if (!letter.absorb(rune)) letter.rest.writeCharCode(rune);
      continue;
    }
    if (letter != null) out.write(letter.compose());
    final char = String.fromCharCode(rune);
    letter = _letterOf(char);
    if (letter == null) out.write(char);
  }
  if (letter != null) out.write(letter.compose());
  return out.toString();
}

List<String> _tokens(String text) => text.split(_tokenSplit).where((t) => t.isNotEmpty).toList();

/// Đọc chữ tìm thành các từ; rỗng thì `null` (không tìm).
CompiledSearch? compileSearch(String? q, {int maxLength = 120}) {
  var source = q ?? '';
  if (source.length > maxLength * 10) source = source.substring(0, maxLength * 10);
  var raw = lowerAccented(source);
  if (raw.length > maxLength) raw = raw.substring(0, maxLength);
  final terms = <SearchTerm>[];
  for (final word in _tokens(raw)) {
    final folded = foldSearchText(word);
    terms.add(SearchTerm(raw: word, folded: folded, accented: folded != word));
  }
  return terms.isEmpty ? null : CompiledSearch(terms);
}

class _PreparedField {
  _PreparedField._(this.lower, this.folded, this.substring, this.primary)
      : lowerTokens = _tokens(lower),
        foldedTokens = _tokens(folded);

  factory _PreparedField(SearchField field) {
    final lower = lowerAccented(field.text ?? '');
    return _PreparedField._(lower, foldSearchText(lower), field.substring, field.primary);
  }

  final String lower;
  final String folded;
  final List<String> lowerTokens;
  final List<String> foldedTokens;
  final bool substring;
  final bool primary;
}

bool _termInField(SearchTerm term, _PreparedField field) {
  if (field.substring) return term.accented ? field.lower.contains(term.raw) : field.folded.contains(term.folded);
  return term.accented
      ? field.lowerTokens.any((token) => token.startsWith(term.raw))
      : field.foldedTokens.any((token) => token.startsWith(term.folded));
}

/// Cả cụm từ đứng liền nhau đúng thứ tự trong trường (từ cuối được khớp đầu từ, các từ trước phải trọn từ).
bool _phraseInField(List<SearchTerm> terms, _PreparedField field) {
  if (terms.length < 2) return false;
  final list = field.foldedTokens;
  final accentedList = field.lowerTokens;
  for (var start = 0; start + terms.length <= list.length; start += 1) {
    var ok = true;
    for (var index = 0; ok && index < terms.length; index += 1) {
      final term = terms[index];
      final source = term.accented ? accentedList : list;
      if (start + index >= source.length) {
        ok = false;
        continue;
      }
      final token = source[start + index];
      final want = term.accented ? term.raw : term.folded;
      ok = index == terms.length - 1 ? token.startsWith(want) : token == want;
    }
    if (ok) return true;
  }
  return false;
}

/// Điểm liên quan; 0 nghĩa là KHÔNG khớp (thiếu ít nhất một từ). Càng cao càng lên đầu:
/// cụm liền nhau ở trường chính > cụm liền nhau ở trường khác > đủ từ trong trường chính > đủ từ rải rác. Trường chính trùng hẳn chữ
/// tìm được cộng thêm.
int searchScore(CompiledSearch search, Iterable<SearchField> fields) {
  final prepared = [
    for (final field in fields)
      if (field.text != null && field.text!.isNotEmpty) _PreparedField(field),
  ];
  if (!search.terms.every((term) => prepared.any((field) => _termInField(term, field)))) return 0;
  final primary = prepared.where((field) => field.primary).toList();
  var score = 1;
  if (primary.any((field) => _phraseInField(search.terms, field))) {
    score += 300;
  } else if (prepared.any((field) => _phraseInField(search.terms, field))) {
    score += 200;
  }
  if (primary.any((field) => search.terms.every((term) => _termInField(term, field)))) score += 50;
  final wanted = search.terms.map((term) => term.folded).join(' ');
  if (primary.any((field) => field.foldedTokens.join(' ') == wanted)) score += 100;
  return score;
}

/// Có khớp không (đủ mọi từ theo luật đầu từ / dấu).
bool searchMatches(CompiledSearch search, Iterable<SearchField> fields) => searchScore(search, fields) > 0;

/// Lọc theo chữ tìm rồi xếp điểm liên quan giảm dần; cùng điểm giữ nguyên thứ tự đầu vào. Không tìm ([search] null) thì trả nguyên
/// danh sách.
List<T> rankBySearch<T>(Iterable<T> items, CompiledSearch? search, Iterable<SearchField> Function(T item) fieldsOf) {
  if (search == null) return items.toList();
  return rankByScore(items, (item) => searchScore(search, fieldsOf(item)));
}

/// Bỏ mục có điểm 0 rồi xếp điểm giảm dần; cùng điểm giữ nguyên thứ tự đầu vào (sắp ổn định).
List<T> rankByScore<T>(Iterable<T> items, int Function(T item) scoreOf) {
  final scored = <(int, int, T)>[];
  var index = 0;
  for (final item in items) {
    final score = scoreOf(item);
    if (score > 0) scored.add((score, index, item));
    index += 1;
  }
  scored.sort((a, b) => a.$1 != b.$1 ? b.$1 - a.$1 : a.$2 - b.$2);
  return [for (final entry in scored) entry.$3];
}
