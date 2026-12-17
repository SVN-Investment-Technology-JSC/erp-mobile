import '../../chat/data/services/chat_service.dart';
import '../domain/meeting_chat_share.dart';

/// Cổng chat thật cho "Chia sẻ vào chat" của phòng họp: danh sách hội thoại, mở chat 1-1, gửi tin (API chat nội bộ của web).
class ChatServiceMeetingGateway implements MeetingChatGateway {
  ChatServiceMeetingGateway([ChatService? service]) : _chat = service ?? ChatService();

  final ChatService _chat;

  @override
  Future<List<MeetingChatConversation>> conversations() async {
    final list = await _chat.getConversations();
    return [
      for (final c in list)
        if (c.id.isNotEmpty) MeetingChatConversation(id: c.id, kind: c.kind, title: c.title, peerUserId: c.peerUserId, memberCount: c.memberCount),
    ];
  }

  @override
  Future<String> openDirect(String userId) async {
    final c = await _chat.createDirectChat(userId);
    if (c == null || c.id.isEmpty) throw const MeetingShareException('Không mở được cuộc trò chuyện.');
    return c.id;
  }

  @override
  Future<void> send(String conversationId, String body) async {
    final r = await _chat.sendMessageWithStatus(conversationId, body);
    if (r.message == null) throw MeetingShareException(r.errorMessage ?? 'Không gửi được.');
  }
}
