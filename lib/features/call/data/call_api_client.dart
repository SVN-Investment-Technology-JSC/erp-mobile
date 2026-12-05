import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_client_helper.dart';
import '../../../core/realtime/realtime_service.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/call_api.dart';
import '../domain/call_ringing_logic.dart';
import '../domain/call_models.dart';

/// Cài đặt thật của [CallApi] (giống `call-api.ts` của web): tín hiệu đi qua socket realtime dùng chung (emit có ack),
/// cấu hình và thẻ vào phòng qua HTTP `/api/realtime/v1/calls/...` bằng cookie phiên như mọi API khác của app.
class CallApiClient implements CallApi {
  CallApiClient({RealtimeService? realtime, Dio? dio})
      : _realtime = realtime ?? RealtimeService.instance,
        _dio = dio ?? _createDio();

  static const String root = '/api/realtime/v1/calls';

  final RealtimeService _realtime;
  final Dio _dio;

  static Dio _createDio() {
    final dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ));
    ApiClientHelper.configureDio(dio);
    return dio;
  }

  Future<CallAck> _send(String event, Map<String, dynamic> payload) async {
    try {
      return CallAck.parse(await _realtime.request(event, payload));
    } catch (e) {
      debugPrint('[Call] $event failed: $e');
      return CallAck.offline;
    }
  }

  @override
  Future<CallAck> invite(String conversationId, CallMedia media) =>
      _send(kCallInviteEvent, {'conversationId': conversationId, 'media': media.wire});

  @override
  Future<CallAck> accept(String callId) => _send(kCallAcceptEvent, {'callId': callId});

  @override
  Future<CallAck> decline(String callId) => _send(kCallDeclineEvent, {'callId': callId});

  @override
  Future<CallAck> end(String callId, {bool all = false}) =>
      _send(kCallEndEvent, {'callId': callId, if (all) 'all': true});

  @override
  Future<CallAck> add(String callId, List<String> userIds) => _send(kCallAddEvent, {'callId': callId, 'userIds': userIds});

  @override
  Future<CallAck> moderate(String callId, String userId, String action) =>
      _send(kCallModerateEvent, {'callId': callId, 'userId': userId, 'action': action});

  @override
  Future<CallAck> heartbeat(String callId) => _send(kCallHeartbeatEvent, {'callId': callId});

  @override
  Future<CallAck> joinMeeting(String code) async {
    try {
      final res = await _dio.post('/api/realtime/v1/meetings/${Uri.encodeComponent(code)}/join');
      final data = res.data;
      if (data is Map) {
        final body = Map<String, dynamic>.from(data);
        // `{ call: CallState }` hoặc chính CallState; `{ ok:false, error, message }` khi bị từ chối.
        final call = CallState.tryParse(body['call'] ?? body);
        if (call != null) return CallAck.ok(call);
        if (body['ok'] == false) {
          return CallAck.fail(body['error']?.toString() ?? 'unavailable', body['message']?.toString() ?? '');
        }
      }
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final body = e.response?.data;
      final message = body is Map ? body['message']?.toString() ?? '' : '';
      if (status == 404 || status == 403) return CallAck.fail('not_found', message);
      if (status == 410) return CallAck.fail('revoked', message);
      if (status == 409 || status == 429) return CallAck.fail('too_many', message);
      if (message.trim().isNotEmpty && status != null && status < 500) return CallAck.fail('invalid', message);
    } catch (e) {
      debugPrint('[Call] joinMeeting failed: $e');
    }
    return CallAck.offline;
  }

  @override
  Future<CallTokenResponse> token(String callId) async {
    try {
      final res = await _dio.post('$root/${Uri.encodeComponent(callId)}/token');
      final data = res.data;
      if (res.statusCode == 200 && data is Map) {
        final token = CallTokenResponse.fromJson(Map<String, dynamic>.from(data));
        if (token.url.isNotEmpty && token.token.isNotEmpty) return token;
      }
    } on DioException catch (e) {
      final body = e.response?.data;
      final message = body is Map ? body['message'] : null;
      if (message is String && message.trim().isNotEmpty) throw CallApiException(message);
    } catch (e) {
      debugPrint('[Call] token failed: $e');
    }
    throw const CallApiException('Không vào được cuộc gọi, vui lòng thử lại.');
  }

  @override
  Future<CallConfig?> config() async {
    try {
      final res = await _dio.get('$root/config');
      final data = res.data;
      if (res.statusCode == 200 && data is Map) return CallConfig.fromJson(Map<String, dynamic>.from(data));
    } catch (e) {
      debugPrint('[Call] config failed: $e');
    }
    return null;
  }

  @override
  Future<List<CallIncoming>> ringing() async {
    try {
      final res = await _dio.get('$root/ringing');
      if (res.statusCode == 200) return parseRingingResponse(res.data);
    } on DioException catch (e) {
      // 404: máy chủ chưa triển khai endpoint này, lặng lẽ bỏ qua.
      if (e.response?.statusCode != 404) debugPrint('[Call] ringing failed: $e');
    } catch (e) {
      debugPrint('[Call] ringing failed: $e');
    }
    return const [];
  }
}
