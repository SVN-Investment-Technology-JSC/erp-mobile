import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Kho khoá-giá trị an toàn (Keychain iOS / Keystore Android). Tách thành interface để test không cần plugin.
abstract class SecureKeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

/// Bản thật dùng `flutter_secure_storage`.
///
/// iOS: `first_unlock_this_device` để isolate nền (FCM từ chối cuộc gọi) vẫn đọc được phiên khi máy đã mở khoá một lần,
/// và không đồng bộ lên iCloud Keychain / không chuyển sang máy khác.
class PlatformSecureKeyValueStore implements SecureKeyValueStore {
  const PlatformSecureKeyValueStore();

  static const FlutterSecureStorage _storage = FlutterSecureStorage(
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
    mOptions: MacOsOptions(accessibility: KeychainAccessibility.first_unlock_this_device),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) => _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// Bản trong bộ nhớ cho test.
@visibleForTesting
class InMemorySecureKeyValueStore implements SecureKeyValueStore {
  final Map<String, String> data = {};
  bool failWrites = false;

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites) throw StateError('secure write failed');
    data[key] = value;
  }

  @override
  Future<void> delete(String key) async => data.remove(key);
}
