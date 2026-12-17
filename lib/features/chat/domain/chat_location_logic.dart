/// Chia sẻ vị trí / hành trình trong chat (cùng quy ước với web `location-model.ts`): phần thuần, không phụ thuộc widget hay mạng nên thử nghiệm được.
/// Bản đồ dựng từ ô CARTO Voyager (dữ liệu OpenStreetMap) (Web Mercator, ô 256 điểm).
library;

import 'dart:math' as math;

const double kTileSize = 256;
const int kMinZoom = 2;
const int kMaxZoom = 18;
const String kTileUrl = 'https://basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';
const String kMapAttribution = '© OpenStreetMap, © CARTO';

/// Thời lượng chia sẻ trực tiếp cho chọn (phút): 15 phút, 1 giờ, 8 giờ.
const List<int> kLiveLocationMinutes = [15, 60, 480];
const int kLocationLabelMax = 120;

class LatLng {
  const LatLng(this.lat, this.lng);

  final double lat;
  final double lng;

  @override
  bool operator ==(Object other) => other is LatLng && other.lat == lat && other.lng == lng;

  @override
  int get hashCode => Object.hash(lat, lng);
}

/// Điểm ảnh trong "thế giới" ở mức phóng [zoom] (0,0 là góc tây-bắc).
({double x, double y}) projectLatLng(LatLng point, int zoom) {
  final scale = kTileSize * math.pow(2, zoom);
  final lat = point.lat.clamp(-85.0511, 85.0511).toDouble();
  final sinLat = math.sin(lat * math.pi / 180);
  return (
    x: (point.lng + 180) / 360 * scale,
    y: (0.5 - math.log((1 + sinLat) / (1 - sinLat)) / (4 * math.pi)) * scale,
  );
}

class MapView {
  const MapView({required this.center, required this.zoom, required this.width, required this.height});

  final LatLng center;
  final int zoom;
  final double width;
  final double height;
}

class PlacedTile {
  const PlacedTile({required this.url, required this.left, required this.top});

  final String url;
  final double left;
  final double top;
}

/// Các ô cần để phủ khung quanh tâm, kèm vị trí (điểm ảnh trong khung). Kinh độ quay vòng theo trục x.
List<PlacedTile> tilesForView(MapView view) {
  final origin = projectLatLng(view.center, view.zoom);
  final left = origin.x - view.width / 2;
  final top = origin.y - view.height / 2;
  final n = math.pow(2, view.zoom).toInt();
  final tiles = <PlacedTile>[];
  for (var tx = (left / kTileSize).floor(); tx <= ((left + view.width) / kTileSize).floor(); tx++) {
    for (var ty = (top / kTileSize).floor(); ty <= ((top + view.height) / kTileSize).floor(); ty++) {
      if (ty < 0 || ty >= n) continue;
      final wrapped = ((tx % n) + n) % n;
      tiles.add(PlacedTile(
        url: kTileUrl.replaceFirst('{z}', '${view.zoom}').replaceFirst('{x}', '$wrapped').replaceFirst('{y}', '$ty'),
        left: (tx * kTileSize - left).roundToDouble(),
        top: (ty * kTileSize - top).roundToDouble(),
      ));
    }
  }
  return tiles;
}

/// Điểm ảnh của một toạ độ trong khung của [view].
({double x, double y}) pixelFor(LatLng point, MapView view) {
  final origin = projectLatLng(view.center, view.zoom);
  final at = projectLatLng(point, view.zoom);
  return (x: at.x - origin.x + view.width / 2, y: at.y - origin.y + view.height / 2);
}

/// Mức phóng lớn nhất mà mọi điểm còn nằm trong khung (chừa [padding] mỗi cạnh); một điểm duy nhất dùng [single].
MapView fitMapView(List<LatLng> points, double width, double height, {double padding = 24, int single = 16}) {
  if (points.isEmpty) return MapView(center: const LatLng(16, 106), zoom: 5, width: width, height: height);
  final lats = points.map((p) => p.lat);
  final lngs = points.map((p) => p.lng);
  final north = lats.reduce(math.max);
  final south = lats.reduce(math.min);
  final east = lngs.reduce(math.max);
  final west = lngs.reduce(math.min);
  final center = LatLng((north + south) / 2, (east + west) / 2);
  if (points.length == 1 || (north == south && east == west)) {
    return MapView(center: center, zoom: single, width: width, height: height);
  }
  for (var zoom = kMaxZoom; zoom >= kMinZoom; zoom--) {
    final nw = projectLatLng(LatLng(north, west), zoom);
    final se = projectLatLng(LatLng(south, east), zoom);
    if (se.x - nw.x <= width - padding * 2 && se.y - nw.y <= height - padding * 2) {
      return MapView(center: center, zoom: zoom, width: width, height: height);
    }
  }
  return MapView(center: center, zoom: kMinZoom, width: width, height: height);
}

/// Làm thưa hành trình về tối đa [max] điểm (giữ điểm đầu và cuối) để vẽ nhanh.
List<T> simplifyPoints<T>(List<T> points, {int max = 400}) {
  if (points.length <= max) return points;
  final step = (points.length - 1) / (max - 1);
  return [for (var i = 0; i < max; i++) points[(i * step).round()]];
}

/// "850 m", "2,4 km", "12 km".
String formatDistance(double meters) {
  if (!meters.isFinite || meters < 0) return '0 m';
  if (meters < 1000) return '${meters.round()} m';
  final km = meters / 1000;
  return km < 10 ? '${km.toStringAsFixed(1).replaceAll('.', ',')} km' : '${km.round()} km';
}

/// "5 phút", "1 giờ 20 phút".
String formatDuration(double seconds) {
  final total = math.max(0, (seconds / 60).round());
  if (total < 1) return 'dưới 1 phút';
  if (total < 60) return '$total phút';
  final hours = total ~/ 60;
  final minutes = total % 60;
  return minutes == 0 ? '$hours giờ' : '$hours giờ $minutes phút';
}

/// "21.02850, 105.85420".
String coordinatesText(LatLng point) => '${point.lat.toStringAsFixed(5)}, ${point.lng.toStringAsFixed(5)}';

String googleMapsLink(LatLng point) => 'https://www.google.com/maps?q=${point.lat.toStringAsFixed(6)},${point.lng.toStringAsFixed(6)}';

/// Chỉ đường từ vị trí hiện tại tới điểm đó.
String directionsLink(LatLng point) =>
    'https://www.google.com/maps/dir/?api=1&destination=${point.lat.toStringAsFixed(6)},${point.lng.toStringAsFixed(6)}';

/// Phần chữ NGƯỜI GỬI tự nhập trong tin vị trí: `body` của máy chủ là chữ người gửi + hai dòng dự phòng cho bản app cũ.
String typedTextOfLocationMessage(String body) {
  final lines = body.split('\n');
  return lines.length <= 2 ? '' : lines.sublist(0, lines.length - 2).join('\n').trim();
}

/// Lời báo theo tình trạng cấp quyền / dịch vụ vị trí.
String locationFailureText(String status) {
  switch (status) {
    case 'serviceDisabled':
      return 'GPS đang tắt. Hãy bật dịch vụ vị trí rồi thử lại.';
    case 'permissionDenied':
      return 'Bạn chưa cho phép truy cập vị trí. Hãy cấp quyền vị trí cho ứng dụng.';
    case 'permissionDeniedForever':
      return 'Quyền vị trí đã bị tắt hẳn. Hãy vào Cài đặt của điện thoại, bật quyền vị trí cho ứng dụng.';
    default:
      return 'Chưa xác định được vị trí của bạn. Hãy bật GPS / Wi-Fi và thử lại.';
  }
}

/// Đường ảnh bản đồ kiểu Google của một tin vị trí (qua máy chủ ERP; khoá Google nằm ở máy chủ). [version] đổi theo mỗi lần vị trí cập nhật.
String messageMapPath(String conversationId, String messageId, double width, double height, String version, {int scale = 1}) {
  final query = Uri(queryParameters: {'w': '${width.round()}', 'h': '${height.round()}', 'scale': '$scale', 'v': version}).query;
  return '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/map?$query';
}

/// Đường ảnh bản đồ kiểu Google quanh một toạ độ (xem trước ở hộp chia sẻ vị trí).
String pointMapPath(LatLng point, int zoom, double width, double height, {int scale = 1}) {
  final query = Uri(queryParameters: {'lat': '${point.lat}', 'lng': '${point.lng}', 'zoom': '$zoom', 'w': '${width.round()}', 'h': '${height.round()}', 'scale': '$scale'}).query;
  return '/api/platform/v1/chat/static-map?$query';
}
