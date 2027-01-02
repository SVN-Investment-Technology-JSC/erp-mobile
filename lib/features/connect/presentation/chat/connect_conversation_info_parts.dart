import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/thread/chat_thread_control.dart';
import '../../../chat/presentation/widgets/components/chat_conversation_actions.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../domain/connect_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Khối dùng chung của các màn thông tin hội thoại kênh khách (thông tin nhóm, thông tin hội thoại 1-1 của khách, thông tin khách của
/// nhân viên): cùng nút và chữ với "Thông tin hội thoại" chat nội bộ.

/// Nút nhanh "Tắt/Bật thông báo" và "Ghim/Bỏ ghim hội thoại". [customer]: màn Tuỳ chọn kiểu Zalo của vỏ khách (vị trí icon `connect.portal.info.*`).
List<Widget> connectPrefsQuickActions(ConnectConversation c, {required VoidCallback? onMute, required VoidCallback? onPin, bool customer = false}) {
  final muted = c.isMutedNow;
  return [
    ChatInfoQuickAction(
      key: const Key('quickMute'),
      slot: customer ? (muted ? MobileIconSlots.connectPortalInfoUnmute : MobileIconSlots.connectPortalInfoMute) : MobileIconSlots.connectConversationMute,
      icon: muted ? LucideIcons.bellOff : LucideIcons.bell,
      label: muted ? 'connect.chat.unmute'.tr() : 'connect.chat.mute'.tr(),
      isActive: muted,
      onTap: onMute,
    ),
    ChatInfoQuickAction(
      key: const Key('quickPin'),
      slot: customer ? (c.pinned ? MobileIconSlots.connectPortalInfoUnpin : MobileIconSlots.connectPortalInfoPin) : MobileIconSlots.connectConversationPin,
      icon: LucideIcons.pin,
      label: c.pinned ? 'connect.chat.unpin'.tr() : 'connect.chat.pin'.tr(),
      isActive: c.pinned,
      onTap: onPin,
    ),
  ];
}

/// Nút nhanh "Tìm tin nhắn" (màn thông tin mở từ khung chat): đóng màn thông tin và mở ô tìm của khung chat; null khi không mở từ khung.
Widget? connectSearchQuickAction(ChatThreadControl? control, {bool customer = false}) => control == null
    ? null
    : ChatInfoQuickAction(
        key: const Key('quickSearch'),
        slot: customer ? MobileIconSlots.connectPortalSearch : MobileIconSlots.chatThreadSearch,
        icon: LucideIcons.search,
        label: 'connect.chat.search_messages'.tr(),
        onTap: () => control.openSearch(),
      );

/// "Đã tắt thông báo đến 14:30" dưới hàng nút nhanh khi đang tắt; null khi không tắt.
Widget? connectMuteNote(ConnectConversation c) {
  if (!c.isMutedNow) return null;
  return Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      'connect.chat.muted_note'.tr(args: {'note': chatMuteNote(c.mutedUntil?.toUtc().toIso8601String())}),
      key: const Key('muteNote'),
      style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
    ),
  );
}

/// Mục "Ẩn trò chuyện", "Xóa lịch sử trò chuyện", "Xóa hội thoại phía mình" (đỏ) của phần thiết lập.
List<Widget> connectPrefsTiles({required VoidCallback? onHide, required VoidCallback? onClear, required VoidCallback? onDelete}) => [
  ChatInfoTile(key: const Key('infoHide'), slot: MobileIconSlots.connectConversationHide, icon: LucideIcons.eyeOff, title: 'connect.chat.hide'.tr(), onTap: onHide),
  ChatInfoTile(key: const Key('infoClear'), slot: MobileIconSlots.connectConversationClearHistory, icon: LucideIcons.trash2, title: 'connect.chat.clear'.tr(), isDanger: true, showChevron: false, onTap: onClear),
  ChatInfoTile(key: const Key('infoDelete'), slot: MobileIconSlots.connectConversationDelete, icon: LucideIcons.messageSquareX, title: 'connect.chat.delete'.tr(), isDanger: true, showChevron: false, onTap: onDelete),
];

/// Phần THÊM của màn Tuỳ chọn (thông tin hội thoại) do nơi mở khung chat gắn (vùng Cá nhân: "Tạo nhóm với …", Chặn). Nguồn không gắn thì
/// màn như cũ. Gọi / Video ở thanh đầu khung chat (như Zalo), không lặp ở đây.
class ConnectInfoExtras {
  const ConnectInfoExtras({this.rows = const [], this.dangerTiles = const [], this.quickActions = const [], this.onAvatarTap});

  /// Nút tròn thêm ở hàng nút nhanh (chat 1-1 cá nhân: "Trang cá nhân").
  final List<Widget> quickActions;

  /// Bấm ảnh đầu màn (chat 1-1 cá nhân: mở trang cá nhân); null = không bấm được.
  final VoidCallback? onAvatarTap;

  /// Dòng thêm trong thẻ chức năng ("Tạo nhóm với …").
  final List<Widget> rows;

  /// Dòng đỏ ở vùng nguy hiểm (Chặn), trước Xoá lịch sử / Rời nhóm.
  final List<Widget> dangerTiles;

  static const ConnectInfoExtras none = ConnectInfoExtras();
}

/// Dựng [ConnectInfoExtras] theo trạng thái hội thoại mới nhất (màn thông tin dựng lại sau mỗi thao tác).
typedef ConnectInfoExtrasBuilder = ConnectInfoExtras Function(BuildContext context, ConnectConversation conversation);

/// Vị trí icon của mục menu khung chat khi hiện thành dòng ở màn Tuỳ chọn của khách (mã web `connect.portal.info.*`).
const Map<String, String> _customerMenuSlots = {'saved': MobileIconSlots.connectPortalInfoSaved, 'meeting': MobileIconSlots.connectPortalInfoMeetings};

/// Kiểu Zalo (màn Tuỳ chọn của khách): dòng của các mục menu khung chat (Tin nhắn đã lưu, Họp online…) — khung kiểu Zalo không có menu "⋯".
List<Widget> connectMenuActionTiles(ChatThreadControl? control) {
  final menu = control?.menu?.call() ?? const [];
  final run = control?.runMenu;
  if (run == null) return const [];
  return [
    for (final a in menu)
      ChatInfoTile(key: Key('infoMenu_${a.id}'), slot: _customerMenuSlots[a.id] ?? a.slot, icon: a.icon, title: a.label, onTap: () => run(a)),
  ];
}

/// Kiểu Zalo: dòng "Ẩn trò chuyện" (thẻ thiết lập) và vùng đỏ "Xoá lịch sử trò chuyện", "Xoá hội thoại phía mình" (vị trí icon `connect.portal.info.*`).
Widget connectCustomerHideTile({required VoidCallback? onHide}) =>
    ChatInfoTile(key: const Key('infoHide'), slot: MobileIconSlots.connectPortalInfoHide, icon: LucideIcons.eyeOff, title: 'connect.chat.hide'.tr(), onTap: onHide);

List<Widget> connectCustomerDangerTiles({required VoidCallback? onClear, required VoidCallback? onDelete}) => [
  ChatInfoTile(key: const Key('infoClear'), slot: MobileIconSlots.connectPortalInfoClear, icon: LucideIcons.trash2, title: 'connect.chat.clear'.tr(), isDanger: true, showChevron: false, onTap: onClear),
  ChatInfoTile(key: const Key('infoDelete'), slot: MobileIconSlots.connectPortalInfoDelete, icon: LucideIcons.messageSquareX, title: 'connect.chat.delete'.tr(), isDanger: true, showChevron: false, onTap: onDelete),
];
