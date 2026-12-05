import 'call_models.dart';

/// Luật cho tệp gửi trong chat cuộc gọi — bản Dart của `call-files.ts` (web). Kiểm ở người gửi VÀ người nhận (người nhận
/// không tin người gửi). Tệp đi thẳng qua phòng LiveKit, chỉ nằm trong bộ nhớ của những người đang trong cuộc; không bao giờ tự mở.

/// Tổng dung lượng tệp một máy giữ trong bộ nhớ cho MỘT cuộc gọi (gửi + nhận); quá thì từ chối tệp mới.
const int kCallFileTotalMaxBytes = 200 * 1024 * 1024;

const String kCallFileMaxLabel = '20 MB';
const String kCallFileTooMany = 'Mỗi lượt chỉ gửi tối đa $kCallFileMaxCount tệp.';
const String kCallFileMemoryFull = 'Bộ nhớ chứa tệp của cuộc gọi này đã đầy, không nhận/gửi thêm được.';

/// Tệp chạy được / có kịch bản: không nhận, không gửi (đúng danh sách của web).
const Set<String> kCallFileBlockedExtensions = {
  'exe', 'msi', 'bat', 'cmd', 'com', 'scr', 'pif', 'dll', 'lnk', 'reg', 'hta', 'cpl', 'msc', //
  'js', 'mjs', 'cjs', 'vbs', 'vbe', 'wsf', 'wsh', 'ps1', 'psm1', 'sh', 'jar', 'apk', 'appimage', //
  'html', 'htm', 'xhtml', 'svg', 'swf',
};

const Map<String, String> _typeByExtension = {
  'pdf': 'application/pdf',
  'png': 'image/png',
  'jpg': 'image/jpeg',
  'jpeg': 'image/jpeg',
  'gif': 'image/gif',
  'webp': 'image/webp',
  'bmp': 'image/bmp',
  'avif': 'image/avif',
  'mp4': 'video/mp4',
  'm4v': 'video/mp4',
  'webm': 'video/webm',
  'mov': 'video/quicktime',
  'mp3': 'audio/mpeg',
  'wav': 'audio/wav',
  'm4a': 'audio/mp4',
  'ogg': 'audio/ogg',
  'txt': 'text/plain',
  'csv': 'text/csv',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'ppt': 'application/vnd.ms-powerpoint',
  'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
  'zip': 'application/zip',
  'rar': 'application/vnd.rar',
  '7z': 'application/x-7z-compressed',
};

const String _genericType = 'application/octet-stream';
final RegExp _safeType = RegExp(r'^[a-z0-9][a-z0-9!#$&^_.+-]{0,60}/[a-z0-9][a-z0-9!#$&^_.+-]{0,100}$');
final RegExp _scriptableType = RegExp(r'(html|xml|javascript|ecmascript|svg|x-sh|x-msdownload|x-msdos)');

/// Ký tự điều khiển, ký tự cấm trong tên tệp Windows và ký tự đảo chiều chữ (U+202A..U+202E, U+2066..U+2069).
final RegExp _badNameChars = RegExp(r'[\u0000-\u001f\u007f<>:"|?*\u202a-\u202e\u2066-\u2069]', unicode: true);

String callFileExtension(String name) {
  final dot = name.lastIndexOf('.');
  return dot > 0 && dot < name.length - 1 ? name.substring(dot + 1).toLowerCase() : '';
}

/// Tên tệp an toàn để hiện và để đặt tên khi lưu: bỏ đường dẫn, ký tự điều khiển/cấm, cắt 120 ký tự nhưng giữ đuôi.
String sanitizeCallFileName(Object? raw) {
  final text = raw is String ? raw : '';
  final parts = text.split(RegExp(r'[\\/]'));
  var base = parts.isEmpty ? '' : parts.last;
  base = base.replaceAll(_badNameChars, '').replaceAll(RegExp(r'\s+'), ' ').trim().replaceFirst(RegExp(r'^\.+'), '');
  if (base.isEmpty) return 'tep';
  if (base.length <= 120) return base;
  final extension = callFileExtension(base);
  final tail = extension.isNotEmpty && extension.length <= 12 ? '.$extension' : '';
  return '${base.substring(0, 120 - tail.length)}$tail';
}

/// Loại nội dung: theo đuôi nếu biết, không thì theo loại khai báo nếu hợp lệ và không chạy được, còn lại là loại chung.
String callFileTypeOf(String name, [String? declared]) {
  final byExtension = _typeByExtension[callFileExtension(name)];
  if (byExtension != null) return byExtension;
  final type = (declared ?? '').split(';').first.trim().toLowerCase();
  return _safeType.hasMatch(type) && !_scriptableType.hasMatch(type) ? type : _genericType;
}

/// Lý do một tệp không gửi/nhận được, hoặc `null` nếu hợp lệ. [name] là tên đã làm sạch.
String? problemOfCallFile({required String name, required int size}) {
  final label = name.isEmpty ? 'Tệp' : name;
  if (size <= 0) return '$label: tệp rỗng, không gửi được.';
  if (size > kCallFileMaxBytes) return '$label: vượt quá $kCallFileMaxLabel, không gửi được.';
  if (kCallFileBlockedExtensions.contains(callFileExtension(label))) {
    return '$label: loại tệp này không gửi được trong cuộc gọi.';
  }
  return null;
}

/// Dung lượng dễ đọc: "512 B", "12,5 KB", "3,2 MB".
String formatCallFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  final kb = bytes / 1024;
  if (kb < 1024) return '${kb.toStringAsFixed(kb < 10 ? 1 : 0).replaceAll('.', ',')} KB';
  final mb = kb / 1024;
  return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
}
