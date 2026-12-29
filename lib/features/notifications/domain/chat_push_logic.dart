import 'dart:convert';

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

/// Thẻ thông báo của một CUỘC chat nội bộ, ĐÚNG như máy chủ (`chatConversationNoticeTag` = `ep-chat-c:<id>`, Android `tag`, iOS `apns-collapse-id`
/// và `thread-id`): tin sau cùng thẻ thay tin trước nên một người nhắn nhiều tin vẫn chỉ một dòng; mở / đọc cuộc thì gỡ đúng thẻ này.
String chatConversationTag(String conversationId) => 'ep-chat-c:${conversationId.trim().toLowerCase()}';

/// Thẻ theo cuộc của bản app cũ (`ep-chat-conv:`), còn có thể treo trên máy sau khi cập nhật: vẫn gỡ khi mở cuộc.
String chatLegacyConversationTag(String conversationId) => 'ep-chat-conv:${conversationId.trim().toLowerCase()}';

/// Gói tin mới của kênh KHÁCH (ERP Connect): `type=connect.message` kèm mã hội thoại.
/// Loại gói đẩy cho nhân viên khi khách nhắn (ghép chuỗi để không bị nhầm là khoá dịch `connect.inbox.*`).
const String _staffInboxMessageType = 'connect.inbox' '.message';

bool isConnectMessagePush(Map<String, dynamic> data) {
  final type = _text(data, 'type').isNotEmpty ? _text(data, 'type') : _text(data, 'eventType');
  // `connect.inbox.message`: máy chủ mới đẩy cho NHÂN VIÊN khi khách nhắn (không còn chuông).
  return (type == 'connect.message' || type == _staffInboxMessageType) && _text(data, 'conversationId').isNotEmpty;
}

/// Thẻ thông báo tin khách của một hội thoại khách (máy chủ `chatExternalNoticeTag('connect', id)`): mở hội thoại thì gỡ thẻ này.
String connectConversationNoticeTag(String conversationId) => 'ep-chat-x:connect:${conversationId.trim().toLowerCase()}';

/// Các thẻ cần gỡ khi người dùng mở cuộc [conversationId]: thẻ chat nội bộ (cả thẻ cũ của app) và thẻ tin khách (cùng màn chat dùng cho cả hai).
/// Thẻ của doanh nghiệp mình là khách (`connect:<mã-dn>:<id>`) cần mã doanh nghiệp: gỡ bằng cách dò thông báo đang hiện ([chatNoticeConversationOf]).
List<String> chatActiveConversationTags(String conversationId) =>
    [chatConversationTag(conversationId), chatLegacyConversationTag(conversationId), connectConversationNoticeTag(conversationId)];

/// Mã cuộc (chữ thường) của một thông báo chat đang hiện, đọc từ thẻ (Android `tag`, iOS `thread-id`): chat nội bộ `ep-chat-c:<id>` (và thẻ cũ
/// `ep-chat-conv:<id>`), tin khách phía nhân viên `ep-chat-x:<nguồn>:<id>`, tin phía khách / cầu nối `connect:<mã-dn>:<id>`. Thẻ theo TIN (chat công việc
/// `ep-chat:<tin>`, bình luận) hay thẻ khác: null.
String? chatNoticeConversationOf(String? tag) {
  final t = (tag ?? '').trim().toLowerCase();
  if (t.isEmpty) return null;
  String? tail(String prefix, {int extraSegments = 0}) {
    if (!t.startsWith(prefix)) return null;
    final parts = t.substring(prefix.length).split(':');
    if (parts.length != extraSegments + 1) return null;
    final id = parts.last.trim();
    return id.isEmpty ? null : id;
  }

  return tail('ep-chat-c:') ?? tail('ep-chat-conv:') ?? tail('ep-chat-x:', extraSegments: 1) ?? tail('connect:', extraSegments: 1);
}

/// Mã cuộc của thông báo TIN CHAT do app tự hiện (lúc app mở), đọc từ payload JSON đã lưu; dùng khi thẻ là thẻ theo tin (chat công việc).
/// Chỉ nhận gói tin mới (chat nội bộ / công việc / khách): thông báo cuộc gọi, chuông nghiệp vụ cũng mang `conversationId` nhưng không được gỡ theo cuộc.
String? chatNoticePayloadConversationOf(String? payload) {
  final p = payload ?? '';
  if (p.isEmpty || !p.contains('conversationId')) return null;
  try {
    final decoded = jsonDecode(p);
    if (decoded is! Map) return null;
    final data = Map<String, dynamic>.from(decoded);
    if (!isChatMessagePush(data) && !isConnectMessagePush(data)) return null;
    final id = chatPushConversationId(data);
    return id.isEmpty ? null : id;
  } catch (_) {
    return null;
  }
}

/// Một thông báo đang hiện trên máy (Android: `tag`; iOS: `thread-id` ở [key]), đủ để biết nó thuộc cuộc nào.
class ShownChatNotice {
  const ShownChatNotice({this.id, this.key, this.payload});

  /// Mã thông báo của plugin (thông báo app tự hiện); thông báo FCM tự hiện của iOS: null.
  final int? id;

  /// Android: thẻ; iOS: `thread-id`.
  final String? key;
  final String? payload;

  /// Cuộc của thông báo (theo thẻ, không có thì theo payload); null = không phải thông báo của một cuộc chat.
  String? get conversationId => chatNoticeConversationOf(key) ?? chatNoticePayloadConversationOf(payload);
}

/// Thông báo đang hiện của cuộc [conversationId] (gỡ khi mở / đọc cuộc đó ở bất kỳ đâu).
List<ShownChatNotice> chatNoticesOfConversation(Iterable<ShownChatNotice> shown, String conversationId) {
  final id = conversationId.trim().toLowerCase();
  if (id.isEmpty) return const [];
  return [for (final n in shown) if (n.conversationId == id) n];
}

/// Thông báo đang hiện mà cuộc của nó đã đọc hết (danh sách vừa tải về cho số chưa đọc = 0, ví dụ đã đọc trên web / trợ lý): gỡ.
/// Chỉ xét cuộc CÓ trong [unreadByConversation] (danh sách có thể chỉ là một phần). Cuộc vừa có thông báo mới SAU lúc bắt đầu tải danh sách
/// ([fetchedAt], [lastNoticeAt]) thì giữ: danh sách đó có thể chưa kịp có tin mới.
List<ShownChatNotice> staleChatNotices(
  Iterable<ShownChatNotice> shown,
  Map<String, int> unreadByConversation, {
  DateTime? fetchedAt,
  Map<String, DateTime> lastNoticeAt = const {},
}) {
  final unread = {for (final e in unreadByConversation.entries) e.key.trim().toLowerCase(): e.value};
  final out = <ShownChatNotice>[];
  for (final n in shown) {
    final id = n.conversationId;
    if (id == null || unread[id] != 0) continue;
    final at = lastNoticeAt[id];
    if (at != null && (fetchedAt == null || !at.isBefore(fetchedAt))) continue;
    out.add(n);
  }
  return out;
}

/// Chữ của thông báo / dòng xem trước không bao giờ lộ bản mã khi lưu (`enc:v1:...`, máy chủ quên giải mã): thay bằng [fallback].
String chatSafeNoticeText(String text, {String fallback = 'Tin nhắn mới'}) => text.contains('enc:v1:') ? fallback : text;

/// Cầu nối giữa nơi biết "cuộc đã đọc" (màn chat, danh sách, tín hiệu realtime) và dịch vụ đẩy (gỡ thông báo đang hiện), không cần import Firebase.
/// Dịch vụ đẩy gắn [onDismiss] / [onSweep] lúc khởi động; chưa gắn (test, chưa khởi động) thì bỏ qua.
class ChatNotices {
  ChatNotices._();

  /// Gỡ mọi thông báo của một cuộc.
  static void Function(String conversationId)? onDismiss;

  /// Gỡ thông báo của các cuộc có số chưa đọc = 0 trong danh sách vừa tải ([fetchedAt] = lúc bắt đầu tải).
  static void Function(Map<String, int> unreadByConversation, DateTime fetchedAt)? onSweep;

  /// Cuộc [conversationId] đã được đọc (ở máy này hay máy khác): gỡ thông báo của nó.
  static void dismiss(String? conversationId) {
    final id = conversationId?.trim().toLowerCase() ?? '';
    if (id.isEmpty) return;
    onDismiss?.call(id);
  }

  /// Danh sách cuộc vừa tải xong: gỡ thông báo còn treo của cuộc đã đọc hết.
  static void sweep(Map<String, int> unreadByConversation, DateTime fetchedAt) {
    if (unreadByConversation.isEmpty) return;
    onSweep?.call(unreadByConversation, fetchedAt);
  }
}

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
