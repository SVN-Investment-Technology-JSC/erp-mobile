import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'chat_service.dart';

/// Một lần CHIA SẺ VỊ TRÍ TRỰC TIẾP của mình đang chạy.
class LiveShare {
  const LiveShare({required this.conversationId, required this.messageId, required this.liveUntil});

  final String conversationId;
  final String messageId;
  final DateTime liveUntil;

  Map<String, Object> toJson() => {'conversationId': conversationId, 'messageId': messageId, 'liveUntil': liveUntil.toUtc().toIso8601String()};

  static LiveShare? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final until = DateTime.tryParse('${raw['liveUntil']}');
    final c = raw['conversationId'];
    final m = raw['messageId'];
    if (until == null || c is! String || m is! String || c.isEmpty || m.isEmpty) return null;
    return LiveShare(conversationId: c, messageId: m, liveUntil: until);
  }
}

enum LiveStopReason { user, expired, endedByServer, permissionDenied, gone }

class LiveShareEvent {
  const LiveShareEvent.started(this.share) : stopReason = null, error = null;
  const LiveShareEvent.stopped(this.share, LiveStopReason reason) : stopReason = reason, error = null;
  const LiveShareEvent.failed(this.share, String message) : stopReason = null, error = message;

  final LiveShare share;
  final LiveStopReason? stopReason;
  final String? error;
}

/// Điểm vị trí thiết bị.
class LiveFix {
  const LiveFix(this.lat, this.lng, this.accuracy);

  final double lat;
  final double lng;
  final double? accuracy;
}

/// Nguồn vị trí thiết bị (tách ra để thử nghiệm bằng bản giả).
abstract class LivePositionSource {
  /// Luồng vị trí liên tục; báo [LocationPermissionError] khi thiếu quyền, lỗi khác thì lỗi thường.
  Stream<LiveFix> watch();
}

class LocationPermissionError implements Exception {
  const LocationPermissionError();
}

class GeolocatorPositionSource implements LivePositionSource {
  const GeolocatorPositionSource();

  @override
  Stream<LiveFix> watch() async* {
    if (!await Geolocator.isLocationServiceEnabled()) throw StateError('Dịch vụ vị trí đang tắt.');
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) throw const LocationPermissionError();
    yield* Geolocator.getPositionStream(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 5),
    ).map((p) => LiveFix(p.latitude, p.longitude, p.accuracy));
  }
}

/// Cổng gọi máy chủ cho chia sẻ trực tiếp (bản giả khi thử nghiệm).
abstract class LiveLocationApi {
  /// `true` còn chia sẻ, `false` hết hạn/đã dừng, `null` lỗi mạng (thử lại ở nhịp sau); ném [LocationGone] khi tin không còn / mất quyền.
  Future<bool?> update(String conversationId, String messageId, LiveFix fix);

  Future<void> stop(String conversationId, String messageId);
}

class ChatLiveLocationApi implements LiveLocationApi {
  const ChatLiveLocationApi();

  @override
  Future<bool?> update(String conversationId, String messageId, LiveFix fix) =>
      ChatService().updateLiveLocation(conversationId, messageId, lat: fix.lat, lng: fix.lng, accuracy: fix.accuracy);

  @override
  Future<void> stop(String conversationId, String messageId) async {
    await ChatService().stopLiveLocation(conversationId, messageId);
  }
}

/// Giữ các lần chia sẻ vị trí trực tiếp của mình: theo dõi vị trí thiết bị và gửi lên máy chủ mỗi 15 giây cho tới khi hết hạn hoặc bấm dừng.
/// Ghi vào bộ nhớ để tiếp tục khi mở lại app. LƯU Ý: chỉ gửi khi app đang chạy (trước nền); app bị hệ điều hành dừng ở nền thì vị trí đứng lại
/// ở lần gửi cuối cho tới khi mở lại app (chạy nền liên tục cần dịch vụ nền riêng của hệ điều hành).
class LiveLocationService {
  LiveLocationService({
    LiveLocationApi api = const ChatLiveLocationApi(),
    LivePositionSource source = const GeolocatorPositionSource(),
    DateTime Function()? now,
    Future<SharedPreferences> Function()? prefs,
    this.sendEvery = const Duration(seconds: 15),
  }) : _api = api,
       _source = source,
       _now = now ?? DateTime.now,
       _prefs = prefs ?? SharedPreferences.getInstance;

  static final LiveLocationService instance = LiveLocationService();

  static const String storageKey = 'ep_chat_live_locations';

  final LiveLocationApi _api;
  final LivePositionSource _source;
  final DateTime Function() _now;
  final Future<SharedPreferences> Function() _prefs;
  final Duration sendEvery;

  final Map<String, _Active> _active = {};
  final StreamController<LiveShareEvent> _events = StreamController<LiveShareEvent>.broadcast();

  Stream<LiveShareEvent> get events => _events.stream;

  List<LiveShare> get shares => [for (final a in _active.values) a.share];

  bool isSharing(String messageId) => _active.containsKey(messageId);

  /// Bắt đầu theo dõi và gửi vị trí cho một lần chia sẻ; đã hết hạn thì không làm gì (`false`).
  bool start(LiveShare share) {
    if (_active.containsKey(share.messageId)) return true;
    if (!share.liveUntil.isAfter(_now())) return false;
    final entry = _Active(share);
    entry.sub = _source.watch().listen(
      (fix) {
        entry.last = fix;
        // Vị trí đầu tiên gửi ngay; sau đó theo nhịp của bộ hẹn giờ.
        if (entry.lastSentAt == null) unawaited(_push(entry));
      },
      onError: (Object error) {
        if (error is LocationPermissionError) {
          _finish(entry, LiveStopReason.permissionDenied);
        } else {
          _events.add(LiveShareEvent.failed(share, 'Chưa lấy được vị trí của bạn. Hãy kiểm tra GPS và quyền vị trí.'));
        }
      },
    );
    entry.timer = Timer.periodic(sendEvery, (_) {
      if (!_active.containsKey(share.messageId)) return;
      if (!share.liveUntil.isAfter(_now())) {
        _finish(entry, LiveStopReason.expired);
        return;
      }
      if (entry.last != null) unawaited(_push(entry));
    });
    _active[share.messageId] = entry;
    unawaited(_persist());
    _events.add(LiveShareEvent.started(share));
    return true;
  }

  Future<void> _push(_Active entry) async {
    final fix = entry.last;
    if (fix == null || !_active.containsKey(entry.share.messageId)) return;
    entry.lastSentAt = _now();
    try {
      final live = await _api.update(entry.share.conversationId, entry.share.messageId, fix);
      if (live == false) _finish(entry, LiveStopReason.endedByServer);
    } on LocationGone {
      _finish(entry, LiveStopReason.gone);
    } catch (e) {
      debugPrint('[LiveLocation] update failed: $e');
    }
  }

  /// Người dùng bấm dừng: báo máy chủ rồi thôi theo dõi.
  Future<void> stop(String messageId) async {
    final entry = _active[messageId];
    if (entry == null) return;
    final share = entry.share;
    _finish(entry, LiveStopReason.user);
    try {
      await _api.stop(share.conversationId, share.messageId);
    } catch (_) {
      // Hết hạn tự dừng ở máy chủ.
    }
  }

  void _finish(_Active entry, LiveStopReason reason) {
    if (_active.remove(entry.share.messageId) == null) return;
    entry.timer?.cancel();
    unawaited(entry.sub?.cancel());
    unawaited(_persist());
    _events.add(LiveShareEvent.stopped(entry.share, reason));
  }

  /// Dừng mọi lần chia sẻ (đăng xuất). Không báo máy chủ: hết hạn sẽ tự dừng.
  void dispose() {
    for (final entry in List<_Active>.of(_active.values)) {
      _finish(entry, LiveStopReason.user);
    }
  }

  Future<void> _persist() async {
    try {
      final prefs = await _prefs();
      await prefs.setString(storageKey, jsonEncode([for (final s in shares) s.toJson()]));
    } catch (e) {
      debugPrint('[LiveLocation] persist failed: $e');
    }
  }

  /// Nối lại các lần chia sẻ còn hạn đã lưu (mở lại app).
  Future<void> resume() async {
    try {
      final prefs = await _prefs();
      final raw = prefs.getString(storageKey);
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return;
      for (final item in decoded) {
        final share = LiveShare.tryParse(item);
        if (share != null) start(share);
      }
      await _persist();
    } catch (e) {
      debugPrint('[LiveLocation] resume failed: $e');
    }
  }
}

class _Active {
  _Active(this.share);

  final LiveShare share;
  StreamSubscription<LiveFix>? sub;
  Timer? timer;
  LiveFix? last;
  DateTime? lastSentAt;
}
