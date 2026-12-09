import 'package:dio/dio.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_environment.dart';
import '../../../core/location/device_location_service.dart';
import '../../../core/utils/error_handler.dart';
import '../../attendance/data/services/hrm_attendance_service.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'dev_toolkit_controller.dart';

/// Cầu nối nhận lệnh bấm nút Chấm công vào / ra từ Apple Watch qua
/// `WatchConnectivity` (`ep_watch/dev_punch`) và chạy đúng luồng
/// `Check-in thật (API)` / `Check-out thật (API)` theo cấu hình GPS/Mock đang bật trên điện thoại.
class DevWatchBridge {
  DevWatchBridge._();
  static final DevWatchBridge instance = DevWatchBridge._();

  static const MethodChannel _channel = MethodChannel('ep_watch/dev_punch');

  bool _initialized = false;
  bool _busy = false;

  void init() {
    if (_initialized) return;
    _initialized = true;
    _channel.setMethodCallHandler(_handleCall);
  }

  Future<dynamic> _handleCall(MethodCall call) async {
    if (call.method != 'punch') return null;
    final args = call.arguments is Map ? Map<String, dynamic>.from(call.arguments as Map) : const <String, dynamic>{};
    final action = (args['action'] ?? '').toString().trim();
    if (action != 'checkIn' && action != 'checkOut') {
      return {'ok': false, 'message': 'Lệnh không hợp lệ.'};
    }
    return _executePunch(isCheckIn: action == 'checkIn');
  }

  Future<Map<String, dynamic>> _executePunch({required bool isCheckIn}) async {
    if (_busy) {
      return {'ok': false, 'message': 'Đang xử lý lượt trước...'};
    }

    final auth = AuthProvider.instance;
    if (auth == null || !auth.isLoggedIn) {
      return {'ok': false, 'message': 'Hãy đăng nhập trên iPhone trước.'};
    }

    _busy = true;
    final dev = DevToolkitController.instance;
    final attendance = HrmAttendanceService();
    final actionLabel = isCheckIn ? 'WATCH CHECK-IN' : 'WATCH CHECK-OUT';

    try {
      await dev.loadPersistedMockState();
      final ctx = await attendance.getAttendanceContext();
      final fix = await DeviceLocationService.getToolkitTestFix(requestPermission: true);

      if (!fix.isOk && (ctx?.requireGps ?? true)) {
        final msg = 'Không đọc được GPS (${fix.status.name}).';
        dev.log('ERROR', '[$actionLabel] $msg');
        return {'ok': false, 'message': msg};
      }

      final record = isCheckIn
          ? await attendance.checkIn(
              employeeId: ctx?.employeeId,
              latitude: fix.latitude,
              longitude: fix.longitude,
              accuracy: fix.accuracy,
            )
          : await attendance.checkOut(
              employeeId: ctx?.employeeId,
              latitude: fix.latitude,
              longitude: fix.longitude,
              accuracy: fix.accuracy,
            );

      dev.markAttendanceMutated();
      final sourceLabel = fix.isSimulated ? 'MOCK (${AppEnvironment.name.toUpperCase()})' : 'REAL GPS';
      final recordedAt = _shortTime(isCheckIn ? record.firstCheckInAt : record.lastCheckOutAt);
      final doneText = isCheckIn ? 'Đã vào ca' : 'Đã ra ca';
      final timeSuffix = recordedAt.isNotEmpty ? ' $recordedAt' : '';
      dev.log(
        'INFO',
        '[$actionLabel • THÀNH CÔNG] $sourceLabel | '
        '${fix.latitude?.toStringAsFixed(6)}, ${fix.longitude?.toStringAsFixed(6)} | '
        '$doneText$timeSuffix',
      );
      return {
        'ok': true,
        'message': '$doneText$timeSuffix',
        'source': fix.isSimulated ? 'MOCK' : 'GPS',
      };
    } catch (e) {
      final statusCode = e is DioException ? e.response?.statusCode : null;
      final userMsg = ApiErrorHandler.parse(
        e,
        defaultMessage: isCheckIn ? 'Chấm công vào thất bại.' : 'Chấm công ra thất bại.',
      );
      dev.log('ERROR', '[$actionLabel • LỖI${statusCode != null ? ' ($statusCode)' : ''}] $userMsg');
      return {'ok': false, 'message': userMsg};
    } finally {
      _busy = false;
    }
  }

  static String _shortTime(String? raw) {
    if (raw == null || raw.trim().isEmpty) return '';
    final dt = DateTime.tryParse(raw.trim())?.toLocal();
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
