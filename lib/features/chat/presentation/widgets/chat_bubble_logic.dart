import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

/// Kích thước bong bóng chat nổi (px).
const double kChatBubbleSize = 56;

/// Khe hở giữa bong bóng và mép màn hình khi đã hít vào mép.
const double kChatBubbleEdgeGap = 4;

/// Chừa thêm ở đáy cho thanh điều hướng dưới của màn hình chính (cao khoảng 66px).
const double kChatBubbleBottomReserve = 72;

/// Chừa ở đỉnh ngoài status bar.
const double kChatBubbleTopGap = 8;

/// Vị trí bong bóng lưu theo **tỷ lệ**: [onRight] là mép hít (phải/trái), [yRatio] (0..1) là vị trí dọc trong
/// vùng cho phép. Lưu tỷ lệ nên xoay màn hình hay đổi cỡ vẫn hợp lệ.
@immutable
class ChatBubblePlacement {
  const ChatBubblePlacement({this.onRight = true, this.yRatio = 0.62});

  final bool onRight;
  final double yRatio;

  static const ChatBubblePlacement initial = ChatBubblePlacement();

  ChatBubblePlacement copyWith({bool? onRight, double? yRatio}) =>
      ChatBubblePlacement(onRight: onRight ?? this.onRight, yRatio: yRatio ?? this.yRatio);

  @override
  bool operator ==(Object other) =>
      other is ChatBubblePlacement && other.onRight == onRight && other.yRatio == yRatio;

  @override
  int get hashCode => Object.hash(onRight, yRatio);
}

/// Hình chữ nhật (góc trái-trên của bong bóng) mà bong bóng được phép nằm trong đó.
Rect chatBubbleBounds(Size screen, EdgeInsets padding, {double size = kChatBubbleSize}) {
  final minX = kChatBubbleEdgeGap + padding.left;
  final maxX = math.max(minX, screen.width - size - kChatBubbleEdgeGap - padding.right);
  final minY = padding.top + kChatBubbleTopGap;
  final maxY = math.max(minY, screen.height - size - padding.bottom - kChatBubbleBottomReserve);
  return Rect.fromLTRB(minX, minY, maxX, maxY);
}

/// Kẹp [offset] (góc trái-trên) vào vùng cho phép.
Offset clampChatBubbleOffset(Offset offset, Rect bounds) => Offset(
      offset.dx.clamp(bounds.left, bounds.right).toDouble(),
      offset.dy.clamp(bounds.top, bounds.bottom).toDouble(),
    );

/// Đổi tỷ lệ đã lưu ra toạ độ thật (góc trái-trên).
Offset chatBubbleOffsetFor(ChatBubblePlacement p, Rect bounds) {
  final y = bounds.top + (bounds.bottom - bounds.top) * p.yRatio.clamp(0.0, 1.0);
  return Offset(p.onRight ? bounds.right : bounds.left, y);
}

/// Thả tay tại [offset]: hít vào mép trái/phải gần nhất, trả về tỷ lệ để lưu.
ChatBubblePlacement chatBubbleSnap(Offset offset, Rect bounds, {double size = kChatBubbleSize}) {
  final clamped = clampChatBubbleOffset(offset, bounds);
  final centerX = clamped.dx + size / 2;
  final screenMid = (bounds.left + bounds.right + size) / 2;
  final span = bounds.bottom - bounds.top;
  final ratio = span <= 0 ? 0.0 : ((clamped.dy - bounds.top) / span).clamp(0.0, 1.0);
  return ChatBubblePlacement(onRight: centerX >= screenMid, yRatio: ratio.toDouble());
}

/// Các màn hình chat tự báo "đang mở" để bong bóng ẩn đi (không cần NavigatorObserver, vì màn hình chat được mở từ nhiều chỗ).
class ChatBubbleVisibility {
  ChatBubbleVisibility._();

  /// Số màn hình chat (danh sách hội thoại / khung hội thoại) đang mở.
  static final ValueNotifier<int> chatScreens = ValueNotifier<int>(0);

  /// Gọi trong `initState` của màn hình chat. Hoãn một nhịp để không đổi state giữa lúc dựng/gỡ cây.
  static void enterChatScreen() => scheduleMicrotask(() => chatScreens.value++);

  /// Gọi trong `dispose` của màn hình chat.
  static void leaveChatScreen() =>
      scheduleMicrotask(() => chatScreens.value = chatScreens.value > 0 ? chatScreens.value - 1 : 0);
}
