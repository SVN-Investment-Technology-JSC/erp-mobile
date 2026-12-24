import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/thread/chat_thread_parts.dart' show chatSenderName;
import '../../domain/call_controller.dart';
import '../../domain/call_models.dart';
import '../call_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Nút **Gọi thoại / Gọi video** ở đầu hội thoại 1-1 và nhóm (giống `CallButtons` của web). Ẩn ở kênh chung toàn công ty và
/// khi máy chủ chưa bật gọi; khoá khi đang trong một cuộc gọi khác hoặc nhóm vượt số người tối đa. Bấm chỉ mở màn xem trước.
class CallHeaderButtons extends StatefulWidget {
  const CallHeaderButtons({super.key, required this.conversation, required this.title});

  final ChatConversation conversation;
  final String title;

  @override
  State<CallHeaderButtons> createState() => _CallHeaderButtonsState();
}

class _CallHeaderButtonsState extends State<CallHeaderButtons> {
  @override
  void initState() {
    super.initState();
    // Cấu hình có thể đã cũ (vừa bật gọi trên máy chủ): hỏi lại nếu đã quá 5 phút.
    CallService.instance.refreshConfig();
  }

  @override
  Widget build(BuildContext context) {
    final kind = widget.conversation.kind;
    if (kind != 'direct' && kind != 'group') return const SizedBox.shrink();
    return ValueListenableBuilder<CallController?>(
      valueListenable: CallService.instance.controller,
      builder: (context, controller, _) {
        if (controller == null) return const SizedBox.shrink();
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (!controller.enabled) return const SizedBox.shrink();
            final limit = controller.maxParticipants;
            final tooMany = widget.conversation.memberCount > limit;
            final busy = controller.busy;
            final reason = busy ? 'Bạn đang trong một cuộc gọi' : tooMany ? 'Nhóm quá đông để gọi (tối đa $limit người)' : null;
            void start(CallMedia media) => CallService.instance.startCall(widget.conversation, media, widget.title);
            const color = WebPalette.neutral600;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.callStartVoice, LucideIcons.phone, size: 21),
                  color: color,
                  disabledColor: WebPalette.neutral300,
                  tooltip: reason ?? 'Gọi thoại',
                  onPressed: busy || tooMany ? null : () => start(CallMedia.audio),
                ),
                IconButton(
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.callStartVideo, LucideIcons.video, size: 23),
                  color: color,
                  disabledColor: WebPalette.neutral300,
                  tooltip: reason ?? 'Gọi video',
                  onPressed: busy || tooMany ? null : () => start(CallMedia.video),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Gắn vào `ChatThreadScreen.headerActionsHook` lúc khởi động: nút gọi chỉ ở cuộc 1-1 và nhóm của chat nội bộ
/// (kênh chung toàn công ty `company` và trao đổi công việc `work` không có, như web).
List<Widget> callHeaderActions(BuildContext context, ChatConversation conversation) {
  if (conversation.kind != 'direct' && conversation.kind != 'group') return const [];
  return [CallHeaderButtons(conversation: conversation, title: callConversationTitle(context, conversation))];
}

/// Tên hiện ở màn cuộc gọi: tên nhóm, hoặc tên người còn lại của cuộc 1-1.
String callConversationTitle(BuildContext context, ChatConversation conversation) {
  final title = (conversation.title ?? '').trim();
  if (conversation.kind == 'group') return title.isEmpty ? 'Nhóm' : title;
  final me = (CallService.instance.controller.value?.me ?? '').toLowerCase();
  final peer = conversation.peerUserId ??
      conversation.memberIds.firstWhere((id) => id.toLowerCase() != me, orElse: () => '');
  if (peer.isNotEmpty) {
    final chat = context.read<ChatProvider>();
    final name = chatSenderName(peer, chat.people);
    if (name.isNotEmpty && name != 'Người dùng') return name;
  }
  return title.isEmpty ? 'Cuộc trò chuyện' : title;
}
