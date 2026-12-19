import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Nút X ở cuối ô tìm của chat: xoá hết chữ và GIỮ focus để gõ tiếp. Chỉ hiện khi có chữ (gọi khi `controller.text` khác rỗng).
class ChatSearchClearButton extends StatelessWidget {
  const ChatSearchClearButton({super.key, required this.controller, required this.focusNode, required this.onCleared});

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Gọi sau khi đã xoá chữ (cập nhật trạng thái tìm của màn hình).
  final VoidCallback onCleared;

  static const String label = 'Xoá tìm kiếm';

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: label,
      icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
      visualDensity: VisualDensity.compact,
      onPressed: () {
        controller.clear();
        onCleared();
        focusNode.requestFocus();
      },
    );
  }
}
