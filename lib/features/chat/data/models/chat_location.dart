import '../../domain/chat_location_logic.dart';

/// Vị trí đính kèm một tin chat (tin vẫn là `kind: text`; máy chủ trả khối `location`, xem web `ChatLocationMeta`).
/// Chia sẻ trực tiếp: [live] là cờ máy chủ tính lúc trả tin; dùng [isLiveAt] để tính lại theo giờ hiện tại (đồng hồ chạy tiếp).
class ChatLocation {
  const ChatLocation({
    required this.lat,
    required this.lng,
    this.accuracy,
    this.label,
    required this.startedAt,
    required this.updatedAt,
    this.liveUntil,
    this.endedAt,
    this.live = false,
    this.distanceMeters = 0,
  });

  final double lat;
  final double lng;
  final double? accuracy;
  final String? label;
  final DateTime startedAt;
  final DateTime updatedAt;

  /// Hạn chia sẻ trực tiếp; null = vị trí tĩnh (gửi một lần).
  final DateTime? liveUntil;
  final DateTime? endedAt;
  final bool live;
  final double distanceMeters;

  LatLng get point => LatLng(lat, lng);

  /// Chia sẻ trực tiếp (có hạn), dù còn hay hết.
  bool get isLiveShare => liveUntil != null;

  /// Còn đang chia sẻ ở thời điểm [now]: còn hạn và chưa dừng.
  bool isLiveAt(DateTime now) => liveUntil != null && endedAt == null && liveUntil!.isAfter(now);

  /// Dòng trạng thái của thẻ.
  String statusAt(DateTime now) {
    if (liveUntil == null) return 'Vị trí đã gửi';
    if (endedAt != null) return 'Đã dừng chia sẻ trực tiếp';
    if (!isLiveAt(now)) return 'Đã hết thời gian chia sẻ trực tiếp';
    return 'Đang chia sẻ trực tiếp, còn ${formatDuration(liveUntil!.difference(now).inSeconds.toDouble())}';
  }

  static DateTime? _date(Object? raw) => raw is String && raw.isNotEmpty ? DateTime.tryParse(raw)?.toLocal() : null;

  static ChatLocation? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final lat = raw['lat'];
    final lng = raw['lng'];
    if (lat is! num || lng is! num) return null;
    final started = _date(raw['startedAt']) ?? DateTime.now();
    return ChatLocation(
      lat: lat.toDouble(),
      lng: lng.toDouble(),
      accuracy: raw['accuracy'] is num ? (raw['accuracy'] as num).toDouble() : null,
      label: (raw['label']?.toString().trim().isNotEmpty ?? false) ? raw['label'].toString().trim() : null,
      startedAt: started,
      updatedAt: _date(raw['updatedAt']) ?? started,
      liveUntil: _date(raw['liveUntil']),
      endedAt: _date(raw['endedAt']),
      live: raw['live'] == true,
      distanceMeters: raw['distanceMeters'] is num ? (raw['distanceMeters'] as num).toDouble() : 0,
    );
  }
}

/// Một điểm của hành trình.
class ChatLocationPoint {
  const ChatLocationPoint({required this.lat, required this.lng, required this.at});

  final double lat;
  final double lng;
  final DateTime at;

  LatLng get point => LatLng(lat, lng);
}

class ChatLocationTrail {
  const ChatLocationTrail({required this.points, required this.location});

  final List<ChatLocationPoint> points;
  final ChatLocation location;
}
