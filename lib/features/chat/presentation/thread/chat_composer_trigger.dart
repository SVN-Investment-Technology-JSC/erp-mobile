import 'package:flutter/widgets.dart';

/// Ký tự gợi mở bảng chọn đang gõ trong ô soạn (vd. "/" chèn mẫu trả lời nhanh, "#" gắn đơn/chứng từ): vị trí ký tự và con trỏ,
/// đoạn `[start, end)` sẽ được thay khi chọn.
class ChatComposerTriggerQuery {
  const ChatComposerTriggerQuery({required this.char, required this.query, required this.start, required this.end});
  final String char;

  /// Chữ gõ sau ký tự gợi mở (chưa có khoảng trắng).
  final String query;
  final int start;
  final int end;

  @override
  bool operator ==(Object other) => other is ChatComposerTriggerQuery && other.char == char && other.query == query && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(char, query, start, end);
}

/// Tìm ký tự gợi mở ngay trước con trỏ (web `findComposerTrigger`): đứng đầu ô hoặc sau khoảng trắng/xuống dòng, từ đó tới con trỏ không có
/// khoảng trắng và không quá [maxLength] ký tự. "https://..." không mở bảng (dấu "/" đứng sau ":").
ChatComposerTriggerQuery? findChatComposerTrigger(String text, int caret, List<String> chars, {int maxLength = 30}) {
  if (chars.isEmpty) return null;
  final end = caret.clamp(0, text.length);
  final space = RegExp(r'\s');
  for (var i = end - 1; i >= 0 && end - i <= maxLength + 1; i--) {
    final ch = text[i];
    if (space.hasMatch(ch)) return null;
    if (chars.contains(ch)) {
      if (i == 0 || space.hasMatch(text[i - 1])) return ChatComposerTriggerQuery(char: ch, query: text.substring(i + 1, end), start: i, end: end);
      return null;
    }
  }
  return null;
}

/// Tham số dựng bảng chọn của một ký tự gợi mở.
class ChatComposerTriggerArgs {
  const ChatComposerTriggerArgs({required this.query, required this.insert, required this.close});

  /// Chữ gõ sau ký tự gợi mở.
  final String query;

  /// Thay đoạn từ ký tự gợi mở tới con trỏ bằng [text] (con trỏ đứng sau đoạn chèn).
  final void Function(String text) insert;

  /// Đóng bảng (giữ đóng khi người dùng gõ tiếp cùng chữ đó).
  final VoidCallback close;
}

/// Bảng chọn hiện phía trên ô soạn khi đang gõ [char] (chỗ cắm của nguồn chat: mẫu trả lời "/" của nhân viên kênh khách, "#" của phần khác).
class ChatComposerTrigger {
  const ChatComposerTrigger({required this.char, required this.builder});
  final String char;
  final Widget Function(BuildContext context, ChatComposerTriggerArgs args) builder;
}

/// Mục thêm vào menu "⋯" ở đầu khung chat (vd. "Tin nhắn đã lưu"). [run] trả mã tin cần cuộn tới trong khung đang mở (null = không cuộn).
class ChatThreadMenuAction {
  const ChatThreadMenuAction({required this.id, required this.label, required this.icon, required this.run, this.slot});
  final String id;
  final String label;
  final IconData icon;

  /// Vị trí icon (MobileIconSlots) của mục; web gán icon thì vẽ icon web thay [icon].
  final String? slot;
  final Future<String?> Function(BuildContext context) run;
}
