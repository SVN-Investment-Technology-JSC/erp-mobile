import '../../../domain/chat_sticker_logic.dart' show chatStickerSafeText;
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/chat_models.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Thanh tin nhắn đã ghim ở đầu luồng chat (tối đa 5 tin/hội thoại, mới ghim trước — 1:1 Web).
class ChatPinnedMessagesBar extends StatelessWidget {
  final List<ChatPinnedMessage> pins;
  final ValueChanged<String> onTapMessage;
  final Future<void> Function(String messageId) onUnpin;

  const ChatPinnedMessagesBar({
    super.key,
    required this.pins,
    required this.onTapMessage,
    required this.onUnpin,
    this.pinSlot = MobileIconSlots.chatPinPinnedMessage,
    this.unpinSlot,
  });

  /// Vị trí icon ghim đầu dòng (vỏ khách: `connect.portal.pin.pinned`).
  final String? pinSlot;

  /// Có thì nút "Bỏ ghim" kèm icon theo vị trí này (vỏ khách: `connect.portal.pin.unpin`); null = chỉ chữ như cũ.
  final String? unpinSlot;

  void _openAllPinsSheet(BuildContext context) {
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.65),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 12, 8),
                child: Row(
                  children: [
                    BrandSlotIcon.lucide(pinSlot, LucideIcons.pin, size: 17, color: WebPalette.info500),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Tin nhắn đã ghim (${pins.length}/5)',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: WebPalette.neutral200),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: const EdgeInsets.all(14),
                  itemCount: pins.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (_, i) {
                    final pin = pins[i];
                    final sender = UserResolver.resolveName(pin.message.senderId);
                    final preview = pin.message.body.trim().isNotEmpty
                        ? chatStickerSafeText(pin.message.body.trim(), sticker: pin.message.sticker)
                        : (pin.message.attachments.isNotEmpty
                              ? '[${pin.message.attachments.length} tệp đính kèm]'
                              : '[Tin nhắn]');
                    return InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () {
                        Navigator.pop(ctx);
                        onTapMessage(pin.message.id);
                      },
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    sender,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                      color: WebPalette.neutral900,
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    preview,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700, height: 1.35),
                                  ),
                                ],
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                Navigator.pop(ctx);
                                await onUnpin(pin.message.id);
                              },
                              style: TextButton.styleFrom(
                                foregroundColor: WebPalette.danger500,
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (unpinSlot != null) ...[BrandSlotIcon.lucide(unpinSlot, LucideIcons.pinOff, size: 14, color: WebPalette.danger500), const SizedBox(width: 4)],
                                  const Text('Bỏ ghim', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (pins.isEmpty) return const SizedBox.shrink();
    final top = pins.first;
    final sender = UserResolver.resolveName(top.message.senderId);
    final text = top.message.body.trim().isNotEmpty ? chatStickerSafeText(top.message.body.trim(), sticker: top.message.sticker) : '[Tệp đính kèm]';

    return Material(
      color: WebPalette.neutral100Xeff6ff,
      child: InkWell(
        onTap: () => pins.length > 1 ? _openAllPinsSheet(context) : onTapMessage(top.message.id),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: WebPalette.info200Xbfdbfe)),
          ),
          child: Row(
            children: [
              BrandSlotIcon.lucide(pinSlot, LucideIcons.pin, size: 15, color: WebPalette.info500),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Tin ghim · $sender',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.info600X1d4ed8),
                    ),
                    Text(
                      text,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => _openAllPinsSheet(context),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.info200Xbfdbfe),
                  ),
                  child: Text(
                    '${pins.length}/5',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.info500),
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
