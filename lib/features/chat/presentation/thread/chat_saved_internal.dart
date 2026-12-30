import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../data/models/chat_models.dart';
import '../../data/services/chat_service.dart';
import '../providers/chat_provider.dart';
import '../screens/chat_saved_messages_screen.dart';
import 'chat_names.dart';

/// Chữ ngắn của một tin đã lưu (như web `messageExcerpt`).
String chatSavedExcerpt(ChatMessage m) {
  if (m.isDeleted) return kChatRecalledText;
  if (m.sticker != null) return '[Nhãn dán]';
  if (m.body.trim().isNotEmpty) return m.body.trim();
  if (m.attachments.isNotEmpty) return m.attachments.length == 1 ? '📎 ${m.attachments.first.fileName}' : '📎 ${m.attachments.length} tệp đính kèm';
  return '';
}

/// Tên một hội thoại nội bộ như người xem thấy: tên nhóm, hoặc (1-1) tên gợi nhớ / tên người kia.
String internalConversationTitle(ChatConversation c, ChatProvider chat) {
  final peer = c.peerUserId;
  if (c.kind == 'direct' && (peer ?? '').isNotEmpty) {
    final name = ChatNames.name(peer, personName: chat.personById(peer)?.fullName, fallback: '');
    if (name.isNotEmpty) return name;
  }
  final t = (c.title ?? '').trim();
  if (t.isNotEmpty) return t;
  return c.kind == 'group' ? 'Nhóm thảo luận' : 'Trò chuyện';
}

/// Nguồn tin đã lưu của chat nội bộ (`GET /api/platform/v1/chat/saved-messages`).
class InternalChatSavedSource extends ChatSavedSource {
  InternalChatSavedSource({required this.api, required this.myUserId, required this.titleOf, required this.senderNameOf});

  final ChatMessageActionsApi api;
  final String myUserId;

  /// Tên hội thoại khi máy chủ không gửi `conversationTitle`.
  final String Function(String conversationId) titleOf;
  final String Function(String userId) senderNameOf;

  @override
  String get key => 'internal';

  @override
  Future<ChatSavedPage> load({String? conversationId, String? before}) async {
    final page = await api.savedMessages(conversationId: conversationId, before: before);
    return ChatSavedPage(
      items: [
        for (final it in page.items)
          ChatSavedEntry(
            messageId: it.message.id,
            conversationId: it.conversationId,
            conversationTitle: it.conversationTitle ?? titleOf(it.conversationId),
            senderLabel: it.message.senderId.toLowerCase() == myUserId.toLowerCase() ? 'Bạn' : senderNameOf(it.message.senderId),
            createdAt: DateTime.tryParse(it.message.createdAt) ?? it.savedAt,
            excerpt: chatSavedExcerpt(it.message),
            savedAt: it.savedAt,
          ),
      ],
      hasMore: page.hasMore,
      nextBefore: page.nextBefore,
    );
  }

  @override
  Future<void> unsave(String messageId) => api.setSaved(messageId, false);

  @override
  String errorText(Object error, String fallback) => error is ChatActionException ? error.message : fallback;
}

/// Mở màn "Tin nhắn đã lưu" của chat nội bộ; trả tin được chọn (null: đóng). [conversationId]: mở từ trong một hội thoại (lọc "Cuộc này").
Future<ChatSavedPick?> pickInternalSavedMessage(
  BuildContext context, {
  required String myUserId,
  String? conversationId,
  String? conversationTitle,
  ChatMessageActionsApi? api,
}) {
  final chat = context.read<ChatProvider>();
  String titleOf(String id) {
    final c = chat.conversations.where((x) => x.id == id).firstOrNull;
    return c == null ? 'Trò chuyện' : internalConversationTitle(c, chat);
  }

  String nameOf(String userId) => ChatNames.name(userId, personName: chat.personById(userId)?.fullName, fallback: 'Người dùng');

  return Navigator.of(context).push<ChatSavedPick>(
    MaterialPageRoute(
      builder: (_) => ChatSavedMessagesScreen(
        sources: [InternalChatSavedSource(api: api ?? ChatService().messageActions, myUserId: myUserId, titleOf: titleOf, senderNameOf: nameOf)],
        conversationId: conversationId,
        conversationTitle: conversationTitle,
      ),
    ),
  );
}

/// Mở hội thoại nội bộ [pick] và cuộn tới tin (cuộc chưa có trong danh sách, vd. đã ẩn: hỏi riêng máy chủ).
typedef InternalChatOpener = Future<void> Function(BuildContext context, ChatConversation conversation, String title, String messageId);

/// "Tin nhắn đã lưu" ở menu đầu danh sách chat nội bộ: chọn một tin → mở đúng hội thoại, cuộn tới tin ([open] mở khung chat).
Future<void> openInternalSavedMessages(
  BuildContext context, {
  required String myUserId,
  required InternalChatOpener open,
  ChatMessageActionsApi? api,
  Future<ChatConversation?> Function(String id)? fetchConversation,
}) async {
  final pick = await pickInternalSavedMessage(context, myUserId: myUserId, api: api);
  if (pick == null || !context.mounted) return;
  final chat = context.read<ChatProvider>();
  final conv = chat.conversations.where((c) => c.id == pick.conversationId).firstOrNull ??
      await (fetchConversation ?? ChatService().getConversation)(pick.conversationId);
  if (!context.mounted) return;
  if (conv == null) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('Không mở được cuộc trò chuyện.'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
    );
    return;
  }
  await open(context, conv, internalConversationTitle(conv, chat), pick.messageId);
}
