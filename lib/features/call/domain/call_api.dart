import 'call_accept_logic.dart';
import 'call_models.dart';

/// Cổng nói chuyện với máy chủ cho cuộc gọi (giống `CallApi` của web; tách ra để thử nghiệm dùng bản giả).
abstract class CallApi {
  Future<CallAck> invite(String conversationId, CallMedia media);
  Future<CallAck> accept(String callId);

  /// Nhận cuộc gọi qua REST (`POST /calls/:id/accept`): nhận + thẻ vào phòng trong một lượt, KHÔNG cần socket (app vừa thức
  /// dậy từ CallKit/thông báo). Máy chủ cũ (404) → [CallAcceptResult.unsupported] để lùi về [accept] qua socket.
  Future<CallAcceptResult> acceptWithToken(String callId) async => const CallAcceptResult.unsupported();
  Future<CallAck> decline(String callId);
  Future<CallAck> end(String callId, {bool all = false});
  Future<CallAck> add(String callId, List<String> userIds);

  /// "👥 Thêm người" của cuộc gọi ERP Connect (đợt 23/12): mời nhân viên [userIds] và/hoặc khách của hội thoại [customerIds]. Mặc định chỉ
  /// mời được nhân viên (cuộc gọi nội bộ); máy khách nhân viên gửi `call.add {customerIds}`, máy khách của khách gọi REST `calls/:id/add`.
  Future<CallAck> addPeople(String callId, {List<String> userIds = const [], List<String> customerIds = const []}) async {
    if (customerIds.isNotEmpty) return const CallAck.fail('not_supported', 'Cuộc gọi này không mời khách được.');
    return add(callId, userIds);
  }

  /// [action]: `mute`, `kick`, `make-host`.
  Future<CallAck> moderate(String callId, String userId, String action);
  Future<CallAck> heartbeat(String callId);

  /// Vào phòng họp bằng link (socket `meeting.join {code}`): máy chủ tạo phòng nếu chưa có và đưa mình vào luôn (không đổ
  /// chuông). Ack lỗi: `not_found`, `forbidden` (bị chủ phòng mời ra), `too_many`, `busy`, `rate_limited`, `unavailable`,
  /// `not_supported`.
  Future<CallAck> joinMeeting(String code) async => CallAck.offline;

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
