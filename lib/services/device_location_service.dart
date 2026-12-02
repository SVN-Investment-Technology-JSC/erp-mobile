import '../core/config/app_environment.dart';
import '../features/dev_tools/data/dev_toolkit_controller.dart';
import 'location/location_provider.dart';

enum DeviceLocationStatus { ok, serviceDisabled, permissionDenied, permissionDeniedForever, failed }

class DeviceLocationFix {
  final DeviceLocationStatus status;
  final double? latitude;
  final double? longitude;
  final double? accuracy;
  final DateTime? at;
  final bool isSimulated;

  const DeviceLocationFix.failure(this.status)
      : latitude = null,
        longitude = null,
        accuracy = null,
        at = null,
        isSimulated = false;

  const DeviceLocationFix.ok({
    required double this.latitude,
    required double this.longitude,
    required double this.accuracy,
    required DateTime this.at,
    this.isSimulated = false,
  }) : status = DeviceLocationStatus.ok;

  bool get isOk => status == DeviceLocationStatus.ok;
}

/// Điều phối lấy vị trí thiết bị qua `LocationProvider`.
/// - Luồng chấm công Production (`AppEnvironment.isPointingToProduction == true`) LUÔN dùng `RealLocationProvider` (GPS thật).
/// - Chỉ dùng `MockLocationProvider` cho chấm công khi trỏ tới server Dev/Staging (`AppEnvironment.allowsLiveMockGps`),
///   đúng tài khoản Developer (`DevToolkitAccess.canAccess()`), Developer Mode đang bật và Mock GPS đang bật.
/// - Luồng kiểm thử tọa độ trong Developer Toolkit (`getToolkitTestFix`) hoạt động trên mọi bản build (kể cả Release)
///   để kiểm tra khoảng cách và Dry-run mà không ghi dữ liệu chấm công giả vào Production.
class DeviceLocationService {
  static const LocationProvider _realProvider = RealLocationProvider();

  static LocationProvider _resolvePunchProvider() {
    if (AppEnvironment.allowsLiveMockGps &&
        DevToolkitAccess.canAccess() &&
        DevToolkitController.instance.mockGpsEnabled) {
      final dev = DevToolkitController.instance;
      return MockLocationProvider(
        latitude: dev.mockLat,
        longitude: dev.mockLng,
        accuracy: dev.mockAccuracy,
      );
    }
    return _realProvider;
  }

  /// Lấy vị trí cho luồng chấm công thực tế (Production luôn dùng GPS thật).
  static Future<DeviceLocationFix> getFix({bool requestPermission = true}) {
    return _resolvePunchProvider().getFix(requestPermission: requestPermission);
  }

  /// Lấy vị trí cho luồng kiểm thử/mô phỏng bên trong Developer Toolkit (hoạt động cả trên Release).
  static Future<DeviceLocationFix> getToolkitTestFix({bool requestPermission = true}) {
    if (DevToolkitAccess.canAccess() && DevToolkitController.instance.mockGpsEnabled) {
      final dev = DevToolkitController.instance;
      return MockLocationProvider(
        latitude: dev.mockLat,
        longitude: dev.mockLng,
        accuracy: dev.mockAccuracy,
      ).getFix(requestPermission: requestPermission);
    }
    return _realProvider.getFix(requestPermission: requestPermission);
  }

  /// Luôn đọc GPS thật từ phần cứng (dùng để hiển thị đối chiếu trong Developer Toolkit).
  static Future<DeviceLocationFix> getRealFix({bool requestPermission = true}) {
    return _realProvider.getFix(requestPermission: requestPermission);
  }
}
