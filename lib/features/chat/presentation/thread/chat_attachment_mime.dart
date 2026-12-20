/// Đoán loại MIME từ đuôi tệp (dùng khi xin URL tải lên của chat nội bộ).
String guessChatMimeType(String fileName) {
  final ext = fileName.contains('.')
      ? fileName.split('.').last.toLowerCase()
      : '';
  switch (ext) {
    case 'jpg':
    case 'jpeg':
      return 'image/jpeg';
    case 'png':
      return 'image/png';
    case 'gif':
      return 'image/gif';
    case 'webp':
      return 'image/webp';
    case 'heic':
      return 'image/heic';
    case 'heif':
      return 'image/heif';
    case 'mp4':
      return 'video/mp4';
    case 'mov':
      return 'video/quicktime';
    case 'm4v':
      return 'video/x-m4v';
    case 'webm':
      return 'video/webm';
    case '3gp':
      return 'video/3gpp';
    case 'mp3':
      return 'audio/mpeg';
    case 'm4a':
      return 'audio/mp4';
    case 'aac':
      return 'audio/aac';
    case 'wav':
      return 'audio/wav';
    case 'ogg':
      return 'audio/ogg';
    case 'ppt':
      return 'application/vnd.ms-powerpoint';
    case 'pptx':
      return 'application/vnd.openxmlformats-officedocument.presentationml.presentation';
    case 'odt':
      return 'application/vnd.oasis.opendocument.text';
    case 'ods':
      return 'application/vnd.oasis.opendocument.spreadsheet';
    case 'odp':
      return 'application/vnd.oasis.opendocument.presentation';
    case 'rtf':
      return 'application/rtf';
    case 'csv':
      return 'text/csv';
    case 'json':
      return 'application/json';
    case 'rar':
      return 'application/vnd.rar';
    case '7z':
      return 'application/x-7z-compressed';
    case 'pdf':
      return 'application/pdf';
    case 'doc':
      return 'application/msword';
    case 'docx':
      return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
    case 'xls':
      return 'application/vnd.ms-excel';
    case 'xlsx':
      return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
    case 'txt':
      return 'text/plain';
    case 'zip':
      return 'application/zip';
    default:
      return 'application/octet-stream';
  }
}

/// Tên tệp cho ảnh dán từ bàn phím (không có tên gốc): `anh-dan-<thời điểm>.<đuôi>`.
String pastedImageFileName(String mimeType, {DateTime? at}) {
  final t = at ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  final stamp =
      '${t.year}${two(t.month)}${two(t.day)}-${two(t.hour)}${two(t.minute)}${two(t.second)}';
  final ext = switch (mimeType.toLowerCase()) {
    'image/jpeg' || 'image/jpg' => 'jpg',
    'image/gif' => 'gif',
    'image/webp' => 'webp',
    _ => 'png',
  };
  return 'anh-dan-$stamp.$ext';
}

/// Loại tệp máy chủ Chat cho phép (web `CHAT_ALLOWED_CONTENT_TYPES`); loại khác bị từ chối ngay khi khởi tạo tải lên.
const Set<String> kChatAllowedContentTypes = {
  'image/png',
  'image/jpeg',
  'image/webp',
  'image/gif',
  'application/pdf',
  'application/msword',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'application/vnd.ms-excel',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'application/vnd.ms-powerpoint',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'application/zip',
  'application/x-zip-compressed',
  'application/x-7z-compressed',
  'application/vnd.rar',
  'text/plain',
  'text/csv',
  ...kChatVideoContentTypes,
  // Ảnh HEIC gốc của iPhone: bộ chọn ảnh / màn chia sẻ đã đổi sang JPEG; còn sót thì vẫn gửi được như tệp.
  'image/heic',
  'image/heif',
};

/// Video chat nhận (web `CHAT_VIDEO_CONTENT_TYPES`).
const Set<String> kChatVideoContentTypes = {'video/mp4', 'video/quicktime', 'video/webm', 'video/3gpp', 'video/x-m4v'};

String _bareType(String contentType) => contentType.split(';').first.trim().toLowerCase();

bool isChatAllowedContentType(String contentType) => kChatAllowedContentTypes.contains(_bareType(contentType));

bool isChatVideoContentType(String contentType) => kChatVideoContentTypes.contains(_bareType(contentType));

/// Loại tệp gửi lên máy chủ: ưu tiên đoán theo đuôi (ổn định giữa các máy), không đoán được thì dùng loại hệ điều hành báo.
String chatUploadContentType(String fileName, [String? declared]) {
  final guessed = guessChatMimeType(fileName);
  if (guessed != 'application/octet-stream') return guessed;
  final bare = _bareType(declared ?? '');
  return bare.isEmpty ? guessed : bare;
}
