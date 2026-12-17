import 'package:flutter/foundation.dart';

/// Kết quả quay về app sau khi kết nối Google (OAuth mở bằng trình duyệt trong app, máy chủ chuyển về deep link do Super admin cấu hình,
/// ví dụ `savinaerp://google-drive?gdrive=ok` hoặc `...?gdrive=error&message=...`). Callback phía máy chủ không cần cookie.
class GoogleDriveReturn {
  const GoogleDriveReturn({required this.ok, this.message});
  final bool ok;
  final String? message;

  /// Nhận dạng link quay về; trả null nếu không phải. Chấp nhận scheme `savinaerp://google-drive` và `https://<host ERP>/...?gdrive=`.
  static GoogleDriveReturn? tryParse(String raw) {
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return null;
    final flag = uri.queryParameters['gdrive'];
    if (flag == null) return null;
    final isScheme = uri.scheme == 'savinaerp' && uri.host == 'google-drive';
    final isWeb = uri.scheme == 'https' && uri.host.toLowerCase() == 'erp.svndts.com' && uri.path.contains('shared');
    if (!isScheme && !isWeb) return null;
    return GoogleDriveReturn(ok: flag == 'ok', message: uri.queryParameters['message']);
  }

  /// Giữ kết quả cho màn Google Drive (đang mở thì làm mới ngay; chưa mở thì nhận khi mở).
  static final ValueNotifier<GoogleDriveReturn?> pending = ValueNotifier<GoogleDriveReturn?>(null);

  /// Số màn Google Drive đang mở (để biết có cần mở thêm khi nhận link quay về) và cách mở màn.
  static int openScreens = 0;

  static GoogleDriveReturn? take() {
    final v = pending.value;
    pending.value = null;
    return v;
  }
}
