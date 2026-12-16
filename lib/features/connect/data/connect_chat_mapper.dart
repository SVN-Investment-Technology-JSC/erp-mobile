import '../../chat/data/models/chat_models.dart';
import '../domain/connect_models.dart';

/// Chuyển mô hình kênh khách sang mô hình khung chat dùng chung (`ChatMessage`, `ChatConversation`...).
/// Nguồn thứ ba của `ChatThreadBackend`: dữ liệu ERP và dữ liệu khách không lẫn vào nhau.
const String kConnectConversationKind = 'connect';

String _iso(DateTime t) => t.toUtc().toIso8601String();

ChatAttachment connectAttachmentToChat(ConnectAttachment a) => ChatAttachment(
  id: a.id,
  fileName: a.fileName,
  contentType: a.contentType,
  sizeBytes: a.sizeBytes,
  isImage: a.isImage,
);

ChatMessage connectMessageToChat(ConnectMessage m) => ChatMessage(
  id: m.id,
  conversationId: m.conversationId,
  senderId: m.senderId,
  kind: m.isSystem ? 'system' : 'text',
  body: m.body,
  attachments: [for (final a in m.attachments) connectAttachmentToChat(a)],
  createdAt: _iso(m.createdAt),
  updatedAt: _iso(m.createdAt),
);

ChatPerson connectParticipantToPerson(ConnectParticipant p) => ChatPerson(id: p.id, fullName: p.displayName, email: '');

ChatConversation connectConversationToChat(ConnectConversation c) => ChatConversation(
  id: c.id,
  kind: kConnectConversationKind,
  title: c.title,
  memberIds: [for (final p in c.participants) p.id],
  memberCount: c.participants.length,
  unreadCount: c.unreadCount,
  lastMessageAt: c.lastMessageAt == null ? null : _iso(c.lastMessageAt!),
  createdAt: _iso(c.lastMessageAt ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true)),
);

ChatMessagePageData connectPageToChat(ConnectMessagePage page, ChatConversation conversation) => ChatMessagePageData(
  messages: [for (final m in page.messages) connectMessageToChat(m)],
  members: [
    for (final p in page.participants)
      ChatMember(
        userId: p.id,
        lastReadAt: () {
          for (final r in page.readMarkers) {
            if (r.participantId == p.id && r.lastReadAt != null) return _iso(r.lastReadAt!);
          }
          return null;
        }(),
      ),
  ],
  hasMore: page.hasMore,
);
