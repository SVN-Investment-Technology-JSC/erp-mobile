import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../data/api/connect_http.dart';
import '../../data/connect_chat_mapper.dart';
import '../../domain/connect_models.dart';
import '../../presentation/chat/connect_chat_thread_backend.dart';
import '../../presentation/chat/connect_direct_info_screen.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';

/// Câu hiển thị khi tệp/ảnh đã bị thu hồi khỏi kho chuyển tạm (410 `relay_expired`): "chỉ còn trên máy người nhận".
const String kPersonalRelayExpiredText = 'Tệp chỉ còn trên máy người nhận.';

/// Chữ cam kết đầu khung chat cá nhân (tệp/ảnh chỉ lưu điện thoại).
const String kPersonalRelayNoticeText = 'Tệp và ảnh chỉ lưu trên điện thoại của người nhận. Tải về để giữ.';

/// Trả câu lỗi hợp cảnh cho tệp của vùng cá nhân: 410 (`relay_expired`) → "chỉ còn trên máy người nhận".
String? personalAttachmentErrorText(Object error) {
  if (error is ConnectApiException && (error.status == 410 || error.code == 'relay_expired')) return kPersonalRelayExpiredText;
  return null;
}

/// Dải nhắc "Tệp và ảnh chỉ lưu trên điện thoại… Tải về để giữ" đầu khung chat cá nhân.
class PersonalRelayNotice extends StatelessWidget {
  const PersonalRelayNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Container(
      width: double.infinity,
      color: p.brandSoft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(LucideIcons.smartphone, size: 16, color: p.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              kPersonalRelayNoticeText,
              style: TextStyle(fontSize: 12.5, color: p.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// Ghi chú "Gọi trong vùng cá nhân sắp có" (vùng cá nhân chưa có gọi khách ↔ khách — xem báo cáo W7 mục 8).
class PersonalCallsSoonNote extends StatelessWidget {
  const PersonalCallsSoonNote({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Tooltip(
      message: 'Gọi trong vùng cá nhân sắp có',
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Icon(LucideIcons.phoneOff, size: 18, color: p.muted),
      ),
    );
  }
}

/// Mở khung chat của một hội thoại CÁ NHÂN (nhóm cá nhân hoặc chat bạn bè). Dùng repository gắn thẻ cá nhân.
/// KHÔNG có nút gọi (vùng cá nhân chưa hỗ trợ gọi khách ↔ khách).
Future<void> openPersonalConversation(
  BuildContext context,
  PersonalSpaceController controller,
  String conversationId, {
  String? fallbackTitle,
}) async {
  if (!await controller.ensureSession()) return;
  final repo = controller.personalChatRepository;
  final session = controller.session;
  if (session == null || !context.mounted) return;

  ConnectConversation? conv;
  try {
    for (final c in await repo.listConversations()) {
      if (c.id == conversationId) {
        conv = c;
        break;
      }
    }
  } catch (_) {
    // giữ fallback
  }
  if (!context.mounted) return;

  final c = conv ??
      ConnectConversation(
        id: conversationId,
        kind: ConnectConversationKind.group,
        title: fallbackTitle ?? 'Nhóm cá nhân',
        participants: const [],
      );
  final navigator = Navigator.of(context);
  final title = c.displayTitle.isEmpty ? (fallbackTitle ?? '') : c.displayTitle;
  final backend = ConnectChatThreadBackend(
    repository: repo,
    conversationId: c.id,
    title: title,
    selfId: session.accountId,
    participants: c.participants,
    isGroup: c.isGroup,
    initialConversation: c,
    onLeftGroup: () => navigator.maybePop(),
    onDirectInfo: c.isGroup
        ? null
        : (ctx, b) async {
            final closed = await Navigator.of(ctx).push<bool>(
              MaterialPageRoute(
                builder: (_) => ConnectDirectInfoScreen(
                  repository: repo,
                  conversation: b.state ?? c,
                  personName: title,
                  subtitle: 'Bạn bè',
                  reload: () async {
                    for (final x in await repo.listConversations()) {
                      if (x.id == c.id) return x;
                    }
                    return null;
                  },
                  onConversationChanged: b.applyConversation,
                ),
              ),
            );
            if (closed == true) await navigator.maybePop();
          },
  );
  await navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => ChatThreadScreen(
        conversation: connectConversationToChat(c.copyWith(title: title)),
        title: title,
        subtitle: c.isGroup ? '${c.participants.length} thành viên' : 'Bạn bè',
        backend: backend,
        toolsInMenu: true,
        // Cam kết "tệp/ảnh chỉ lưu điện thoại" ở đầu mọi khung chat cá nhân.
        topBanner: const PersonalRelayNotice(),
        // Vùng cá nhân: KHÔNG có nút gọi (xem W7 mục 8).
        trailingActions: const [],
      ),
    ),
  );
}

/// Mở (hoặc tạo) chat 1-1 với bạn [friendId] rồi vào khung chat.
Future<void> openPersonalFriendChat(
  BuildContext context,
  PersonalSpaceController controller,
  String friendId, {
  String? displayName,
}) async {
  if (!await controller.ensureSession()) return;
  String conversationId;
  try {
    conversationId = await controller.api.friendChat(friendId);
  } on ConnectApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Không mở được chat.')));
    }
    return;
  }
  if (!context.mounted) return;
  await openPersonalConversation(context, controller, conversationId, fallbackTitle: displayName);
}
