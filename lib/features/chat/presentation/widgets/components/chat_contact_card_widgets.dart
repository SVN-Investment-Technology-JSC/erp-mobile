import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../thread/chat_contact_card.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../thread/chat_mine_colors.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Thẻ danh thiếp trong bong bóng chat: tên, số điện thoại, nút Gọi và Sao chép.
class ChatContactCardView extends StatelessWidget {
  const ChatContactCardView({super.key, required this.card, required this.isMe});

  final ChatContactCard card;
  final bool isMe;

  Future<void> _call(BuildContext context) async {
    final ok = await launchUrl(Uri(scheme: 'tel', path: card.dialNumber));
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Không mở được ứng dụng gọi điện'), behavior: SnackBarBehavior.floating),
      );
    }
  }

  Future<void> _copy(BuildContext context) async {
    await Clipboard.setData(ClipboardData(text: card.dialNumber));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Đã sao chép số điện thoại'),
        duration: Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final fg = isMe ? ChatMine.fg(context) : WebPalette.neutral800;
    final sub = isMe ? ChatMine.sub(context) : WebPalette.neutral500;
    final initial = card.name.trim().isEmpty ? '#' : card.name.trim().characters.first.toUpperCase();
    return Container(
      constraints: const BoxConstraints(minWidth: 210),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: isMe ? ChatMine.fg(context).withValues(alpha: 0.18) : WebPalette.info100Xdbeafe,
                foregroundColor: isMe ? ChatMine.fg(context) : WebPalette.info600X1d4ed8,
                child: Text(initial, style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              const SizedBox(width: 10),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: fg, fontSize: 14, fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(card.phone, style: TextStyle(color: sub, fontSize: 13)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Divider(height: 1, color: isMe ? ChatMine.fg(context).withValues(alpha: 0.18) : WebPalette.neutral200),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton.icon(
                onPressed: () => _call(context),
                icon: BrandSlotIcon.lucide(MobileIconSlots.chatContactCardCall, LucideIcons.phone, size: 16),
                label: const Text('Gọi'),
                style: TextButton.styleFrom(foregroundColor: isMe ? ChatMine.fg(context) : WebPalette.info500),
              ),
              TextButton.icon(
                onPressed: () => _copy(context),
                icon: BrandSlotIcon.lucide(MobileIconSlots.chatContactCardCopy, LucideIcons.copy, size: 16),
                label: const Text('Sao chép'),
                style: TextButton.styleFrom(foregroundColor: isMe ? ChatMine.fg(context) : WebPalette.info500),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
