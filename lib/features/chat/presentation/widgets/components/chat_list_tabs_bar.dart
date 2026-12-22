import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/text_scale.dart';
import '../../../data/services/chat_list_tab_memory.dart';

/// Thanh tab con đầu danh sách chat nội bộ: "Nội bộ" | "Khách hàng", mỗi tab một huy hiệu chưa đọc riêng.
/// Kiểu tab gạch chân (cấp phụ), tách bạch với thanh Nội bộ / Công việc dạng viên thuốc ở trên.
class ChatListTabsBar extends StatelessWidget {
  const ChatListTabsBar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.internalUnread,
    required this.customersUnread,
  });

  final ChatListTab selected;
  final ValueChanged<ChatListTab> onSelect;
  final int internalUnread;
  final int customersUnread;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('chatListTabs'),
      margin: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
      child: Row(
        children: [
          Expanded(
            child: _Tab(
              tab: ChatListTab.internal,
              label: 'connect.chat.tab_internal'.tr(),
              icon: LucideIcons.messageCircle,
              slot: MobileIconSlots.chatInternal,
              unread: internalUnread,
              selected: selected == ChatListTab.internal,
              onTap: () => onSelect(ChatListTab.internal),
            ),
          ),
          Expanded(
            child: _Tab(
              tab: ChatListTab.customers,
              label: 'connect.chat.tab_customers'.tr(),
              icon: LucideIcons.headset,
              // Vị trí icon "Khách hàng" của chat (web cấu hình được) — trước đây vẽ ở tab lớn Khách hàng, nay ở tab con.
              slot: MobileIconSlots.chatCustomers,
              unread: customersUnread,
              selected: selected == ChatListTab.customers,
              onTap: () => onSelect(ChatListTab.customers),
            ),
          ),
        ],
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({required this.tab, required this.label, required this.icon, this.slot, required this.unread, required this.selected, required this.onTap});

  final ChatListTab tab;
  final String label;
  final IconData icon;
  /// Vị trí icon web gán được (`MobileIconSlots`); chưa gán thì vẽ [icon].
  final String? slot;
  final int unread;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? WebPalette.neutral900 : WebPalette.neutral500;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        key: Key('chatListTab_${tab.name}'),
        onTap: onTap,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
        child: SizedBox(
          height: scaledExtent(context, 40),
          child: Stack(
            children: [
              Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        BrandSlotIcon.lucide(slot, icon, size: 15, color: color),
                        const SizedBox(width: 6),
                        Text(
                          label,
                          style: TextStyle(fontSize: 13.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: color),
                        ),
                        if (unread > 0) ...[
                          const SizedBox(width: 6),
                          Container(
                            key: Key('chatListTabBadge_${tab.name}'),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                            child: Text(
                              unread > 99 ? '99+' : '$unread',
                              style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, height: 1.1),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 12,
                right: 12,
                bottom: 0,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 2.5,
                  decoration: BoxDecoration(
                    color: selected ? WebPalette.neutral900 : Colors.transparent,
                    borderRadius: const BorderRadius.vertical(top: Radius.circular(2)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
