import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../thread/chat_thread_control.dart';
import 'chat_info_kit.dart';

/// Mục "Tin đã ghim (n)" của màn thông tin hội thoại mở từ khung chat (thông tin khách, thông tin nhóm khách), như web: bấm một tin là
/// đóng màn thông tin và cuộn tới tin đó; nút × bỏ ghim (khi [canUnpin]). Không có tin ghim thì không có mục.
class ChatInfoPinnedSection extends StatefulWidget {
  const ChatInfoPinnedSection({super.key, required this.control, required this.nameOf, this.canUnpin = true});

  final ChatThreadControl control;
  final String Function(String userId) nameOf;
  final bool canUnpin;

  @override
  State<ChatInfoPinnedSection> createState() => _ChatInfoPinnedSectionState();
}

class _ChatInfoPinnedSectionState extends State<ChatInfoPinnedSection> {
  late var _pins = widget.control.pins();
  final Set<String> _busy = {};

  Future<void> _unpin(String id) async {
    if (!_busy.add(id)) return;
    setState(() {});
    final next = await widget.control.unpin(id);
    if (!mounted) return;
    setState(() {
      _busy.remove(id);
      if (next != null) _pins = next;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_pins.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: ChatInfoCollapsible(
        toggleKey: const Key('infoPins-toggle'),
        title: 'Tin đã ghim (${_pins.length})',
        children: [
          for (final pin in _pins)
            ChatInfoTile(
              key: Key('infoPin-${pin.message.id}'),
              slot: MobileIconSlots.chatPinPinnedMessage,
              icon: LucideIcons.pin,
              title: chatPinnedSnippet(pin.message),
              titleMaxLines: 2,
              subtitle: widget.nameOf(pin.message.senderId),
              showChevron: false,
              onTap: () => widget.control.jumpTo(pin.message.id),
              trailing: widget.canUnpin
                  ? IconButton(
                      key: Key('infoUnpin-${pin.message.id}'),
                      tooltip: 'Bỏ ghim',
                      constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                      onPressed: _busy.contains(pin.message.id) ? null : () => _unpin(pin.message.id),
                      icon: BrandSlotIcon.lucide(MobileIconSlots.chatPinUnpin, LucideIcons.x, size: 18, color: WebPalette.neutral400),
                    )
                  : null,
            ),
        ],
      ),
    );
  }
}
