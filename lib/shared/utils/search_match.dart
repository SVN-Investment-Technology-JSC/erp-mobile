/// Bỏ dấu tiếng Việt và chữ hoa (so khớp không phân biệt dấu): "Dự Án" → "du an".
String foldSearchText(String input) {
  const from = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

/// Khớp dạng `%từ%` (chứa chữ ở BẤT KỲ vị trí nào, không chỉ đầu chuỗi), không phân biệt hoa thường và dấu. Nhiều từ cách nhau bằng dấu cách thì
/// mọi từ đều phải có mặt (thứ tự tuỳ ý), nên gõ "phù mỹ dự án" vẫn ra "Dự án EVN Phù Mỹ". Ô tìm trống thì khớp tất cả.
bool matchesSearch(String query, Iterable<String?> fields) {
  final tokens = foldSearchText(query).split(RegExp(r'\s+')).where((t) => t.isNotEmpty).toList();
  if (tokens.isEmpty) return true;
  final haystack = foldSearchText(fields.whereType<String>().join(' '));
  return tokens.every(haystack.contains);
}
