import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'secure_key_value_store.dart';

/// Nơi DUY NHẤT lưu bí mật phiên đăng nhập (cookie phiên nhân viên, token phiên khách) trên máy.
///
/// - Lưu bằng Keychain/Keystore, không còn nằm trong SharedPreferences (dạng chữ thô, đọc được khi root/backup).
/// - Mật khẩu KHÔNG được lưu ở bất kỳ đâu; bản cũ (`saved_login_password`) bị xoá khi chạy [migrateLegacy].
/// - [migrateLegacy] idempotent và cũng được gọi lười khi đọc trượt, để isolate nền (FCM) chạy trước khi mở app vẫn đọc đúng.
class SessionVault {
  SessionVault._();

  static const String cookiesKey = 'session_cookies';
  static const String customerWalletKey = 'connect_customer_wallet';

  /// Thẻ làm mới của PHIÊN TÀI KHOẢN khách khi bật Face ID / vân tay: nằm riêng ngoài ví, app chỉ đọc sau khi mở khoá sinh trắc học.
  static const String customerBiometricKey = 'connect_account_biometric';

  /// Khoá SharedPreferences cũ của bản trước khi có secure storage.
  static const String legacyCookiesKey = 'session_cookies';
  static const List<String> legacySecretPrefsKeys = ['saved_login_password', 'saved_login_portal'];

  static SecureKeyValueStore store = const PlatformSecureKeyValueStore();

  @visibleForTesting
  static void resetForTest(SecureKeyValueStore replacement) {
    store = replacement;
    _migrated = false;
  }

  static bool _migrated = false;

  static Future<String?> _safeRead(String key) async {
    try {
      final v = await store.read(key);
      return (v == null || v.isEmpty) ? null : v;
    } catch (e) {
      debugPrint('[SessionVault] read $key failed: $e');
      return null;
    }
  }

  /// Cookie phiên nhân viên (chuỗi `a=b; c=d`), `null` nếu chưa có.
  static Future<String?> readCookies() async {
    final v = await _safeRead(cookiesKey);
    if (v != null) return v;
    // Chưa có trong kho an toàn: có thể đang ở bản cũ (chưa chạy migrate, ví dụ isolate nền).
    if (!_migrated) await migrateLegacy(forceReloadPrefs: true);
    final migrated = await _safeRead(cookiesKey);
    if (migrated != null) return migrated;
    // Kho an toàn đang lỗi (migrate không ghi được): vẫn dùng bản cũ trong phiên này, lần mở sau sẽ chuyển tiếp.
    try {
      final legacy = (await SharedPreferences.getInstance()).getString(legacyCookiesKey);
      return (legacy == null || legacy.isEmpty) ? null : legacy;
    } catch (_) {
      return null;
    }
  }

  static Future<void> writeCookies(String cookies) async {
    if (cookies.isEmpty) return;
    try {
      await store.write(cookiesKey, cookies);
      await _removeLegacyCookies();
    } catch (e) {
      // Không ghi được vào kho an toàn: phiên chỉ sống trong RAM của lần chạy này, KHÔNG rơi về lưu thô.
      debugPrint('[SessionVault] write cookies failed: $e');
    }
  }

  static Future<void> clearCookies() async {
    try {
      await store.delete(cookiesKey);
    } catch (e) {
      debugPrint('[SessionVault] delete cookies failed: $e');
    }
    await _removeLegacyCookies();
  }

  /// "Ví phiên" khách (JSON: các thẻ theo doanh nghiệp, doanh nghiệp đang mở, thẻ danh tính nếu đã xác minh số).
  static Future<String?> readCustomerWallet() => _safeRead(customerWalletKey);

  /// Trả `false` nếu không ghi được (khi đó ví chỉ sống trong RAM, không lưu thô ở đâu khác).
  static Future<bool> writeCustomerWallet(String json) async {
    try {
      await store.write(customerWalletKey, json);
      return true;
    } catch (e) {
      debugPrint('[SessionVault] write customer wallet failed: $e');
      return false;
    }
  }

  /// Đăng xuất khách: xoá MỌI thẻ (cả thẻ làm mới đặt sau sinh trắc học).
  static Future<void> clearAllCustomer() async {
    try {
      await store.delete(customerWalletKey);
    } catch (_) {}
    await clearCustomerBiometric();
  }

  /// Thẻ làm mới của tài khoản khách đặt sau Face ID / vân tay (CHỈ gọi sau khi đã mở khoá sinh trắc học).
  static Future<String?> readCustomerBiometric() => _safeRead(customerBiometricKey);

  static Future<bool> writeCustomerBiometric(String refreshToken) async {
    try {
      await store.write(customerBiometricKey, refreshToken);
      return true;
    } catch (e) {
      debugPrint('[SessionVault] write biometric secret failed: $e');
      return false;
    }
  }

  static Future<void> clearCustomerBiometric() async {
    try {
      await store.delete(customerBiometricKey);
    } catch (_) {}
  }

  static Future<void> _removeLegacyCookies() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.containsKey(legacyCookiesKey)) await prefs.remove(legacyCookiesKey);
    } catch (_) {}
  }

  /// Chuyển êm: cookie cũ trong SharedPreferences -> kho an toàn, rồi xoá bản cũ; xoá mật khẩu đã lưu thô.
  /// Chỉ xoá bản cũ SAU khi ghi kho an toàn thành công (lỗi ghi thì giữ nguyên, lần mở sau thử lại).
  static Future<void> migrateLegacy({bool forceReloadPrefs = false}) async {
    if (_migrated && !forceReloadPrefs) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (forceReloadPrefs) await prefs.reload();
      final legacy = prefs.getString(legacyCookiesKey);
      if (legacy != null && legacy.isNotEmpty) {
        final current = await _safeRead(cookiesKey);
        if (current == null) {
          await store.write(cookiesKey, legacy);
        }
        await prefs.remove(legacyCookiesKey);
      }
      for (final k in legacySecretPrefsKeys) {
        if (prefs.containsKey(k)) await prefs.remove(k);
      }
      _migrated = true;
    } catch (e) {
      debugPrint('[SessionVault] migrate failed (sẽ thử lại lần sau): $e');
    }
  }
}
