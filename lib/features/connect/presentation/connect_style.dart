import 'package:flutter/material.dart';

import '../../../core/i18n/app_i18n.dart';

/// Màu và kích thước dùng chung của giao diện kênh khách (gọn, tối thiểu, vùng chạm >= 44).
class ConnectStyle {
  ConnectStyle._();

  static const Color brand = Color(0xFF0D9488);
  static const Color brandDark = Color(0xFF0F766E);
  static const Color ink = Color(0xFF0F172A);
  static const Color muted = Color(0xFF64748B);
  static const Color line = Color(0xFFE2E8F0);
  static const Color surface = Color(0xFFF8FAFC);
  static const Color danger = Color(0xFFDC2626);

  /// Vùng chạm tối thiểu.
  static const double touch = 48;
  static const double maxFormWidth = 440;

  static ButtonStyle primaryButton() => FilledButton.styleFrom(
    backgroundColor: brand,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(touch),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
  );

  static InputDecoration field(String label, {String? hint, String? errorText, Widget? prefix}) => InputDecoration(
    labelText: label,
    hintText: hint,
    errorText: errorText,
    prefixIcon: prefix,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: line)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: const BorderSide(color: brand, width: 1.6)),
  );
}

/// Chữ viết tắt (hai chữ) cho avatar.
String connectInitials(String name) {
  final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  if (parts.isEmpty) return '?';
  if (parts.length == 1) return parts.first.substring(0, parts.first.length >= 2 ? 2 : 1).toUpperCase();
  return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
}

class ConnectAvatar extends StatelessWidget {
  const ConnectAvatar({super.key, required this.name, this.size = 44, this.group = false});
  final String name;
  final double size;
  final bool group;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: group ? ConnectStyle.brandDark : ConnectStyle.brand, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: group
          ? Icon(Icons.groups_rounded, color: Colors.white, size: size * 0.5)
          : Text(
              connectInitials(name),
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: size * 0.34),
            ),
    );
  }
}

/// Thời gian ngắn cho danh sách: hôm nay -> HH:mm, khác -> dd/MM.
String connectShortTime(DateTime? t, {DateTime? now}) {
  if (t == null) return '';
  final local = t.toLocal();
  final n = (now ?? DateTime.now());
  String two(int v) => v.toString().padLeft(2, '0');
  if (local.year == n.year && local.month == n.month && local.day == n.day) return '${two(local.hour)}:${two(local.minute)}';
  return '${two(local.day)}/${two(local.month)}';
}

class ConnectCountBadge extends StatelessWidget {
  const ConnectCountBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: ConnectStyle.danger, borderRadius: BorderRadius.circular(10)),
      alignment: Alignment.center,
      child: Text(
        count > 99 ? '99+' : '$count',
        style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1.1),
      ),
    );
  }
}

/// Nút "?" mở gợi ý NGẮN (thay cho đoạn mô tả dài trên màn hình). [textKey] là khoá i18n của gợi ý.
class ConnectHelpButton extends StatelessWidget {
  const ConnectHelpButton(this.textKey, {super.key});
  final String textKey;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      key: const Key('helpButton'),
      tooltip: '?',
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      icon: const Icon(Icons.help_outline_rounded, size: 22, color: ConnectStyle.muted),
      onPressed: () => showModalBottomSheet<void>(
        context: context,
        useSafeArea: true,
        backgroundColor: Colors.white,
        showDragHandle: true,
        builder: (_) => Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
          child: Text(textKey.tr(), key: const Key('helpText'), style: const TextStyle(fontSize: 15, height: 1.45, color: ConnectStyle.ink)),
        ),
      ),
    );
  }
}
