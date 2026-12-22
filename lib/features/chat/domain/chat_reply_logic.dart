import '../data/models/chat_models.dart';
import 'chat_sticker_logic.dart' show chatStickerSafeText;

/// Trích dẫn tin trả lời (như Zalo, cùng luật với web): trả lời đúng MỘT ảnh trong album, ảnh thu nhỏ + "Ảnh 3/6" trong trích dẫn và
/// trong khung "Đang trả lời". Phần thuần (không giao diện) để test được.

/// Dòng thay khi tin gốc đã thu hồi (cùng chữ với bong bóng tin đã thu hồi).
const String kChatReplyRecalledText = 'Tin nhắn đã được thu hồi';

/// Không biết tệp gì (máy chủ cũ không gửi ảnh nào, tin gốc chưa tải về máy).
const String kChatReplyUnknownAttachment = 'Tệp đính kèm';

/// Nhãn ngắn của ảnh/tệp được trích: "Ảnh", "Ảnh 3/6" (album), tệp khác là tên tệp. Không có tệp thì rỗng.
String chatReplyAttachmentLabel(ChatReplyAttachment? attachment, {int? index, int? count}) {
  if (attachment == null) return '';
  if (!attachment.isImage) return attachment.fileName.trim().isNotEmpty ? attachment.fileName.trim() : kChatReplyUnknownAttachment;
  final n = count ?? 1;
  return n > 1 ? 'Ảnh ${(index ?? 0) + 1}/$n' : 'Ảnh';
}

/// Rút gọn chữ một dòng cho trích dẫn.
String _flat(String body) => body.replaceAll(RegExp(r'\s+'), ' ').trim();

/// Dựng trích dẫn từ một tin ĐÃ CÓ trong máy (khung "Đang trả lời", bù cho máy chủ cũ chưa gửi `attachment`), cùng luật với máy chủ:
/// [attachmentId] là ảnh/tệp người dùng chọn; không chọn thì ảnh đầu, không có ảnh thì tệp đầu; ảnh đã chọn không còn thì không trích ảnh.
ChatReplyPreview chatReplyPreviewOfMessage(ChatMessage message, {String? attachmentId}) {
  if (message.isDeleted) {
    return ChatReplyPreview(id: message.id, senderId: message.senderId, excerpt: '', isDeleted: true, text: '');
  }
  final text = _flat(chatStickerSafeText(message.body, sticker: message.sticker));
  final files = message.attachments;
  final wanted = attachmentId?.toLowerCase();
  final picked = wanted != null
      ? files.where((f) => f.id.toLowerCase() == wanted).firstOrNull
      : (files.where((f) => f.isImage).firstOrNull ?? files.firstOrNull);
  if (picked == null) {
    return ChatReplyPreview(
      id: message.id,
      senderId: message.senderId,
      excerpt: text,
      hasAttachments: files.isNotEmpty,
      text: text,
    );
  }
  final same = files.where((f) => f.isImage == picked.isImage).toList();
  return ChatReplyPreview(
    id: message.id,
    senderId: message.senderId,
    excerpt: text,
    hasAttachments: true,
    text: text,
    attachment: ChatReplyAttachment.of(picked),
    attachmentIndex: same.indexOf(picked),
    attachmentCount: same.length,
  );
}

/// Trích dẫn để VẼ: máy chủ cũ không gửi `attachment` mà tin gốc có tệp → lấy từ tin gốc nếu nó đang có trong danh sách đã tải
/// ([original]); có rồi thì giữ nguyên.
ChatReplyPreview chatReplyPreviewResolved(ChatReplyPreview reply, ChatMessage? original) {
  if (reply.isDeleted || reply.attachment != null || reply.text != null) return reply;
  if (original == null || original.id != reply.id || original.isDeleted || original.attachments.isEmpty) return reply;
  final local = chatReplyPreviewOfMessage(original);
  return ChatReplyPreview(
    id: reply.id,
    senderId: reply.senderId,
    excerpt: reply.excerpt,
    hasAttachments: true,
    text: reply.excerpt.trim().isNotEmpty ? reply.excerpt : local.text,
    attachment: local.attachment,
    attachmentIndex: local.attachmentIndex,
    attachmentCount: local.attachmentCount,
  );
}

/// Dòng chữ của trích dẫn (luôn có nội dung, không bao giờ là ô trống):
/// thu hồi → "Tin nhắn đã được thu hồi"; có ảnh/tệp → "Ảnh 3/6" (kèm " · chữ" nếu tin gốc có chữ); chỉ có chữ → chữ;
/// máy chủ cũ, tin chỉ có tệp mà không biết tệp nào → "Tệp đính kèm".
String chatReplySnippet(ChatReplyPreview reply) {
  if (reply.isDeleted) return kChatReplyRecalledText;
  final text = _flat(reply.text ?? reply.excerpt);
  final label = chatReplyAttachmentLabel(reply.attachment, index: reply.attachmentIndex, count: reply.attachmentCount);
  if (label.isNotEmpty) return text.isEmpty ? label : '$label · $text';
  if (text.isNotEmpty) return text;
  return reply.hasAttachments ? kChatReplyUnknownAttachment : 'Tin nhắn';
}
