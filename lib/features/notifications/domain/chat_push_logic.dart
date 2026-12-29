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

/// Loại gói đẩy cho nhân viên khi khách gọi nhỡ (thẻ cuộc gọi nhỡ trong hội thoại khách, cùng thẻ `ep-chat-x:connect:<id>` với tin khách).
const String connectStaffMissedCallPushType = 'connect.inbox' '.call-missed';

bool isConnectMessagePush(Map<String, dynamic> data) {
  final type = _text(data, 'type').isNotEmpty ? _text(data, 'type') : _text(data, 'eventType');
  // `connect.inbox.message`: máy chủ đẩy cho NHÂN VIÊN khi khách nhắn, và tin của đồng nghiệp trong NHÓM khách (như nhóm chat nội bộ).
  // `connect.inbox.call-missed`: khách gọi nhỡ (thẻ cuộc gọi trong hội thoại): mở / đọc hội thoại thì gỡ như tin.
  return (type == 'connect.message' || type == _staffInboxMessageType || type == connectStaffMissedCallPushType) &&
      _text(data, 'conversationId').isNotEmpty;
}

/// Thẻ thông báo tin khách của một hội thoại khách (máy chủ `chatExternalNoticeTag('connect', id)`): mở hội thoại thì gỡ thẻ này.
String connectConversationNoticeTag(String conversationId) => 'ep-chat-x:connect:${conversationId.trim().toLowerCase()}';

/// Thẻ thông báo chat công việc / trao đổi chung dự án theo LUỒNG, ĐÚNG như máy chủ (`chatWorkNoticeTag` = `ep-chat-w:<kênh>`, [threadId] = mã kênh
/// chat của Workspace, `data.conversationId` của gói): nhiều tin của một luồng chỉ một thông báo; thu hồi tin mới nhất thay / gỡ đúng thông báo đó.
/// Thẻ cũ theo TIN (`ep-chat:<tin>`, `ep-ws-chat:<tin>`) vẫn gỡ được theo payload ([ShownChatNotice.workId]).
String chatWorkNoticeTag(String threadId) => 'ep-chat-w:${threadId.trim().toLowerCase()}';

/// Ghép mã KÊNH chat Workspace (thẻ `ep-chat-w:<kênh>`, `conversationId` của gói) với mã công việc / dự án mà màn chat công việc dùng làm mã cuộc
/// ([ChatActiveConversation], `workId` của gói). Học từ gói đẩy và từ hộp thư chat công việc; mở luồng thì gỡ được cả thông báo do hệ thống hiện
/// (chỉ có thẻ, không có payload). Giữ trong bộ nhớ, tối đa [_max] luồng.
class WorkChatNoticeThreads {
  WorkChatNoticeThreads._();

  static const int _max = 500;
  static final Map<String, String> _entityOfThread = <String, String>{};

  /// Ghi cặp kênh [threadId] ↔ công việc / dự án [entityId].
  static void remember(String threadId, String entityId) {
    final t = threadId.trim().toLowerCase();
    final e = entityId.trim().toLowerCase();
    if (t.isEmpty || e.isEmpty) return;
    _entityOfThread.remove(t);
    _entityOfThread[t] = e;
    while (_entityOfThread.length > _max) {
      _entityOfThread.remove(_entityOfThread.keys.first);
    }
  }

  /// Gói đẩy chat công việc (`module=workspace`, `conversationId` = kênh, `workId`/`targetId` = công việc / dự án): ghi cặp.
  static void rememberPush(Map<String, dynamic> data) {
    if (_text(data, 'module').toLowerCase() != 'workspace') return;
    final entity = chatPushWorkId(data);
    final thread = _text(data, 'conversationId');
    if (entity.isNotEmpty && thread.isNotEmpty) remember(thread, entity);
  }

  /// Công việc / dự án của kênh [threadId]; null nếu chưa biết.
  static String? entityOf(String threadId) => _entityOfThread[threadId.trim().toLowerCase()];

  /// Các kênh đã biết của công việc / dự án [entityId].
  static List<String> threadsOf(String entityId) {
    final e = entityId.trim().toLowerCase();
    return [for (final entry in _entityOfThread.entries) if (entry.value == e) entry.key];
  }

  static void debugReset() => _entityOfThread.clear();
}

/// Mã công việc / dự án (chữ thường) của gói chat công việc (`module=workspace`: `workId`, không có thì `targetId`); rỗng nếu không phải.
String chatPushWorkId(Map<String, dynamic> data) {
  if (_text(data, 'module').toLowerCase() != 'workspace') return '';
  final id = _text(data, 'workId').isNotEmpty ? _text(data, 'workId') : _text(data, 'targetId');
  return id.toLowerCase();
}

/// Các thẻ cần gỡ khi người dùng mở cuộc [conversationId]: thẻ chat nội bộ (cả thẻ cũ của app), thẻ tin khách (cùng màn chat dùng cho cả hai)
/// và thẻ luồng chat công việc (mã là kênh, hoặc mã công việc / dự án đã biết kênh qua [WorkChatNoticeThreads]).
/// Thẻ của doanh nghiệp mình là khách (`connect:<mã-dn>:<id>`) cần mã doanh nghiệp: gỡ bằng cách dò thông báo đang hiện ([chatNoticeConversationOf]).
List<String> chatActiveConversationTags(String conversationId) => [
  chatConversationTag(conversationId),
  chatLegacyConversationTag(conversationId),
  connectConversationNoticeTag(conversationId),
  chatWorkNoticeTag(conversationId),
  for (final thread in WorkChatNoticeThreads.threadsOf(conversationId)) chatWorkNoticeTag(thread),
];

/// Mã cuộc (chữ thường) của một thông báo chat đang hiện, đọc từ thẻ (Android `tag`, iOS `thread-id`): chat nội bộ `ep-chat-c:<id>` (và thẻ cũ
/// `ep-chat-conv:<id>`), tin khách phía nhân viên `ep-chat-x:<nguồn>:<id>`, tin phía khách / cầu nối `connect:<mã-dn>:<id>`, luồng chat công việc
/// `ep-chat-w:<kênh>` (mã là KÊNH). Thẻ theo TIN (chat công việc cũ `ep-chat:<tin>`, bình luận) hay thẻ khác: null.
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

  return tail('ep-chat-c:') ??
      tail('ep-chat-conv:') ??
      tail('ep-chat-w:') ??
      tail('ep-chat-x:', extraSegments: 1) ??
      tail('connect:', extraSegments: 1);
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

/// Mã công việc / dự án của thông báo CHAT CÔNG VIỆC do app tự hiện, đọc từ payload JSON đã lưu (`module=workspace`); null nếu không phải.
String? chatNoticePayloadWorkIdOf(String? payload) {
  final p = payload ?? '';
  if (p.isEmpty || !p.contains('workspace')) return null;
  try {
    final decoded = jsonDecode(p);
    if (decoded is! Map) return null;
    final data = Map<String, dynamic>.from(decoded);
    if (!isChatMessagePush(data)) return null;
    final id = chatPushWorkId(data);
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

  /// Chat công việc: mã công việc / dự án (mã cuộc của màn chat công việc), theo payload hoặc theo kênh của thẻ `ep-chat-w:` đã biết.
  String? get workId {
    final fromPayload = chatNoticePayloadWorkIdOf(payload);
    if (fromPayload != null) return fromPayload;
    final t = (key ?? '').trim().toLowerCase();
    return t.startsWith('ep-chat-w:') ? WorkChatNoticeThreads.entityOf(t.substring('ep-chat-w:'.length)) : null;
  }
}

/// Thông báo đang hiện của cuộc [conversationId] (gỡ khi mở / đọc cuộc đó ở bất kỳ đâu). Chat công việc: [conversationId] là mã kênh hoặc mã
/// công việc / dự án.
List<ShownChatNotice> chatNoticesOfConversation(Iterable<ShownChatNotice> shown, String conversationId) {
  final id = conversationId.trim().toLowerCase();
  if (id.isEmpty) return const [];
  return [for (final n in shown) if (n.conversationId == id || n.workId == id) n];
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

/// Có bỏ qua thông báo của gói này không: tin mới (cả thẻ cuộc gọi nhỡ của khách) của đúng cuộc đang mở thì không báo (chat khác vẫn báo). Chat
/// công việc: màn chat dùng mã công việc / dự án (`workId`), gói mang mã kênh (`conversationId`): khớp một trong hai.
bool shouldSuppressChatNotice(Map<String, dynamic> data, String? activeConversationId) {
  if (activeConversationId == null || activeConversationId.isEmpty) return false;
  if (!isChatMessagePush(data) && !isConnectMessagePush(data)) return false;
  final active = activeConversationId.toLowerCase();
  if (chatPushConversationId(data) == active) return true;
  final work = chatPushWorkId(data);
  return work.isNotEmpty && work == active;
}

/// Gói IM LẶNG chỉ đổi số trên icon app (`chat.badge`: tin tới cuộc mình đã tắt thông báo): không hiện, không kêu.
bool isChatBadgeOnly(Map<String, dynamic> data) => _text(data, 'type') == 'chat.badge';

/// Số trên icon app máy chủ gửi kèm (`data.badge`: tổng chưa đọc thật của người nhận, chat nội bộ + khách, hoặc của khách ở app khách); null nếu
/// không có (máy chủ cũ / chưa tính được).
int? chatPushBadge(Map<String, dynamic> data) {
  final raw = _text(data, 'badge');
  if (raw.isEmpty) return null;
  final n = int.tryParse(raw) ?? double.tryParse(raw)?.truncate();
  if (n == null) return null;
  return n < 0 ? 0 : n;
}

/// Một tin cần báo ngay TRONG app (banner / âm như tin nội bộ) mà chỉ biết qua tín hiệu realtime (`connect.staff.changed` có `alert`): hội thoại khách
/// ở "Chờ nhận" / nhóm nhờ "Thêm người", cuộc gọi nhỡ của khách.
class ChatInAppAlert {
  const ChatInAppAlert({required this.conversationId, required this.title, required this.body, this.call = false, this.messageId, required this.at});

  final String conversationId;
  final String title;
  final String body;

  /// Thẻ cuộc gọi nhỡ (không phải tin).
  final bool call;
  final String? messageId;

  /// Lúc nhận tín hiệu.
  final DateTime at;

  /// Thẻ thông báo: cùng thẻ với thông báo đẩy của máy chủ (`ep-chat-x:connect:<id>`) để không thành hai dòng.
  String get tag => connectConversationNoticeTag(conversationId);

  /// Payload như gói đẩy của máy chủ (bấm vào mở đúng hội thoại khách, mở / đọc hội thoại thì gỡ).
  Map<String, dynamic> toPayload() => {
    'type': call ? connectStaffMissedCallPushType : _staffInboxMessageType,
    'module': 'connect',
    'conversationId': conversationId.toLowerCase(),
    'targetId': conversationId.toLowerCase(),
    if (messageId != null) 'messageId': messageId,
    'deepLink': '/connect/${conversationId.toLowerCase()}',
    'tag': tag,
    'title': title,
    'body': body,
    'inApp': 'true',
  };
}

/// Khoảng chờ trước khi tự báo một [ChatInAppAlert]: thông báo đẩy của máy chủ cho cùng tin (thường tới sau tín hiệu vài trăm ms) đã hiện thì
/// không báo thêm.
const Duration chatInAppAlertGrace = Duration(milliseconds: 2500);

/// Còn cần tự báo [alert] không: không khi đang mở đúng hội thoại ([activeConversationId]), hoặc thông báo đẩy của hội thoại đó đã tới (lúc
/// [lastPushAt]) trong khoảng 10 giây trước tín hiệu hay sau đó.
bool chatInAppAlertStillNeeded(ChatInAppAlert alert, {DateTime? lastPushAt, String? activeConversationId}) {
  final id = alert.conversationId.trim().toLowerCase();
  if (id.isEmpty) return false;
  if ((activeConversationId ?? '').toLowerCase() == id) return false;
  if (lastPushAt != null && lastPushAt.isAfter(alert.at.subtract(const Duration(seconds: 10)))) return false;
  return true;
}

/// Cầu nối nơi biết tin cần báo trong app (danh sách khách) và dịch vụ đẩy (hiện thông báo cục bộ). Chưa gắn (test, chưa khởi động): bỏ qua.
class ChatInAppAlerts {
  ChatInAppAlerts._();

  static void Function(ChatInAppAlert alert)? onAlert;

  static void announce(ChatInAppAlert alert) => onAlert?.call(alert);
}
