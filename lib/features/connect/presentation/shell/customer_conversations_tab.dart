import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';
import '../connect_style.dart';
import 'customer_conversations_controller.dart';

/// Tab "Trò chuyện" của khách: hội thoại 1-1 và nhóm.
class CustomerConversationsTab extends StatelessWidget {
  const CustomerConversationsTab({super.key, required this.controller, required this.onOpen});

  final CustomerConversationsController controller;
  final void Function(ConnectConversation) onOpen;

  @override
  Widget build(BuildContext context) {
    final c = controller;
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
    return RefreshIndicator(
      color: ConnectStyle.brand,
      onRefresh: () => c.reload(silent: true),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        itemCount: c.items.length,
        separatorBuilder: (_, _) => const Divider(height: 1, indent: 72, color: ConnectStyle.line),
        itemBuilder: (context, i) => ConnectConversationTile(conversation: c.items[i], onTap: () => onOpen(c.items[i])),
      ),
    );
  }
}

class ConnectConversationTile extends StatelessWidget {
  const ConnectConversationTile({super.key, required this.conversation, required this.onTap, this.extra});
  final ConnectConversation conversation;
  final VoidCallback onTap;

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
    final unread = conversation.unreadCount > 0;
    return InkWell(
      onTap: onTap,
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
                      if (unread) ...[const SizedBox(width: 8), ConnectCountBadge(conversation.unreadCount)],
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
