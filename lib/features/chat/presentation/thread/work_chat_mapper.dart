import '../../data/models/chat_models.dart';
import '../../../workspace/data/models/workspace_models.dart';

/// Tên hiện khi không đọc được thông tin tài liệu (web `UNKNOWN_WORK_ATTACHMENT`).
const String kWorkChatUnknownAttachmentName = 'Tài liệu đính kèm';

/// Mọi tài liệu đính kèm của một tin, kể cả tin cũ chỉ có `attachmentDocumentId`.
List<String> workChatAttachmentIds(ProjectChatMessage m) {
  if (m.attachmentDocumentIds.isNotEmpty) return m.attachmentDocumentIds;
  final single = m.attachmentDocumentId;
  return single != null && single.isNotEmpty ? [single] : const [];
}

/// Tệp đính kèm dạng chat nội bộ từ một tài liệu Workspace.
ChatAttachment workChatAttachmentOf(WorkspaceDocumentItem doc) {
  final type = doc.contentType.toLowerCase();
  return ChatAttachment(
    id: doc.id,
    fileName: doc.fileName.isNotEmpty ? doc.fileName : doc.name,
    contentType: doc.contentType,
    sizeBytes: doc.sizeBytes ?? 0,
    isImage: type.startsWith('image/'),
  );
}

/// Tin trao đổi công việc dưới dạng tin chat nội bộ để dùng chung bong bóng, ô soạn, thanh ghim...
/// [documents] tra tên/loại tệp theo id tài liệu; id lạ hiện nhãn "Tài liệu đính kèm".
ChatMessage workChatToMessage(
  ProjectChatMessage m, {
  required String channelId,
  Map<String, ChatAttachment> documents = const {},
}) {
  final quote = m.replyTo;
  return ChatMessage(
    id: m.id,
    conversationId: channelId,
    senderId: m.createdBy,
    body: m.body,
    mentions: m.mentions,
    replyTo: quote == null
        ? null
        : ChatReplyPreview(
            id: quote.id,
            senderId: quote.createdBy,
            excerpt: quote.excerpt,
            isDeleted: quote.isDeleted,
            hasAttachments: quote.hasAttachment,
          ),
    attachments: [
      for (final id in workChatAttachmentIds(m))
        documents[id] ?? ChatAttachment(id: id, fileName: kWorkChatUnknownAttachmentName, contentType: ''),
    ],
    reactions: [for (final r in m.reactions) ChatReactionSummary(reaction: r.reaction, userIds: r.userIds)],
    isDeleted: m.isDeleted,
    isEdited: m.isEdited,
    createdAt: m.createdAt,
    updatedAt: m.updatedAt.isNotEmpty ? m.updatedAt : m.createdAt,
  );
}

/// Mốc đọc của từng người → danh sách thành viên có `lastReadAt` để dùng lại dòng "Đã xem" của chat nội bộ.
/// Người đọc tới tin chưa tải / cũ hơn mọi tin đang có thì mốc là epoch (chưa xem tin nào đang hiện).
List<ChatMember> workChatReadersToMembers(List<ProjectChatReader> readers, List<ProjectChatMessage> messages) {
  final createdById = {for (final m in messages) m.id: m.createdAt};
  return [
    for (final r in readers)
      ChatMember(userId: r.userId, lastReadAt: createdById[r.messageId] ?? '1970-01-01T00:00:00Z'),
  ];
}

/// Ghi nhận [userId] đã đọc tới [messageId]: thêm người mới hoặc dời mốc của người đã có.
List<ChatMember> workChatWithReader(
  List<ChatMember> members,
  List<ChatMessage> messages,
  String userId,
  String messageId,
) {
  final readAt = messages.where((m) => m.id == messageId).firstOrNull?.createdAt;
  if (readAt == null) return members;
  final key = userId.toLowerCase();
  return [...members.where((m) => m.userId.toLowerCase() != key), ChatMember(userId: userId, lastReadAt: readAt)];
}

/// Tin ghim của luồng công việc → tin ghim chat nội bộ.
List<ChatPinnedMessage> workChatPinsToPinned(
  List<ProjectChatPin> pins, {
  required String channelId,
  Map<String, ChatAttachment> documents = const {},
}) => [
  for (final p in pins)
    ChatPinnedMessage(
      message: workChatToMessage(p.message, channelId: channelId, documents: documents),
      pinnedBy: p.pinnedBy,
      pinnedAt: p.pinnedAt,
    ),
];
