import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';

/// Một địa điểm mô phỏng đã lưu trong lịch sử (tối đa 5 địa điểm).
class DevMockLocationItem {
  final String label;
  final double latitude;
  final double longitude;

  const DevMockLocationItem({
    required this.label,
    required this.latitude,
    required this.longitude,
  });

  Map<String, dynamic> toJson() => {
        'label': label,
        'latitude': latitude,
        'longitude': longitude,
      };

  factory DevMockLocationItem.fromJson(Map<String, dynamic> json) {
    final lat = (json['latitude'] as num?)?.toDouble() ?? 0;
    final lng = (json['longitude'] as num?)?.toDouble() ?? 0;
    final rawLabel = (json['label'] ?? '').toString().trim();
    return DevMockLocationItem(
      label: rawLabel.isNotEmpty ? rawLabel : '${lat.toStringAsFixed(6)}, ${lng.toStringAsFixed(6)}',
      latitude: lat,
      longitude: lng,
    );
  }
}

/// Kiểm soát quyền truy cập Developer Toolkit theo nhiều lớp:
/// 1) Phải là bản non-release (`AppEnvironment.isDevToolkitEnabled`)
/// 2) Đã đăng nhập hợp lệ trong `AuthProvider`
/// 3) Email khớp `khoand@savinajsc.com` (không phân biệt hoa/thường)
class DevToolkitAccess {
  DevToolkitAccess._();

  static const String _allowedEmail = 'khoand@savinajsc.com';

  static bool canAccess([AuthProvider? auth]) {
    if (!AppEnvironment.isDevToolkitEnabled) return false;
    final resolved = auth ?? AuthProvider.instance;
    if (resolved == null || !resolved.isLoggedIn) return false;
    final email = (resolved.email ?? '').trim().toLowerCase();
    if (email.isEmpty) return false;
    return email == _allowedEmail;
  }
}

/// Bản ghi 1 request/response HTTP trong API Inspector (đã che thông tin nhạy cảm).
class DevApiLogEntry {
  final String id;
  final DateTime timestamp;
  final String method;
  final String path;
  final int? statusCode;
  final int durationMs;
  final Map<String, dynamic> requestHeaders;
  final dynamic requestBody;
  final dynamic responseBody;
  final String? errorMessage;

  const DevApiLogEntry({
    required this.id,
    required this.timestamp,
    required this.method,
    required this.path,
    this.statusCode,
    required this.durationMs,
    this.requestHeaders = const {},
    this.requestBody,
    this.responseBody,
    this.errorMessage,
  });

  bool get isError => errorMessage != null || (statusCode != null && statusCode! >= 400);
}

/// Bản ghi log nội bộ của Developer Toolkit.
class DevLogEntry {
  final DateTime timestamp;
  final String level; // INFO | WARN | ERROR
  final String message;

  const DevLogEntry({
    required this.timestamp,
    required this.level,
    required this.message,
  });
}

/// Bộ điều khiển trạng thái Developer Toolkit (singleton, chỉ hoạt động khi `DevToolkitAccess.canAccess()`).
class DevToolkitController extends ChangeNotifier {
  DevToolkitController._() {
    loadPersistedMockState();
  }

  static final DevToolkitController instance = DevToolkitController._();

  static const int _maxApiLogs = 80;
  static const int _maxDevLogs = 120;
  static const int maxMockHistory = 5;

  static const String _prefDevModeKey = 'dev_toolkit_dev_mode_enabled';
  static const String _prefMockGpsEnabledKey = 'dev_toolkit_mock_gps_enabled';
  static const String _prefRememberKey = 'dev_toolkit_remember_mock_gps';
  static const String _prefMockLatKey = 'dev_toolkit_mock_lat';
  static const String _prefMockLngKey = 'dev_toolkit_mock_lng';
  static const String _prefMockHistoryKey = 'dev_toolkit_mock_history';

  bool _devModeEnabled = true;
  bool _mockGpsEnabled = false;
  bool _rememberMockPosition = false;
  bool _persistedLoaded = false;
  double _mockLat = 16.054407;
  double _mockLng = 108.202167;
  double _mockAccuracy = 5.0;
  final List<DevMockLocationItem> _mockHistory = [];

  String _officeName = 'Văn phòng kiểm thử';
  double _officeLat = 16.054407;
  double _officeLng = 108.202167;
  double _officeRadiusMeters = 100.0;

  final List<DevApiLogEntry> _apiLogs = [];
  final List<DevLogEntry> _devLogs = [];
  bool _pendingAttendanceRefresh = false;

  /// Đánh dấu vừa thực hiện thành công 1 lượt Check-in/Check-out thật trong Toolkit
  /// để `AttendanceScreen` chỉ reload đúng lúc khi quay lại (tránh gọi refresh trùng/thừa).
  void markAttendanceMutated() {
    _pendingAttendanceRefresh = true;
  }

  /// Trả `true` đúng 1 lần nếu có lượt chấm công thật thành công cần làm mới trên `AttendanceScreen`.
  bool consumeAttendanceRefresh() {
    if (!_pendingAttendanceRefresh) return false;
    _pendingAttendanceRefresh = false;
    return true;
  }

  bool get devModeEnabled => DevToolkitAccess.canAccess() && _devModeEnabled;
  bool get mockGpsEnabled => devModeEnabled && _mockGpsEnabled;
  bool get rememberMockPosition => _rememberMockPosition;
  double get mockLat => _mockLat;
  double get mockLng => _mockLng;
  double get mockAccuracy => _mockAccuracy;
  List<DevMockLocationItem> get mockHistory => List.unmodifiable(_mockHistory);

  /// Nạp tọa độ đã ghi nhớ & danh sách lịch sử 5 địa điểm từ SharedPreferences.
  Future<void> loadPersistedMockState() async {
    if (_persistedLoaded) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      _devModeEnabled = prefs.getBool(_prefDevModeKey) ?? true;
      _mockGpsEnabled = _devModeEnabled && (prefs.getBool(_prefMockGpsEnabledKey) ?? false);
      _rememberMockPosition = prefs.getBool(_prefRememberKey) ?? false;
      if (_rememberMockPosition) {
        final savedLat = prefs.getDouble(_prefMockLatKey);
        final savedLng = prefs.getDouble(_prefMockLngKey);
        if (savedLat != null && savedLng != null) {
          _mockLat = savedLat;
          _mockLng = savedLng;
        }
      }
      final rawHistory = prefs.getString(_prefMockHistoryKey);
      if (rawHistory != null && rawHistory.isNotEmpty) {
        final decoded = jsonDecode(rawHistory);
        if (decoded is List) {
          _mockHistory
            ..clear()
            ..addAll(
              decoded
                  .whereType<Map>()
                  .map((e) => DevMockLocationItem.fromJson(Map<String, dynamic>.from(e)))
                  .take(maxMockHistory),
            );
        }
      }
      _persistedLoaded = true;
      notifyListeners();
    } catch (_) {
      _persistedLoaded = true;
    }
  }

  Future<void> setRememberMockPosition(bool remember) async {
    if (!DevToolkitAccess.canAccess()) return;
    _rememberMockPosition = remember;
    notifyListeners();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefRememberKey, remember);
      if (remember) {
        await prefs.setDouble(_prefMockLatKey, _mockLat);
        await prefs.setDouble(_prefMockLngKey, _mockLng);
      } else {
        await prefs.remove(_prefMockLatKey);
        await prefs.remove(_prefMockLngKey);
      }
    } catch (_) {}
  }

  Future<void> _persistHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _prefMockHistoryKey,
        jsonEncode(_mockHistory.map((e) => e.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> removeMockHistoryAt(int index) async {
    if (!DevToolkitAccess.canAccess()) return;
    if (index < 0 || index >= _mockHistory.length) return;
    _mockHistory.removeAt(index);
    notifyListeners();
    await _persistHistory();
  }

  String get officeName => _officeName;
  double get officeLat => _officeLat;
  double get officeLng => _officeLng;
  double get officeRadiusMeters => _officeRadiusMeters;

  List<DevApiLogEntry> get apiLogs => List.unmodifiable(_apiLogs);
  List<DevLogEntry> get devLogs => List.unmodifiable(_devLogs);

  /// Bật/tắt Developer Mode (khi tắt sẽ đồng thời vô hiệu hóa Mock GPS & Inspector).
  void setDevModeEnabled(bool enabled) {
    if (!DevToolkitAccess.canAccess()) {
      reset();
      return;
    }
    if (_devModeEnabled == enabled) return;
    _devModeEnabled = enabled;
    if (!enabled) {
      _mockGpsEnabled = false;
    }
    _persistToggleState();
    log('INFO', enabled ? 'Đã bật Developer Mode' : 'Đã tắt Developer Mode');
    notifyListeners();
  }

  /// Bật/tắt chế độ Mock GPS (chỉ có tác dụng khi qua lớp kiểm tra quyền & Developer Mode đang bật).
  void setMockGpsEnabled(bool enabled) {
    if (!DevToolkitAccess.canAccess()) {
      reset();
      return;
    }
    if (enabled && !_devModeEnabled) {
      _devModeEnabled = true;
    }
    if (_mockGpsEnabled == enabled) return;
    _mockGpsEnabled = enabled;
    _persistToggleState();
    log('INFO', enabled ? 'Đã bật Mock GPS ($_mockLat, $_mockLng)' : 'Đã tắt Mock GPS (dùng GPS thật)');
    notifyListeners();
  }

  Future<void> _persistToggleState() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_prefDevModeKey, _devModeEnabled);
      await prefs.setBool(_prefMockGpsEnabledKey, _mockGpsEnabled);
    } catch (_) {}
  }

  /// Cập nhật tọa độ GPS mô phỏng, tùy chọn ghi nhớ qua SharedPreferences và thêm vào lịch sử (tối đa 5 địa điểm).
  Future<void> updateMockPosition({
    required double latitude,
    required double longitude,
    double? accuracy,
    String? label,
    bool addToHistory = true,
  }) async {
    if (!DevToolkitAccess.canAccess()) return;
    _mockLat = latitude;
    _mockLng = longitude;
    if (accuracy != null && accuracy > 0) _mockAccuracy = accuracy;
    if (addToHistory) {
      final key = '${latitude.toStringAsFixed(6)},${longitude.toStringAsFixed(6)}';
      _mockHistory.removeWhere((e) => '${e.latitude.toStringAsFixed(6)},${e.longitude.toStringAsFixed(6)}' == key);
      final cleanLabel = (label ?? '').trim();
      _mockHistory.insert(
        0,
        DevMockLocationItem(
          label: cleanLabel.isNotEmpty ? cleanLabel : '${latitude.toStringAsFixed(6)}, ${longitude.toStringAsFixed(6)}',
          latitude: latitude,
          longitude: longitude,
        ),
      );
      if (_mockHistory.length > maxMockHistory) {
        _mockHistory.removeRange(maxMockHistory, _mockHistory.length);
      }
      await _persistHistory();
    }
    if (_rememberMockPosition) {
      try {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(_prefRememberKey, true);
        await prefs.setDouble(_prefMockLatKey, _mockLat);
        await prefs.setDouble(_prefMockLngKey, _mockLng);
      } catch (_) {}
    }
    log('INFO', 'Cập nhật tọa độ mô phỏng: ${_mockLat.toStringAsFixed(6)}, ${_mockLng.toStringAsFixed(6)}');
    notifyListeners();
  }

  /// Cập nhật tọa độ văn phòng đối chiếu khoảng cách (chỉ lưu cục bộ trong phiên test).
  void updateOfficeConfig({
    required String name,
    required double latitude,
    required double longitude,
    required double radiusMeters,
  }) {
    if (!DevToolkitAccess.canAccess()) return;
    _officeName = name.trim().isEmpty ? 'Văn phòng kiểm thử' : name.trim();
    _officeLat = latitude;
    _officeLng = longitude;
    _officeRadiusMeters = radiusMeters.clamp(1.0, 50000.0);
    log('INFO', 'Cập nhật văn phòng test "$_officeName" (${_officeLat.toStringAsFixed(6)}, ${_officeLng.toStringAsFixed(6)}, R=${_officeRadiusMeters.toStringAsFixed(0)}m)');
    notifyListeners();
  }

  /// Ghi nhận 1 request/response từ ApiClientHelper (tự che header nhạy cảm).
  void recordApiCall(DevApiLogEntry entry) {
    if (!DevToolkitAccess.canAccess()) return;
    _apiLogs.insert(0, entry);
    if (_apiLogs.length > _maxApiLogs) {
      _apiLogs.removeRange(_maxApiLogs, _apiLogs.length);
    }
    notifyListeners();
  }

  void clearApiLogs() {
    if (!DevToolkitAccess.canAccess()) return;
    _apiLogs.clear();
    notifyListeners();
  }

  void log(String level, String message) {
    if (!DevToolkitAccess.canAccess()) return;
    _devLogs.insert(0, DevLogEntry(timestamp: DateTime.now(), level: level, message: message));
    if (_devLogs.length > _maxDevLogs) {
      _devLogs.removeRange(_maxDevLogs, _devLogs.length);
    }
    notifyListeners();
  }

  void clearDevLogs() {
    if (!DevToolkitAccess.canAccess()) return;
    _devLogs.clear();
    notifyListeners();
  }

  /// Che giá trị cookie/token nhạy cảm trước khi lưu vào API Inspector.
  static Map<String, dynamic> sanitizeHeaders(Map<String, dynamic> raw) {
    final result = <String, dynamic>{};
    for (final entry in raw.entries) {
      final keyLower = entry.key.toLowerCase();
      if (keyLower == 'cookie' || keyLower == 'authorization' || keyLower == 'x-csrf-token') {
        result[entry.key] = '***masked***';
      } else {
        result[entry.key] = entry.value?.toString() ?? '';
      }
    }
    return result;
  }

  /// Reset toàn bộ trạng thái Developer Toolkit khi đăng xuất hoặc đổi tài khoản.
  void reset() {
    final hadState = !_devModeEnabled || _mockGpsEnabled || _apiLogs.isNotEmpty || _devLogs.isNotEmpty;
    _devModeEnabled = true;
    _mockGpsEnabled = false;
    _pendingAttendanceRefresh = false;
    _apiLogs.clear();
    _devLogs.clear();
    if (hadState) {
      notifyListeners();
    }
  }
}
