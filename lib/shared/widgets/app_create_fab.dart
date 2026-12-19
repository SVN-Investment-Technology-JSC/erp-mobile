import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Nút Tạo mới nổi chuẩn toàn app (đồng bộ 1:1 với nút "+ Tạo mới" màn hình Công việc của tôi).
class AppCreateFab extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData icon;
  final Object? heroTag;

  const AppCreateFab({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon = LucideIcons.plus,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: heroTag ?? 'app_create_fab_$label',
      backgroundColor: WebPalette.neutral900,
      foregroundColor: Colors.white,
      elevation: 4,
      icon: Icon(icon, size: 20),
      label: Text(
        label,
        style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
      ),
      onPressed: onPressed,
    );
  }
}
