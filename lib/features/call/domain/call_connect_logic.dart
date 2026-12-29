/// Logic thuần (không phụ thuộc Flutter/LiveKit) của việc NỐI một cuộc gọi cho tới khi có tiếng hai chiều, như Zalo:
/// - trạng thái hiển thị "Đang gọi… / Đang kết nối… / mm:ss" đi theo TIẾNG THẬT của bên kia, không theo tín hiệu máy chủ
///   (máy chủ báo "đã nhận" ngay lúc bên kia bấm Nghe, còn tiếng của họ có thể tới sau vài giây — hoặc không tới);
/// - khi nào coi là đã "thông": đã nhận tiếng/hình của bên kia, hoặc họ đã nối xong mà không phát micro;
/// - lần nối LiveKit chậm/hỏng: phân loại lỗi, khi nào xin thẻ mới, chờ bao lâu trước lần thử sau;
/// - CallKit (iOS): khi nào được tắt màn cuộc gọi của hệ thống;
/// - gọi lại sau khi không kết nối được.
library;

import 'call_audio_logic.dart';
import 'call_models.dart';
import 'call_room.dart';

/// Giai đoạn của cuộc gọi theo tiếng thật (chỉ có nghĩa khi đã ở trong phòng):
/// - [ringing]: mình gọi đi, bên kia chưa bắt máy ("Đang gọi…", nhạc chờ);
/// - [connecting]: bên kia đã bắt máy / mình vừa nhận, nhưng chưa có tiếng của họ ("Đang kết nối…", chưa tính giờ);
/// - [live]: đã có tiếng/hình của bên kia (bắt đầu tính giờ).
enum CallMediaStage { none, ringing, connecting, live }

/// Cuộc gọi đôi (1-1, không phải họp, chưa mời thêm người).
bool callIsPair(CallState call) => !callIsGroup(call);

/// Bên kia đã nối xong phương tiện (ICE) mà vẫn không phát micro sau chừng này thì coi là đã thông (họ vào không micro / bị từ
/// chối quyền micro) — không để "Đang kết nối…" treo mãi.
const Duration kCallNoMicGrace = Duration(seconds: 3);

/// Đã "thông" với ít nhất một người khác trong phòng chưa:
/// - đã nhận được luồng tiếng của họ (kể cả khi họ đang tắt micro) hoặc hình camera / chia sẻ màn hình của họ; hoặc
/// - họ đã nối xong (ICE) và micro của họ đang tắt tiếng; hoặc
/// - họ đã nối xong từ ít nhất [noMicGrace] (theo [connectedSince], khoá là identity viết thường) mà không phát micro.
bool callRemoteMediaReady(
  Iterable<CallParticipantView> people, {
  required Map<String, DateTime> connectedSince,
  required DateTime now,
  Duration noMicGrace = kCallNoMicGrace,
}) {
  for (final p in people) {
    if (p.isLocal) continue;
    if (p.audioReceiving || p.cameraTrack != null || p.screenTrack != null) return true;
    if (!p.mediaConnected) continue;
    if (p.micPublished && !p.micOn) return true;
    final since = connectedSince[p.identity.toLowerCase()];
    if (!p.micPublished && since != null && !now.difference(since).isNegative && now.difference(since) >= noMicGrace) return true;
  }
  return false;
}

/// Cuộc gọi đôi, sau khi bên kia đã vào phòng: chờ tiếng thật / đã có tiếng / vào lâu mà chưa có micro (xem `CallController.audioWait`).
enum CallAudioWait { none, waiting, heard, noMic }

/// Bên kia vào phòng chừng này mà vẫn chưa phát micro: hiện "Chưa nghe được tiếng của …" và chạy đồng hồ.
const Duration kCallNoAudioNotice = Duration(seconds: 10);

/// Đã có TIẾNG THẬT của ít nhất một người khác: nhận được gói tiếng của họ ([CallParticipantView.audioHeard]), hoặc họ đã phát micro
/// rồi tự tắt (im lặng là chủ ý, không phải lỗi). Khác [callRemoteMediaReady]: không tính "nối xong mà không phát micro" hay chỉ có hình.
bool callRemoteAudioHeard(Iterable<CallParticipantView> people) {
  for (final p in people) {
    if (p.isLocal) continue;
    if (p.audioHeard) return true;
    if (p.micPublished && !p.micOn) return true;
  }
  return false;
}

/// Còn bao lâu nữa thì một người đã nối xong mà chưa phát micro được coi là thông (để hẹn giờ xét lại). `null` = không ai cần chờ.
Duration? callNoMicRecheckIn(
  Iterable<CallParticipantView> people, {
  required Map<String, DateTime> connectedSince,
  required DateTime now,
  Duration noMicGrace = kCallNoMicGrace,
}) {
  Duration? soonest;
  for (final p in people) {
    if (p.isLocal || !p.mediaConnected || p.micPublished) continue;
    final since = connectedSince[p.identity.toLowerCase()];
    if (since == null) continue;
    var left = noMicGrace - now.difference(since);
    if (left.isNegative) left = Duration.zero;
    if (soonest == null || left < soonest) soonest = left;
  }
  return soonest;
}

/// Giai đoạn hiển thị của cuộc gọi [call] (đang ở trong phòng) — xem [CallMediaStage].
/// [mediaLive]: đã thông với bên kia ([callRemoteMediaReady] từng đúng). [remotePresent]: có người khác trong phòng.
CallMediaStage callMediaStageOf(CallState call, {required String me, required bool mediaLive, required bool remotePresent}) {
  if (call.isMeeting) return CallMediaStage.live;
  if (!callIsPair(call)) {
    // Nhóm: giữ cách cũ (một người bắt máy là tính giờ), chỉ đổi khi chưa ai bắt máy và chưa ai vào phòng.
    return call.answeredAt == null && !remotePresent ? CallMediaStage.ringing : CallMediaStage.live;
  }
  if (mediaLive) return CallMediaStage.live;
  final outgoing = call.initiatorId.toLowerCase() == me.toLowerCase();
  if (outgoing && call.answeredAt == null) return CallMediaStage.ringing;
  return CallMediaStage.connecting;
}

/* ------------------------------------------------------------------ CallKit (iOS) */

/// Cuộc "đang ở trong / đang vào" của máy này đổi từ [previous] sang [now]: màn CallKit nào phải tắt ([end]) và id nào nhớ lại
/// ([keep]). [going] = bộ điều khiển còn ở pha xem trước / đang vào / trong cuộc gọi.
///
/// Khi [going] mà [now] rỗng là khoảnh khắc chuyển tiếp (vừa nhận xong, đang dựng phòng...) — KHÔNG tắt: tắt nhầm màn CallKit
/// vừa bấm Nghe là iOS tắt phiên âm thanh rồi cho app ngủ (máy khoá: không có tiếng, LiveKit đứng tới khi mở khoá vào app).
({String? end, String? keep}) callKitActiveChange({required String? previous, required String? now, required bool going}) {
  if (now == previous) return (end: null, keep: previous);
  if (now == null && going) return (end: null, keep: previous);
  return (end: previous, keep: now);
}

/* ------------------------------------------------------------------ gọi lại */

/// Hội thoại để gọi lại cuộc [call] (sau khi không kết nối được): chat nội bộ → `conversationId`; gọi khách (ERP Connect) →
/// phía nhân viên dùng `connect:<hội thoại>`, phía khách dùng thẳng hội thoại. Họp / thiếu hội thoại → `null`.
String? callBackTarget(CallState call, {required String me}) {
  if (call.isMeeting) return null;
  final connect = call.connect;
  if (connect != null) {
    if (connect.conversationId.isEmpty) return null;
    final customerSide = connect.customerId.toLowerCase() == me.toLowerCase();
    return customerSide ? connect.conversationId : '$kConnectCallPrefix${connect.conversationId}';
  }
  return call.conversationId.isEmpty ? null : call.conversationId;
}

/// Lý do kết thúc mà màn "đã kết thúc" nên có nút Gọi lại (lỗi kết nối, không phải ai đó chủ động cúp).
bool callEndOffersCallBack(String? reason) =>
    reason == kCallEndNoMedia || reason == kCallEndConnectFailed || reason == kCallEndLost || reason == kCallEndJoinTimeout;

/// Lý do kết thúc phía máy (ngoài các lý do của máy chủ): không có tiếng của bên kia, không nối được phòng, mất kết nối giữa cuộc.
const String kCallEndNoMedia = 'no_media';
const String kCallEndConnectFailed = 'connect_failed';
const String kCallEndLost = 'lost';

/// Cuộc gọi đang diễn ra / đã được nhận trên THIẾT BỊ KHÁC của chính mình: máy này rời êm (KHÔNG gửi `end`/`decline`), CallKit
/// kết thúc với lý do "đã trả lời ở nơi khác".
const String kCallEndAnsweredElsewhere = 'answered_elsewhere';

/// Lý do kết thúc của máy chủ: đã bắt máy nhưng không vào được phòng trong thời hạn (~20 giây).
const String kCallEndJoinTimeout = 'join_timeout';

/// Câu báo khi máy chủ kết thúc cuộc vì bên nhận đã bắt máy mà không vào được phòng ([kCallEndJoinTimeout]).
String callJoinTimeoutText({required bool outgoing, String? otherName}) => outgoing
    ? 'Không kết nối được${otherName != null ? ' với $otherName' : ''}: bên kia đã nghe máy nhưng chưa vào được cuộc gọi. '
        'Bạn có thể gọi lại.'
    : 'Không kết nối được: máy bạn chưa vào được cuộc gọi kịp. Kiểm tra mạng rồi gọi lại.';

/* ------------------------------------------------------------------ nối lại khi lần nối chậm/hỏng */

/// Mã ngắn (không chứa thông tin riêng) của một lần nối hỏng, dùng cho đo đạc và để chọn cách thử lại.
String callConnectFailureCode(Object? error) {
  if (error is CallRoomConnectException) return error.kind;
  if (error is String) return error;
  return CallRoomConnectException.failed;
}

/// Lần thử sau nên xin thẻ vào phòng mới (thẻ bị từ chối, hoặc đã hỏng hai lần liền — thẻ cũ có thể đã hết hạn).
bool callConnectNeedsNewToken(Object? error, {required int nextAttempt}) =>
    callConnectFailureCode(error) == CallRoomConnectException.unauthorized || nextAttempt >= 3;

/// Chờ trước lần nối thứ [nextAttempt] (>= 2): máy đang không có mạng thì chờ lâu hơn một chút (đổi wifi ↔ 4G), còn lại thử lại
/// gần như ngay.
Duration callConnectRetryDelay(int nextAttempt, Object? error) {
  if (callConnectFailureCode(error) == CallRoomConnectException.offline) return const Duration(milliseconds: 1200);
  return nextAttempt <= 2 ? const Duration(milliseconds: 250) : const Duration(milliseconds: 800);
}
