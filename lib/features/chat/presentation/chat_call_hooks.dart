import 'package:flutter/widgets.dart';

import '../data/models/chat_models.dart';

/// ĐIỂM MÓC cho phân hệ gọi (`lib/features/call`) vẽ thẻ cuộc gọi trong khung chat và dòng xem trước ở danh sách hội thoại,
/// để chat không phải import phân hệ gọi. Gán một lần lúc khởi động (`main.dart`); chưa gán thì chat vẫn hiện `body` chữ.
class ChatCallHooks {
  ChatCallHooks._();

  /// Thẻ cuộc gọi cho một tin có khối `call` hợp lệ. Trả `null` nếu tin không phải tin cuộc gọi / khối `call` thiếu
  /// trường (khi đó khung chat rơi về bong bóng chữ). [time] là giờ hiện sẵn như tin thường.
  static Widget? Function(
    BuildContext context,
    ChatMessage message,
    ChatConversation conversation, {
    required bool isMe,
    required String myUserId,
    required String time,
  })? cardBuilder;

  /// Dòng xem trước của tin cuộc gọi ở danh sách hội thoại ("Cuộc gọi nhỡ", "Cuộc gọi video đi"...); `null` nếu không phải.
  static String? Function(ChatMessagePreview message, ChatConversation conversation, String myUserId)? previewText;
}
