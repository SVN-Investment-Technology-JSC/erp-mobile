import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../features/notifications/data/services/notification_router.dart';
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/thread/chat_thread_message_hooks.dart';
import '../../../chat/presentation/widgets/components/chat_info_kit.dart' show ChatInfoTile;
import '../../call/connect_call_binding.dart';
import '../../call/connect_call_buttons.dart';
import '../../../call/domain/call_models.dart' show CallMedia;
import '../../../call/presentation/call_service.dart';
import '../../data/api/connect_http.dart';
import '../../data/connect_chat_mapper.dart';
import '../../domain/connect_models.dart';
import '../../presentation/chat/connect_chat_thread_backend.dart';
import '../../presentation/chat/connect_conversation_info_parts.dart' show ConnectInfoExtras;
import '../../presentation/chat/connect_direct_info_screen.dart';
import '../../presentation/connect_style.dart';
import '../data/personal_space_controller.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import 'personal_todos.dart';

/// Câu hiển thị khi tệp/ảnh đã bị thu hồi khỏi kho chuyển tạm (410 `relay_expired`): "chỉ còn trên máy người nhận".
const String kPersonalRelayExpiredText = 'Tệp chỉ còn trên máy người nhận.';

/// Chữ cam kết đầu khung chat cá nhân (tệp/ảnh chỉ lưu điện thoại) — chỉ khi máy chủ còn tự xoá ảnh/tệp ([PersonalSpaceController.filesAutoDelete]).
const String kPersonalRelayNoticeText = 'Tệp và ảnh chỉ lưu trên điện thoại của người nhận. Tải về để giữ.';

/// Trả câu lỗi hợp cảnh cho tệp của vùng cá nhân: 410 (`relay_expired`) → "chỉ còn trên máy người nhận".
String? personalAttachmentErrorText(Object error) {
  if (error is ConnectApiException && (error.status == 410 || error.code == 'relay_expired')) return kPersonalRelayExpiredText;
  return null;
}

/// Dải nhắc "Tệp và ảnh chỉ lưu trên điện thoại… Tải về để giữ" đầu khung chat cá nhân.
class PersonalRelayNotice extends StatelessWidget {
  const PersonalRelayNotice({super.key});

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    return Container(
      width: double.infinity,
      color: p.brandSoft,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Icon(LucideIcons.smartphone, size: 16, color: p.brand),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              kPersonalRelayNoticeText,
              style: TextStyle(fontSize: 12.5, color: p.ink, height: 1.35),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mở khung chat của một hội thoại CÁ NHÂN (nhóm cá nhân hoặc chat bạn bè). Dùng repository gắn thẻ cá nhân.
/// Khi vùng cá nhân bật gọi (`settings.callsEnabled`): hiện nút gọi thoại/video và gắn phiên gọi vùng cá nhân (thẻ cá nhân) suốt lúc mở khung.
Future<void> openPersonalConversation(
  BuildContext context,
  PersonalSpaceController controller,
  String conversationId, {
  String? fallbackTitle,
  String? initialMessageId,
  CallMedia? startCall,
}) async {
  if (!await controller.ensureSession()) return;
  final repo = controller.personalChatRepository;
  final session = controller.session;
  if (session == null || !context.mounted) return;

  ConnectConversation? conv;
  try {
    for (final c in await repo.listConversations()) {
      if (c.id == conversationId) {
        conv = c;
        break;
      }
    }
  } catch (_) {
    // giữ fallback
  }
  if (!context.mounted) return;

  final c = conv ??
      ConnectConversation(
        id: conversationId,
        kind: ConnectConversationKind.group,
        title: fallbackTitle ?? 'Nhóm cá nhân',
        participants: const [],
      );
  final navigator = Navigator.of(context);
  final title = c.displayTitle.isEmpty ? (fallbackTitle ?? '') : c.displayTitle;
  // Gọi vùng cá nhân (W7 đợt mẫu): bật khi máy chủ cho (`settings.callsEnabled`). Gắn phiên gọi dùng thẻ CÁ NHÂN suốt lúc mở khung,
  // đóng khung thì trả phiên về doanh nghiệp đang mở (không đổi nếu đang dở cuộc gọi).
  final personalBinding = controller.callsEnabled ? ConnectCallBinding.forPersonal() : null;
  final callsOn = personalBinding != null;
  if (callsOn) {
    CallService.instance.attachCustomer(personalBinding, navigatorKey: NotificationRouter.navigatorKey);
  }
  // Màn thông tin: Gọi / Video (khi bật gọi), "Việc cần làm" của cuộc này, lịch nhóm (màn nhóm tự có), chặn (1-1).
  ConnectInfoExtras extras(BuildContext ctx, ConnectConversation conv) => ConnectInfoExtras(
    quickActions: callsOn ? connectCallQuickActions(conversationId: c.id, title: title, group: c.isGroup, expectMe: session.accountId) : const [],
    sections: [PersonalChatTodosCard(key: ValueKey('chatTodos_${c.id}'), controller: controller, conversationId: c.id, group: c.isGroup)],
    settingsTiles: [
      if (!conv.isGroup && (conv.peerId ?? '').isNotEmpty)
        ChatInfoTile(
          key: const Key('infoBlock'),
          slot: MobileIconSlots.connectPortalPersonalBlock,
          icon: LucideIcons.ban,
          title: 'Chặn',
          isDanger: true,
          showChevron: false,
          onTap: () => unawaited(confirmPersonalBlock(ctx, controller, friendId: conv.peerId!, name: title)),
        ),
    ],
  );
  final backend = PersonalChatThreadBackend(
    controller: controller,
    repository: repo,
    conversationId: c.id,
    title: title,
    selfId: session.accountId,
    participants: c.participants,
    isGroup: c.isGroup,
    initialConversation: c,
    onLeftGroup: () => navigator.maybePop(),
    infoExtras: extras,
    onDirectInfo: c.isGroup
        ? null
        : (ctx, b) async {
            final closed = await Navigator.of(ctx).push<bool>(
              MaterialPageRoute(
                builder: (_) => ConnectDirectInfoScreen(
                  repository: repo,
                  conversation: b.state ?? c,
                  personName: title,
                  reload: () async {
                    for (final x in await repo.listConversations()) {
                      if (x.id == c.id) return x;
                    }
                    return null;
                  },
                  onConversationChanged: b.applyConversation,
                  control: b.threadControl,
                  extras: extras,
                ),
              ),
            );
            if (closed == true) await navigator.maybePop();
          },
  );
  // Gọi từ Danh bạ (nút gọi thoại / video ở dòng người đó): mở khung chat rồi bắt đầu gọi khi phiên gọi cá nhân sẵn sàng.
  if (startCall != null && callsOn) unawaited(_startWhenReady(c.id, startCall, title, group: c.isGroup));
  await navigator.push<void>(
    MaterialPageRoute(
      builder: (_) => ChatThreadScreen(
        conversation: connectConversationToChat(c.copyWith(title: title)),
        title: title,
        subtitle: c.isGroup ? '${c.participants.length} thành viên' : null,
        backend: backend,
        toolsInMenu: true,
        initialMessageId: initialMessageId,
        // Ảnh/tệp lưu vĩnh viễn (mặc định từ 01/01/2027): không nhắc gì; máy chủ cũ / Super admin bật tự xoá thì nhắc tải về để giữ.
        topBanner: controller.filesAutoDelete ? const PersonalRelayNotice(key: Key('personalRelayNotice')) : null,
        // Gọi thoại/video vùng cá nhân (thẻ cá nhân). 1-1 bạn bè vẫn dùng biểu diễn cuộc gọi nhóm ở máy chủ (chỉ là chữ trên thẻ).
        trailingActions: callsOn
            ? personalConnectCallActions(conversationId: c.id, title: title, isGroup: c.isGroup, expectMe: session.accountId)
            : const [],
      ),
    ),
  );
  // Đóng khung chat cá nhân: trả phiên gọi về doanh nghiệp đang mở (giữ nguyên nếu đang dở cuộc gọi — attachCustomer tự bỏ qua).
  if (callsOn) {
    CallService.instance.attachCustomer(CallService.customerBindingFactory?.call(), navigatorKey: NotificationRouter.navigatorKey);
  }
}

/// Khung chat VÙNG CÁ NHÂN: như khung kênh khách, thêm "Tạo việc" ở menu nhấn giữ của tin chữ (tên việc = chữ của tin, gắn tin nguồn,
/// việc chung của cuộc đó).
class PersonalChatThreadBackend extends ConnectChatThreadBackend with ChatThreadMessageHooks {
  PersonalChatThreadBackend({
    required this.controller,
    required super.repository,
    required super.conversationId,
    required super.title,
    required super.selfId,
    super.participants,
    super.isGroup,
    super.onLeftGroup,
    super.onDirectInfo,
    super.initialConversation,
    super.infoExtras,
  });

  final PersonalSpaceController controller;

  bool _todoable(ChatMessage m) => m.kind == 'text' && !m.isDeleted && m.sticker == null && m.location == null && m.body.trim().isNotEmpty;

  @override
  List<ChatMessageExtraAction> extraMessageActions(BuildContext context, ChatMessage message) => [
    if (_todoable(message))
      ChatMessageExtraAction(
        key: const Key('todoFromMessage'),
        slot: MobileIconSlots.connectPortalTabTodo,
        icon: LucideIcons.listTodo,
        title: 'Tạo việc',
        onTap: () => unawaited(
          showPersonalTodoFromMessage(context, controller, conversationId: conversationId, messageId: message.id, text: message.body, group: isGroup),
        ),
      ),
  ];
}

/// "Chặn" người quen (màn thông tin 1-1, Danh bạ): hỏi lại rồi chặn; xong tải lại danh bạ. Trả true khi đã chặn.
Future<bool> confirmPersonalBlock(BuildContext context, PersonalSpaceController controller, {required String friendId, required String name}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text('Chặn $name?'),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
        TextButton(key: const Key('confirmBlock'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Chặn')),
      ],
    ),
  );
  if (ok != true) return false;
  try {
    await controller.api.block(friendId);
    unawaited(controller.loadFriends());
    messenger?.showSnackBar(const SnackBar(content: Text('Đã chặn'), behavior: SnackBarBehavior.floating));
    return true;
  } on ConnectApiException catch (e) {
    messenger?.showSnackBar(SnackBar(content: Text(e.message ?? 'Không chặn được'), behavior: SnackBarBehavior.floating));
    return false;
  }
}

/// Bắt đầu gọi khi bộ điều khiển cuộc gọi (vừa gắn phiên cá nhân) đã bật; thử trong ~3 giây.
Future<void> _startWhenReady(String conversationId, CallMedia media, String title, {required bool group}) async {
  for (var i = 0; i < 12; i++) {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    final c = CallService.instance.controller.value;
    if (c != null && c.enabled && !c.busy) {
      CallService.instance.startCallTo(conversationId, media, title, group: group);
      return;
    }
  }
}

/// Mở (hoặc tạo) chat 1-1 với bạn [friendId] rồi vào khung chat.
Future<void> openPersonalFriendChat(
  BuildContext context,
  PersonalSpaceController controller,
  String friendId, {
  String? displayName,
}) async {
  if (!await controller.ensureSession()) return;
  String conversationId;
  try {
    conversationId = await controller.api.friendChat(friendId);
  } on ConnectApiException catch (e) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message ?? 'Không mở được chat.')));
    }
    return;
  }
  if (!context.mounted) return;
  await openPersonalConversation(context, controller, conversationId, fallbackTitle: displayName);
}
