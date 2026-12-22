import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/security/tls_policy.dart';

/// Hâm nóng đường tới máy chủ cuộc gọi (LiveKit) trong lúc ĐANG ĐỔ CHUÔNG — chưa vào phòng (bên gọi coi "thấy người kia trong
/// phòng" là đã nghe máy, nên không được nối phòng trước khi bấm Nghe). Làm đúng việc `Room.prepareConnection` của LiveKit làm với
/// máy chủ tự dựng: một yêu cầu HEAD tới địa chỉ máy chủ → phân giải DNS (hệ điều hành nhớ lại), đánh thức sóng 4G, bắt tay
/// TCP/TLS. Bấm Nghe xong, lần nối websocket thật nhanh hơn vài trăm ms trên 4G. Địa chỉ lấy từ lần vào phòng trước (máy chủ trả
/// kèm thẻ vào phòng). Không bao giờ ném lỗi, không chặn gì, không gửi thẻ hay thông tin người dùng.
class CallWarmup {
  CallWarmup._();

  static const String _prefsKey = 'ep_call_livekit_url_v1';
  static String? _url;
  static DateTime? _lastWarm;
  static bool _loaded = false;

  /// Thử nghiệm: thay việc gửi HEAD thật.
  @visibleForTesting
  static Future<void> Function(Uri uri)? debugHead;

  /// Ghi nhớ địa chỉ máy chủ cuộc gọi (gọi mỗi lần vào phòng).
  static void rememberLiveKitUrl(String url) {
    final value = url.trim();
    if (value.isEmpty || value == _url) return;
    _url = value;
    _loaded = true;
    unawaited(SharedPreferences.getInstance().then((p) => p.setString(_prefsKey, value)).then((_) {}, onError: (Object _) {}));
  }

  static Future<String?> _cachedUrl() async {
    if (_loaded) return _url;
    _loaded = true;
    try {
      _url = (await SharedPreferences.getInstance()).getString(_prefsKey);
    } catch (_) {}
    return _url;
  }

  /// Hâm nóng một lần (bỏ qua nếu vừa hâm trong [minGap]).
  static Future<void> warmLiveKit({Duration minGap = const Duration(seconds: 20)}) async {
    final now = DateTime.now();
    final last = _lastWarm;
    if (last != null && now.difference(last) < minGap) return;
    _lastWarm = now;
    final uri = callWarmupHttpUri(await _cachedUrl());
    if (uri == null) return;
    final head = debugHead;
    if (head != null) {
      try {
        await head(uri);
      } catch (_) {}
      return;
    }
    final client = TlsPolicy.apply(HttpClient())..connectionTimeout = const Duration(seconds: 4);
    try {
      final request = await client.headUrl(uri).timeout(const Duration(seconds: 4));
      final response = await request.close().timeout(const Duration(seconds: 4));
      await response.drain<void>().timeout(const Duration(seconds: 2));
    } catch (_) {
      // Hâm không được (mạng chập chờn): không sao, lúc bấm Nghe nối như thường.
    } finally {
      client.close(force: true);
    }
  }

  @visibleForTesting
  static void debugReset() {
    _url = null;
    _lastWarm = null;
    _loaded = false;
    debugHead = null;
  }
}

/// Địa chỉ HTTP(S) để hâm nóng từ địa chỉ websocket của LiveKit (`wss://` → `https://`, `ws://` → `http://`); bỏ query (không
/// bao giờ mang thẻ). Địa chỉ lạ → `null`.
@visibleForTesting
Uri? callWarmupHttpUri(String? url) {
  if (url == null || url.trim().isEmpty) return null;
  final parsed = Uri.tryParse(url.trim());
  if (parsed == null || parsed.host.isEmpty) return null;
  final scheme = switch (parsed.scheme.toLowerCase()) {
    'wss' || 'https' => 'https',
    'ws' || 'http' => 'http',
    _ => null,
  };
  if (scheme == null) return null;
  return Uri(scheme: scheme, host: parsed.host, port: parsed.hasPort ? parsed.port : null, path: parsed.path);
}
