import 'package:flutter/painting.dart';

import 'search_match.dart' show foldSearchText;

bool _isCombiningMark(int unit) => unit >= 0x0300 && unit <= 0x036F;

/// Chữ [text] có chứa [query] không, không phân biệt hoa thường và dấu (đ → d, "thong bao" khớp "Thông báo"). [query] rỗng: khớp.
bool containsFolded(String text, String query) {
  final q = foldSearchText(query.trim());
  return q.isEmpty || foldSearchText(text).contains(q);
}

/// Các đoạn `[start, end)` của [text] khớp [query] theo bản bỏ dấu (không phân biệt hoa thường / dấu), không chồng nhau, theo thứ tự.
/// Khớp cả cụm trước; cả cụm không có thì khớp từng từ. Chỉ số là chỉ số của chính [text] (dấu tổ hợp ngay sau chữ khớp tính vào đoạn).
List<(int, int)> foldedMatchRanges(String text, String query) {
  final whole = foldSearchText(query.trim());
  if (whole.isEmpty || text.isEmpty) return const [];
  // Bản bỏ dấu của [text] và chỗ gốc (đầu, cuối) của từng đơn vị chữ trong bản đó.
  final folded = StringBuffer();
  final starts = <int>[];
  final ends = <int>[];
  var offset = 0;
  for (final rune in text.runes) {
    final width = rune > 0xFFFF ? 2 : 1;
    final piece = foldSearchText(String.fromCharCode(rune));
    for (var k = 0; k < piece.length; k++) {
      starts.add(offset);
      ends.add(offset + width);
    }
    folded.write(piece);
    offset += width;
  }
  final hay = folded.toString();

  List<(int, int)> find(String needle) {
    final out = <(int, int)>[];
    var from = 0;
    while (needle.isNotEmpty && from <= hay.length - needle.length) {
      final at = hay.indexOf(needle, from);
      if (at < 0) break;
      var end = ends[at + needle.length - 1];
      while (end < text.length && _isCombiningMark(text.codeUnitAt(end))) {
        end++;
      }
      out.add((starts[at], end));
      from = at + needle.length;
    }
    return out;
  }

  final phrase = find(whole);
  if (phrase.isNotEmpty) return phrase;
  final words = whole.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toSet();
  if (words.length < 2) return const [];
  final all = [for (final w in words) ...find(w)]..sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : b.$2 - a.$2);
  final merged = <(int, int)>[];
  for (final r in all) {
    if (merged.isNotEmpty && r.$1 < merged.last.$2) {
      if (r.$2 > merged.last.$2) merged[merged.length - 1] = (merged.last.$1, r.$2);
    } else {
      merged.add(r);
    }
  }
  return merged;
}

/// Đoạn trích một dòng của [text] quanh chỗ khớp [query] đầu tiên: chữ nhiều dòng gộp một dòng; chỗ khớp nằm xa thì cắt bớt phía trước
/// (giữ khoảng [lead] ký tự, bắt đầu ở đầu một từ) và thêm "…".
String searchSnippet(String text, String query, {int lead = 24}) {
  final flat = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  final ranges = foldedMatchRanges(flat, query);
  if (ranges.isEmpty || ranges.first.$1 <= lead) return flat;
  var start = ranges.first.$1 - lead;
  final space = flat.indexOf(' ', start);
  if (space >= 0 && space < ranges.first.$1) start = space + 1;
  // Không cắt giữa cặp ký tự thay thế (emoji) hay trước dấu tổ hợp.
  while (start > 0 && (_isCombiningMark(flat.codeUnitAt(start)) || (flat.codeUnitAt(start) & 0xFC00) == 0xDC00)) {
    start--;
  }
  return '…${flat.substring(start)}';
}

/// Chữ [text] tách thành các đoạn để tô chữ khớp [query] (không phân biệt dấu) bằng [highlight]; phần còn lại dùng kiểu của khung chữ.
List<TextSpan> highlightSearchSpans(String text, String query, {TextStyle? highlight}) {
  final ranges = foldedMatchRanges(text, query);
  if (ranges.isEmpty) return [TextSpan(text: text)];
  final style = highlight ?? const TextStyle(fontWeight: FontWeight.w800);
  final spans = <TextSpan>[];
  var at = 0;
  for (final (start, end) in ranges) {
    if (start > at) spans.add(TextSpan(text: text.substring(at, start)));
    spans.add(TextSpan(text: text.substring(start, end), style: style));
    at = end;
  }
  if (at < text.length) spans.add(TextSpan(text: text.substring(at)));
  return spans;
}
