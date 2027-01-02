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
    this.compact = false,
    this.slots = const {},
  });

  /// Bố cục gọn của vỏ khách ERP Connect: không nút "⋯" cạnh từng tin (nhấn giữ mở menu), tin liên tiếp cùng người gộp cụm (ảnh 1 lần,
  /// tên người chỉ ở nhóm, giờ ở tin cuối cụm), ô soạn: cảm xúc bên trái, bên phải khi trống "⋯" + mic + ảnh / có chữ thì nút gửi, thanh
  /// đầu: nút danh sách mở màn Tuỳ chọn thay menu "⋯". Chat nội bộ nhân viên không đặt (giữ nguyên).
  final bool compact;

  /// Vị trí icon riêng của khung (khoá: [ChatThreadLookSlot]) để quản trị gán icon; vắng khoá nào thì dùng vị trí chung của chat.
  final Map<String, String> slots;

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

/// Khoá của [ChatThreadLook.slots]: nút của thanh đầu ([back], [options] mở Tuỳ chọn), ô soạn ([emoji] / [keyboard], [more] mở khay công cụ,
/// [mic], [image], [send]), mục của khay công cụ ([file], [location]; ảnh dùng [image]), menu nhấn giữ tin ([reply], [forward]), nút xuống tin
/// mới ([jumpLatest]) và thanh tin ghim ([pin], [unpin]).
abstract final class ChatThreadLookSlot {
  static const back = 'back';
  static const options = 'options';
  static const emoji = 'emoji';
  static const keyboard = 'keyboard';
  static const more = 'more';
  static const mic = 'mic';
  static const image = 'image';
  static const send = 'send';
  static const file = 'file';
  static const location = 'location';
  static const reply = 'reply';
  static const forward = 'forward';
  static const jumpLatest = 'jumpLatest';
  static const pin = 'pin';
  static const unpin = 'unpin';
}
