import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../call/connect_call_buttons.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_crm_services.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../chat/connect_chat_thread_backend.dart';
import '../crm/connect_crm_dashboard_screen.dart';
import '../crm/connect_erp_chat_binding.dart';
import 'connect_case_banner.dart';
import 'connect_inbox_detail_sheet.dart';
import 'connect_staff_actions.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mở khung chat với khách phía NHÂN VIÊN (dùng chung cho tab "Khách hàng" và danh sách chat Nội bộ): cùng màn chat với chat nội bộ qua
/// [ConnectChatThreadBackend]; đầu khung có dải trạng thái + Nhận / Xong, nút gọi thoại/video và "Thông tin khách".
/// [onChanged] chạy sau mỗi thao tác và khi đóng màn (danh sách tải lại).
Future<void> openConnectStaffThread(
  BuildContext context,
  ConnectInboxItem item, {
  ConnectInboxRepository? inbox,
  ConnectChatRepository? chat,
  VoidCallback? onChanged,
  Future<void> Function(String conversationId)? onOpenConversation,
}) async {
  final services = ConnectServices.instance..ensureReady();
  final repo = inbox ?? services.inbox;
  final chatRepo = chat ?? services.staffChat;
  final auth = context.read<AuthProvider>();
  final selfId = auth.userId ?? '';
  final c = item.conversation;
  final open = onOpenConversation ?? (String id) => openConnectStaffThreadById(context, id, inbox: repo, chat: chatRepo, onChanged: onChanged);
  final navigator = Navigator.of(context);
  final canManage = ConnectInboxAccess.canManage(auth);
  late final ConnectChatThreadBackend backend;
  // Thông tin khách: đổi tên gợi nhớ / tắt thông báo thì đầu khung cập nhật; ẩn / xoá hội thoại thì đóng luôn khung chat.
  Future<void> openInfo(BuildContext ctx) => showConnectInboxDetailSheet(
    ctx,
    item: item,
    inbox: repo,
    canManage: canManage,
    onChanged: () {
      onChanged?.call();
      repo.conversation(c.id).then((fresh) => backend.applyConversation(fresh.conversation)).catchError((Object _) {});
    },
    directory: services.directory,
    onOpenConversation: open,
    chat: chatRepo,
    selfId: selfId,
    onHidden: () => navigator.maybePop(),
  );
  backend = ConnectChatThreadBackend(
    repository: chatRepo,
    conversationId: c.id,
    title: c.displayTitle,
    selfId: selfId,
    participants: c.participants,
    isGroup: c.isGroup,
    initialConversation: c,
    // Đã đọc xong ở máy chủ: số chưa đọc ở huy hiệu chat, tab Nội bộ / Khách hàng và mục Khách hàng giảm ngay.
    onRead: ConnectInboxAccess.requestRefresh,
    // Rời / giải tán / ẩn nhóm từ màn thông tin nhóm: đóng khung chat.
    onLeftGroup: () => navigator.maybePop(),
    // Chat 1-1: bấm tên ở đầu khung mở "Thông tin khách" (như bấm tên chat nội bộ).
    onDirectInfo: (ctx, _) => openInfo(ctx),
    // Thẻ nghiệp vụ ERP + "# để gắn chứng từ"; "Xem chi tiết" mở bảng điều khiển đơn hàng của khách (màn 28).
    erp: ConnectErpChatBinding(
      side: 'staff',
      cards: ConnectCrmServices.instance.staffCards,
      onOpenPath: (ctx, path) {
        final crm = parseStaffCrmPath(path);
        if (crm != null) unawaited(openCrmDashboard(ctx, crmCustomerId: crm.crmCustomerId, initialOrderId: crm.orderId, onOpenConversation: open));
      },
    ),
  );
  await navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => ChatThreadScreen(
        conversation: connectConversationToChat(c),
        title: c.displayTitle,
        subtitle: c.isGroup ? 'connect.chat.members'.tr(args: {'n': c.participants.length}) : null,
        backend: backend,
        toolsInMenu: true,
        topBanner: ConnectCaseBanner(
          item: item,
          inbox: repo,
          selfId: selfId,
          onChanged: () => onChanged?.call(),
          trailing: Builder(
            builder: (ctx) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Phụ trách & chia sẻ: đổi người phụ trách, giao trao đổi, mời đồng nghiệp, tạo nhóm, cấp lại link vào (cùng bộ với web).
                IconButton(
                  key: const Key('staffActionsButton'),
                  tooltip: 'connect.actions.title'.tr(),
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                  icon: const Icon(LucideIcons.userRoundCog, size: 22, color: WebPalette.neutral600),
                  onPressed: () => showConnectStaffActionsSheet(
                    ctx,
                    item: item,
                    canManage: canManage,
                    inbox: repo,
                    directory: services.directory,
                    onOpenConversation: open,
                    onInfo: () => openInfo(ctx),
                    onChanged: () => onChanged?.call(),
                  ),
                ),
                IconButton(
                  key: const Key('inboxDetailButton'),
                  tooltip: 'connect.inbox.detail'.tr(),
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
                  icon: const Icon(LucideIcons.info, size: 22, color: WebPalette.neutral600),
                  onPressed: () => openInfo(ctx),
                ),
              ],
            ),
          ),
        ),
        trailingActions: [
          if (!c.isGroup) ConnectCallButtons(conversationId: c.id, title: c.title, staffSide: true),
        ],
      ),
    ),
  );
  ConnectInboxAccess.requestRefresh();
  onChanged?.call();
}

/// Mở theo mã hội thoại (thông báo đẩy, khách vừa mời): tải hội thoại (máy chủ kiểm phạm vi) rồi mở. Không mở được thì báo ngắn.
Future<void> openConnectStaffThreadById(
  BuildContext context,
  String conversationId, {
  ConnectInboxRepository? inbox,
  ConnectChatRepository? chat,
  VoidCallback? onChanged,
}) async {
  final repo = inbox ?? (ConnectServices.instance..ensureReady()).inbox;
  final messenger = ScaffoldMessenger.maybeOf(context);
  ConnectInboxItem item;
  try {
    item = await repo.conversation(conversationId);
  } catch (_) {
    messenger?.showSnackBar(SnackBar(content: Text('connect.chat.load_failed'.tr()), behavior: SnackBarBehavior.floating));
    return;
  }
  if (!context.mounted) return;
  await openConnectStaffThread(context, item, inbox: repo, chat: chat, onChanged: onChanged);
}
