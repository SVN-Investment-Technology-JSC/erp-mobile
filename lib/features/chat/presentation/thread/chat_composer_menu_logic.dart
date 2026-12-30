import '../../data/models/chat_models.dart';

/// Chức năng trong menu dấu ba chấm của ô soạn tin (gom nút chụp ảnh / ảnh / tệp / danh thiếp cho gọn, như Zalo).
/// [projectDocument]: mục riêng của trao đổi dự án / công việc — đính kèm tài liệu có sẵn của dự án (web: nút "Tài liệu dự án").
enum ChatComposerAction { camera, image, file, contact, location, projectDocument }

/// Mục hiện trong menu ba chấm theo cuộc trò chuyện, CÙNG thứ tự ở mọi khung chat (docs/chat-thao-tac-chuan.md §5): Ảnh, video · Tệp ·
/// Vị trí · Chụp ảnh (thay "Chụp màn hình" của bản máy tính) · Danh thiếp. Ảnh và chụp ảnh chỉ khi kênh có nút ảnh; vị trí nơi có; không hiện
/// gì khi đang sửa tin (menu bị ẩn). Mục riêng của phân hệ (tài liệu dự án) đứng cuối.
List<ChatComposerAction> composerMenuActions({
  required bool hasImageButton,
  required bool editing,
  bool hasLocation = false,
  bool hasProjectDocuments = false,
}) {
  if (editing) return const [];
  return [
    if (hasImageButton) ChatComposerAction.image,
    ChatComposerAction.file,
    // Chia sẻ vị trí / hành trình: chat nội bộ, kênh khách (trao đổi công việc không có).
    if (hasLocation) ChatComposerAction.location,
    if (hasImageButton) ChatComposerAction.camera,
    ChatComposerAction.contact,
    if (hasProjectDocuments) ChatComposerAction.projectDocument,
  ];
}

/// Cách chia sẻ một tin có tệp.
enum ChatShareRoute { forwardInApp, shareOut }

/// Lối chia sẻ của một tin: chuyển tiếp trong ứng dụng (người/nhóm khác) luôn có khi tin không phải tin hệ thống; chia sẻ ra ứng dụng khác
/// (bảng chia sẻ của điện thoại) chỉ khi tin có tệp đính kèm. Tin đã thu hồi không chia sẻ được.
List<ChatShareRoute> chatShareRoutes(ChatMessage message) {
  if (message.isDeleted || message.kind == 'system') return const [];
  return [ChatShareRoute.forwardInApp, if (message.attachments.isNotEmpty) ChatShareRoute.shareOut];
}

/// Có hiện mục "Chia sẻ" trong menu tin nhắn không: chỉ với tin có tệp (tin chữ vẫn dùng "Chuyển tiếp" sẵn có).
bool showShareAction(ChatMessage message) => message.attachments.isNotEmpty && chatShareRoutes(message).isNotEmpty;

/// Nhãn mục "Tải xuống" trong menu giữ-lâu của tin có tệp: "Tải xuống" (một tệp) hoặc "Tải xuống tất cả (N tệp)"; `null` khi tin không có tệp,
/// đã thu hồi hoặc là tin hệ thống (không hiện mục).
String? chatDownloadActionLabel(ChatMessage message) {
  if (message.isDeleted || message.kind == 'system' || message.attachments.isEmpty) return null;
  return message.attachments.length == 1 ? 'Tải xuống' : 'Tải xuống tất cả (${message.attachments.length} tệp)';
}

/// Tên hiển thị của một tệp trong danh sách chia sẻ: cắt tên quá dài ở giữa, giữ đuôi tệp.
String shareFileLabel(String fileName, {int max = 34}) {
  final name = fileName.trim().isEmpty ? 'Tệp đính kèm' : fileName.trim();
  if (name.length <= max) return name;
  final dot = name.lastIndexOf('.');
  final ext = (dot > 0 && name.length - dot <= 8) ? name.substring(dot) : '';
  final keep = max - ext.length - 1;
  return '${name.substring(0, keep < 4 ? 4 : keep)}…$ext';
}
