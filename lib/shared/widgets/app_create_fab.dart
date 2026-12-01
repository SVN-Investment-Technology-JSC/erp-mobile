import 'package:flutter/material.dart';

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
    this.icon = Icons.add,
    this.heroTag,
  });

  @override
  Widget build(BuildContext context) {
    return FloatingActionButton.extended(
      heroTag: heroTag ?? 'app_create_fab_$label',
      backgroundColor: const Color(0xFF0F172A),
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
