/// Đo đạc cuộc gọi phía app: gửi mốc thời gian lên máy chủ để lần sau biết chính xác cuộc gọi chậm/hỏng ở bước nào.
///
/// Hợp đồng (máy chủ làm song song): `POST /api/realtime/v1/calls/:callId/events` (khách ERP Connect:
/// `/api/connect/v1/calls/:callId/events`), cùng cách xác thực như các lời gọi cuộc gọi khác, thân JSON
/// `{ platform: ios|android, appVersion, network: wifi|cellular|ethernet|none|unknown, events: [{ stage, at, detail? }] }`, tối đa
/// [kCallTelemetryMaxBatch] mốc một lần. Máy chủ trả 204; 404 = bản máy chủ chưa có → im lặng tắt đo đạc tới khi mở lại app.
///
/// Luật: không bao giờ làm chậm/hỏng cuộc gọi — mọi lần gửi là "bắn rồi quên", hết giờ ngắn, lỗi nào cũng nuốt; chi tiết không
/// được chứa thẻ / địa chỉ / thông tin cá nhân ([sanitizeCallTelemetryDetail]).
library;

import 'dart:async';

/// Các mốc theo hợp đồng.
abstract final class CallTelemetryStage {
  static const String incomingShown = 'incoming_shown';
  static const String answerTapped = 'answer_tapped';
  static const String acceptOk = 'accept_ok';
  static const String tokenOk = 'token_ok';
  static const String roomConnecting = 'room_connecting';
  static const String roomConnected = 'room_connected';
  static const String remoteAudio = 'remote_audio';
  static const String reconnecting = 'reconnecting';
  static const String reconnected = 'reconnected';
  static const String connectRetry = 'connect_retry';
  static const String connectFailed = 'connect_failed';
  static const String endedLocal = 'ended_local';

  /// Micro / tiếng (cùng tên với web, 29/12): bắt đầu mở micro của mình; micro đã phát lên phòng (`ms=` từ mic_opening); mở / phát
  /// micro hỏng (`permission|busy|timeout|other`); lần đầu thấy micro người kia đã phát và đã nhận track (`ms=` từ lúc họ vào phòng);
  /// lần đầu thật sự nhận được tiếng người kia.
  static const String micOpening = 'mic_opening';
  static const String micPublished = 'mic_published';
  static const String micFailed = 'mic_failed';
  static const String remoteMic = 'remote_mic';
  static const String audioHeard = 'audio_heard';

  static const Set<String> all = {
    incomingShown,
    answerTapped,
    acceptOk,
    tokenOk,
    roomConnecting,
    roomConnected,
    remoteAudio,
    reconnecting,
    reconnected,
    connectRetry,
    connectFailed,
    endedLocal,
    micOpening,
    micPublished,
    micFailed,
    remoteMic,
    audioHeard,
  };

  /// Mốc quan trọng: gửi ngay (không chờ gom), vì sau đó app có thể bị tắt / cuộc gọi đã xong.
  static const Set<String> urgent = {remoteAudio, connectFailed, endedLocal, audioHeard, micFailed};
}

/// Tối đa số mốc một lần gửi (máy chủ cũng chặn ở mức này).
const int kCallTelemetryMaxBatch = 20;

/// Tối đa số mốc giữ lại cho một cuộc khi chưa gửi được (mốc cũ nhất bị bỏ trước).
const int kCallTelemetryMaxPending = 60;

/// Tối đa độ dài chi tiết.
const int kCallTelemetryDetailMax = 200;

/// Hết giờ của một lần gửi (không bao giờ để treo).
const Duration kCallTelemetryTimeout = Duration(seconds: 6);

class CallTelemetryEvent {
  const CallTelemetryEvent({required this.stage, required this.at, this.detail});

  final String stage;
  final DateTime at;
  final String? detail;

  Map<String, dynamic> toJson() => {
        'stage': stage,
        'at': at.toUtc().toIso8601String(),
        if (detail != null && detail!.isNotEmpty) 'detail': detail,
      };
}

final RegExp _url = RegExp(r'[a-zA-Z][a-zA-Z0-9+.-]*://\S+');
final RegExp _email = RegExp(r'\S+@\S+');
final RegExp _jwt = RegExp(r'[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{4,}');
final RegExp _longToken = RegExp(r'[A-Za-z0-9+/_=-]{24,}');
final RegExp _phoneLike = RegExp(r'\+?\d[\d .-]{7,}\d');
final RegExp _keyValueSecret = RegExp(r'(token|cookie|authorization|password|secret|access_token)\s*[=:]\s*\S+', caseSensitive: false);

/// Làm sạch chi tiết trước khi gửi: bỏ địa chỉ, thẻ, email, số dài (điện thoại), cặp khoá bí mật; tối đa [kCallTelemetryDetailMax]
/// ký tự. Rỗng → `null`.
String? sanitizeCallTelemetryDetail(String? raw) {
  if (raw == null) return null;
  var text = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return null;
  text = text
      .replaceAll(_keyValueSecret, '<secret>')
      .replaceAll(_url, '<url>')
      .replaceAll(_email, '<email>')
      .replaceAll(_jwt, '<token>')
      .replaceAll(_longToken, '<redacted>')
      .replaceAll(_phoneLike, '<number>');
  if (text.length > kCallTelemetryDetailMax) text = text.substring(0, kCallTelemetryDetailMax);
  return text;
}

/// Loại mạng theo hợp đồng từ tên kết quả của `connectivity_plus` (`wifi`, `mobile`, `ethernet`, `none`, `vpn`...). Có wifi thì
/// coi là wifi (đường mặc định), rồi tới ethernet, di động.
String callTelemetryNetwork(Iterable<String> kinds) {
  final set = {for (final k in kinds) k.toLowerCase()};
  if (set.contains('wifi')) return 'wifi';
  if (set.contains('ethernet')) return 'ethernet';
  if (set.contains('mobile')) return 'cellular';
  if (set.isEmpty || (set.length == 1 && set.contains('none'))) return set.isEmpty ? 'unknown' : 'none';
  return 'unknown';
}

/// Thân một lần gửi.
Map<String, dynamic> callTelemetryBody({
  required String platform,
  required String appVersion,
  required String network,
  required List<CallTelemetryEvent> events,
}) =>
    {
      'platform': platform,
      'appVersion': appVersion,
      'network': network,
      'events': [for (final e in events.take(kCallTelemetryMaxBatch)) e.toJson()],
    };

/// Mã HTTP nghĩa là máy chủ chưa có đường đo đạc (tắt đo đạc tới khi mở lại app).
bool callTelemetryUnsupported(int? status) => status == 404 || status == 405 || status == 501;

/// Nơi gửi lên máy chủ (nhân viên: REST ERP; khách: REST Connect). Trả mã HTTP, `null` = không tới được máy chủ. Không được ném.
abstract class CallTelemetrySink {
  Future<int?> post(String callId, Map<String, dynamic> body);
}

/// Thông tin chung của mỗi lần gửi.
class CallTelemetryContext {
  const CallTelemetryContext({required this.platform, required this.appVersion, required this.network});

  final String platform;
  final String appVersion;
  final String network;
}

/// Hàng đợi mốc theo cuộc gọi + gửi gom (mỗi lần tối đa [kCallTelemetryMaxBatch] mốc, theo thứ tự). Ghi mốc ([record]) không bao giờ
/// chờ mạng; mốc thường được gom [debounce] rồi gửi, mốc quan trọng ([CallTelemetryStage.urgent]) gửi ngay.
class CallTelemetry {
  CallTelemetry({
    required CallTelemetrySink sink,
    required Future<CallTelemetryContext> Function() context,
    this.debounce = const Duration(milliseconds: 1500),
    DateTime Function()? now,
  })  : _sink = sink,
        _context = context,
        _now = now ?? DateTime.now;

  final CallTelemetrySink _sink;
  final Future<CallTelemetryContext> Function() _context;
  final DateTime Function() _now;
  final Duration debounce;

  final Map<String, List<CallTelemetryEvent>> _pending = {};
  final Map<String, Timer> _timers = {};
  final Map<String, Future<void>> _chains = {};
  bool _disabled = false;
  bool _closed = false;

  /// Máy chủ chưa có đường đo đạc (404): không gửi nữa.
  bool get disabled => _disabled;

  /// Số mốc đang chờ gửi (thử nghiệm).
  int pendingCount(String callId) => _pending[callId]?.length ?? 0;

  /// Ghi một mốc của cuộc [callId]. [at]: giờ xảy ra thật (vd. lúc bấm Nghe trên CallKit, do native ghi), mặc định là bây giờ.
  void record(String callId, String stage, {String? detail, DateTime? at}) {
    if (_disabled || _closed || callId.isEmpty || !CallTelemetryStage.all.contains(stage)) return;
    final list = _pending.putIfAbsent(callId, () => []);
    list.add(CallTelemetryEvent(stage: stage, at: (at ?? _now()).toUtc(), detail: sanitizeCallTelemetryDetail(detail)));
    if (list.length > kCallTelemetryMaxPending) list.removeRange(0, list.length - kCallTelemetryMaxPending);
    if (CallTelemetryStage.urgent.contains(stage) || list.length >= kCallTelemetryMaxBatch) {
      unawaited(flush(callId));
      return;
    }
    _timers[callId] ??= Timer(debounce, () {
      _timers.remove(callId);
      unawaited(flush(callId));
    });
  }

  /// Gửi ngay các mốc đang chờ (của [callId], hoặc mọi cuộc). Không ném, không chờ quá [kCallTelemetryTimeout] mỗi lần gửi.
  Future<void> flush([String? callId]) async {
    final ids = callId != null ? [callId] : _pending.keys.toList();
    final futures = <Future<void>>[];
    for (final id in ids) {
      _timers.remove(id)?.cancel();
      final previous = _chains[id] ?? Future<void>.value();
      final next = previous.then((_) => _sendAll(id)).catchError((Object _) {});
      _chains[id] = next;
      futures.add(next.whenComplete(() {
        if (identical(_chains[id], next)) _chains.remove(id);
      }));
    }
    await Future.wait(futures);
  }

  Future<void> _sendAll(String callId) async {
    while (!_disabled) {
      final list = _pending[callId];
      if (list == null || list.isEmpty) {
        _pending.remove(callId);
        return;
      }
      final batch = list.take(kCallTelemetryMaxBatch).toList();
      list.removeRange(0, batch.length);
      if (list.isEmpty) _pending.remove(callId);
      int? status;
      try {
        final ctx = await _context().timeout(const Duration(seconds: 2));
        final body = callTelemetryBody(platform: ctx.platform, appVersion: ctx.appVersion, network: ctx.network, events: batch);
        status = await _sink.post(callId, body).timeout(kCallTelemetryTimeout, onTimeout: () => null);
      } catch (_) {
        status = null;
      }
      if (callTelemetryUnsupported(status)) {
        _disabled = true;
        _pending.clear();
        for (final t in _timers.values) {
          t.cancel();
        }
        _timers.clear();
        return;
      }
      // Lỗi mạng / máy chủ: bỏ lô này (đo đạc không được dồn ứ hay thử lại mãi), tiếp lô sau nếu có.
    }
  }

  /// Gửi nốt rồi thôi nhận mốc mới (đổi phiên đăng nhập).
  Future<void> close() async {
    await flush();
    _closed = true;
    for (final t in _timers.values) {
      t.cancel();
    }
    _timers.clear();
    _pending.clear();
  }
}
