import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../connect_style.dart';
import 'customer_conversations_controller.dart';

/// Tab "Thông báo" của khách: tin mới, được thêm vào nhóm...; bấm mở đúng hội thoại.
class CustomerNotificationsTab extends StatefulWidget {
  const CustomerNotificationsTab({super.key, required this.controller, required this.onOpen, required this.active});
  final CustomerConversationsController controller;
  final void Function(String conversationId) onOpen;
  final bool active;

  @override
  State<CustomerNotificationsTab> createState() => _CustomerNotificationsTabState();
}

class _CustomerNotificationsTabState extends State<CustomerNotificationsTab> {
  @override
  void didUpdateWidget(covariant CustomerNotificationsTab old) {
    super.didUpdateWidget(old);
    // Xem tab thì coi như đã đọc.
    if (widget.active && !old.active) widget.controller.markNotificationsRead();
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.controller.notifications;
    if (items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.notifications_none_rounded, size: 44, color: ConnectStyle.muted),
              const SizedBox(height: 12),
              Text('connect.notifications.empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: ConnectStyle.muted)),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      itemCount: items.length,
      separatorBuilder: (_, _) => const Divider(height: 1, color: ConnectStyle.line),
      itemBuilder: (context, i) {
        final n = items[i];
        return InkWell(
          onTap: n.conversationId == null ? null : () => widget.onOpen(n.conversationId!),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            color: n.read ? Colors.white : const Color(0xFFF0FDFA),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.chat_bubble_outline_rounded, size: 20, color: n.read ? ConnectStyle.muted : ConnectStyle.brand),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(n.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: ConnectStyle.ink)),
                      const SizedBox(height: 2),
                      Text(n.body, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, color: ConnectStyle.muted)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(connectShortTime(n.createdAt), style: const TextStyle(fontSize: 12, color: ConnectStyle.muted)),
              ],
            ),
          ),
        );
      },
    );
  }
}
