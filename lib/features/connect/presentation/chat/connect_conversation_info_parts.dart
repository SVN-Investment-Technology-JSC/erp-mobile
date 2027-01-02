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

/// Nút nhanh "Tắt/Bật thông báo" và "Ghim/Bỏ ghim hội thoại".
List<Widget> connectPrefsQuickActions(ConnectConversation c, {required VoidCallback? onMute, required VoidCallback? onPin}) {
  final muted = c.isMutedNow;
  return [
    ChatInfoQuickAction(
      key: const Key('quickMute'),
      slot: MobileIconSlots.connectConversationMute,
      icon: muted ? LucideIcons.bellOff : LucideIcons.bell,
      label: muted ? 'connect.chat.unmute'.tr() : 'connect.chat.mute'.tr(),
      isActive: muted,
      onTap: onMute,
    ),
    ChatInfoQuickAction(
      key: const Key('quickPin'),
      slot: MobileIconSlots.connectConversationPin,
      icon: LucideIcons.pin,
      label: c.pinned ? 'connect.chat.unpin'.tr() : 'connect.chat.pin'.tr(),
      isActive: c.pinned,
      onTap: onPin,
    ),
  ];
}

/// Nút nhanh "Tìm tin nhắn" (màn thông tin mở từ khung chat): đóng màn thông tin và mở ô tìm của khung chat; null khi không mở từ khung.
Widget? connectSearchQuickAction(ChatThreadControl? control) => control == null
    ? null
    : ChatInfoQuickAction(
        key: const Key('quickSearch'),
        slot: MobileIconSlots.chatThreadSearch,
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

/// Phần THÊM của màn thông tin hội thoại do nơi mở khung chat gắn (vùng Cá nhân: Gọi / Video, "Việc cần làm", Chặn; khách của doanh nghiệp:
/// Gọi / Video). Nguồn không gắn thì màn như cũ.
class ConnectInfoExtras {
  const ConnectInfoExtras({this.quickActions = const [], this.sections = const [], this.settingsTiles = const []});

  /// Nút nhanh đứng ĐẦU hàng (Gọi, Video).
  final List<Widget> quickActions;

  /// Khối ngay dưới hàng nút nhanh (Việc cần làm).
  final List<Widget> sections;

  /// Dòng thêm trong thẻ thiết lập (Chặn).
  final List<Widget> settingsTiles;

  static const ConnectInfoExtras none = ConnectInfoExtras();
}

/// Dựng [ConnectInfoExtras] theo trạng thái hội thoại mới nhất (màn thông tin dựng lại sau mỗi thao tác).
typedef ConnectInfoExtrasBuilder = ConnectInfoExtras Function(BuildContext context, ConnectConversation conversation);
