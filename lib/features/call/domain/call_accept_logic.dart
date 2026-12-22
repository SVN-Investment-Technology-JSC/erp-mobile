/// Logic thuần (không phụ thuộc Flutter/Dio) của đường NHẬN cuộc gọi nhanh qua REST và vài luật thiết bị trong cuộc gọi.
///
/// Hợp đồng máy chủ (`POST /api/realtime/v1/calls/:callId/accept`, dùng chung web/mobile/trợ lý):
/// - HTTP 200 `{ ok: true, call: CallState, token: CallTokenResponse }` — nhận + thẻ vào phòng trong MỘT lượt, không cần socket.
/// - HTTP 200 `{ ok: false, error, message }` — lỗi nghiệp vụ (ended, not_found, forbidden, busy...).
/// - 404: máy chủ cũ chưa có route → lùi về đường socket `call.accept` + `POST /token`.
/// `POST .../decline` → `{ ok: true }` hoặc `{ ok: false, error, message }`.
library;

import 'call_models.dart';

/// Kết quả gọi REST nhận cuộc gọi.
class CallAcceptResult {
  const CallAcceptResult({required this.ack, this.token});

  /// Máy chủ cũ (404 / 405 / 501): dùng đường socket.
  const CallAcceptResult.unsupported()
      : ack = const CallAck.fail('not_supported', ''),
        token = null;

  /// Không tới được máy chủ (mất mạng, hết giờ, 5xx): có thể thử lại.
  static const CallAcceptResult offline = CallAcceptResult(ack: CallAck.offline);

  final CallAck ack;

  /// Thẻ vào phòng LiveKit đi kèm khi nhận thành công (thiếu thì lấy bằng `POST /token`).
  final CallTokenResponse? token;

  bool get unsupported => !ack.ok && ack.error == 'not_supported' && ack.message.isEmpty;
  bool get retryable => !ack.ok && ack.error == 'unavailable';
}

/// Mã HTTP nghĩa là "máy chủ chưa có route này".
bool callRestRouteMissing(int? status) => status == 404 || status == 405 || status == 501;

/// Mã lỗi: cuộc gọi đã được nhận trên THIẾT BỊ KHÁC của chính mình (máy chủ: chỉ thiết bị nhận đầu tiên thắng, thiết bị sau nhận
/// HTTP 409 không kèm thẻ). Máy này phải rời êm: tắt chuông / CallKit, KHÔNG gửi `end` / `decline` (gửi là giết cả cuộc đang nói
/// ở thiết bị kia).
const String kCallAnsweredElsewhere = 'answered_elsewhere';

/// Đọc phản hồi `POST /calls/:id/accept`. [status] `null` = không có phản hồi (mất mạng, hết giờ).
CallAcceptResult parseCallAcceptResponse({required int? status, Object? body}) {
  if (callRestRouteMissing(status)) return const CallAcceptResult.unsupported();
  if (status == 401 || status == 403) {
    return const CallAcceptResult(ack: CallAck.fail('unauthorized', 'Phiên đăng nhập đã hết hạn. Mở app và đăng nhập lại để nghe cuộc gọi.'));
  }
  // 409: đã được nhận ở thiết bị khác của mình (thân lạ / thiếu mã vẫn coi là vậy — không được thử nhận lại).
  if (status == 409) {
    final map = body is Map ? body : const {};
    final code = (map['error'] ?? map['code'])?.toString().trim();
    final message = map['message']?.toString().trim() ?? '';
    final known = code != null && code.isNotEmpty && code != 'invalid';
    return CallAcceptResult(ack: CallAck.fail(known ? code : kCallAnsweredElsewhere, message));
  }
  if (status == null || status >= 500 || body is! Map) return CallAcceptResult.offline;
  if (status < 200 || status >= 300) {
    final message = body['message']?.toString().trim() ?? '';
    return CallAcceptResult(
      ack: CallAck.fail(
        (body['error'] ?? body['code'])?.toString() ?? 'invalid',
        message.isNotEmpty ? message : 'Chưa nhận được cuộc gọi, vui lòng thử lại.',
      ),
    );
  }
  if (body['ok'] != true) return CallAcceptResult(ack: CallAck.parse(body));
  final call = CallState.tryParse(body['call']);
  if (call == null) return CallAcceptResult.offline;
  final rawToken = body['token'];
  CallTokenResponse? token;
  if (rawToken is Map) {
    final parsed = CallTokenResponse.fromJson(Map<String, dynamic>.from(rawToken));
    if (parsed.url.isNotEmpty && parsed.token.isNotEmpty) token = parsed;
  }
  return CallAcceptResult(ack: CallAck.ok(call), token: token);
}

/// Kết quả `POST /calls/:id/decline`: `true` = đã xong (kể cả "cuộc gọi không còn"); `false` = chưa gửi được (thử lại /
/// lùi về socket); `null` = máy chủ cũ chưa có route (dùng socket).
bool? parseCallDeclineResponse({required int? status, Object? body}) {
  if (callRestRouteMissing(status)) return null;
  if (status == null || status >= 500 || status == 401 || status == 403) return false;
  if (status >= 200 && status < 300) return true;
  // 4xx khác (400 sai dữ liệu, 409...): máy chủ đã trả lời, không gửi lại.
  return status >= 400;
}

/// Đọc `POST /calls/:id/heartbeat` (trả như `CallAck` của socket). `null` = máy chủ cũ chưa có route (404); không tới được
/// máy chủ / 5xx / 401 → `CallAck.offline` (bộ điều khiển bỏ qua "unavailable", không cho rời cuộc).
CallAck? parseCallHeartbeatResponse({required int? status, Object? body}) {
  if (callRestRouteMissing(status)) return null;
  if (status == null || status >= 500 || status == 401 || status == 403) return CallAck.offline;
  return CallAck.parse(body);
}

/// Ack của REST `decline` / `end` (`{ ok: true }` không kèm trạng thái cuộc gọi) → `CallAck`: thành công không có `call` thì
/// trả `fail('done')` (người gọi chỉ cần biết "đã xong"); lỗi nghiệp vụ giữ nguyên mã.
CallAck callSimpleAckOf(Object? body) {
  if (body is Map && body['ok'] == true) {
    final call = CallState.tryParse(body['call']);
    return call != null ? CallAck.ok(call) : const CallAck.fail('done', '');
  }
  final ack = CallAck.parse(body);
  return ack.ok || ack.error != 'unavailable' ? ack : const CallAck.fail('done', '');
}

/// Ack "đã xong" của REST (không kèm trạng thái cuộc gọi).
bool callAckDone(CallAck ack) => !ack.ok && ack.error == 'done';

/// Câu báo khi nhận cuộc gọi thất bại, theo mã lỗi máy chủ.
String callAcceptFailureText(CallAck ack) {
  switch (ack.error) {
    case kCallAnsweredElsewhere:
      return 'Cuộc gọi đã được nhận trên thiết bị khác của bạn.';
    case 'ended':
    case 'not_found':
      return 'Cuộc gọi đã kết thúc: người gọi đã huỷ, hết giờ chuông hoặc đã được nhận ở nơi khác.';
    case 'forbidden':
      return 'Bạn không thuộc cuộc gọi này.';
    case 'busy':
      return ack.message.isNotEmpty ? ack.message : 'Bạn đang trong một cuộc gọi khác.';
    case 'unavailable':
      return 'Không kết nối được cuộc gọi. Kiểm tra mạng rồi thử lại.';
  }
  return ack.message.isNotEmpty ? ack.message : 'Chưa nhận được cuộc gọi, vui lòng thử lại.';
}

/// Lỗi nhận cuộc gọi có nghĩa là cuộc gọi không còn để nhận ở máy này (hiện màn "đã kết thúc", không phải hộp lỗi).
bool callAcceptGone(CallAck ack) =>
    !ack.ok && (ack.error == 'ended' || ack.error == 'not_found' || ack.error == kCallAnsweredElsewhere);

/* ------------------------------------------------------------------ chất lượng mạng */

/// Chất lượng kết nối của một người (LiveKit `ConnectionQuality`).
enum CallNetworkQuality { unknown, excellent, good, poor, lost }

/// Có nên hiện "Mạng yếu" không: mạng của mình kém/mất, hoặc (gọi đôi) mạng người kia kém/mất.
bool callNetworkWeak(CallNetworkQuality local, Iterable<CallNetworkQuality> remotes, {required bool pair}) {
  bool bad(CallNetworkQuality q) => q == CallNetworkQuality.poor || q == CallNetworkQuality.lost;
  if (bad(local)) return true;
  return pair && remotes.any(bad);
}

/* ------------------------------------------------------------------ cảm biến tiệm cận */

/// Tắt màn hình khi áp tai (như điện thoại / Zalo): chỉ khi đang trong cuộc gọi thoại nghe bằng loa trong — không camera,
/// không loa ngoài, không tai nghe/Bluetooth, app đang mở. Họp và gọi video không bật.
bool callWantsProximity({
  required bool inCall,
  required bool cameraOn,
  required bool speakerOn,
  required bool headset,
  required bool meeting,
  required bool foreground,
}) =>
    inCall && foreground && !meeting && !cameraOn && !speakerOn && !headset;
