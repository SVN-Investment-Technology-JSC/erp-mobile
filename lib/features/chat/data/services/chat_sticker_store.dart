import 'dart:collection';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:lottie/lottie.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/config/app_environment.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/chat_sticker_logic.dart';

/// Tải một tệp (đường dẫn đầy đủ) về dạng byte; ném lỗi khi không tải được. Tách ra để kiểm thử.
typedef StickerFetcher = Future<Uint8List> Function(String url);

Future<Uint8List> _dioFetch(String url) async {
  final cookies = await AuthProvider.getStoredCookies();
  final res = await _dio.get<List<int>>(
    url,
    options: Options(responseType: ResponseType.bytes, headers: {if (cookies != null && cookies.isNotEmpty) 'cookie': cookies}),
  );
  final data = res.data;
  if (res.statusCode != 200 || data == null || data.isEmpty) throw StateError('sticker ${res.statusCode}');
  return Uint8List.fromList(data);
}

final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 20)));

/// Lấy hoạt ảnh nhãn dán: RAM (đã giải mã) → đĩa (`chat_stickers/`) → mạng. Tải lỗi thì nhớ một lúc để không gọi dồn dập;
/// người gọi hiện emoji tương ứng khi [composition] trả null.
class ChatStickerStore {
  ChatStickerStore({StickerFetcher? fetcher, Future<Directory?> Function()? cacheDir, this.maxCompositions = 64, this.retryAfter = const Duration(seconds: 45)})
    : _fetcher = fetcher ?? _dioFetch,
      _cacheDir = cacheDir ?? _defaultCacheDir;

  static ChatStickerStore instance = ChatStickerStore();

  final StickerFetcher _fetcher;
  final Future<Directory?> Function() _cacheDir;
  final int maxCompositions;
  final Duration retryAfter;

  final LinkedHashMap<String, LottieComposition> _compositions = LinkedHashMap();
  final Map<String, Future<LottieComposition?>> _inflight = {};
  final Map<String, DateTime> _failedAt = {};

  static Future<Directory?> _defaultCacheDir() async {
    try {
      final base = await getTemporaryDirectory();
      final dir = Directory('${base.path}/chat_stickers');
      if (!await dir.exists()) await dir.create(recursive: true);
      return dir;
    } catch (_) {
      return null;
    }
  }

  /// Đã có sẵn trong RAM (không chờ).
  LottieComposition? cached(String id) {
    final c = _compositions.remove(id);
    if (c != null) _compositions[id] = c;
    return c;
  }

  /// Hoạt ảnh của nhãn dán [id]; null khi mã sai, máy chủ chưa có tệp, hoặc tệp hỏng.
  Future<LottieComposition?> composition(String id) {
    final hit = cached(id);
    if (hit != null) return Future.value(hit);
    final code = stickerCode(id);
    if (code == null) return Future.value(null);
    final failed = _failedAt[id];
    if (failed != null && DateTime.now().difference(failed) < retryAfter) return Future.value(null);
    return _inflight[id] ??= _load(id, code).whenComplete(() {
      _inflight.remove(id); // khối lệnh, không trả giá trị: trả về chính Future này sẽ chờ chính nó mãi
    });
  }

  Future<LottieComposition?> _load(String id, String code) async {
    try {
      final bytes = await _bytes(id, code);
      final composition = await LottieComposition.fromBytes(bytes);
      _compositions[id] = composition;
      while (_compositions.length > maxCompositions) {
        _compositions.remove(_compositions.keys.first);
      }
      _failedAt.remove(id);
      return composition;
    } catch (e) {
      debugPrint('[ChatStickerStore] $id: $e');
      _failedAt[id] = DateTime.now();
      return null;
    }
  }

  Future<Uint8List> _bytes(String id, String code) async {
    final dir = await _cacheDir();
    final file = dir == null ? null : File('${dir.path}/$code.json');
    if (file != null) {
      try {
        if (await file.exists()) {
          final bytes = await file.readAsBytes();
          if (bytes.isNotEmpty) return bytes;
        }
      } catch (_) {}
    }
    final url = stickerUrl(AppEnvironment.apiBaseUrl, id)!;
    final bytes = await _fetcher(url);
    // Chỉ ghi đĩa khi giải mã được (tránh lưu trang lỗi HTML).
    await LottieComposition.fromBytes(bytes);
    if (file != null) {
      try {
        await file.writeAsBytes(bytes, flush: false);
      } catch (_) {}
    }
    return bytes;
  }

  @visibleForTesting
  void clearForTest() {
    _compositions.clear();
    _inflight.clear();
    _failedAt.clear();
  }
}

/// Nhãn dán đã dùng gần đây / yêu thích, lưu theo máy (SharedPreferences).
class ChatStickerPrefs {
  ChatStickerPrefs._();

  static const _recentKey = 'chat_sticker_recent_v1';
  static const _favoriteKey = 'chat_sticker_favorite_v1';
  static const _emojiRecentKey = 'chat_emoji_recent_v2';
  static const _toneKey = 'chat_emoji_tone_v1';
  static const int recentLimit = 24;

  static Future<List<String>> _list(String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getStringList(key) ?? const [];
    } catch (_) {
      return const [];
    }
  }

  static Future<void> _save(String key, List<String> value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(key, value);
    } catch (_) {}
  }

  static Future<List<String>> recentStickers() async => [for (final id in await _list(_recentKey)) if (isChatStickerId(id)) id];
  static Future<void> saveRecentStickers(List<String> ids) => _save(_recentKey, ids);
  static Future<List<String>> favoriteStickers() async => [for (final id in await _list(_favoriteKey)) if (isChatStickerId(id)) id];
  static Future<void> saveFavoriteStickers(List<String> ids) => _save(_favoriteKey, ids);
  static Future<List<String>> recentEmoji() async => _list(_emojiRecentKey);
  static Future<void> saveRecentEmoji(List<String> v) => _save(_emojiRecentKey, v);

  static Future<int> emojiTone() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final t = prefs.getInt(_toneKey) ?? 0;
      return t >= 0 && t <= 5 ? t : 0;
    } catch (_) {
      return 0;
    }
  }

  static Future<void> saveEmojiTone(int tone) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_toneKey, tone);
    } catch (_) {}
  }
}

/// Gần đây: mới dùng lên đầu, không trùng, tối đa [ChatStickerPrefs.recentLimit].
List<String> rememberStickerIn(List<String> recent, String id) =>
    [id, ...recent.where((c) => c != id)].take(ChatStickerPrefs.recentLimit).toList();

/// Thêm / bỏ yêu thích; thêm thì lên đầu.
List<String> toggleFavoriteIn(List<String> favorites, String id) =>
    favorites.contains(id) ? [for (final f in favorites) if (f != id) f] : [id, ...favorites];
