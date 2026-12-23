import 'dart:convert';
import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/connect_account_models.dart';

/// Tuỳ chọn THEO MÁY của phía khách (không gửi máy chủ): "Cuộc gọi & họp online" và bản sao "Lưu ảnh/file tự động" để lớp tự lưu đọc
/// nhanh không cần mạng.
///
/// Micro / camera khi vào cuộc gọi ghi THẲNG vào khoá `ep_call_prefs_v1` mà `CallService` đọc lúc dựng cuộc gọi (chung cho máy này), nên
/// bật/tắt ở Cài đặt có hiệu lực ngay ở cuộc gọi kế tiếp; chuông lưu ở `connect.call-prefs` và `CallService.ringInAppAllowed` đọc.
abstract final class ConnectDevicePrefs {
  static const String callServiceKey = 'ep_call_prefs_v1';
  static const String ringKey = 'connect.call-prefs';
  static const String autoSaveKey = 'connect.auto-save-media';

  static bool _ringtone = true;
  static bool _autoSave = false;

  /// Đã đọc từ máy (gọi [load] một lần khi vỏ khách dựng).
  static bool get ringtone => _ringtone;
  static bool get autoSaveMedia => _autoSave;

  static Future<void> load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(ringKey);
      if (raw != null) _ringtone = ConnectCallDevicePrefs.fromJson(jsonDecode(raw)).ringtone;
      _autoSave = p.getBool(autoSaveKey) ?? false;
    } catch (_) {}
  }

  static Future<ConnectCallDevicePrefs> readCallPrefs() async {
    try {
      final p = await SharedPreferences.getInstance();
      final call = p.getStringList(callServiceKey);
      final raw = p.getString(ringKey);
      final ring = raw == null ? const ConnectCallDevicePrefs() : ConnectCallDevicePrefs.fromJson(jsonDecode(raw));
      _ringtone = ring.ringtone;
      if (call == null || call.length < 2) {
        // Chưa từng gọi trên máy này: hiện đúng mặc định CallService sẽ dùng (`CallPrefs`: micro bật, camera bật).
        return ConnectCallDevicePrefs(micOnJoin: true, cameraOnJoin: true, ringtone: ring.ringtone);
      }
      return ConnectCallDevicePrefs(micOnJoin: call[0] == '1', cameraOnJoin: call[1] == '1', ringtone: ring.ringtone);
    } catch (_) {
      return const ConnectCallDevicePrefs();
    }
  }

  static Future<void> saveCallPrefs(ConnectCallDevicePrefs prefs) async {
    _ringtone = prefs.ringtone;
    try {
      final p = await SharedPreferences.getInstance();
      final old = p.getStringList(callServiceKey);
      final front = old != null && old.length >= 3 ? old[2] : '1';
      await p.setStringList(callServiceKey, [prefs.micOnJoin ? '1' : '0', prefs.cameraOnJoin ? '1' : '0', front]);
      await p.setString(ringKey, jsonEncode(prefs.toJson()));
    } catch (_) {}
  }

  static Future<void> setAutoSaveMedia(bool on) async {
    _autoSave = on;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setBool(autoSaveKey, on);
    } catch (_) {}
  }

  static void debugReset() {
    _ringtone = true;
    _autoSave = false;
  }
}

/// Bộ nhớ đệm trên máy (Dung lượng & lưu trữ): thư mục tạm của app (ảnh/tệp đã mở, bản xuất PDF) + ảnh đã giải mã trong RAM.
class ConnectLocalCache {
  ConnectLocalCache({Future<Directory> Function()? directory}) : _directory = directory ?? getTemporaryDirectory;
  final Future<Directory> Function() _directory;

  Future<int> sizeBytes() async {
    try {
      final dir = await _directory();
      if (!await dir.exists()) return 0;
      var total = 0;
      await for (final e in dir.list(recursive: true, followLinks: false)) {
        if (e is File) {
          try {
            total += await e.length();
          } catch (_) {}
        }
      }
      return total;
    } catch (_) {
      return 0;
    }
  }

  /// Xoá mọi tệp trong thư mục tạm (giữ thư mục), xoá ảnh đã giải mã trong RAM.
  Future<void> clear() async {
    try {
      PaintingBinding.instance.imageCache.clear();
      PaintingBinding.instance.imageCache.clearLiveImages();
    } catch (_) {}
    try {
      final dir = await _directory();
      if (!await dir.exists()) return;
      await for (final e in dir.list(followLinks: false)) {
        try {
          await e.delete(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }
}
