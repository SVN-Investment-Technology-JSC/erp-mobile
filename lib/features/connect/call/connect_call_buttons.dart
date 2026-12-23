import 'package:flutter/material.dart';

import '../../../core/i18n/app_i18n.dart';
import '../../call/domain/call_controller.dart';
import '../../call/domain/call_models.dart';
import '../../call/presentation/call_service.dart';
import '../presentation/customer/cx_scope.dart';
import '../presentation/shell/customer_inbox_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Nút gọi thoại / gọi video ở đầu khung chat SVN Connect (hội thoại riêng 1-1; nhóm chưa gọi được theo hợp đồng).
/// Ẩn khi máy chủ tắt gọi (`calls/config.enabled = false`) hoặc chưa có phiên cuộc gọi; khoá khi đang trong cuộc khác.
class ConnectCallButtons extends StatelessWidget {
  const ConnectCallButtons({super.key, required this.conversationId, required this.title, required this.staffSide, this.expectMe});

  /// Mã hội thoại Connect.
  final String conversationId;

  /// Tên hiện trên màn cuộc gọi (khách: tên nhân viên; nhân viên: tên khách).
  final String title;

  /// Nhân viên gọi khách (REST `/api/realtime/v1/calls/connect`) hay khách gọi doanh nghiệp (`/api/connect/v1/calls`).
  final bool staffSide;

  /// Khách: mã người tham gia của mình ở doanh nghiệp chứa hội thoại; phiên cuộc gọi chưa chuyển kịp sang doanh nghiệp này thì khoá.
  final String? expectMe;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<CallController?>(
      valueListenable: CallService.instance.controller,
      builder: (context, controller, _) {
        if (controller == null) return const SizedBox.shrink();
        if (CallService.instance.isCustomer == staffSide) return const SizedBox.shrink();
        return ListenableBuilder(
          listenable: controller,
          builder: (context, _) {
            if (!controller.enabled) return const SizedBox.shrink();
            final ready = !controller.busy && (expectMe == null || controller.me.toLowerCase() == expectMe!.toLowerCase());
            void start(CallMedia media) =>
                CallService.instance.startCallTo(staffSide ? '$kConnectCallPrefix$conversationId' : conversationId, media, title);
            // Phía khách theo mẫu (thanh tiêu đề xanh): biểu tượng trắng.
            final color = CxScope.of(context) ? Colors.white : WebPalette.info800X0f766e;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('connectCallAudio'),
                  tooltip: 'connect.chat.call_audio'.tr(),
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                  icon: const Icon(LucideIcons.phone, size: 23),
                  color: color,
                  disabledColor: WebPalette.neutral300,
                  onPressed: ready ? () => start(CallMedia.audio) : null,
                ),
                IconButton(
                  key: const Key('connectCallVideo'),
                  tooltip: 'connect.chat.call_video'.tr(),
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                  icon: const Icon(LucideIcons.video, size: 24),
                  color: color,
                  disabledColor: WebPalette.neutral300,
                  onPressed: ready ? () => start(CallMedia.video) : null,
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Nút gọi trên khung chat của KHÁCH (gắn vào `CustomerShell.callActions` ở `main.dart`).
List<Widget> customerCallActions(BuildContext context, CustomerThread thread) {
  if (thread.conversation.isGroup) return const [];
  final staff = thread.staff;
  return [
    ConnectCallButtons(
      conversationId: thread.conversation.id,
      title: staff?.displayName ?? thread.session.tenantName,
      staffSide: false,
      expectMe: thread.session.accountId,
    ),
  ];
}
