import '../../data/models/chat_models.dart';

/// Mốc hoạt động của cuộc hội thoại: tin cuối, không có thì lúc tạo. Không đọc được → null.
DateTime? conversationActivityAt(ChatConversation c) {
  for (final raw in [c.lastMessageAt, c.lastMessage?.createdAt, c.createdAt]) {
    final parsed = DateTime.tryParse((raw ?? '').trim());
    if (parsed != null) return parsed.toUtc();
  }
  return null;
}

/// Xếp danh sách hội thoại: cuộc ghim lên đầu (ghim sau lên trước), còn lại theo tin mới nhất (mới trên cùng).
/// `List.sort` của Dart không ổn định nên mọi cặp bằng nhau phải phân định bằng vị trí ban đầu, không trả 0.
/// [byTime] = false (đang tìm kiếm): chỉ đưa cuộc ghim lên đầu, giữ nguyên thứ tự xếp hạng của kết quả tìm.
List<ChatConversation> sortConversationsByLatest(Iterable<ChatConversation> input, {bool byTime = true}) {
  final entries = [for (var i = 0; i < input.length; i++) (index: i, conversation: input.elementAt(i))];
  entries.sort((a, b) {
    final x = a.conversation;
    final y = b.conversation;
    if (x.isPinned != y.isPinned) return x.isPinned ? -1 : 1;
    if (x.isPinned) {
      final pin = _compareDesc(DateTime.tryParse(x.pinnedAt ?? '')?.toUtc(), DateTime.tryParse(y.pinnedAt ?? '')?.toUtc());
      if (pin != 0) return pin;
    }
    if (byTime) {
      final time = _compareDesc(conversationActivityAt(x), conversationActivityAt(y));
      if (time != 0) return time;
    }
    return a.index.compareTo(b.index);
  });
  return [for (final e in entries) e.conversation];
}

/// Mới trước; không có mốc thì xuống cuối.
int _compareDesc(DateTime? a, DateTime? b) {
  if (a == null && b == null) return 0;
  if (a == null) return 1;
  if (b == null) return -1;
  return b.compareTo(a);
}
