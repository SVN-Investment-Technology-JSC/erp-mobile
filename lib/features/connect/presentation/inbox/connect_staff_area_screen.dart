import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/widgets/chat_bubble_logic.dart';
import 'connect_inbox_view.dart';

/// Màn Khách hàng riêng của nhân viên (web `/customers`): hộp thư quản lý đầy đủ (Của tôi / Chờ nhận / Tất cả), danh bạ khách,
/// mời khách, cài đặt. Mở từ mục Khách hàng ở màn hình chính / tìm nhanh và thông báo `/customers`. Khung Tin nhắn không còn tab lớn
/// "Khách hàng": chat với khách của mình nằm ở tab con Khách hàng trong tab Nội bộ.
class ConnectStaffAreaScreen extends StatefulWidget {
  const ConnectStaffAreaScreen({super.key, this.initialView = ConnectStaffView.inbox, this.initialConversationId, this.debugBody});

  final ConnectStaffView initialView;
  final String? initialConversationId;

  /// Chỉ dùng trong test: thay hộp thư (cần mạng) bằng widget giả.
  @visibleForTesting
  final Widget? debugBody;

  @override
  State<ConnectStaffAreaScreen> createState() => _ConnectStaffAreaScreenState();
}

class _ConnectStaffAreaScreenState extends State<ConnectStaffAreaScreen> {
  @override
  void initState() {
    super.initState();
    // Như khung Tin nhắn: đang ở màn chat với khách thì ẩn bong bóng chat nổi.
    ChatBubbleVisibility.enterChatScreen();
  }

  @override
  void dispose() {
    ChatBubbleVisibility.leaveChatScreen();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('connectStaffArea'),
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0.5,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: WebPalette.neutral900),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(
          'home.modules.connect_inbox'.tr(),
          style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
        ),
      ),
      body: widget.debugBody ?? ConnectInboxView(initialView: widget.initialView, initialConversationId: widget.initialConversationId),
    );
  }
}
