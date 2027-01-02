import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/data/services/chat_service.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../../chat/presentation/thread/chat_composer_trigger.dart';
import '../../call/connect_call_buttons.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_crm_services.dart';
import '../../data/connect_extensions.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_models.dart';
import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../domain/connect_repositories.dart';
import '../../domain/connect_message_actions.dart';
import '../chat/connect_chat_thread_backend.dart';
import '../chat/connect_quick_replies.dart';
import '../chat/connect_saved_messages.dart';
import '../crm/connect_crm_dashboard_screen.dart';
import '../crm/connect_erp_chat_binding.dart';
import '../work/connect_work_thread.dart';
import 'connect_case_banner.dart';
import 'connect_inbox_detail_sheet.dart';
import 'connect_staff_actions.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Dòng phụ ở đầu khung chat khách phía nhân viên (như web): nhóm "Nhóm khách · 5 thành viên" / "Nhóm khách · Đã giải tán"; 1-1 theo
/// trạng thái khách: "Chưa mở link mời", "Đã khoá", "Chưa xác minh SĐT", còn lại "Khách hàng". [presence] ("Đang trực tuyến" / "Hoạt động … trước",
/// khi khách cho hiện) thay "Khách hàng" / "Chưa xác minh SĐT" như web; khách bị khoá / chưa vào vẫn hiện trạng thái đó.
String connectStaffThreadSubtitle(ConnectConversation c, ConnectCustomerInfo? customer, {String? presence}) {
  if (c.isGroup) {
    return c.isDissolved ? 'connect.chat.staff_sub.group_dissolved'.tr() : 'connect.chat.staff_sub.group'.tr(args: {'n': c.participants.length});
  }
  if (customer != null && customer.pending) return 'connect.chat.staff_sub.pending'.tr();
  if (customer != null && customer.blocked) return 'connect.chat.staff_sub.blocked'.tr();
  if (presence != null) return presence;
  if (customer == null) return 'connect.chat.staff_sub.customer'.tr();
  if (!customer.verified) return 'connect.chat.staff_sub.unverified'.tr();
  return 'connect.chat.staff_sub.customer'.tr();
}

/// Mở chat 1-1 NỘI BỘ với đồng nghiệp [userId] (bấm tên đồng nghiệp trong nhóm khách); null là không mở được.
typedef ConnectStaffDirectOpener = Future<ChatConversation?> Function(String userId);

/// Mở khung chat với khách phía NHÂN VIÊN (dùng chung cho tab "Khách hàng" và danh sách chat Nội bộ): cùng màn chat với chat nội bộ qua
/// [ConnectChatThreadBackend]; đầu khung có dải trạng thái + Nhận / Xong, nút gọi thoại/video và "Thông tin khách".
/// [onChanged] chạy sau mỗi thao tác và khi đóng màn (danh sách tải lại). Nhóm khách: bấm ảnh/tên người gửi để nhắn riêng — khách thì
/// hội thoại 1-1 với khách (như "Nhắn riêng"), đồng nghiệp thì chat nội bộ 1-1 ([openStaffDirect], mặc định API chat nội bộ).
Future<void> openConnectStaffThread(
  BuildContext context,
  ConnectInboxItem item, {
  ConnectInboxRepository? inbox,
  ConnectChatRepository? chat,
  VoidCallback? onChanged,
  Future<void> Function(String conversationId)? onOpenConversation,
  String? initialMessageId,
  ConnectStaffDirectOpener? openStaffDirect,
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
  late final ConnectStaffWorkThreadBackend backend;
  // Khách 1-1 mới nhất (chặn / bỏ chặn ở Thông tin khách đổi dòng phụ "Đã khoá").
  var customer = item.customer;
  // Thông tin khách: đổi tên gợi nhớ / tắt thông báo thì đầu khung cập nhật; ẩn / xoá hội thoại thì đóng luôn khung chat.
  Future<void> openInfo(BuildContext ctx) => showConnectInboxDetailSheet(
    ctx,
    item: item,
    inbox: repo,
    canManage: canManage,
    onChanged: () {
      onChanged?.call();
      repo.conversation(c.id).then((fresh) {
        customer = fresh.customer ?? customer;
        backend.applyConversation(fresh.conversation);
        backend.refreshHeader();
      }).catchError((Object _) {});
    },
    directory: services.directory,
    onOpenConversation: open,
    chat: chatRepo,
    selfId: selfId,
    onHidden: () => navigator.maybePop(),
    // Tìm tin nhắn + Tin đã ghim trong Thông tin khách điều khiển khung chat đang mở.
    control: backend.threadControl,
  );
  // Kênh khách phía nhân viên + "⚡ Biến thành…" (tự ẩn khi không có quyền `connect.work.create`).
  backend = ConnectStaffWorkThreadBackend(
    onOpenConversation: open,
    // Kiểm duyệt: tin của khách có "Gỡ tin" khi có quyền `connect.moderate`.
    directory: services.directory,
    repository: chatRepo,
    conversationId: c.id,
    title: c.displayTitle,
    selfId: selfId,
    participants: c.participants,
    isGroup: c.isGroup,
    initialConversation: c,
    // Đã đọc xong ở máy chủ: số chưa đọc ở huy hiệu chat, tab Nội bộ / Khách hàng và mục Khách hàng giảm ngay.
    onRead: ConnectInboxAccess.requestRefresh,
    // Vừa gửi: hội thoại lên đầu tab Khách hàng ngay.
    onSent: ConnectInboxAccess.requestRefresh,
    // Rời / giải tán / ẩn nhóm từ màn thông tin nhóm: đóng khung chat.
    onLeftGroup: () => navigator.maybePop(),
    // Chat 1-1: bấm tên ở đầu khung mở "Thông tin khách" (như bấm tên chat nội bộ).
    onDirectInfo: (ctx, _) => openInfo(ctx),
    // "Tin nhắn đã lưu" của hội thoại khác: mở hội thoại đó tại đúng tin.
    onOpenMessage: (ctx, conversationId, messageId) =>
        openConnectStaffThreadById(ctx, conversationId, inbox: repo, chat: chatRepo, onChanged: onChanged, initialMessageId: messageId),
    subtitleOf: (conv) => connectStaffThreadSubtitle(conv, customer, presence: backend.presenceText),
    // Nhóm khách: bấm ảnh/tên người gửi để nhắn riêng (web `openMemberDirect`).
    onOpenMemberDirect: (ctx, p) => _openMemberDirect(ctx, p, directory: services.directory, openConversation: open, onChanged: onChanged, openStaffDirect: openStaffDirect),
    // Thẻ nghiệp vụ ERP + "# để gắn chứng từ"; "Xem chi tiết" mở bảng điều khiển đơn hàng của khách (màn 28).
    erp: ConnectErpChatBinding(
      side: 'staff',
      cards: ConnectCrmServices.instance.staffCards,
      // Phần Bán hàng / Nghiệp vụ tắt (capabilities.sales / work): thẻ tĩnh, không "#".
      allowsSource: (source) => ConnectExtensions.known.allowsCard(source),
      hashRefs: () => ConnectExtensions.known.sales,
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
        subtitle: connectStaffThreadSubtitle(c, item.customer),
        backend: backend,
        initialMessageId: initialMessageId,
        toolsInMenu: true,
        // Nhận / Xong / Mở lại chỉ cho hội thoại riêng với khách (nhóm không có người phụ trách — máy chủ trả 409, như web).
        topBanner: c.isGroup
            ? null
            : ConnectCaseBanner(
                item: item,
                inbox: repo,
                selfId: selfId,
                onChanged: () => onChanged?.call(),
              ),
        // Gọi 1-1 / gọi cả nhóm (khi công ty bật).
        trailingActions: staffConnectCallActions(conversationId: c.id, title: c.title, isGroup: c.isGroup),
        // Menu "⋯": Thông tin khách, Phụ trách & chia sẻ, Họp online (thanh đầu chỉ còn tên + Gọi + Video + ⋯; hàng trạng thái chỉ còn Xong).
        menuActions: [
          ChatThreadMenuAction(
            id: 'info',
            label: 'connect.inbox.info.title'.tr(),
            slot: MobileIconSlots.connectActionInfo,
            icon: LucideIcons.info,
            run: (ctx) async {
              await openInfo(ctx);
              return null;
            },
          ),
          ChatThreadMenuAction(
            id: 'staffActions',
            label: 'connect.actions.title'.tr(),
            slot: MobileIconSlots.connectActionMenu,
            icon: LucideIcons.userRoundCog,
            run: (ctx) async {
              await showConnectStaffActionsSheet(
                ctx,
                item: item,
                canManage: canManage,
                inbox: repo,
                directory: services.directory,
                onOpenConversation: open,
                onInfo: () => openInfo(ctx),
                onChanged: () => onChanged?.call(),
              );
              return null;
            },
          ),
          ...staffConnectMenuActions(conversationId: c.id, customerName: c.title),
        ],
      ),
    ),
  );
  ConnectInboxAccess.requestRefresh();
  onChanged?.call();
}

/// Nhắn riêng với người gửi trong nhóm khách: khách → hội thoại 1-1 với khách (API "Nhắn riêng"), đồng nghiệp → chat nội bộ 1-1.
Future<void> _openMemberDirect(
  BuildContext context,
  ConnectParticipant p, {
  required ConnectCustomerDirectoryRepository directory,
  required Future<void> Function(String conversationId) openConversation,
  VoidCallback? onChanged,
  ConnectStaffDirectOpener? openStaffDirect,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  void failed() => messenger?.showSnackBar(SnackBar(content: Text('connect.chat.dm_failed'.tr()), behavior: SnackBarBehavior.floating));
  if (p.isStaff) {
    ChatConversation? conv;
    try {
      conv = await (openStaffDirect ?? ChatService().createDirectChat)(p.id);
    } catch (_) {
      conv = null;
    }
    if (conv == null) {
      failed();
      return;
    }
    if (!context.mounted) return;
    final chat = Provider.of<ChatProvider?>(context, listen: false);
    if (chat != null) unawaited(chat.loadConversations(silent: true));
    final target = conv;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ChatThreadScreen(conversation: target, title: p.displayName)));
    return;
  }
  String id;
  try {
    id = await directory.messagePrivately(p.id);
  } catch (_) {
    failed();
    return;
  }
  onChanged?.call();
  await openConversation(id);
}

/// Mở theo mã hội thoại (thông báo đẩy, khách vừa mời): tải hội thoại (máy chủ kiểm phạm vi) rồi mở. Không mở được thì báo ngắn.
Future<void> openConnectStaffThreadById(
  BuildContext context,
  String conversationId, {
  ConnectInboxRepository? inbox,
  ConnectChatRepository? chat,
  VoidCallback? onChanged,
  String? initialMessageId,
}) async {
  final repo = inbox ?? (ConnectServices.instance..ensureReady()).inbox;
  final messenger = ScaffoldMessenger.maybeOf(context);
  ConnectInboxItem item;
  try {
    item = await repo.conversation(conversationId);
  } on ConnectApiException catch (e) {
    // Nhóm khách nhờ "Thêm người" (chưa có người phụ trách) mà mình giữ Hộp thư chung: "Nhận" để vào nhóm; người đầu tiên nhận mới vào.
    if (e.code != kConnectGroupAddRequestCode || !context.mounted) {
      messenger?.showSnackBar(SnackBar(content: Text('connect.chat.load_failed'.tr()), behavior: SnackBarBehavior.floating));
      return;
    }
    final taken = await showConnectAddRequestDialog(context, message: e.message, take: () => repo.takeAddRequest(conversationId));
    if (taken == null || !context.mounted) return;
    item = taken;
    onChanged?.call();
  } catch (_) {
    messenger?.showSnackBar(SnackBar(content: Text('connect.chat.load_failed'.tr()), behavior: SnackBarBehavior.floating));
    return;
  }
  if (!context.mounted) return;
  await openConnectStaffThread(context, item, inbox: repo, chat: chat, onChanged: onChanged, initialMessageId: initialMessageId);
}

/// "Tin nhắn đã lưu" của nhân viên (menu "⋮" của hộp thư khách): mọi hội thoại khách trong phạm vi; "Xem trong cuộc trò chuyện" mở đúng tin.
Future<void> openConnectStaffSavedMessages(BuildContext context, {ConnectInboxRepository? inbox, ConnectChatRepository? chat, VoidCallback? onChanged}) async {
  final services = ConnectServices.instance..ensureReady();
  final chatRepo = chat ?? services.staffChat;
  if (chatRepo is! ConnectMessageActions) return;
  final selfId = context.read<AuthProvider>().userId ?? '';
  final navigator = Navigator.of(context);
  final pick = await navigator.push<ConnectSavedPick>(
    MaterialPageRoute(
      builder: (_) => ConnectSavedMessagesScreen(sources: [ConnectSavedSource(key: 'staff', actions: chatRepo as ConnectMessageActions, meId: selfId)], customerSide: false),
    ),
  );
  if (pick == null || !context.mounted) return;
  await openConnectStaffThreadById(context, pick.conversationId, inbox: inbox, chat: chatRepo, onChanged: onChanged, initialMessageId: pick.messageId);
}

/// "Mẫu trả lời nhanh" của nhân viên (menu "⋮" của hộp thư khách).
Future<void> openConnectStaffQuickReplies(BuildContext context, {ConnectChatRepository? chat}) async {
  final chatRepo = chat ?? (ConnectServices.instance..ensureReady()).staffChat;
  if (chatRepo is! ConnectMessageActions) return;
  await openConnectQuickRepliesManager(context, chatRepo as ConnectMessageActions);
}

/// Hộp "Khách nhờ thêm người vào nhóm này." với nút "Nhận" (web `ConnectChatListThread`): nhận thì trả hội thoại (đã vào nhóm); người khác nhận
/// trước thì báo câu của máy chủ ngay trong hộp. Đóng = null.
Future<ConnectInboxItem?> showConnectAddRequestDialog(BuildContext context, {String? message, required Future<ConnectInboxItem> Function() take}) =>
    showDialog<ConnectInboxItem>(context: context, builder: (_) => _AddRequestDialog(message: message, take: take));

class _AddRequestDialog extends StatefulWidget {
  const _AddRequestDialog({this.message, required this.take});
  final String? message;
  final Future<ConnectInboxItem> Function() take;

  @override
  State<_AddRequestDialog> createState() => _AddRequestDialogState();
}

class _AddRequestDialogState extends State<_AddRequestDialog> {
  bool _busy = false;
  String? _error;

  Future<void> _take() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final item = await widget.take();
      if (mounted) Navigator.of(context).pop(item);
    } on ConnectApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = (e.message ?? '').trim().isNotEmpty ? e.message : 'Không nhận được yêu cầu.';
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Không nhận được yêu cầu.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = (widget.message ?? '').trim().isNotEmpty ? widget.message!.trim() : 'Khách nhờ thêm người vào nhóm này.';
    return AlertDialog(
      key: const Key('connectAddRequestDialog'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(_error!, key: const Key('connectAddRequestError'), style: const TextStyle(color: Colors.red)),
          ],
        ],
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(), child: const Text('Để sau')),
        FilledButton(key: const Key('connectAddRequestTake'), onPressed: _busy || _error != null ? null : _take, child: Text(_busy ? 'Đang nhận…' : 'Nhận')),
      ],
    );
  }
}
