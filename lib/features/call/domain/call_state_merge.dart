/// Logic thuần giữ trạng thái cuộc gọi đúng khi tín hiệu socket bị lỡ (socket vừa dựng lại do đổi mạng, app vừa ra khỏi nền...).
///
/// Máy chủ là nguồn sự thật, nhưng `call.state` chỉ đi qua socket: lỡ một gói là người gọi kẹt "Đang gọi..." và nhạc chờ kêu
/// mãi dù bên kia đã bắt máy. Hai lưới an toàn:
/// 1. [callStateAdvances]: trạng thái máy chủ trả trong nhịp tim / lần hỏi lại có MỚI hơn bản đang giữ không (chỉ áp khi tiến
///    lên, để gói cũ đến muộn không đè gói mới đã tới qua socket).
/// 2. [callAnsweredByMedia]: người được mời đã có mặt trong phòng LiveKit (nghe/nói được rồi) thì coi như đã bắt máy ngay — như
///    Zalo, giao diện đổi theo tiếng chứ không chờ tín hiệu.
library;

import 'call_models.dart';

/// Thứ tự tiến của trạng thái một người: được mời → trong cuộc → đã xong (rời / từ chối / nhỡ / bận).
int _rank(String? status) => switch (status) {
      null => -1,
      'invited' => 0,
      'joined' => 1,
      _ => 2,
    };

/// [server] (cùng cuộc gọi) có thông tin mới hơn [local] không: cuộc đã kết thúc, có người bắt máy, hoặc trạng thái của ít nhất
/// một người tiến lên (hay có người mới được mời) mà không ai lùi lại. Có người lùi = gói cũ → `false`.
bool callStateAdvances(CallState local, CallState server) {
  if (local.callId != server.callId || local.isEnded) return false;
  if (server.isEnded) return true;
  var forward = local.answeredAt == null && server.answeredAt != null;
  for (final p in server.participants) {
    final before = _rank(local.statusOf(p.userId));
    final after = _rank(p.status);
    if (after < before) return false;
    if (after > before) forward = true;
  }
  // Người có ở bản cũ mà bản máy chủ không có: bản máy chủ cũ hơn (danh sách chỉ thêm, không bớt).
  for (final p in local.participants) {
    if (server.statusOf(p.userId) == null) return false;
  }
  return forward;
}

/// Cuộc gọi chưa ai bắt máy mà một người đang được mời đã vào phòng LiveKit ([present] = identity của những người khác đang
/// có mặt trong phòng): trả bản đã "bắt máy" (người đó `joined`, cuộc `active`, `answeredAt` = [now]) để tắt nhạc chờ và bắt
/// đầu tính giờ ngay. Không thì `null`. Họp bằng link không có "bắt máy".
CallState? callAnsweredByMedia(CallState call, Iterable<String> present, {required String me, required DateTime now}) {
  if (call.isEnded || call.isMeeting || call.answeredAt != null) return null;
  final here = {for (final id in present) id.toLowerCase()}..remove(me.toLowerCase());
  if (here.isEmpty) return null;
  var changed = false;
  final participants = [
    for (final p in call.participants)
      if (p.status == 'invited' && here.contains(p.userId.toLowerCase()))
        () {
          changed = true;
          return CallParticipant(userId: p.userId, status: 'joined', invitedAt: p.invitedAt);
        }()
      else
        p,
  ];
  if (!changed) return null;
  return CallState(
    callId: call.callId,
    conversationId: call.conversationId,
    media: call.media,
    initiatorId: call.initiatorId,
    hostId: call.hostId,
    mode: call.mode,
    status: 'active',
    participants: participants,
    maxParticipants: call.maxParticipants,
    startedAt: call.startedAt,
    answeredAt: now.toUtc().toIso8601String(),
    endedAt: call.endedAt,
    endReason: call.endReason,
    meetingId: call.meetingId,
    meetingCode: call.meetingCode,
    meetingTitle: call.meetingTitle,
  );
}

/// Gói `call.state` [state] có làm tắt màn CallKit của cuộc đó trên iPhone này không, và với lý do gì (xem `endCall` native):
/// - cuộc đã kết thúc → `missed` (mình chưa nhận mà người gọi huỷ / hết giờ: Nhật ký ghi "nhỡ") hoặc `ended`;
/// - mình đã nhận / từ chối ở máy khác mà máy này không ở trong cuộc ([mine] = `false`) → `elsewhere` (native CHỈ tắt chuông,
///   giữ nguyên nếu chính máy này đã bấm Nghe trên CallKit);
/// - còn lại → `null` (không đụng CallKit).
String? callKitEndReasonFor(CallState state, {required String me, required bool mine}) {
  final status = state.statusOf(me);
  if (state.isEnded) {
    final missed = status != 'joined' && (state.endReason == 'cancelled' || state.endReason == 'timeout');
    return missed ? 'missed' : 'ended';
  }
  if (!mine && status != null && status != 'invited') return 'elsewhere';
  return null;
}

/// Gói trạng thái (chưa kết thúc) của cuộc máy này đang ở trong lại ghi MÌNH còn "được mời" trong khi bản đang giữ đã ghi mình
/// "trong cuộc": gói cũ đến muộn / lặp (máy chủ không bao giờ đưa người đang trong cuộc về "được mời") → bỏ, không áp.
bool callStateRegressesMe(CallState local, CallState server, {required String me}) =>
    !server.isEnded && local.callId == server.callId && local.statusOf(me) == 'joined' && server.statusOf(me) == 'invited';

/// Đang gọi đi mà chưa ai bắt máy (cần hỏi lại máy chủ dày hơn nhịp tim thường để không kẹt "Đang gọi...").
bool callAwaitingAnswer(CallState? call) => call != null && !call.isEnded && !call.isMeeting && call.answeredAt == null;
