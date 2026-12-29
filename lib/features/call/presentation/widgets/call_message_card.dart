import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/chat_call_hooks.dart';
import '../../domain/call_card_logic.dart';
import '../../domain/call_controller.dart';
import '../../domain/call_models.dart';
import '../../../connect/call/connect_goi_hop.dart';
import '../call_service.dart';
import '../call_source_scope.dart';
import 'call_header_buttons.dart' show callConversationTitle;
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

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
    var view = buildCallCardView(info, myUserId);
    String duration(int s) => formatCallCardDuration(s, (key, args) => AppI18n.instance.translate(key, args: args));
    var subtitle = view.durationSeconds != null ? duration(view.durationSeconds!) : trCallCard(view.subtitle);
    var title = trCallCard(view.title);
    // Cuộc gọi NHÓM với khách ERP Connect: "Cuộc gọi nhóm · n người" (giống thẻ của web), kèm tên người trong cuộc.
    final connectGroup = conversation.kind == 'connect' && (info.connectGroup || info.mode == 'room');
    if (connectGroup) {
      final g = connectGroupCallCardText(
        media: info.media,
        answered: info.answeredAt != null || info.talkSeconds > 0,
        outgoing: view.outgoing,
        joinedCount: info.joined,
        durationSeconds: info.talkSeconds,
        endReason: info.endReason,
        durationText: duration(info.talkSeconds),
      );
      title = g.title;
      subtitle = g.detail;
      final names = info.names.values.take(4).join(', ');
      if (names.isNotEmpty) subtitle = '$subtitle · $names';
      if (g.missed != view.missed) {
        view = CallCardView(outcome: view.outcome, title: view.title, subtitle: view.subtitle, durationSeconds: view.durationSeconds, media: view.media, outgoing: view.outgoing, missed: g.missed);
      }
    }
    final accent = view.missed ? _red : WebPalette.neutral600;
    final directionIcon = view.missed
        ? LucideIcons.phoneMissed
        : connectGroup
            ? LucideIcons.users
            : view.outgoing
            ? LucideIcons.phoneOutgoing
            : LucideIcons.phoneIncoming;
    final directionSlot = view.missed
        ? MobileIconSlots.callHistoryMissed
        : connectGroup
            ? MobileIconSlots.callHistoryGroup
            : view.outgoing
            ? MobileIconSlots.callHistoryOutgoing
            : MobileIconSlots.callHistoryIncoming;
    final mediaIcon = view.media == CallMedia.video ? LucideIcons.video : LucideIcons.phone;
    final mediaSlot = view.media == CallMedia.video ? MobileIconSlots.callMediaVideo : MobileIconSlots.callMediaVoice;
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
                    title,
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: view.missed ? _red : WebPalette.neutral900),
                  ),
                  const SizedBox(height: 5),
                  Row(
                    children: [
                      BrandSlotIcon.lucide(directionSlot, directionIcon, size: 15, color: accent),
                      const SizedBox(width: 4),
                      BrandSlotIcon.lucide(mediaSlot, mediaIcon, size: 15, color: accent),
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
    // Kênh toàn công ty / trao đổi công việc không gọi được (như nút gọi ở đầu khung chat). Hội thoại ERP Connect: chỉ 1-1.
    final connect = conversation.kind == 'connect';
    // Nhóm khách (đợt 23/12): gọi lại = gọi cả nhóm (máy chủ đổ chuông mọi người; công ty tắt gọi nhóm thì máy chủ báo lỗi).
    final callable = conversation.kind == 'direct' || conversation.kind == 'group' || connect;
    // Khung chat phía khách qua cầu nối tài khoản ERP: gọi lại qua nguồn cầu nối của doanh nghiệp đó (gọi như khách).
    final scope = CallSourceScope.maybeOf(context);
    final target = connect && scope == null && !CallService.instance.isCustomer ? '$kConnectCallPrefix${conversation.id}' : conversation.id;
    return ValueListenableBuilder<CallController?>(
      valueListenable: CallService.instance.controller,
      builder: (context, controller, _) {
        if (controller == null || !callable) return _button(null);
        return ListenableBuilder(
          listenable: Listenable.merge([controller, CallService.instance.sourcesRevision]),
          builder: (context, _) {
            final enabled = (scope == null ? controller.enabled : CallService.instance.sourceEnabled(scope.sourceId)) && !controller.busy;
            return _button(enabled
                ? () => CallService.instance.startCallTo(
                      target,
                      media,
                      connect ? (conversation.title ?? '') : callConversationTitle(context, conversation),
                      sourceId: scope?.sourceId,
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
