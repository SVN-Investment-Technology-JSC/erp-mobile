/// Một tệp được chia sẻ từ ứng dụng khác vào SVN ERP (đã được copy sang cache tạm của app).
class IncomingSharedFile {
  final String path;
  final String name;
  final String mimeType;
  final int sizeBytes;

  const IncomingSharedFile({
    required this.path,
    required this.name,
    required this.mimeType,
    required this.sizeBytes,
  });

  bool get isImage => mimeType.toLowerCase().startsWith('image/');

  static IncomingSharedFile? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final path = (raw['path'] ?? '').toString().trim();
    if (path.isEmpty) return null;
    final name = (raw['name'] ?? '').toString().trim();
    final mime = (raw['mimeType'] ?? 'application/octet-stream').toString().trim();
    final sizeRaw = raw['sizeBytes'];
    final size = sizeRaw is num ? sizeRaw.toInt() : int.tryParse('$sizeRaw') ?? 0;
    return IncomingSharedFile(
      path: path,
      name: name.isEmpty ? path.split('/').last : name,
      mimeType: mime.isEmpty ? 'application/octet-stream' : mime,
      sizeBytes: size < 0 ? 0 : size,
    );
  }
}

/// Dữ liệu chia sẻ từ ứng dụng khác (một hoặc nhiều tệp, và/hoặc văn bản/liên kết).
class IncomingSharePayload {
  final List<IncomingSharedFile> files;
  final String text;
  final String subject;

  const IncomingSharePayload({
    this.files = const [],
    this.text = '',
    this.subject = '',
  });

  bool get isEmpty => files.isEmpty && text.trim().isEmpty;
  int get totalBytes => files.fold<int>(0, (sum, f) => sum + f.sizeBytes);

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
    final text = (raw['text'] ?? '').toString().trim();
    final subject = (raw['subject'] ?? '').toString().trim();
    final payload = IncomingSharePayload(files: files, text: text, subject: subject);
    return payload.isEmpty ? null : payload;
  }
}

/// Định dạng dung lượng tệp ngắn gọn (vd: `35 KB`, `1,2 MB`).
String formatSharedFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb < 10 ? kb.toStringAsFixed(1).replaceAll('.', ',') : kb.round()} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
}
