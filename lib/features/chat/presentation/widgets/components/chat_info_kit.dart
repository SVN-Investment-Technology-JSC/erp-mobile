import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../../core/theme/text_scale.dart';

/// Bộ khối giao diện của màn "Thông tin hội thoại" chat nội bộ (nền xám nhạt, phần đầu ảnh + tên, hàng nút tròn, thẻ trắng bo góc,
/// mục thu gọn, dòng có biểu tượng, dòng đỏ ở vùng nguy hiểm). Màn thông tin của chat khách (ERP Connect) dựng bằng đúng các khối này
/// để hai bên giống nhau; đổi kiểu ở đây là đổi cho cả hai.

/// Khung màn thông tin: thanh trên cùng màu nền, nút quay lại, nội dung cuộn dọc.
class ChatInfoScaffold extends StatelessWidget {
  const ChatInfoScaffold({super.key, required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral100Xf4f6fa,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral100Xf4f6fa,
        foregroundColor: WebPalette.neutral900,
        elevation: 0,
        scrolledUnderElevation: 0,
        // Ghi màu rõ: theme app đặt `appBarTheme.titleTextStyle` không kèm màu nên AppBar bỏ qua [foregroundColor] (chữ trắng trên nền sáng).
        title: Text(title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
        leading: IconButton(icon: const Icon(LucideIcons.chevronLeft, size: 19), onPressed: () => Navigator.of(context).maybePop()),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
        child: Column(children: children),
      ),
    );
  }
}

/// Phần đầu: ảnh (bấm để đổi khi [onAvatarTap] có, kèm huy hiệu máy ảnh khi [avatarEditable]), tên (bấm để đổi khi [onTitleTap] có,
/// kèm bút chì khi [titleEditable]) và dòng phụ.
class ChatInfoHero extends StatelessWidget {
  const ChatInfoHero({
    super.key,
    required this.avatar,
    required this.title,
    this.subtitle,
    this.avatarEditable = false,
    this.onAvatarTap,
    this.titleEditable = false,
    this.onTitleTap,
    this.titleKey,
    this.titleTextKey,
    this.avatarEditSlot = MobileIconSlots.chatGroupChangeAvatar,
    this.titleEditSlot = MobileIconSlots.chatGroupRename,
  });

  /// Vị trí icon của huy hiệu máy ảnh / bút chì cạnh tên (1-1: tên gợi nhớ; ERP Connect: mã riêng của Connect).
  final String? avatarEditSlot;
  final String? titleEditSlot;

  final Widget avatar;
  final String title;
  final String? subtitle;
  final bool avatarEditable;
  final VoidCallback? onAvatarTap;
  final bool titleEditable;
  final VoidCallback? onTitleTap;

  /// Khoá của vùng bấm tên / của chữ tên (cho test).
  final Key? titleKey;
  final Key? titleTextKey;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        GestureDetector(
          onTap: onAvatarTap,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              avatar,
              if (avatarEditable)
                Positioned(
                  right: -2,
                  bottom: -2,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: BrandSlotIcon.lucide(avatarEditSlot, LucideIcons.camera, size: 15, color: WebPalette.neutral900),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        InkWell(
          key: titleKey,
          onTap: onTitleTap,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    title,
                    key: titleTextKey,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                  ),
                ),
                if (titleEditable) ...[const SizedBox(width: 6), BrandSlotIcon.lucide(titleEditSlot, LucideIcons.pencil, size: 17, color: WebPalette.neutral500)],
              ],
            ),
          ),
        ),
        if ((subtitle ?? '').isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(subtitle!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
        ],
      ],
    );
  }
}

/// Hàng nút nhanh dưới phần đầu (nút tròn + nhãn tối đa hai dòng). Chia thành các hàng ĐỀU nhau (6 nút = 3 + 3, 5 nút = 3 + 2), mỗi ô
/// rộng như nhau và nở theo cỡ chữ, nên nhãn không vỡ lẻ từng chữ ở màn hẹp (320 px) hay chữ to.
class ChatInfoQuickActions extends StatelessWidget {
  const ChatInfoQuickActions({super.key, required this.children});
  final List<Widget> children;

  static const double _gap = 8;

  @override
  Widget build(BuildContext context) {
    final n = children.length;
    if (n == 0) return const SizedBox.shrink();
    final minCell = scaledExtent(context, 72);
    final maxCell = scaledExtent(context, 92);
    return LayoutBuilder(
      builder: (context, c) {
        final w = c.maxWidth.isFinite ? c.maxWidth : n * (maxCell + _gap);
        final fit = ((w + _gap) / (minCell + _gap)).floor().clamp(1, 5);
        final rows = (n / fit).ceil();
        final perRow = (n / rows).ceil();
        final cell = ((w - _gap * (perRow - 1)) / perRow).clamp(0.0, maxCell);
        return Column(
          children: [
            for (var r = 0; r < rows; r++)
              Padding(
                padding: EdgeInsets.only(top: r == 0 ? 0 : 14),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (var i = r * perRow; i < n && i < (r + 1) * perRow; i++) ...[
                      if (i > r * perRow) const SizedBox(width: _gap),
                      SizedBox(width: cell, child: children[i]),
                    ],
                  ],
                ),
              ),
          ],
        );
      },
    );
  }
}

/// Một nút nhanh: vòng tròn trắng có biểu tượng (xanh nhạt khi [isActive]) và nhãn hai dòng.
class ChatInfoQuickAction extends StatelessWidget {
  const ChatInfoQuickAction({super.key, required this.icon, required this.label, this.isActive = false, this.onTap, this.slot});

  final IconData icon;

  /// Vị trí icon web gán được (`MobileIconSlots`); chưa gán thì vẽ [icon].
  final String? slot;
  final String label;
  final bool isActive;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: scaledExtent(context, 72),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: isActive ? WebPalette.info100Xdbeafe : Colors.white,
                shape: BoxShape.circle,
                boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.04), blurRadius: 6, offset: const Offset(0, 2))],
              ),
              child: BrandSlotIcon.lucide(slot, icon, size: 21, color: isActive ? WebPalette.info500 : WebPalette.neutral900),
            ),
            const SizedBox(height: 6),
            Text(
              label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: WebPalette.neutral600),
            ),
          ],
        ),
      ),
    );
  }
}

/// Nhãn nhỏ phía trên một thẻ (vd. "Thiết lập bảo mật").
class ChatInfoSectionLabel extends StatelessWidget {
  const ChatInfoSectionLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(text, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
      ),
    );
  }
}

/// Thẻ trắng bo góc có bóng mờ. Nền trắng nằm trên Material riêng (không phải DecoratedBox có màu bọc ListTile, Flutter 3.50 báo lỗi): hiệu ứng chạm
/// của các dòng vẽ lên được; lớp ngoài chỉ vẽ bóng.
class _InfoCardSurface extends StatelessWidget {
  const _InfoCardSurface({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.025), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Material(color: Colors.white, borderRadius: BorderRadius.circular(14), clipBehavior: Clip.antiAlias, child: child),
    );
  }
}

/// Mục thu gọn: thẻ trắng có tiêu đề đậm + mũi tên lên/xuống; mở thì các dòng con nằm dưới, cách nhau bằng vạch mảnh.
class ChatInfoCollapsible extends StatefulWidget {
  const ChatInfoCollapsible({super.key, required this.title, required this.children, this.initiallyOpen = true, this.toggleKey});

  final String title;
  final List<Widget> children;
  final bool initiallyOpen;

  /// Khoá của vùng bấm tiêu đề (cho test).
  final Key? toggleKey;

  @override
  State<ChatInfoCollapsible> createState() => _ChatInfoCollapsibleState();
}

class _ChatInfoCollapsibleState extends State<ChatInfoCollapsible> {
  late bool _open = widget.initiallyOpen;

  @override
  Widget build(BuildContext context) {
    return _InfoCardSurface(
      child: Column(
        children: [
          InkWell(
            key: widget.toggleKey,
            onTap: () => setState(() => _open = !_open),
            borderRadius: BorderRadius.circular(14),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      widget.title,
                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ),
                  Icon(_open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 22, color: WebPalette.neutral400),
                ],
              ),
            ),
          ),
          if (_open)
            for (final child in widget.children) ...[const Divider(height: 1, indent: 14, color: WebPalette.neutral100), child],
        ],
      ),
    );
  }
}

/// Thẻ trắng gom nhiều dòng, vạch ngăn thụt theo cột chữ (bỏ qua cột biểu tượng).
class ChatInfoCard extends StatelessWidget {
  const ChatInfoCard({super.key, required this.children, this.dividerIndent = 50});
  final List<Widget> children;
  final double dividerIndent;

  @override
  Widget build(BuildContext context) {
    return _InfoCardSurface(
      child: Column(
        children: [
          for (int i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, indent: dividerIndent, color: WebPalette.neutral100),
            children[i],
          ],
        ],
      ),
    );
  }
}

/// Dòng có biểu tượng (hoặc [leading], vd. ảnh đại diện) + tiêu đề (+ dòng phụ) + số/nút bên phải + mũi tên. [isDanger]: chữ và biểu
/// tượng đỏ (rời nhóm, xoá, chặn...).
class ChatInfoTile extends StatelessWidget {
  const ChatInfoTile({
    super.key,
    this.icon,
    this.leading,
    required this.title,
    this.subtitle,
    this.trailingText,
    this.trailing,
    this.isDanger = false,
    this.showChevron = true,
    this.onTap,
    this.titleMaxLines,
    this.slot,
  });

  /// Vị trí icon web gán được cho [icon] (`MobileIconSlots`); chưa gán thì vẽ [icon].
  final String? slot;

  /// Giới hạn dòng của tiêu đề (vd. 1 cho tên thành viên: cắt "…" thay vì xuống dòng từng chữ); null = không giới hạn.
  final int? titleMaxLines;
  final IconData? icon;
  final Widget? leading;
  final String title;
  final String? subtitle;
  final String? trailingText;
  final Widget? trailing;
  final bool isDanger;
  final bool showChevron;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = isDanger ? Colors.redAccent : WebPalette.neutral900;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 14, vertical: subtitle == null && leading == null ? 13 : 9),
        child: Row(
          children: [
            if (leading != null)
              leading!
            else if (icon != null)
              BrandSlotIcon.lucide(slot, icon!, size: 22, color: isDanger ? Colors.redAccent : WebPalette.neutral700),
            if (leading != null || icon != null) const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    title,
                    maxLines: titleMaxLines,
                    overflow: titleMaxLines == null ? null : TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.w500, color: color),
                  ),
                  if ((subtitle ?? '').isNotEmpty)
                    Text(subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                ],
              ),
            ),
            if (trailingText != null) ...[
              Text(trailingText!, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
              const SizedBox(width: 4),
            ],
            ?trailing,
            if (showChevron) const Icon(LucideIcons.chevronRight, size: 20, color: WebPalette.neutral400),
          ],
        ),
      ),
    );
  }
}

/// Dòng "nhãn: giá trị" trong một mục (Điện thoại, Phụ trách, Nhãn...): nhãn xám cột trái, giá trị (chữ, chip, nút) bên phải.
class ChatInfoField extends StatelessWidget {
  const ChatInfoField({super.key, required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: scaledExtent(context, 92),
            child: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(label, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 14, color: WebPalette.neutral900),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dòng chữ nhạt trong một mục (đang tải, chưa có gì, gợi ý); [alert] thì chữ đỏ.
class ChatInfoNotice extends StatelessWidget {
  const ChatInfoNotice(this.text, {super.key, this.alert = false});
  final String text;
  final bool alert;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Align(
      alignment: Alignment.centerLeft,
      child: Text(text, style: TextStyle(fontSize: 13, color: alert ? Colors.redAccent : WebPalette.neutral500)),
    ),
  );
}
