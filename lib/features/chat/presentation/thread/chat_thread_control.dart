import '../../data/models/chat_models.dart';
import 'chat_composer_trigger.dart' show ChatThreadMenuAction;

/// Điều khiển khung chat đang mở cho các màn mở từ khung đó (thông tin khách / thông tin nhóm khách), như web `StaffThreadControl`:
/// đọc tin đang ghim, tới một tin, bỏ ghim, mở ô tìm tin. Khung chat gắn vào `ChatThreadBackend.threadControl` khi mở và gỡ khi đóng.
/// [jumpTo] và [openSearch] tự đóng các màn đang đè lên khung chat trước.
class ChatThreadControl {
  const ChatThreadControl({required this.pins, required this.jumpTo, required this.unpin, required this.openSearch, this.menu, this.runMenu});

  /// Tin đang ghim (mới ghim trước).
  final List<ChatPinnedMessage> Function() pins;

  /// Đóng các màn phía trên rồi cuộn tới tin [messageId] (tải thêm nếu tin còn cũ).
  final Future<void> Function(String messageId) jumpTo;

  /// Bỏ ghim; trả danh sách ghim mới (null là lỗi, khung chat đã báo).
  final Future<List<ChatPinnedMessage>?> Function(String messageId) unpin;

  /// Đóng các màn phía trên rồi mở ô tìm tin của khung chat; chọn kết quả là tới tin đó.
  final Future<void> Function() openSearch;

  /// Mục menu của khung chat (Tin nhắn đã lưu, Họp online…): khung kiểu Zalo không có menu "⋯" ở thanh đầu nên màn Tuỳ chọn hiện các mục này.
  final List<ChatThreadMenuAction> Function()? menu;

  /// Chạy một mục của [menu] (kết quả là một tin của khung: đóng các màn phía trên rồi tới tin đó).
  final Future<void> Function(ChatThreadMenuAction action)? runMenu;

  static final Map<String, List<ChatThreadControl>> _open = {};

  /// Khung chat đang mở của hội thoại [conversationId] (mới mở sau cùng), cho các màn không được truyền điều khiển: Ảnh/Video - Tệp - Liên kết
  /// ("Xem tin nhắn gốc"). Null khi không có khung chat nào của hội thoại đó đang mở.
  static ChatThreadControl? of(String conversationId) {
    final list = _open[conversationId.toLowerCase()];
    return list == null || list.isEmpty ? null : list.last;
  }

  /// Khung chat ghi danh khi mở; trả hàm gỡ (gọi khi đóng).
  static void Function() register(String conversationId, ChatThreadControl control) {
    final key = conversationId.toLowerCase();
    (_open[key] ??= []).add(control);
    return () {
      final list = _open[key];
      list?.remove(control);
      if (list != null && list.isEmpty) _open.remove(key);
    };
  }
}

/// Chữ ngắn của một tin đã ghim ở mục "Tin đã ghim": nội dung, hoặc "Tệp đính kèm" / "Tin nhắn" (như web).
String chatPinnedSnippet(ChatMessage m) {
  final body = m.sticker != null ? '' : m.body.trim();
  if (body.isNotEmpty) return body.replaceAll(RegExp(r'\s+'), ' ');
  if (m.sticker != null) return 'Nhãn dán';
  return m.attachments.isNotEmpty ? 'Tệp đính kèm' : 'Tin nhắn';
}
