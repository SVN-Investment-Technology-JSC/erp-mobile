import 'dart:math' as math;
import 'package:geolocator/geolocator.dart';
import '../device_location_service.dart';

/// Giao diện trừu tượng cung cấp vị trí thiết bị (tách biệt Real GPS và Mock GPS).
abstract class LocationProvider {
  const LocationProvider();

  Future<DeviceLocationFix> getFix({bool requestPermission = true});
}

/// Triển khai đọc GPS thật từ phần cứng thiết bị qua Geolocator.
class RealLocationProvider extends LocationProvider {
  const RealLocationProvider();

  @override
  Future<DeviceLocationFix> getFix({bool requestPermission = true}) async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        return const DeviceLocationFix.failure(DeviceLocationStatus.serviceDisabled);
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied && requestPermission) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.deniedForever) {
        return const DeviceLocationFix.failure(DeviceLocationStatus.permissionDeniedForever);
      }
      if (permission == LocationPermission.denied) {
        return const DeviceLocationFix.failure(DeviceLocationStatus.permissionDenied);
      }
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.best,
          timeLimit: Duration(seconds: 15),
        ),
      );
      return DeviceLocationFix.ok(
        latitude: pos.latitude,
        longitude: pos.longitude,
        accuracy: pos.accuracy,
        at: DateTime.now(),
        isSimulated: false,
      );
    } catch (_) {
      return const DeviceLocationFix.failure(DeviceLocationStatus.failed);
    }
  }
}

/// Triển khai GPS mô phỏng phục vụ kiểm thử tọa độ & khoảng cách trong Developer Toolkit.
/// (Chấm công thật trên Production vẫn luôn dùng `RealLocationProvider` tại `DeviceLocationService.getFix()`.)
class MockLocationProvider extends LocationProvider {
  final double latitude;
  final double longitude;
  final double accuracy;

  const MockLocationProvider({
    required this.latitude,
    required this.longitude,
    this.accuracy = 5.0,
  });

  @override
  Future<DeviceLocationFix> getFix({bool requestPermission = true}) async {
    return DeviceLocationFix.ok(
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      at: DateTime.now(),
      isSimulated: true,
    );
  }
}

/// Tính khoảng cách Haversine (mét) giữa 2 tọa độ GPS.
double haversineDistanceMeters({
  required double lat1,
  required double lon1,
  required double lat2,
  required double lon2,
}) {
  const double earthRadiusM = 6371000.0;
  final dLat = _degToRad(lat2 - lat1);
  final dLon = _degToRad(lon2 - lon1);
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(_degToRad(lat1)) * math.cos(_degToRad(lat2)) * math.sin(dLon / 2) * math.sin(dLon / 2);
  final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
  return earthRadiusM * c;
}

double _degToRad(double deg) => deg * (math.pi / 180.0);
