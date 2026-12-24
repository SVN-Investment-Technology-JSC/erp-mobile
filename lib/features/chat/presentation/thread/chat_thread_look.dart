import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Màu riêng của một khung chat (vd. cổng khách ERP Connect theo mẫu: thanh tiêu đề xanh chữ trắng, tin người khác nền #f1f5f9 không viền).
/// Null ở mọi trường = giữ màu mặc định của chat nội bộ. Tin của MÌNH vẫn theo `Theme.colorScheme.primary` (xem `ChatMine`).
@immutable
class ChatThreadLook {
  const ChatThreadLook({
    this.pageBackground,
    this.barBackground,
    this.barForeground,
    this.barSubtle,
    this.otherBubble,
    this.otherBubbleBorder = true,
    this.composerField,
    this.barBorder,
    this.barOverlayStyle,
    this.bubbleRadius,
    this.composerBorder,
    this.composerRadius,
    this.sendRadius,
  });

  /// Nền vùng tin.
  final Color? pageBackground;

  /// Nền thanh tiêu đề.
  final Color? barBackground;

  /// Chữ + biểu tượng trên thanh tiêu đề.
  final Color? barForeground;

  /// Dòng phụ dưới tên (đang hoạt động, số thành viên) trên thanh tiêu đề.
  final Color? barSubtle;

  /// Nền tin của người khác.
  final Color? otherBubble;

  /// Tin của người khác có viền mảnh không.
  final bool otherBubbleBorder;

  /// Nền ô soạn tin (dạng viên).
  final Color? composerField;

  /// Gạch mảnh dưới thanh tiêu đề (thay bóng đổ).
  final Color? barBorder;

  /// Chữ thanh trạng thái máy (null: thanh có màu riêng → chữ sáng).
  final SystemUiOverlayStyle? barOverlayStyle;

  /// Bo đều 4 góc bong bóng (null: kiểu đuôi 16/4 của chat nội bộ).
  final double? bubbleRadius;

  /// Viền ô soạn tin.
  final Color? composerBorder;

  /// Bo góc ô soạn tin (null: dạng viên 24).
  final double? composerRadius;

  /// Nút gửi vuông bo góc (null: tròn).
  final double? sendRadius;
}
