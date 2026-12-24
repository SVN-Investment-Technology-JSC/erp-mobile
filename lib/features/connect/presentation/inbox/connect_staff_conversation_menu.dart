import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/presentation/widgets/components/chat_conversation_actions.dart';
import '../../../chat/presentation/widgets/sheets/chat_add_to_group_sheet.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../chat/connect_conversation_menu.dart';
import 'connect_staff_actions.dart';
import 'connect_staff_widgets.dart';

/// Nhóm kênh khách (còn hoạt động) mà khách [customerId] chưa ở trong, để "Thêm vào nhóm".
List<ConnectConversation> connectGroupsWithout(List<ConnectInboxItem> all, String customerId) => [
  for (final i in all)
    if (i.conversation.isGroup && !i.conversation.isDissolved && !i.conversation.participants.any((p) => p.id == customerId)) i.conversation,
];

/// Nhấn giữ hội thoại khách (NHÂN VIÊN) ở danh sách chat: CÙNG menu với chat nội bộ (đọc/chưa đọc, ghim, tắt thông báo có hạn, tên gợi
/// nhớ, đổi tên nhóm, thêm vào nhóm, ẩn, xoá phía mình) gộp nhóm "Phụ trách & chia sẻ" (giao trao đổi, chuyển phụ trách, tạo nhóm, cấp
/// lại / gửi lại link, thông tin khách) trong cùng một bảng. Trả `true` khi đã đổi (danh sách tải lại).
Future<bool> showConnectStaffConversationMenu(
  BuildContext context, {
  required ConnectInboxItem item,
  required ConnectChatRepository chat,
  required bool canManage,
  List<ConnectInboxItem> all = const [],
  ConnectInboxRepository? inbox,
  ConnectCustomerDirectoryRepository? directory,
  Future<void> Function(String conversationId)? onOpenConversation,
  VoidCallback? onInfo,
}) async {
  String? selfId;
  try {
    selfId = context.read<AuthProvider>().userId;
  } catch (_) {}
  final services = ConnectServices.instance..ensureReady();
  final dir = directory ?? services.directory;
  try {
    await dir.refreshCaps();
  } catch (_) {}
  if (!context.mounted) return false;
  final runner = ConnectStaffActionRunner(item: item, inbox: inbox, directory: dir, onOpenConversation: onOpenConversation, onInfo: onInfo, selfId: selfId);
  final c = item.conversation;
  final customer = c.isGroup ? null : item.customer;
  final staffActions = connectStaffActionsFor(item, dir.caps, canManage: canManage, selfId: selfId, withInfo: onInfo != null);
  final groups = customer == null ? const <ConnectConversation>[] : connectGroupsWithout(all, customer.id);

  Future<bool> addToGroup() async {
    if (customer == null) return false;
    var added = false;
    await showChatAddToGroupSheet(
      context,
      personName: c.displayTitle,
      groups: [for (final g in groups) connectConversationToChat(g)],
      onPick: (group) async {
        try {
          await chat.addGroupMembers(group.id, [customer.id]);
          added = true;
          return null;
        } catch (e) {
          return ConnectConversationActions.errorText(e);
        }
      },
      onCreateNew: () {
        if (context.mounted) runner.run(context, ConnectStaffAction.createGroup);
      },
    );
    return added;
  }

  return showConnectConversationMenu<ConnectStaffAction>(
    context,
    repository: chat,
    conversation: c,
    staffSide: true,
    personName: customer?.displayName.isNotEmpty == true ? customer!.displayName : c.title,
    canAddToGroup: customer != null && dir.caps.group && !customer.blocked,
    onAddToGroup: addToGroup,
    extras: [
      for (final a in staffActions) ConversationMenuExtra(value: a, icon: connectStaffActionIcon(a), slot: connectStaffActionSlot(a), label: connectStaffActionLabel(a), key: Key('staffAction_${a.name}')),
    ],
    extrasTitle: staffActions.isEmpty ? null : 'connect.actions.title'.tr(),
    onExtra: (a) => runner.run(context, a),
    subtitle: ConnectOwnerLabel(key: const Key('staffActionsOwner'), ownerName: item.assigneeName, level: customer?.shareLevel ?? ConnectShareLevel.private),
    sheetKey: const Key('staffActionsSheet'),
  );
}

/// Vuốt "Xóa" dòng khách: hỏi lại như chat nội bộ rồi xoá phía mình.
Future<bool> confirmDeleteConnectConversation(BuildContext context, {required ConnectChatRepository chat, required ConnectConversation conversation}) =>
    ConnectConversationActions(chat).run(context, conversation, ConversationMenuAction.delete);
