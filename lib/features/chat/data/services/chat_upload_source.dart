import 'dart:io';
import 'dart:typed_data';

/// Dung lượng tối đa mỗi tệp chat (web `CHAT_MAX_ATTACHMENT_BYTES`); kiểm trước khi tải để báo ngay, khỏi tốn mạng.
const int kChatMaxAttachmentBytes = 100 * 1024 * 1024;

/// Một tệp sẽ tải lên chat, đọc THEO LUỒNG (không nạp cả tệp vào RAM: video 100 MB không làm app văng).
class ChatUploadSource {
  final String fileName;
  final String contentType;
  final int sizeBytes;
  final Stream<List<int>> Function() open;

  const ChatUploadSource({required this.fileName, required this.contentType, required this.sizeBytes, required this.open});

  /// Tệp trên máy (đã biết đường dẫn).
  factory ChatUploadSource.file(File file, {required String fileName, required String contentType, int? sizeBytes}) =>
      ChatUploadSource(
        fileName: fileName,
        contentType: contentType,
        sizeBytes: sizeBytes ?? file.lengthSync(),
        open: () => file.openRead(),
      );

  /// Dữ liệu đã có sẵn trong bộ nhớ (ảnh dán, ảnh chụp đã nén).
  factory ChatUploadSource.bytes(List<int> bytes, {required String fileName, required String contentType}) => ChatUploadSource(
        fileName: fileName,
        contentType: contentType,
        sizeBytes: bytes.length,
        open: () => Stream<List<int>>.value(bytes is Uint8List ? bytes : Uint8List.fromList(bytes)),
      );

  bool get tooLarge => sizeBytes > kChatMaxAttachmentBytes;
}

/// Lời báo khi tệp vượt [kChatMaxAttachmentBytes].
String chatFileTooLargeMessage(String fileName) => '$fileName: mỗi tệp tối đa ${kChatMaxAttachmentBytes ~/ (1024 * 1024)} MB.';
