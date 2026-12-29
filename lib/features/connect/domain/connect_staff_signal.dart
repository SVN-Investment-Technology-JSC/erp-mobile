import '../../notifications/domain/chat_push_logic.dart' show chatSafeNoticeText;
import 'connect_models.dart';

/// Tín hiệu `connect.staff.changed` (`ConnectSignal` của web): nhân viên THẤY ĐƯỢC hội thoại nhận qua phòng riêng, kèm mã hội thoại; tin mới kèm
/// dòng xem trước ([preview]). Bản dự phòng tới cả công ty có `conversationId` rỗng: chỉ báo "tải lại".
class ConnectStaffSignal {
  const ConnectStaffSignal({required this.conversationId, required this.change, this.messageId, this.actorType, this.actorId, this.preview});

  final String conversationId;

  /// `message` | `read` | `members` | `conversation` | `assignment`.
  final String change;
  final String? messageId;
  final String? actorType;
  final String? actorId;
  final ConnectSignalPreview? preview;

  static ConnectStaffSignal fromJson(Map<String, dynamic> j) => ConnectStaffSignal(
    conversationId: (j['conversationId']?.toString() ?? '').trim(),
    change: j['change']?.toString() ?? 'message',
    messageId: _s(j['messageId']),
    actorType: _s(j['actorType']),
    actorId: _s(j['actorId']),
    preview: ConnectSignalPreview.tryParse(j['preview']),
  );

  /// Có thể đổi số đếm "Của tôi" / "Chờ nhận" (tin mới và đã đọc thì không).
  bool get affectsCounts => conversationId.isEmpty || (change != 'message' && change != 'read');
}

/// Dòng xem trước của tin mới trong tín hiệu tới nhân viên (`ConnectSignalPreview`).
class ConnectSignalPreview {
  const ConnectSignalPreview({required this.excerpt, required this.senderType, this.senderId, this.hasAttachments = false, required this.at, this.mentionsMe = false});

  final String excerpt;
  final String senderType;
  final String? senderId;
  final bool hasAttachments;
  final DateTime at;
  final bool mentionsMe;

  static ConnectSignalPreview? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final at = DateTime.tryParse(raw['at']?.toString() ?? '');
    if (at == null) return null;
    return ConnectSignalPreview(
      // Dòng xem trước không bao giờ lộ bản mã khi lưu (`enc:v1:`) nếu máy chủ lỡ gửi chưa giải mã.
      excerpt: chatSafeNoticeText(raw['excerpt']?.toString() ?? ''),
      senderType: raw['senderType']?.toString() == 'staff' ? 'staff' : 'customer',
      senderId: _s(raw['senderId']),
      hasAttachments: raw['hasAttachments'] == true,
      at: at,
      mentionsMe: raw['mentionsMe'] == true,
    );
  }
}

String? _s(Object? v) {
  final t = v?.toString().trim() ?? '';
  return t.isEmpty ? null : t;
}

/// Kết quả áp tín hiệu vào danh sách: danh sách mới, có đổi không, có cần tải lại không.
typedef ConnectStaffSignalResult = ({List<ConnectInboxItem> items, bool changed, bool reload});

/// Áp tín hiệu vào danh sách hội thoại khách đã tải mà KHÔNG gọi API khi đủ dữ liệu (web `applyStaffSignal`):
///  - tin mới có dòng xem trước, dòng đang có: đổi tin cuối, giờ (dòng lên đầu theo giờ), số chưa đọc (chỉ tin của khách, cuộc không đang mở);
///  - mình đã đọc (ở máy khác): về 0 chưa đọc; người khác đọc: không đổi;
///  - còn lại (tin không xem trước, dòng chưa có, đổi thành viên / phụ trách, bản không mã): tải lại.
ConnectStaffSignalResult applyConnectStaffSignal(List<ConnectInboxItem> items, ConnectStaffSignal? s, {required String me, bool Function(String id)? viewing}) {
  final id = s?.conversationId.toLowerCase() ?? '';
  if (s == null || id.isEmpty) return (items: items, changed: false, reload: true);
  final index = items.indexWhere((i) => i.conversation.id.toLowerCase() == id);
  final mine = me.toLowerCase();
  if (s.change == 'read') {
    if (s.actorType != 'staff' || s.actorId?.toLowerCase() != mine || index < 0) return (items: items, changed: false, reload: false);
    final row = items[index];
    if (row.conversation.unreadCount == 0 && !row.conversation.markedUnread) return (items: items, changed: false, reload: false);
    return (items: _replace(items, index, row.copyWith(conversation: row.conversation.copyWith(unreadCount: 0, markedUnread: false))), changed: true, reload: false);
  }
  final p = s.preview;
  if (s.change != 'message' || p == null || index < 0) return (items: items, changed: false, reload: true);
  final row = items[index];
  final c = row.conversation;
  final fromMe = p.senderType == 'staff' && p.senderId?.toLowerCase() == mine;
  final counts = p.senderType == 'customer' && !(viewing?.call(c.id) ?? false);
  final last = ConnectMessage(
    id: s.messageId ?? 'signal:${p.at.toIso8601String()}',
    conversationId: c.id,
    senderId: p.senderId ?? '',
    body: p.excerpt,
    createdAt: p.at,
    mentions: p.mentionsMe ? [me] : const [],
  );
  final next = c.copyWith(
    lastMessage: last,
    lastMessageAt: p.at,
    unreadCount: fromMe ? 0 : c.unreadCount + (counts ? 1 : 0),
    markedUnread: fromMe ? false : null,
  );
  return (items: _replace(items, index, row.copyWith(conversation: next)), changed: true, reload: false);
}

List<ConnectInboxItem> _replace(List<ConnectInboxItem> items, int index, ConnectInboxItem row) => List.of(items)..[index] = row;
