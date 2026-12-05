import 'call_models.dart';

/// Cổng nói chuyện với máy chủ cho cuộc gọi (giống `CallApi` của web; tách ra để thử nghiệm dùng bản giả).
abstract class CallApi {
  Future<CallAck> invite(String conversationId, CallMedia media);
  Future<CallAck> accept(String callId);
  Future<CallAck> decline(String callId);
  Future<CallAck> end(String callId, {bool all = false});
  Future<CallAck> add(String callId, List<String> userIds);

  /// [action]: `mute`, `kick`, `make-host`.
  Future<CallAck> moderate(String callId, String userId, String action);
  Future<CallAck> heartbeat(String callId);

  /// Ném [CallApiException] (câu tiếng Việt) nếu không lấy được thẻ.
  Future<CallTokenResponse> token(String callId);
  Future<CallConfig?> config();

  /// Cuộc gọi đang đổ chuông cho mình (`GET /calls/ringing`) để nhặt cuộc đã lỡ `call.incoming`. Lỗi / máy chủ chưa có
  /// endpoint (404) thì rỗng, không ném.
  Future<List<CallIncoming>> ringing() async => const [];
}

class CallApiException implements Exception {
  const CallApiException(this.message);
  final String message;

  @override
  String toString() => message;
}
