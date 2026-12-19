import '../../../connect/domain/connect_models.dart';
import '../../../connect/presentation/chat_list/connect_chat_list.dart';
import '../../data/models/chat_models.dart';
import 'chat_conversation_order.dart';

/// Một dòng của danh sách "Gần đây" trong tab Nội bộ: hội thoại nội bộ, hoặc hội thoại với khách của mình (SVN Connect, nhãn "Khách").
sealed class ChatListEntry {
  const ChatListEntry();
}

class InternalChatEntry extends ChatListEntry {
  const InternalChatEntry(this.conversation);
  final ChatConversation conversation;
}

class CustomerChatEntry extends ChatListEntry {
  const CustomerChatEntry(this.item);
  final ConnectInboxItem item;
}

/// Xếp chung: cuộc nội bộ đã ghim giữ trên cùng (đúng thứ tự [internal] đã xếp), còn lại theo tin mới nhất giữa nội bộ và khách.
/// [byTime] = false (đang tìm): giữ thứ tự xếp hạng của nội bộ, khách khớp tên nối sau.
List<ChatListEntry> mergeChatListEntries(List<ChatConversation> internal, List<ConnectInboxItem> customers, {bool byTime = true}) {
  final out = <ChatListEntry>[];
  if (!byTime || customers.isEmpty) {
    return [for (final c in internal) InternalChatEntry(c), for (final i in customers) CustomerChatEntry(i)];
  }
  final pinned = internal.where((c) => c.isPinned);
  out.addAll(pinned.map(InternalChatEntry.new));
  final rest = [
    for (final (i, c) in internal.where((c) => !c.isPinned).indexed) (at: conversationActivityAt(c), order: i, entry: InternalChatEntry(c) as ChatListEntry),
    for (final (i, item) in customers.indexed) (at: connectChatActivityAt(item), order: internal.length + i, entry: CustomerChatEntry(item) as ChatListEntry),
  ];
  rest.sort((a, b) {
    final x = a.at;
    final y = b.at;
    if (x != null && y != null && x != y) return y.compareTo(x);
    if (x == null && y != null) return 1;
    if (x != null && y == null) return -1;
    return a.order.compareTo(b.order);
  });
  out.addAll(rest.map((e) => e.entry));
  return out;
}
