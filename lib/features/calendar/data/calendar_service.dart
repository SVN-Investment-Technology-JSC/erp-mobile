import 'package:dio/dio.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../../core/network/api_client_helper.dart';
import '../domain/calendar_models.dart';
import '../domain/calendar_pending.dart';

class CalendarService {
  late final Dio _dio;

  CalendarService() {
    _dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 12),
      receiveTimeout: const Duration(seconds: 20),
    ));
    ApiClientHelper.configureDio(_dio);
  }

  static const String _base = '/api/platform/v1/calendar';

  Map<String, dynamic> _unwrapMap(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      if (raw['data'] is Map) return Map<String, dynamic>.from(raw['data'] as Map);
      return raw;
    }
    return {};
  }

  List<dynamic> _unwrapList(
    dynamic raw, [
    List<String> keys = const ['items', 'events', 'occurrences', 'bookings', 'groups', 'records', 'data'],
  ]) {
    if (raw is List) return raw;
    if (raw is Map) {
      if (raw['data'] is Map) {
        final inner = raw['data'] as Map;
        for (final k in keys) {
          if (inner[k] is List) return inner[k] as List;
        }
      }
      for (final k in keys) {
        if (raw[k] is List) return raw[k] as List;
      }
    }
    return const [];
  }

  Never _rethrowApiError(DioException e) {
    final data = e.response?.data;
    if (data is Map) {
      final code = data['code']?.toString() ?? '';
      final msg = data['message']?.toString() ?? e.message ?? 'Đã xảy ra lỗi';
      if (e.response?.statusCode == 409 && code == 'ROOM_CONFLICT') {
        final rawConflicts = (data['conflicts'] as List?) ?? const [];
        final conflicts = rawConflicts.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
        throw RoomConflictException(msg, conflicts: conflicts);
      }
      if (e.response?.statusCode == 409 && code == 'FLEET_CONFLICT') {
        final rawConflicts = (data['conflicts'] as List?) ?? const [];
        final conflicts = rawConflicts.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList();
        throw FleetConflictException(
          msg,
          resource: data['resource']?.toString() ?? 'vehicle',
          conflicts: conflicts,
        );
      }
      throw Exception(msg);
    }
    throw Exception(e.message ?? 'Không thể kết nối máy chủ Lịch biểu');
  }

  Future<CalendarScope> getScope() async {
    try {
      final res = await _dio.get('$_base/scope');
      return CalendarScope.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarPeopleTree> getPeopleTree() async {
    try {
      final res = await _dio.get('$_base/people-tree');
      return CalendarPeopleTree.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<List<CalendarItem>> getItems({
    required DateTime from,
    required DateTime to,
    List<String>? userIds,
    List<String>? sources,
    List<String>? typeIds,
  }) async {
    try {
      final params = <String, dynamic>{
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        if (userIds != null && userIds.isNotEmpty) 'userIds': userIds.take(200).join(','),
        if (sources != null && sources.isNotEmpty) 'sources': sources.join(','),
        if (typeIds != null && typeIds.isNotEmpty) 'typeIds': typeIds.join(','),
      };
      final res = await _dio.get('$_base/items', queryParameters: params);
      final list = _unwrapList(res.data);
      return list
          .whereType<Map>()
          .map((e) => CalendarItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  /// Đơn nghỉ/công tác chưa duyệt của những người đang xem (khối "Chờ duyệt"); cùng tham số với [getItems], chỉ đọc.
  Future<List<CalendarPendingItem>> getPending({
    required DateTime from,
    required DateTime to,
    List<String>? userIds,
    List<String>? sources,
  }) async {
    try {
      final params = <String, dynamic>{
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        if (userIds != null && userIds.isNotEmpty) 'userIds': userIds.take(200).join(','),
        if (sources != null && sources.isNotEmpty) 'sources': sources.join(','),
      };
      final res = await _dio.get('$_base/pending', queryParameters: params);
      return _unwrapList(res.data)
          .whereType<Map>()
          .map((e) => CalendarPendingItem.tryParse(Map<String, dynamic>.from(e)))
          .whereType<CalendarPendingItem>()
          .toList();
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarEvent> getEvent(String id) async {
    try {
      final res = await _dio.get('$_base/events/$id');
      return CalendarEvent.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarEvent> createEvent(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post('$_base/events', data: payload);
      return CalendarEvent.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarEvent> updateEvent(String id, Map<String, dynamic> payload) async {
    try {
      final res = await _dio.put('$_base/events/$id', data: payload);
      return CalendarEvent.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<void> deleteEvent(String id, {String? occurrenceStart}) async {
    try {
      await _dio.delete(
        '$_base/events/$id',
        queryParameters: occurrenceStart != null && occurrenceStart.isNotEmpty
            ? {'occurrenceStart': occurrenceStart}
            : null,
      );
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<void> respondEvent(String id, String response) async {
    try {
      await _dio.post('$_base/events/$id/respond', data: {'response': response});
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<({List<CalendarRoom> rooms, List<CalendarRoomBooking> bookings})> getRoomBookings({
    required DateTime from,
    required DateTime to,
    List<String>? roomIds,
  }) async {
    try {
      final params = <String, dynamic>{
        'from': from.toUtc().toIso8601String(),
        'to': to.toUtc().toIso8601String(),
        if (roomIds != null && roomIds.isNotEmpty) 'roomIds': roomIds.join(','),
      };
      final res = await _dio.get('$_base/rooms/bookings', queryParameters: params);
      final map = _unwrapMap(res.data);
      final rawRooms = (map['rooms'] ?? map['meetingRooms'] ?? map['meeting_rooms']) as List? ?? const [];
      final rooms = rawRooms
          .whereType<Map>()
          .map((e) => CalendarRoom.fromJson(Map<String, dynamic>.from(e)))
          .where((r) => (r.id.isNotEmpty || r.name.isNotEmpty) && r.active)
          .toList();
      final list = _unwrapList(res.data, const ['bookings', 'items', 'events', 'data']);
      final bookings = list
          .whereType<Map>()
          .map((e) => CalendarRoomBooking.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      return (rooms: rooms, bookings: bookings);
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarSettings> getSettings() async {
    try {
      final res = await _dio.get('$_base/settings');
      return CalendarSettings.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<List<CalendarAttendeeGroup>> getAttendeeGroups() async {
    try {
      final res = await _dio.get('$_base/attendee-groups');
      final list = _unwrapList(res.data, const ['groups', 'items', 'data']);
      return list
          .whereType<Map>()
          .map((e) => CalendarAttendeeGroup.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  // =========================================================================
  // LỊCH ĐIỀU XE (`/api/platform/v1/calendar/fleet...` — Mục 2.2)
  // =========================================================================

  Future<({List<CalendarFleetVehicle> vehicles, List<CalendarFleetDriver> drivers})> getFleet() async {
    try {
      final res = await _dio.get('$_base/fleet');
      final map = _unwrapMap(res.data);
      final vehiclesRaw = (map['vehicles'] as List?) ?? const [];
      final driversRaw = (map['drivers'] as List?) ?? const [];
      return (
        vehicles: vehiclesRaw
            .whereType<Map>()
            .map((e) => CalendarFleetVehicle.fromJson(Map<String, dynamic>.from(e)))
            .where((v) => v.id.isNotEmpty)
            .toList(),
        drivers: driversRaw
            .whereType<Map>()
            .map((e) => CalendarFleetDriver.fromJson(Map<String, dynamic>.from(e)))
            .where((d) => d.id.isNotEmpty)
            .toList(),
      );
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<List<CalendarFleetDispatch>> getFleetDispatches({
    required DateTime from,
    required DateTime to,
    List<String>? vehicleIds,
  }) async {
    try {
      final res = await _dio.get(
        '$_base/fleet/dispatches',
        queryParameters: {
          'from': from.toUtc().toIso8601String(),
          'to': to.toUtc().toIso8601String(),
          if (vehicleIds != null && vehicleIds.isNotEmpty) 'vehicleIds': vehicleIds.join(','),
        },
      );
      final list = _unwrapList(res.data, const ['dispatches', 'items', 'data']);
      return list
          .whereType<Map>()
          .map((e) => CalendarFleetDispatch.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarFleetDispatch> createFleetDispatch(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post('$_base/fleet/dispatches', data: payload);
      return CalendarFleetDispatch.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<List<CalendarFleetDispatch>> createFleetDispatchesBatch(Map<String, dynamic> payload) async {
    try {
      final res = await _dio.post('$_base/fleet/dispatches/batch', data: payload);
      final list = _unwrapList(res.data, const ['dispatches', 'items', 'data']);
      return list
          .whereType<Map>()
          .map((e) => CalendarFleetDispatch.fromJson(Map<String, dynamic>.from(e)))
          .toList();
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<CalendarFleetDispatch> updateFleetDispatch(String id, Map<String, dynamic> payload) async {
    try {
      final res = await _dio.put('$_base/fleet/dispatches/${Uri.encodeComponent(id)}', data: payload);
      return CalendarFleetDispatch.fromJson(_unwrapMap(res.data));
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }

  Future<void> cancelFleetDispatch(String id) async {
    try {
      await _dio.delete('$_base/fleet/dispatches/${Uri.encodeComponent(id)}');
    } on DioException catch (e) {
      _rethrowApiError(e);
    }
  }
}
