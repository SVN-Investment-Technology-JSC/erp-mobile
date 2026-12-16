import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_client_helper.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/meeting_api.dart';
import '../domain/meeting_logic.dart';

/// Đường dẫn API họp bằng link. Chốt theo `docs/meeting-link-api.md` của máy chủ; đổi ở đây nếu máy chủ đặt tiền tố khác.
class MeetingEndpoints {
  const MeetingEndpoints._();

  static const String root = '/api/platform/v1/meetings';
  static const String create = root;
  static const String mine = '$root/mine';
  static String byCode(String code) => '$root/by-code/${Uri.encodeComponent(code)}';
  static String delete(String id) => '$root/${Uri.encodeComponent(id)}';
}

/// Cài đặt thật của [MeetingApi] (HTTP, cookie phiên như mọi API khác của app).
class MeetingApiClient implements MeetingApi {
  MeetingApiClient({Dio? dio}) : _dio = dio ?? _createDio();

  final Dio _dio;

  static Dio _createDio() {
    final dio = Dio(BaseOptions(baseUrl: AuthProvider.authBaseUrl, connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(seconds: 15)));
    ApiClientHelper.configureDio(dio);
    return dio;
  }

  MeetingApiException _fail(Object error) {
    if (error is DioException) {
      final status = error.response?.statusCode;
      final body = error.response?.data;
      final message = body is Map ? body['message']?.toString() : null;
      if (status == 404 || status == 403) {
        return MeetingApiException(meetingErrorText('not_found'), code: 'not_found');
      }
      if (status == 429) return MeetingApiException(meetingErrorText('rate_limited'), code: 'rate_limited');
      if (message != null && message.trim().isNotEmpty && status != null && status < 500) {
        return MeetingApiException(message.trim(), code: 'invalid');
      }
    }
    debugPrint('[Meeting] request failed: $error');
    return MeetingApiException(meetingErrorText('unavailable'), code: 'unavailable');
  }

  @override
  Future<MeetingInfo> create({
    required String title,
    DateTime? scheduledAt,
    DateTime? endAt,
    String? description,
    bool allowGuests = false,
    List<String> participantUserIds = const [],
  }) async {
    final invited = participantUserIds.map((e) => e.trim()).where((e) => e.isNotEmpty).toSet().toList();
    try {
      final res = await _dio.post(
        MeetingEndpoints.create,
        data: {
          'title': title.trim(),
          if (scheduledAt != null) 'scheduledAt': scheduledAt.toUtc().toIso8601String(),
          if (scheduledAt != null && endAt != null) 'endAt': endAt.toUtc().toIso8601String(),
          if (invited.isNotEmpty) 'participantUserIds': invited,
          if (description != null && description.trim().isNotEmpty) 'description': description.trim(),
          if (allowGuests) 'allowGuests': true,
        },
      );
      final info = MeetingInfo.tryParse(res.data);
      if (info != null && info.code.isNotEmpty) return info;
    } catch (e) {
      throw _fail(e);
    }
    throw const MeetingApiException('Chưa tạo được cuộc họp, vui lòng thử lại.');
  }

  @override
  Future<List<MeetingInfo>> mine() async {
    try {
      final res = await _dio.get(MeetingEndpoints.mine);
      final data = res.data;
      final raw = data is Map ? (data['items'] ?? data['data'] ?? data['meetings']) : data;
      if (raw is List) return raw.map(MeetingInfo.tryParse).whereType<MeetingInfo>().toList();
    } catch (e) {
      throw _fail(e);
    }
    return const [];
  }

  @override
  Future<MeetingInfo> byCode(String code) async {
    try {
      final res = await _dio.get(MeetingEndpoints.byCode(code));
      final info = MeetingInfo.tryParse(res.data);
      if (info != null) return info;
    } catch (e) {
      throw _fail(e);
    }
    throw MeetingApiException(meetingErrorText('not_found'), code: 'not_found');
  }

  @override
  Future<MeetingInfo> setGuests(String id, bool allowGuests) async {
    try {
      final res = await _dio.patch(MeetingEndpoints.delete(id), data: {'allowGuests': allowGuests});
      final info = MeetingInfo.tryParse(res.data);
      if (info != null) return info;
    } catch (e) {
      throw _fail(e);
    }
    throw MeetingApiException(meetingErrorText('unavailable'), code: 'unavailable');
  }

  @override
  Future<void> delete(String id) async {
    try {
      await _dio.delete(MeetingEndpoints.delete(id));
    } catch (e) {
      throw _fail(e);
    }
  }
}
