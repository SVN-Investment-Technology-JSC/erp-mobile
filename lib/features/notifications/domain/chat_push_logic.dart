// Logic thuần của thông báo đẩy chat: chọn thẻ thông báo, nhận ra gói "đã đọc ở máy khác" và quyết định có báo hay không.
// (Tách khỏi `PushNotificationService` để kiểm thử không cần Firebase.)

/// Cuộc chat đang MỞ trên màn hình (màn `ChatThreadScreen`). Đang xem đúng cuộc nào thì tin mới của cuộc đó hiện ngay trước mắt, không cần
/// báo (web làm tương tự bằng `isWatching`). Màn chat đăng ký lúc mở và bỏ lúc đóng; dịch vụ đẩy nghe qua [onChanged].
class ChatActiveConversation {
  ChatActiveConversation._();

  static String? _current;

  /// Gọi mỗi khi cuộc đang xem đổi (`null` = không còn cuộc nào mở). Dịch vụ đẩy gắn vào để gỡ thông báo đang chờ và chỉnh banner iOS.
  static void Function(String? conversationId)? onChanged;

  static String? get current => _current;

  static void enter(String conversationId) {
    final id = conversationId.trim().toLowerCase();
    if (id.isEmpty || _current == id) return;
    _current = id;
    onChanged?.call(id);
  }

  /// Chỉ bỏ nếu vẫn là cuộc này (màn mới đã mở cuộc khác trước khi màn cũ đóng thì giữ nguyên).
  static void leave(String conversationId) {
    final id = conversationId.trim().toLowerCase();
    if (_current != id) return;
    _current = null;
    onChanged?.call(null);
  }
}

String _text(Map<String, dynamic> data, String key) => (data[key] ?? '').toString().trim();

/// Mã cuộc trò chuyện của gói đẩy chat (chữ thường), rỗng nếu không có.
String chatPushConversationId(Map<String, dynamic> data) {
  final id = _text(data, 'conversationId').isNotEmpty ? _text(data, 'conversationId') : _text(data, 'targetId');
  return id.toLowerCase();
}

/// Thẻ thông báo của một CUỘC chat: tin sau cùng thẻ thay tin trước nên một người nhắn nhiều tin vẫn chỉ một dòng.
String chatConversationTag(String conversationId) => 'ep-chat-conv:${conversationId.trim().toLowerCase()}';

/// Gói tin mới của kênh KHÁCH (SVN Connect): `type=connect.message` kèm mã hội thoại.
/// Loại gói đẩy cho nhân viên khi khách nhắn (ghép chuỗi để không bị nhầm là khoá dịch `connect.inbox.*`).
const String _staffInboxMessageType = 'connect.inbox' '.message';

bool isConnectMessagePush(Map<String, dynamic> data) {
  final type = _text(data, 'type').isNotEmpty ? _text(data, 'type') : _text(data, 'eventType');
  // `connect.inbox.message`: máy chủ mới đẩy cho NHÂN VIÊN khi khách nhắn (không còn chuông).
  return (type == 'connect.message' || type == _staffInboxMessageType) && _text(data, 'conversationId').isNotEmpty;
}

/// Thẻ thông báo tin khách của một hội thoại khách (máy chủ `chatExternalNoticeTag('connect', id)`): mở hội thoại thì gỡ thẻ này.
String connectConversationNoticeTag(String conversationId) => 'ep-chat-x:connect:${conversationId.trim().toLowerCase()}';

/// Các thẻ cần gỡ khi người dùng mở cuộc [conversationId]: thẻ chat nội bộ và thẻ tin khách (cùng màn chat dùng cho cả hai).
List<String> chatActiveConversationTags(String conversationId) => [chatConversationTag(conversationId), connectConversationNoticeTag(conversationId)];

/// Gói đẩy làm đổi số chưa đọc của khách phía NHÂN VIÊN: tin khách / khách gọi nhỡ (`connect.inbox.*`) và chuông kênh khách
/// (`category = customer-chat`: khách mới vào, được phân công, được giao trao đổi). Nhận được thì làm mới huy hiệu ngay.
bool isConnectStaffPush(Map<String, dynamic> data) {
  final type = _text(data, 'type').isNotEmpty ? _text(data, 'type') : _text(data, 'eventType');
  return type.startsWith('connect.inbox.') || _text(data, 'category') == 'customer-chat';
}

/// Gói chat tin mới (kể cả máy chủ cũ không gửi `tag`).
bool isChatMessagePush(Map<String, dynamic> data) {
  final type = _text(data, 'type').isNotEmpty ? _text(data, 'type') : _text(data, 'eventType');
  return type == 'chat.message' || (type.isEmpty && _text(data, 'module') == 'chat' && _text(data, 'messageId').isNotEmpty);
}

/// Thẻ thông báo của gói đẩy: `data.tag` do máy chủ gửi (theo cuộc); gói tin mới chat cũ không có thì tự dựng theo cuộc; còn lại `null`
/// (chỗ gọi dùng thẻ theo tin/bình luận như trước).
String? chatPushTag(Map<String, dynamic> data) {
  final explicit = _text(data, 'tag');
  if (explicit.isNotEmpty) return explicit;
  if (isChatMessagePush(data)) {
    final conversation = chatPushConversationId(data);
    if (conversation.isNotEmpty) return chatConversationTag(conversation);
  }
  return null;
}

/// Gói im lặng "người dùng đã đọc cuộc này ở máy khác": gỡ thông báo cùng thẻ trên máy này.
bool isChatReadCancel(Map<String, dynamic> data) {
  final type = _text(data, 'type');
  final action = _text(data, 'action').toLowerCase();
  if (type == 'chat.read') return true;
  return action == 'cancel' && _text(data, 'module') == 'chat' && type != 'chat.recalled';
}

/// Thẻ cần gỡ của gói "đã đọc": `data.tag`, không có thì thẻ theo cuộc; rỗng nếu thiếu cả hai.
String chatReadCancelTag(Map<String, dynamic> data) {
  final explicit = _text(data, 'tag');
  if (explicit.isNotEmpty) return explicit;
  final conversation = chatPushConversationId(data);
  return conversation.isEmpty ? '' : chatConversationTag(conversation);
}

/// Có bỏ qua thông báo của gói này không: tin mới của đúng cuộc đang mở thì không báo (chat khác vẫn báo).
bool shouldSuppressChatNotice(Map<String, dynamic> data, String? activeConversationId) {
  if (activeConversationId == null || activeConversationId.isEmpty) return false;
  if (!isChatMessagePush(data) && !isConnectMessagePush(data)) return false;
  return chatPushConversationId(data) == activeConversationId.toLowerCase();
}
