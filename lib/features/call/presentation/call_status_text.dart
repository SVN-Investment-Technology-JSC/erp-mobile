import '../domain/call_connect_logic.dart';
import '../domain/call_controller.dart';
import '../domain/call_models.dart';
import '../domain/call_room.dart';

/// Dòng trạng thái của cuộc gọi (đầu màn cuộc gọi, thanh nổi khi thu nhỏ) — theo TIẾNG THẬT như Zalo, không theo tín hiệu máy
/// chủ: bên kia bắt máy mà chưa có tiếng của họ thì "Đang kết nối…" (không để người dùng tưởng máy hỏng vì im lặng mà đồng hồ vẫn
/// chạy), có tiếng rồi mới tính giờ.
String callStatusText(CallController c, {DateTime? now}) {
  if (c.phase == CallPhase.joining) {
    return c.connectAttempt > 1 ? 'Mạng chậm, đang thử kết nối lại…' : 'Đang kết nối…';
  }
  if (c.connection == CallConnection.reconnecting) return 'Đang kết nối lại…';
  if (c.connection == CallConnection.connecting) return 'Đang kết nối…';
  // Cuộc gọi đôi, bên kia đã vào phòng mà chưa có tiếng thật: không chạy đồng hồ (bằng chứng cuộc 17031500: micro của họ tới sau 13 giây).
  if (c.audioWait == CallAudioWait.waiting) return kCallWaitingAudioText;
  switch (c.mediaStage) {
    case CallMediaStage.ringing:
      return 'Đang gọi...';
    case CallMediaStage.connecting:
      return 'Đang kết nối…';
    case CallMediaStage.live:
    case CallMediaStage.none:
      final started = c.talkStartedAt;
      if (started == null) return c.isMeeting ? '' : 'Đang gọi...';
      return formatCallDuration((now ?? DateTime.now()).difference(started));
  }
}

/// Dòng trạng thái khi bên kia đã vào phòng mà chưa có tiếng thật.
const String kCallWaitingAudioText = 'Đang chờ tiếng…';

/// Dòng báo dưới trạng thái khi bên kia vào phòng đã lâu ([kCallNoAudioNotice]) mà chưa có micro; null = không báo.
String? callNoAudioNotice(CallController c) {
  if (c.audioWait != CallAudioWait.noMic) return null;
  final name = c.otherName;
  return name == null || name.isEmpty ? 'Chưa nghe được tiếng của bên kia' : 'Chưa nghe được tiếng của $name';
}

/// Trạng thái cần tô màu cảnh báo (đang nối / nối lại / chưa có tiếng).
bool callStatusIsWarning(CallController c) =>
    c.connection == CallConnection.reconnecting ||
    (c.phase == CallPhase.inCall && c.mediaStage == CallMediaStage.connecting) ||
    c.audioWait == CallAudioWait.waiting ||
    c.audioWait == CallAudioWait.noMic;
