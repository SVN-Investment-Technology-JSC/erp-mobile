import 'package:flutter/material.dart';

import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Màu tin nhắn của CHÍNH MÌNH như chat web (`.bubbleMine` trong `chat.module.scss`): nền màu chủ đạo của công ty
/// (`--ept-accent`, mặc định vàng), chữ màu tương phản đọc được trên nền đó (chữ tối, không phải chữ trắng).
/// Đọc từ theme nên công ty đổi màu chủ đạo trên web thì tin của mình đổi theo.
abstract final class ChatMine {
  static Color bg(BuildContext context) => Theme.of(context).colorScheme.primary;
  static Color fg(BuildContext context) => Theme.of(context).colorScheme.onPrimary;

  /// Chữ phụ (giờ gửi, mô tả) trên nền tin của mình.
  static Color sub(BuildContext context) => fg(context).withValues(alpha: 0.72);
  static Color faint(BuildContext context) => fg(context).withValues(alpha: 0.6);

  /// Nhắc tên / liên kết trong tin của mình: web `.bubbleMine .mention` = `--ept-info-800`.
  static const Color link = WebPalette.info800X1e3a8a;
}
