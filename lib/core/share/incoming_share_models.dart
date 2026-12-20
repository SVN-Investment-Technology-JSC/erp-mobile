import '../../features/chat/data/services/chat_upload_source.dart';
import '../../features/chat/presentation/thread/chat_attachment_mime.dart';

/// Một tệp được chia sẻ từ ứng dụng khác vào SVN ERP (đã được copy sang thư mục tạm của app / App Group).
class IncomingSharedFile {
  final String path;
  final String name;
  final String mimeType;
  final int sizeBytes;

  /// Lỗi phần native báo khi chép tệp (vd. `too_large`: quá 100 MB nên không chép). Có lỗi thì không gửi được tệp này.
  final String? error;

  const IncomingSharedFile({
    required this.path,
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
    this.error,
  });

  bool get isImage => mimeType.toLowerCase().startsWith('image/');
  bool get isVideo => mimeType.toLowerCase().startsWith('video/') || isChatVideoContentType(chatUploadContentType(name));

  /// Loại gửi lên máy chủ chat (đoán theo đuôi trước, rồi loại hệ điều hành báo).
  String get uploadContentType => chatUploadContentType(name, mimeType);

  /// Lý do không gửi được qua CHAT NỘI BỘ (null = gửi được).
  String? get chatProblem {
    if (error == 'too_large' || sizeBytes > kChatMaxAttachmentBytes) {
      return 'quá ${kChatMaxAttachmentBytes ~/ (1024 * 1024)} MB';
    }
    if (error != null && error!.isNotEmpty) return 'không đọc được tệp';
    if (path.isEmpty) return 'không đọc được tệp';
    if (!isChatAllowedContentType(uploadContentType)) return 'loại tệp chat không nhận';
    return null;
  }

  static IncomingSharedFile? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final path = (raw['path'] ?? '').toString().trim();
    final error = raw['error']?.toString().trim();
    final name = (raw['name'] ?? '').toString().trim();
    // Tệp lỗi (quá lớn) không có đường dẫn vẫn giữ để báo cho người dùng biết tệp nào bị bỏ.
    if (path.isEmpty && (error == null || error.isEmpty || name.isEmpty)) return null;
    final mime = (raw['mimeType'] ?? 'application/octet-stream').toString().trim();
    final sizeRaw = raw['sizeBytes'];
    final size = sizeRaw is num ? sizeRaw.toInt() : int.tryParse('$sizeRaw') ?? 0;
    return IncomingSharedFile(
      path: path,
      name: name.isEmpty ? path.split('/').last : name,
      mimeType: mime.isEmpty ? 'application/octet-stream' : mime,
      sizeBytes: size < 0 ? 0 : size,
      error: (error == null || error.isEmpty) ? null : error,
    );
  }
}

/// Dữ liệu chia sẻ từ ứng dụng khác (một hoặc nhiều tệp, và/hoặc văn bản/liên kết).
class IncomingSharePayload {
  /// Mã của lần chia sẻ (phần native gán) để không mở hai lần cùng một lần chia sẻ.
  final String? id;
  final List<IncomingSharedFile> files;
  final String text;
  final String subject;

  const IncomingSharePayload({
    this.id,
    this.files = const [],
    this.text = '',
    this.subject = '',
  });

  bool get isEmpty => files.isEmpty && text.trim().isEmpty;
  int get totalBytes => files.fold<int>(0, (sum, f) => sum + f.sizeBytes);

  /// Tệp gửi được qua chat nội bộ / tệp bị bỏ (kèm lý do).
  List<IncomingSharedFile> get chatFiles => [for (final f in files) if (f.chatProblem == null) f];
  List<IncomingSharedFile> get chatRejected => [for (final f in files) if (f.chatProblem != null) f];

  static IncomingSharePayload? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final rawFiles = raw['files'];
    final files = <IncomingSharedFile>[];
    if (rawFiles is List) {
      for (final item in rawFiles) {
        final parsed = IncomingSharedFile.tryParse(item);
        if (parsed != null) files.add(parsed);
      }
    }
    final id = raw['id']?.toString().trim();
    final text = (raw['text'] ?? '').toString().trim();
    final subject = (raw['subject'] ?? '').toString().trim();
    final payload = IncomingSharePayload(id: (id == null || id.isEmpty) ? null : id, files: files, text: text, subject: subject);
    return payload.isEmpty ? null : payload;
  }

  /// Gộp nhiều lần chia sẻ dồn dập thành một (tệp nối tiếp, chữ nối dòng, bỏ tệp trùng đường dẫn).
  static IncomingSharePayload merge(List<IncomingSharePayload> items) {
    if (items.length == 1) return items.first;
    final seen = <String>{};
    final files = <IncomingSharedFile>[
      for (final item in items)
        for (final f in item.files)
          if (f.path.isEmpty || seen.add(f.path)) f,
    ];
    final texts = [for (final item in items) if (item.text.trim().isNotEmpty) item.text.trim()];
    final subject = items.map((i) => i.subject).firstWhere((s) => s.trim().isNotEmpty, orElse: () => '');
    return IncomingSharePayload(id: items.last.id, files: files, text: texts.join('\n'), subject: subject);
  }
}

/// Đường dẫn là bản chép TẠM của tệp chia sẻ (thư mục `incoming_share` trong cache của app / App Group), xoá được khi xong.
/// Không bao giờ trả `true` cho tệp nằm ngoài thư mục đó.
bool isIncomingShareTempPath(String path) => path.isNotEmpty && path.contains('/incoming_share/');

/// Định dạng dung lượng tệp ngắn gọn (vd: `35 KB`, `1,2 MB`).
String formatSharedFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb < 10 ? kb.toStringAsFixed(1).replaceAll('.', ',') : kb.round()} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
}
