import 'package:flutter/widgets.dart';

import '../../data/models/chat_models.dart';

/// Chỗ cắm TUỲ CHỌN của một nguồn chat (`ChatThreadBackend`) cho THẺ NGHIỆP VỤ trong khung chat dùng chung (kênh khách ERP Connect, mẫu màn 4, 7):
/// - vẽ tin dạng thẻ (`ChatMessage.erpCard`) thay cho bong bóng chữ;
/// - ô soạn: bảng chọn "#" (gõ `#` hoặc bấm nút `#`) để gửi thẻ vào hội thoại (gợi ý ô soạn chung "Nhập tin nhắn tới {tên}").
/// Nguồn chat nội bộ/công việc không cài nên giữ nguyên hành vi cũ. Khung chat chỉ dùng khi `backend is ChatThreadCardHooks`.
abstract mixin class ChatThreadCardHooks {
  /// Vẽ một tin dạng thẻ; null = vẽ như tin thường. [refresh] tải lại khung chat (sau khi bấm nút trên thẻ).
  Widget? buildMessageCard(BuildContext context, ChatMessage message, {required bool isMe, required VoidCallback refresh}) => null;

  /// Thẻ vẽ TRONG bong bóng (giữ menu nhấn giữ, cảm xúc, giờ): tin chia sẻ bài Nhật ký (`kind: social_post`). null = vẽ chữ của tin.
  Widget? buildInlineCard(BuildContext context, ChatMessage message, {required bool isMe}) => null;

  /// Có bảng chọn "#" (gắn đơn hàng / chứng từ) không.
  bool get supportsHashRefs => false;

  /// Mở bảng chọn "#" với chữ đã gõ sau `#` ([query]); trả `true` khi đã gửi thẻ (khung chat xoá `#…` khỏi ô soạn và tải lại).
  Future<bool> openHashPicker(BuildContext context, {String query = ''}) async => false;
}

/// `#tu-khoa` ngay trước con trỏ (đầu dòng hoặc sau khoảng trắng), như web `hashQueryBeforeCaret`. Null khi không có.
({int start, String query})? chatHashQueryBeforeCaret(String text, int caret) {
  final end = caret.clamp(0, text.length);
  final before = text.substring(0, end);
  final m = RegExp(r'(^|\s)#([^\s#]{0,40})$').firstMatch(before);
  if (m == null) return null;
  final q = m.group(2)!;
  return (start: before.length - q.length - 1, query: q);
}
