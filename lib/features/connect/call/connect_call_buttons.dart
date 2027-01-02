import '../../../core/theme/web_theme/connect_customer_palette.dart';
import 'package:flutter/material.dart';

import '../../../core/i18n/app_i18n.dart';
import '../../chat/presentation/thread/chat_composer_trigger.dart';
import '../../chat/presentation/widgets/components/chat_info_kit.dart' show ChatInfoQuickAction;
import '../../call/domain/call_controller.dart';
import '../../call/domain/call_models.dart';
import '../../call/domain/call_source.dart' show partnerCallSourceId;
import '../../call/presentation/call_service.dart';
import '../presentation/customer/cx_scope.dart';
import '../presentation/shell/customer_inbox_controller.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';
import 'connect_meetings_screen.dart';
import 'connect_staff_goi_hop.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Nút gọi thoại / gọi video ở đầu khung chat ERP Connect: hội thoại riêng 1-1, và (đợt 23/12) hội thoại NHÓM khi công ty bật gọi nhóm — gọi nhóm
/// đổ chuông mọi khách đang hoạt động + nhân viên thành viên (máy chủ quyết, trong trần `groupCallMax`).
/// Ẩn khi máy chủ tắt gọi (`calls/config.enabled = false`) hoặc chưa có phiên cuộc gọi; khoá khi đang trong cuộc khác.
class ConnectCallButtons extends StatelessWidget {
  const ConnectCallButtons({super.key, required this.conversationId, required this.title, required this.staffSide, this.expectMe, this.group = false, this.sourceId});

  /// Gọi qua nguồn khác nguồn mặc định của phiên (cầu nối tài khoản ERP: nhân viên gọi doanh nghiệp mình là khách, như khách).
  final String? sourceId;

  /// Gọi cả nhóm (hội thoại nhóm): loa ngoài mặc định như gọi nhóm nội bộ.
  final bool group;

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
        final via = sourceId;
        if (via == null && CallService.instance.isCustomerSession == staffSide) return const SizedBox.shrink();
        return ListenableBuilder(
          listenable: Listenable.merge([controller, CallService.instance.sourcesRevision]),
          builder: (context, _) {
            if (via != null ? !CallService.instance.sourceEnabled(via) : !controller.enabled) return const SizedBox.shrink();
            final ready = !controller.busy && (via != null || expectMe == null || controller.me.toLowerCase() == expectMe!.toLowerCase());
            void start(CallMedia media) => CallService.instance.startCallTo(
              staffSide ? '$kConnectCallPrefix$conversationId' : conversationId,
              media,
              title,
              group: group,
              sourceId: via,
            );
            // Phía khách kiểu ERP (thanh tiêu đề trắng): biểu tượng xám `neutral-600` như `.icbtn` của mẫu.
            final color = CxScope.of(context) ? ConnectCustomerPalette.n600 : WebPalette.info800X0f766e;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  key: const Key('connectCallAudio'),
                  tooltip: 'connect.chat.call_audio'.tr(),
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalCall, LucideIcons.phone, size: 23),
                  color: color,
                  disabledColor: WebPalette.neutral300,
                  onPressed: ready ? () => start(CallMedia.audio) : null,
                ),
                IconButton(
                  key: const Key('connectCallVideo'),
                  tooltip: 'connect.chat.call_video'.tr(),
                  constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
                  padding: EdgeInsets.zero,
                  icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalVideo, LucideIcons.video, size: 24),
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

/// Nút nhanh "Gọi" / "Video" ở đầu hàng nút của màn thông tin hội thoại phía KHÁCH (doanh nghiệp 1-1, vùng Cá nhân): cùng điều kiện với
/// [ConnectCallButtons] (có phiên gọi khách, máy chủ bật gọi); không gọi được thì rỗng. Đang trong cuộc khác: nút khoá.
List<Widget> connectCallQuickActions({required String conversationId, required String title, bool group = false, String? expectMe}) {
  final controller = CallService.instance.controller.value;
  if (controller == null || !controller.enabled || !CallService.instance.isCustomerSession) return const [];
  final ready = !controller.busy && (expectMe == null || controller.me.toLowerCase() == expectMe.toLowerCase());
  void start(CallMedia media) => CallService.instance.startCallTo(conversationId, media, title, group: group);
  return [
    ChatInfoQuickAction(
      key: const Key('infoCallAudio'),
      slot: MobileIconSlots.connectPortalCall,
      icon: LucideIcons.phone,
      label: 'Gọi',
      onTap: ready ? () => start(CallMedia.audio) : null,
    ),
    ChatInfoQuickAction(
      key: const Key('infoCallVideo'),
      slot: MobileIconSlots.connectPortalVideo,
      icon: LucideIcons.video,
      label: 'Video',
      onTap: ready ? () => start(CallMedia.video) : null,
    ),
  ];
}

/// Nút gọi trên khung chat của KHÁCH (gắn vào `CustomerShell.callActions` ở `main.dart`): gọi thoại/video (nhóm: khi công ty bật gọi
/// nhóm). "Họp online" nằm trong menu "⋯" ([customerThreadMenuActions]) để tên người / công ty đủ chỗ.
List<Widget> customerCallActions(BuildContext context, CustomerThread thread) {
  final c = thread.conversation;
  final buttons = ConnectCallButtons(
    conversationId: c.id,
    title: c.isGroup ? thread.title : (thread.staff?.displayName ?? thread.session.tenantName),
    staffSide: false,
    expectMe: thread.session.accountId,
    group: c.isGroup,
  );
  return [
    if (c.isGroup)
      FutureBuilder<ConnectMeetingConfig>(
        future: ConnectGoiHop.customerConfig(thread.tenantCode),
        builder: (context, snap) => snap.data?.groupCallsEnabled == true ? buttons : const SizedBox.shrink(),
      )
    else
      buttons,
  ];
}

/// Mục menu "⋯" của khung chat khách: "Họp online" (trang họp online của cuộc trò chuyện, mẫu màn 14) khi doanh nghiệp bật.
Future<List<ChatThreadMenuAction>> customerThreadMenuActions(CustomerThread thread) async {
  final config = await ConnectGoiHop.customerConfig(thread.tenantCode);
  if (!config.enabled) return const [];
  return [
    ChatThreadMenuAction(
      id: 'meeting',
      label: 'Họp online',
      slot: MobileIconSlots.connectMeetingOpen,
      icon: LucideIcons.monitorPlay,
      run: (ctx) async {
        await openConnectCustomerMeetings(ctx, tenantCode: thread.tenantCode, conversationId: thread.conversation.id, conversationTitle: thread.title);
        return null;
      },
    ),
  ];
}

/// Nút gọi trên khung chat VÙNG CÁ NHÂN (bạn bè / nhóm cá nhân): gọi thoại/video bằng thẻ cá nhân, KHÔNG có "Họp online".
/// Chỉ dùng khi vùng cá nhân bật gọi (`ConnectPersonalSettings.callsEnabled`) và nơi mở khung đã gắn phiên gọi cá nhân vào [CallService].
List<Widget> personalConnectCallActions({required String conversationId, required String title, required bool isGroup, String? expectMe}) => [
  ConnectCallButtons(conversationId: conversationId, title: title, staffSide: false, group: isGroup, expectMe: expectMe),
];

/// Nút gọi trên khung chat khách của NHÂN VIÊN: 1-1 luôn; nhóm khi công ty bật gọi nhóm (`call-settings.groupCallsEnabled`). "Họp online" ở
/// menu "⋯" ([staffConnectMenuActions]).
List<Widget> staffConnectCallActions({required String conversationId, required String title, required bool isGroup}) => [
  if (isGroup)
    FutureBuilder<ConnectCallSettings?>(
      future: ConnectGoiHop.staffSettings(),
      builder: (context, snap) => snap.data?.groupCallsEnabled == true
          ? ConnectCallButtons(conversationId: conversationId, title: title, staffSide: true, group: true)
          : const SizedBox.shrink(),
    )
  else
    ConnectCallButtons(conversationId: conversationId, title: title, staffSide: true),
];

/// Mục menu "⋯" của khung chat khách phía NHÂN VIÊN: "Họp online" mời khách họp (Họp ngay / Lên lịch); ẩn khi không có máy chủ họp.
List<ChatThreadMenuAction> staffConnectMenuActions({required String conversationId, required String customerName}) => [
  if (ConnectGoiHop.staff() != null)
    ChatThreadMenuAction(
      id: 'meeting',
      label: 'Họp online',
      slot: MobileIconSlots.connectMeetingOpen,
      icon: LucideIcons.monitorPlay,
      run: (ctx) async {
        await showConnectStaffMeetingSheet(ctx, conversationId: conversationId, customerName: customerName);
        return null;
      },
    ),
];

/// Nút gọi trên khung chat phía khách qua CẦU NỐI tài khoản ERP (nhân viên là khách của doanh nghiệp [tenantCode]): gọi như khách, qua
/// `connect-partner/<mã-dn>/calls`. Nhóm: khi doanh nghiệp đó bật gọi nhóm. Ẩn khi doanh nghiệp tắt gọi / chưa tải xong danh sách cầu nối.
List<Widget> partnerConnectCallActions({required String tenantCode, required String conversationId, required String title, required bool isGroup}) {
  final buttons = ConnectCallButtons(
    conversationId: conversationId,
    title: title,
    staffSide: false,
    group: isGroup,
    sourceId: partnerCallSourceId(tenantCode),
  );
  return [
    if (isGroup)
      FutureBuilder<ConnectMeetingConfig>(
        future: ConnectGoiHop.customerConfig(tenantCode),
        builder: (context, snap) => snap.data?.groupCallsEnabled == true ? buttons : const SizedBox.shrink(),
      )
    else
      buttons,
  ];
}

/// Mục menu "⋯" "Họp online" của khung chat phía khách qua cầu nối (khi doanh nghiệp [tenantCode] bật họp): cùng trang họp online của khách, vào
/// phòng qua cầu nối.
Future<List<ChatThreadMenuAction>> partnerConnectMeetingActions({required String tenantCode, required String conversationId, required String title}) async {
  final config = await ConnectGoiHop.customerConfig(tenantCode);
  if (!config.enabled) return const [];
  return [
    ChatThreadMenuAction(
      id: 'meeting',
      label: 'Họp online',
      slot: MobileIconSlots.connectMeetingOpen,
      icon: LucideIcons.monitorPlay,
      run: (ctx) async {
        await openConnectCustomerMeetings(ctx, tenantCode: tenantCode, conversationId: conversationId, conversationTitle: title);
        return null;
      },
    ),
  ];
}
