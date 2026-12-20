import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Màu tên được nhắc trong ô soạn: cùng màu với `ChatMessageBody` (bong bóng tin) để nhìn là biết đó là lời nhắc.
const Color kMentionComposerColor = WebPalette.info500;

/// Ô soạn tin tô xanh tên người ĐÃ CHỌN từ danh sách gợi ý (`@Họ Tên`) và `@all` (khi nhóm cho phép), để phân biệt với nội dung tin.
///
/// Chỉ đổi MÀU, không đổi độ đậm hay cỡ chữ: bề rộng chữ phải đúng như chữ thường, nếu không con trỏ lệch khỏi chữ.
/// Chữ gõ tay "@abc" chưa chọn từ gợi ý thì để nguyên (không được gửi như lời nhắc nên không tô).
class MentionTextEditingController extends TextEditingController {
  MentionTextEditingController({super.text});

  List<String> _names = const [];
  bool _allowAll = false;
  RegExp? _pattern;

  /// Tên đang được tô (không tính `@all`).
  List<String> get mentionNames => _names;

  bool get allowAll => _allowAll;

  static List<String> _normalized(Iterable<String> names) => <String>{
        for (final name in names)
          if (name.trim().isNotEmpty) name.trim(),
      }.toList()
        ..sort((a, b) => b.length.compareTo(a.length));

  /// Danh sách tên và cờ `@all` này đã đúng với đang tô chưa (để khỏi đặt lại / vẽ lại thừa).
  bool hasMentions(Iterable<String> names, {required bool allowAll}) {
    final next = _normalized(names);
    if (allowAll != _allowAll || next.length != _names.length) return false;
    for (var i = 0; i < next.length; i++) {
      if (next[i] != _names[i]) return false;
    }
    return true;
  }

  /// Đặt lại tên cần tô; chỉ báo thay đổi khi khác danh sách cũ.
  void setMentions(Iterable<String> names, {required bool allowAll}) {
    if (hasMentions(names, allowAll: allowAll)) return;
    _names = _normalized(names);
    _allowAll = allowAll;
    _pattern = _buildPattern();
    notifyListeners();
  }

  /// Thêm một tên vừa chọn ngay lúc chèn (trước khi giá trị ô đổi, để lần vẽ đầu đã có màu).
  void addMention(String name) {
    if (name.trim().isEmpty || _names.contains(name.trim())) return;
    _names = [..._names, name.trim()]..sort((a, b) => b.length.compareTo(a.length));
    _pattern = _buildPattern();
  }

  RegExp? _buildPattern() {
    final parts = <String>[..._names.map(RegExp.escape), if (_allowAll) 'all'];
    if (parts.isEmpty) return null;
    // Tên dài trước để "@Nguyễn Văn An" không bị khớp thành "@An"; sau tên phải là khoảng trắng, hết chuỗi hoặc dấu câu.
    return RegExp('(?:^|(?<=\\s))@(?:${parts.join('|')})(?=\\s|\$|[.,!?;:])', caseSensitive: false);
  }

  /// Các đoạn `[start, end)` của chuỗi được tô (để kiểm thử).
  List<(int, int)> mentionRanges(String text) {
    final pattern = _pattern;
    if (pattern == null) return const [];
    return [for (final m in pattern.allMatches(text)) (m.start, m.end)];
  }

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final value = this.value;
    final ranges = mentionRanges(value.text);
    // Đang gõ tiếng Việt qua bộ gõ (vùng gạch chân): giữ cách vẽ mặc định để không phá vùng soạn thảo.
    if (ranges.isEmpty || (withComposing && value.composing.isValid && !value.composing.isCollapsed)) {
      return super.buildTextSpan(context: context, style: style, withComposing: withComposing);
    }
    final text = value.text;
    final highlight = (style ?? const TextStyle()).copyWith(color: kMentionComposerColor);
    final spans = <InlineSpan>[];
    var last = 0;
    for (final (start, end) in ranges) {
      if (start > last) spans.add(TextSpan(text: text.substring(last, start), style: style));
      spans.add(TextSpan(text: text.substring(start, end), style: highlight));
      last = end;
    }
    if (last < text.length) spans.add(TextSpan(text: text.substring(last), style: style));
    return TextSpan(style: style, children: spans);
  }
}
