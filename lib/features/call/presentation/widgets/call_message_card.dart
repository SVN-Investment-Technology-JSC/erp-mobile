import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/chat_call_hooks.dart';
import '../../domain/call_card_logic.dart';
import '../../domain/call_controller.dart';
import '../../domain/call_models.dart';
import '../call_service.dart';
import 'call_header_buttons.dart' show callConversationTitle;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Gắn thẻ cuộc gọi vào khung chat và danh sách hội thoại (gọi một lần ở `main.dart`).
void installCallChatHooks() {
  ChatCallHooks.cardBuilder = (context, message, conversation, {required isMe, required myUserId, required time}) {
    final info = CallCardInfo.tryParse(message.call, fallbackInitiatorId: message.senderId);
    if (info == null) return null;
    return CallMessageCard(info: info, conversation: conversation, myUserId: myUserId, isMe: isMe, time: time);
  };
  ChatCallHooks.previewText = (message, conversation, myUserId) {
    final info = CallCardInfo.tryParse(message.call, fallbackInitiatorId: message.senderId);
    if (info == null) return null;
    final text = callCardPreviewText(info, myUserId);
    return trCallCard(text);
  };
}

String trCallCard(CallCardText text) => AppI18n.instance.translate(text.key, args: text.args);

/// Thẻ cuộc gọi trong khung tin nhắn (như Zalo): ô bo góc nền xanh nhạt, tiêu đề đậm, dòng phụ có biểu tượng, đường kẻ ngang
/// và nút chữ xanh "GỌI LẠI". Nhìn theo người xem; cuộc nhỡ của người nhận có màu nhấn đỏ nhẹ. Không có menu sửa/thu hồi.
class CallMessageCard extends StatelessWidget {
  const CallMessageCard({
    super.key,
    required this.info,
    required this.conversation,
    required this.myUserId,
    required this.isMe,
    required this.time,
  });

  final CallCardInfo info;
  final ChatConversation conversation;
  final String myUserId;
  final bool isMe;
  final String time;

  static const Color _blue = WebPalette.info500;
  static const Color _red = WebPalette.danger500;

  @override
  Widget build(BuildContext context) {
    final view = buildCallCardView(info, myUserId);
    final accent = view.missed ? _red : WebPalette.neutral600;
    final subtitle = view.durationSeconds != null
        ? formatCallCardDuration(view.durationSeconds!, (key, args) => AppI18n.instance.translate(key, args: args))
        : trCallCard(view.subtitle);
    final directionIcon = view.missed
        ? LucideIcons.phoneMissed
        : view.outgoing
            ? LucideIcons.phoneOutgoing
            : LucideIcons.phoneIncoming;
    final mediaIcon = view.media == CallMedia.video ? LucideIcons.video : LucideIcons.phone;
    final width = (MediaQuery.of(context).size.width * 0.74).clamp(200.0, 300.0);
    return Align(
      alignment: isMe ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        width: width,
        margin: EdgeInsets.only(left: isMe ? 0 : 36),
        decoration: BoxDecoration(
          color: view.missed ? WebPalette.danger50Xfef2f2 : WebPalette.info50Xeaf2ff,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: view.missed ? WebPalette.danger100Xfecaca : WebPalette.info100Xd3e3fd),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    trCallCard(view.title),
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: view.missed ? _red : WebPalette.neutral900),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      Icon(directionIcon, size: 15, color: accent),
                      const SizedBox(width: 4),
                      Icon(mediaIcon, size: 15, color: accent),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(subtitle, style: TextStyle(fontSize: 13, color: accent), overflow: TextOverflow.ellipsis),
                      ),
                      Text(time, style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral400)),
                    ],
                  ),
                ],
              ),
            ),
            Divider(height: 1, thickness: 1, color: view.missed ? WebPalette.danger100Xfecaca : WebPalette.info100Xd3e3fd),
            _CallBackButton(info: info, conversation: conversation, media: view.media),
          ],
        ),
      ),
    );
  }
}

class _CallBackButton extends StatelessWidget {
  const _CallBackButton({required this.info, required this.conversation, required this.media});

  final CallCardInfo info;
  final ChatConversation conversation;
  final CallMedia media;

  @override
  Widget build(BuildContext context) {
    // Kênh toàn công ty / trao đổi công việc không gọi được (như nút gọi ở đầu khung chat). Hội thoại SVN Connect: chỉ 1-1.
    final connect = conversation.kind == 'connect';
    final callable = conversation.kind == 'direct' || conversation.kind == 'group' || (connect && conversation.memberCount <= 2);
    final target = connect && !CallService.instance.isCustomer ? '$kConnectCallPrefix${conversation.id}' : conversation.id;
    return ValueListenableBuilder<CallController?>(
      valueListenable: CallService.instance.controller,
      builder: (context, controller, _) {
        if (controller == null || !callable) return _button(null);
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            final enabled = controller.enabled && !controller.busy;
            return _button(enabled
                ? () => CallService.instance.startCallTo(
                      target,
                      media,
                      connect ? (conversation.title ?? '') : callConversationTitle(context, conversation),
                    )
                : null);
          },
        );
      },
    );
  }

  Widget _button(VoidCallback? onPressed) => TextButton(
        onPressed: onPressed,
        style: TextButton.styleFrom(
          foregroundColor: CallMessageCard._blue,
          disabledForegroundColor: WebPalette.neutral400,
          minimumSize: const Size.fromHeight(44),
          shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(bottom: Radius.circular(14))),
        ),
        child: Text(
          AppI18n.instance.translate('call.card.call_back'),
          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, letterSpacing: 0.4),
        ),
      );
}
