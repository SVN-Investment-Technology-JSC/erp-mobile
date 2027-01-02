import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../call/domain/call_controller.dart';
import '../../domain/connect_account_models.dart';

/// Màn "Cập nhật email" của TÀI KHOẢN CŨ (chưa có email khôi phục đã xác minh). Chỉ để NHẮC — không chặn gì: tin nhắn, thông báo đẩy, cuộc gọi
/// (CallKit / ConnectionService, socket) chạy bình thường bên dưới; cuộc gọi đến hiện ĐÈ lên màn này (lớp cuộc gọi của app nằm trên mọi route).
/// - Chỉ mở khi MỞ / VÀO LẠI app (không mở giữa chừng khi đổi doanh nghiệp, tải lại hồ sơ…).
/// - Đang gọi / đang đổ chuông: chờ cuộc gọi xong mới mở.
/// - Máy chủ tắt nhắc (`emailVerificationRequired: false`; hồ sơ lẫn phản hồi phiên đều không có trường = máy chủ cũ, không nhắc) hoặc báo
///   chưa gửi được thư (409 `mail_not_configured`): không mở (nhớ [mailRetryAfter] rồi mới thử lại).
/// - Xác minh xong: hồ sơ có email đã xác minh, không mở lại.
class ConnectEmailGate {
  ConnectEmailGate._();

  static const String _prefsKey = 'connect.email_gate.mail_unavailable_at';

  /// Máy chủ báo chưa gửi được thư: không nhắc trong khoảng này.
  static const Duration mailRetryAfter = Duration(hours: 12);

  static DateTime? _mailUnavailableAt;
  static bool _loaded = false;

  /// Nạp mốc "chưa gửi được thư" đã lưu (một lần).
  static Future<void> load() async {
    if (_loaded) return;
    _loaded = true;
    try {
      final raw = (await SharedPreferences.getInstance()).getString(_prefsKey);
      final at = raw == null ? null : DateTime.tryParse(raw);
      if (at != null) _mailUnavailableAt = at;
    } catch (_) {}
  }

  static bool get mailUnavailable {
    final at = _mailUnavailableAt;
    return at != null && DateTime.now().difference(at) < mailRetryAfter;
  }

  static Future<void> markMailUnavailable() async {
    _mailUnavailableAt = DateTime.now();
    try {
      await (await SharedPreferences.getInstance()).setString(_prefsKey, _mailUnavailableAt!.toIso8601String());
    } catch (_) {}
  }

  /// Hồ sơ cần màn này (và máy chủ gửi được thư).
  static bool wanted(ConnectAccountProfile profile) => profile.needsRecoveryEmail && !mailUnavailable;

  /// Đang có cuộc gọi (đổ chuông, xem trước, đang vào, đang nói, màn "đã kết thúc" còn mở): chờ.
  static bool callBusy(CallController? c) => c?.busy ?? false;

  @visibleForTesting
  static void reset() {
    _mailUnavailableAt = null;
    _loaded = false;
    ConnectEmailVerificationHint.session = null;
  }
}
