import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Ba chấm "đang soạn" nhấp nhô như web (`ChatTypingDots`). Máy tắt hiệu ứng (giảm chuyển động) thì đứng yên.
class ChatTypingDots extends StatefulWidget {
  const ChatTypingDots({super.key, this.color = WebPalette.info500, this.size = 5});

  final Color color;
  final double size;

  @override
  State<ChatTypingDots> createState() => _ChatTypingDotsState();
}

class _ChatTypingDotsState extends State<ChatTypingDots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final still = MediaQuery.maybeDisableAnimationsOf(context) ?? false;
    if (still) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return Semantics(
      label: 'Đang soạn',
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Row(
          key: const Key('chatTypingDots'),
          mainAxisSize: MainAxisSize.min,
          children: [
            for (var i = 0; i < 3; i++)
              Padding(
                padding: EdgeInsets.only(left: i == 0 ? 0 : s * 0.6),
                child: Transform.translate(
                  offset: Offset(0, -s * 0.6 * _bump(_c.value, i)),
                  child: Opacity(
                    opacity: 0.45 + 0.55 * _bump(_c.value, i),
                    child: Container(width: s, height: s, decoration: BoxDecoration(color: widget.color, shape: BoxShape.circle)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Độ nhấc của chấm [i] tại pha [t] (0..1): mỗi chấm trễ 1/6 chu kỳ, nhấc trong 1/3 chu kỳ rồi nằm yên.
  static double _bump(double t, int i) {
    final p = (t - i / 6) % 1.0;
    if (p > 1 / 3) return 0;
    final x = p * 3; // 0..1
    return x < 0.5 ? x * 2 : (1 - x) * 2;
  }
}

/// Dòng lỗi đóng được ngay dưới đầu khung chat (tải tin / gửi tin lỗi), như web: chữ ngắn + "Thử lại" (nếu có) + nút ×.
class ChatInlineErrorLine extends StatelessWidget {
  const ChatInlineErrorLine({super.key, required this.text, required this.onClose, this.actionLabel, this.onAction});

  final String text;
  final VoidCallback onClose;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('chatErrorLine'),
      color: WebPalette.danger50Xfef2f2,
      child: Padding(
        padding: const EdgeInsets.only(left: 14),
        child: Row(
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Text(
                  text,
                  key: const Key('chatErrorText'),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c, fontWeight: FontWeight.w500),
                ),
              ),
            ),
            if (actionLabel != null && onAction != null)
              TextButton(
                key: const Key('chatErrorAction'),
                onPressed: onAction,
                style: TextButton.styleFrom(
                  foregroundColor: WebPalette.danger600Xb91c1c,
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(44, 40),
                ),
                child: Text(actionLabel!, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            IconButton(
              key: const Key('chatErrorClose'),
              tooltip: 'Đóng',
              visualDensity: VisualDensity.compact,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              onPressed: onClose,
              icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.danger600Xb91c1c),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nút "xuống tin mới nhất" khi đang đọc tin cũ: có tin mới tới thì thành nút dài "↓ Tin mới" (như web), không thì nút tròn.
class ChatJumpLatestButton extends StatelessWidget {
  const ChatJumpLatestButton({super.key, required this.hasNew, required this.onTap, this.slot = MobileIconSlots.chatThreadJumpLatest});

  final bool hasNew;

  /// Vị trí icon (vỏ khách: `connect.portal.thread.jump-latest`).
  final String? slot;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = BrandSlotIcon.lucide(slot, LucideIcons.arrowDown, size: hasNew ? 16 : 20, color: hasNew ? Colors.white : WebPalette.info500);
    return Semantics(
      button: true,
      label: hasNew ? 'Tin mới' : 'Xuống tin mới nhất',
      child: Material(
        key: const Key('chatJumpLatest'),
        color: hasNew ? WebPalette.info500 : Colors.white,
        elevation: 3,
        shape: hasNew ? const StadiumBorder() : const CircleBorder(),
        child: InkWell(
          customBorder: hasNew ? const StadiumBorder() : const CircleBorder(),
          onTap: onTap,
          child: Padding(
            padding: hasNew ? const EdgeInsets.symmetric(horizontal: 12, vertical: 7) : const EdgeInsets.all(8),
            child: hasNew
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      icon,
                      const SizedBox(width: 4),
                      // Chữ to của máy vẫn áp nhưng có trần để viên thuốc không đè lên tin.
                      MediaQuery.withClampedTextScaling(
                        maxScaleFactor: 1.3,
                        child: const Text('Tin mới', key: Key('chatJumpLatestLabel'), style: TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                    ],
                  )
                : icon,
          ),
        ),
      ),
    );
  }
}
