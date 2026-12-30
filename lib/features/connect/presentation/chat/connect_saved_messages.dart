import 'package:flutter/material.dart';

import '../../../chat/presentation/screens/chat_saved_messages_screen.dart';
import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_message_actions.dart';
import '../connect_style.dart';

/// Một nguồn tin đã lưu: thao tác tin của MỘT doanh nghiệp (khách có thể có nhiều doanh nghiệp trong ví) + mã của chính mình ở đó.
class ConnectSavedSource extends ChatSavedSource {
  const ConnectSavedSource({required this.key, required this.actions, required this.meId, this.label});

  /// Khoá nguồn (khách: mã doanh nghiệp).
  @override
  final String key;
  final ConnectMessageActions actions;
  final String meId;

  /// Tên doanh nghiệp hiện cạnh tên hội thoại khi có nhiều nguồn; null = không hiện.
  @override
  final String? label;

  @override
  Future<ChatSavedPage> load({String? conversationId, String? before}) async {
    final page = await actions.savedMessages(conversationId: conversationId, before: before);
    return ChatSavedPage(
      items: [
        for (final it in page.items)
          ChatSavedEntry(
            messageId: it.message.id,
            conversationId: it.conversation.id,
            conversationTitle: it.conversation.title,
            senderLabel: it.message.senderId.toLowerCase() == meId.toLowerCase()
                ? 'Bạn'
                : ((it.message.senderName ?? '').isEmpty ? 'Người dùng' : it.message.senderName!),
            createdAt: it.message.createdAt,
            excerpt: connectMessageExcerpt(it.message),
            savedAt: it.savedAt,
          ),
      ],
      hasMore: page.hasMore,
      nextBefore: page.nextBefore,
    );
  }

  @override
  Future<void> unsave(String messageId) => actions.setMessageSaved(messageId, false);

  @override
  String errorText(Object error, String fallback) => error is ConnectApiException && (error.message ?? '').isNotEmpty ? error.message! : fallback;
}

/// Tin được chọn "Xem trong cuộc trò chuyện" (màn trả về khi đóng).
typedef ConnectSavedPick = ChatSavedPick;

/// Màn "Tin nhắn đã lưu" của kênh khách (cả hai phía): CÙNG màn với chat nội bộ ([ChatSavedMessagesScreen]); phía khách dùng màu kênh khách
/// ([customerSide]), phía nhân viên giữ màu ERP.
class ConnectSavedMessagesScreen extends StatelessWidget {
  const ConnectSavedMessagesScreen({super.key, required this.sources, this.conversationId, this.conversationTitle, this.customerSide = true});

  final List<ConnectSavedSource> sources;
  final String? conversationId;
  final String? conversationTitle;
  final bool customerSide;

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return ChatSavedMessagesScreen(
      sources: sources,
      conversationId: conversationId,
      conversationTitle: conversationTitle,
      look: customerSide
          ? ChatSavedLook(brand: p.brand, ink: p.ink, muted: p.muted, card: p.card, line: p.line, background: p.bg, danger: p.danger)
          : ChatSavedLook(danger: p.danger),
    );
  }
}
