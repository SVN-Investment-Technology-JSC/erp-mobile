import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Các mảnh giao diện nhỏ dùng chung trong form tạo công việc (nhãn ô, ô chọn, ô "không áp dụng").
const Color kCreateItemBorder = WebPalette.neutral300;
const Color kCreateItemText = WebPalette.neutral900;
const Color kCreateItemMuted = WebPalette.neutral500;

class CreateItemLabel extends StatelessWidget {
  final String text;
  const CreateItemLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
      );
}

/// Ô có nhãn phía trên.
class CreateItemField extends StatelessWidget {
  final String label;
  final Widget child;
  const CreateItemField({super.key, required this.label, required this.child});

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [CreateItemLabel(label), child],
      );
}

/// Hai ô cạnh nhau.
class CreateItemPair extends StatelessWidget {
  final Widget left;
  final Widget right;
  const CreateItemPair({super.key, required this.left, required this.right});

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Expanded(child: left), const SizedBox(width: 12), Expanded(child: right)],
      );
}

/// Khung ô chọn: chữ, mũi tên, viền.
class CreateItemBox extends StatelessWidget {
  final String text;
  final bool placeholder;
  final IconData trailing;
  final IconData? leading;
  const CreateItemBox({
    super.key,
    required this.text,
    this.placeholder = false,
    this.trailing = LucideIcons.chevronDown,
    this.leading,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kCreateItemBorder),
        ),
        child: Row(
          children: [
            if (leading != null) ...[
              Icon(leading, size: 14, color: kCreateItemMuted),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: placeholder ? WebPalette.neutral400 : kCreateItemText),
              ),
            ),
            Icon(trailing, size: trailing == LucideIcons.chevronDown ? 18 : 16, color: kCreateItemMuted),
          ],
        ),
      );
}

/// Ô không áp dụng cho loại đang chọn (vd. "Nhóm không giao người").
class CreateItemNone extends StatelessWidget {
  final String text;
  final bool italic;
  const CreateItemNone(this.text, {super.key, this.italic = true});

  @override
  Widget build(BuildContext context) => Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: kCreateItemBorder),
          color: WebPalette.neutral50,
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 12.5,
            color: WebPalette.neutral400,
            fontStyle: italic ? FontStyle.italic : FontStyle.normal,
          ),
        ),
      );
}

InputDecoration createItemInputDecoration({String? hint}) => InputDecoration(
      hintText: hint,
      hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: kCreateItemBorder)),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    );

/// Nút biểu tượng nhỏ trên thanh tiêu đề của một việc (nhân bản, bỏ).
class CreateItemIconButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback? onTap;
  final Color color;
  const CreateItemIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.color = kCreateItemMuted,
  });

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: kCreateItemBorder),
            ),
            child: Icon(icon, size: 16, color: onTap == null ? WebPalette.neutral300 : color),
          ),
        ),
      );
}
