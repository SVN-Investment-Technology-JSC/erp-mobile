import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/notification_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';

class NotificationService {
  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 8),
    receiveTimeout: const Duration(seconds: 15),
  ));

  NotificationService() {
    ApiClientHelper.configureDio(_dio);
  }

  // 1. Get Notification List
  Future<List<NotificationRecord>> getNotifications({
    String? cursor,
    int? limit,
    bool? unread,
    NotificationModule? module,
    String? category,
    String? query,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (cursor != null && cursor.isNotEmpty) queryParams['cursor'] = cursor;
      if (limit != null) queryParams['limit'] = limit;
      if (unread != null) queryParams['unread'] = unread;
      if (module != null) queryParams['module'] = module.name;
      if (category != null && category.isNotEmpty) queryParams['category'] = category;
      if (query != null && query.trim().isNotEmpty) queryParams['query'] = query.trim();

      final response = await _dio.get(
        '/realtime/v1/notifications',
        queryParameters: queryParams,
      );

      if (response.statusCode == 200 && response.data != null) {
        dynamic raw = response.data;
        if (raw is Map) {
          raw = raw['items'] ?? raw['data'] ?? raw;
        }
        if (raw is List) {
          return raw
              .whereType<Map<String, dynamic>>()
              .map((item) => NotificationRecord.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[NotificationService] getNotifications error: $e');
    }
    return [];
  }

  // 1.1. Get Notification Groups (GET /realtime/v1/notifications/groups — 1:1 Web)
  Future<List<NotificationGroup>> getGroups() async {
    try {
      final response = await _dio.get('/realtime/v1/notifications/groups');
      if (response.statusCode == 200 && response.data != null) {
        dynamic raw = response.data;
        if (raw is Map) {
          raw = raw['items'] ?? raw['data'] ?? raw['groups'] ?? raw;
        }
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((item) => NotificationGroup.fromJson(Map<String, dynamic>.from(item)))
              .where((g) => g.category.isNotEmpty)
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[NotificationService] getGroups error: $e');
    }
    return [];
  }

  // 2. Get Notification Summary (Unread count)
  Future<NotificationSummary> getSummary() async {
    try {
      final response = await _dio.get('/realtime/v1/summary');
      if (response.statusCode == 200 && response.data != null) {
        dynamic raw = response.data;
        if (raw is Map) {
          raw = raw['data'] ?? raw;
          if (raw is Map<String, dynamic>) {
            return NotificationSummary.fromJson(raw);
          } else if (raw is Map) {
            return NotificationSummary.fromJson(Map<String, dynamic>.from(raw));
          }
        }
      }
    } catch (e) {
      debugPrint('[NotificationService] getSummary error: $e');
    }
    return NotificationSummary(unreadCount: 0, lastSequence: 0);
  }

  // 3. Mark single notification as read / unread
  Future<bool> setRead(String id, bool read) async {
    try {
      final response = await _dio.patch(
        '/realtime/v1/notifications/$id',
        data: {'read': read},
      );
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('[NotificationService] setRead error: $e');
      return false;
    }
  }

  // 4. Mark all notifications as read
  Future<bool> readAll() async {
    try {
      final response = await _dio.post('/realtime/v1/notifications/read-all');
      return response.statusCode == 200 || response.statusCode == 201 || response.statusCode == 204;
    } catch (e) {
      debugPrint('[NotificationService] readAll error: $e');
      return false;
    }
  }

  // 5. Get Notification Preferences
  Future<List<NotificationPreference>> getPreferences() async {
    try {
      final response = await _dio.get('/realtime/v1/preferences');
      if (response.statusCode == 200 && response.data != null) {
        dynamic raw = response.data;
        if (raw is Map) {
          raw = raw['data'] ?? raw['preferences'] ?? raw['items'] ?? raw;
        }
        if (raw is List) {
          return raw
              .whereType<Map<String, dynamic>>()
              .map((item) => NotificationPreference.fromJson(item))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[NotificationService] getPreferences error: $e');
    }
    return [];
  }

  // 6. Update Notification Preferences
  Future<bool> setPreferences(List<NotificationPreference> preferences) async {
    try {
      final response = await _dio.put(
        '/realtime/v1/preferences',
        data: {
          'preferences': preferences.map((p) => p.toJson()).toList(),
        },
      );
      return response.statusCode == 200 || response.statusCode == 204;
    } catch (e) {
      debugPrint('[NotificationService] setPreferences error: $e');
      return false;
    }
  }
}
