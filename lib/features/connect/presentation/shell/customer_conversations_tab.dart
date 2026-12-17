import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../connect_style.dart';
import 'connect_notify_prompt.dart';
import 'customer_conversations_controller.dart';

/// Tab "Trò chuyện" của khách: hội thoại 1-1 và nhóm.
class CustomerConversationsTab extends StatefulWidget {
  const CustomerConversationsTab({super.key, required this.controller, required this.onOpen});

  final CustomerConversationsController controller;
  final void Function(ConnectConversation) onOpen;

  @override
  State<CustomerConversationsTab> createState() => _CustomerConversationsTabState();
}

class _CustomerConversationsTabState extends State<CustomerConversationsTab> {
  final _searchCtl = TextEditingController();

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  /// Menu giữ lâu: ghim, tắt tiếng, đánh dấu chưa đọc, ẩn (như danh sách chat nội bộ).
  Future<void> _menu(ConnectConversation conv) {
    final c = widget.controller;
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(padding: const EdgeInsets.all(16), child: Text(conv.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
          _item(ctx, 'convPin', conv.pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined, conv.pinned ? 'connect.chat.unpin' : 'connect.chat.pin', () => c.setPinned(conv.id, !conv.pinned)),
          _item(ctx, 'convMute', conv.muted ? Icons.notifications_active_outlined : Icons.notifications_off_outlined, conv.muted ? 'connect.chat.unmute' : 'connect.chat.mute', () => c.setMuted(conv.id, !conv.muted)),
          _item(ctx, 'convUnread', Icons.mark_chat_unread_outlined, conv.markedUnread ? 'connect.chat.mark_read' : 'connect.chat.mark_unread', () => c.setMarkedUnread(conv.id, !conv.markedUnread)),
          _item(ctx, 'convHide', Icons.visibility_off_outlined, 'connect.chat.hide', () => c.hide(conv.id)),
        ],
      ),
    );
  }

  Widget _item(BuildContext ctx, String key, IconData icon, String label, Future<void> Function() action) => ListTile(
    key: Key(key),
    minTileHeight: 52,
    leading: Icon(icon),
    title: Text(label.tr()),
    onTap: () {
      Navigator.pop(ctx);
      action();
    },
  );

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final onOpen = widget.onOpen;
    if (c.loading) return const Center(child: CircularProgressIndicator(color: ConnectStyle.brand));
    if (c.failed && c.items.isEmpty) {
      return _Message(
        icon: Icons.wifi_off_rounded,
        text: 'connect.chat.load_failed'.tr(),
        action: 'connect.common.retry'.tr(),
        onAction: () => c.reload(),
      );
    }
    if (c.items.isEmpty) {
      return _Message(icon: Icons.chat_bubble_outline_rounded, text: 'connect.chat.empty'.tr());
    }
    final list = c.visible;
    return Column(
      children: [
        const ConnectNotifyBanner(),
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
          child: TextField(
            key: const Key('convSearch'),
            controller: _searchCtl,
            textInputAction: TextInputAction.search,
            decoration: ConnectStyle.field('connect.chat.search'.tr(), prefix: const Icon(Icons.search_rounded)).copyWith(isDense: true),
            onChanged: (v) {
              if (v.trim().isEmpty) c.search('');
            },
            onSubmitted: c.search,
          ),
        ),
        const Divider(height: 1, color: ConnectStyle.line),
        Expanded(
          child: RefreshIndicator(
            color: ConnectStyle.brand,
            onRefresh: () => c.reload(silent: true),
            child: list.isEmpty
                ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [Padding(padding: const EdgeInsets.all(32), child: Text('connect.chat.no_match'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted)))])
                : ListView.separated(
                    physics: const AlwaysScrollableScrollPhysics(),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, indent: 72, color: ConnectStyle.line),
                    itemBuilder: (context, i) => ConnectConversationTile(conversation: list[i], onTap: () => onOpen(list[i]), onLongPress: () => _menu(list[i])),
                  ),
          ),
        ),
      ],
    );
  }
}

class ConnectConversationTile extends StatelessWidget {
  const ConnectConversationTile({super.key, required this.conversation, required this.onTap, this.onLongPress, this.extra});
  final ConnectConversation conversation;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  /// Dòng phụ thêm (phía nhân viên: trạng thái, người phụ trách, nhãn).
  final Widget? extra;

  String _preview() {
    final m = conversation.lastMessage;
    if (m == null) return '';
    var text = m.body.trim();
    if (text.isEmpty && m.attachments.isNotEmpty) {
      text = m.attachments.first.isImage ? 'connect.chat.preview_image'.tr() : 'connect.chat.preview_file'.tr();
    }
    if (conversation.isGroup) {
      for (final p in conversation.participants) {
        if (p.id == m.senderId) return '${p.displayName}: $text';
      }
    }
    return text;
  }

  @override
  Widget build(BuildContext context) {
    final unread = conversation.unreadCount > 0 || conversation.markedUnread;
    return InkWell(
      onTap: onTap,
      onLongPress: onLongPress,
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        color: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            ConnectAvatar(name: conversation.title, group: conversation.isGroup, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          conversation.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: unread ? FontWeight.w800 : FontWeight.w600, color: ConnectStyle.ink),
                        ),
                      ),
                      if (conversation.pinned) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.push_pin_rounded, size: 14, color: ConnectStyle.muted)),
                      if (conversation.muted) const Padding(padding: EdgeInsets.only(left: 4), child: Icon(Icons.notifications_off_outlined, size: 14, color: ConnectStyle.muted)),
                      const SizedBox(width: 8),
                      Text(connectShortTime(conversation.lastMessageAt), style: const TextStyle(fontSize: 12, color: ConnectStyle.muted)),
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          _preview(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: unread ? ConnectStyle.ink : ConnectStyle.muted, fontWeight: unread ? FontWeight.w600 : FontWeight.w400),
                        ),
                      ),
                      if (unread) ...[const SizedBox(width: 8), if (conversation.unreadCount > 0) ConnectCountBadge(conversation.unreadCount) else const Icon(Icons.circle, size: 10, color: ConnectStyle.brand)],
                    ],
                  ),
                  if (extra != null) ...[const SizedBox(height: 6), extra!],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Message extends StatelessWidget {
  const _Message({required this.icon, required this.text, this.action, this.onAction});
  final IconData icon;
  final String text;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 44, color: ConnectStyle.muted),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14, color: ConnectStyle.muted, height: 1.4)),
            if (action != null) ...[
              const SizedBox(height: 12),
              TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48)), onPressed: onAction, child: Text(action!)),
            ],
          ],
        ),
      ),
    );
  }
}
