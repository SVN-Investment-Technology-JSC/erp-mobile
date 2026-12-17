import 'dart:typed_data';

import 'call_accept_logic.dart';
import 'call_audio_logic.dart';
import 'call_models.dart';

/// Lớp bọc phòng phương tiện (LiveKit) — bản Dart của `call-room.ts` (web). Bộ điều khiển và thử nghiệm chỉ biết
/// [CallRoom], không biết `livekit_client`, nên thử nghiệm dùng phòng giả.

enum CallConnection { connecting, connected, reconnecting, disconnected }

/// Lý do rời phòng: bị mời ra / phòng đóng (`removed`), tự rời (`closed`), mất kết nối hẳn (`lost`).
enum CallRoomExit { removed, closed, lost }

/// Một người trong phòng, đúng như giao diện cần vẽ.
class CallParticipantView {
  const CallParticipantView({
    required this.identity,
    required this.name,
    required this.isLocal,
    this.speaking = false,
    this.micOn = false,
    this.cameraOn = false,
    this.screenOn = false,
    this.cameraTrack,
    this.screenTrack,
    this.quality = CallNetworkQuality.unknown,
  });

  final String identity;
  final String name;
  final bool isLocal;
  final bool speaking;
  final bool micOn;
  final bool cameraOn;
  final bool screenOn;

  /// Luồng hình (kiểu `VideoTrack` của LiveKit) — để `Object?` cho tầng domain không phụ thuộc thư viện.
  final Object? cameraTrack;
  final Object? screenTrack;

  /// Chất lượng kết nối của người này (LiveKit tự đo).
  final CallNetworkQuality quality;
}

/// Thông tin một tệp đang tới (từ tiêu đề stream; chưa tin được, bộ điều khiển kiểm lại).
class CallIncomingFile {
  const CallIncomingFile({required this.id, required this.from, required this.name, required this.size, required this.type});

  /// `<người gửi>:<id tin>` để người khác không giả id đè tin của nhau.
  final String id;
  final String from;
  final String name;
  final int size;
  final String type;
}

class CallRoomHandlers {
  const CallRoomHandlers({
    required this.onChange,
    required this.onChat,
    required this.onFileStart,
    required this.onFileProgress,
    required this.onFileDone,
    required this.onFileFailed,
    required this.onConnection,
    required this.onDisconnected,
    required this.onDeviceError,
  });

  final void Function() onChange;
  final void Function(CallChatMessage message) onChat;

  /// Có tệp đang tới; trả `false` để bỏ qua (phòng không đọc stream đó).
  final bool Function(CallIncomingFile file) onFileStart;
  final void Function(String id, double progress) onFileProgress;
  final void Function(String id, Uint8List bytes) onFileDone;
  final void Function(String id) onFileFailed;
  final void Function(CallConnection state) onConnection;
  final void Function(CallRoomExit reason) onDisconnected;

  /// [kind]: `mic`, `camera` hoặc `null` (không rõ).
  final void Function(Object error, String? kind) onDeviceError;
}

/// Lựa chọn khi vào phòng.
class CallJoinMedia {
  const CallJoinMedia({
    required this.micOn,
    required this.cameraOn,
    this.frontCamera = true,
    this.speakerOn = false,
    this.outputMuted = false,
    this.audioPick,
    this.callKit = false,
  });

  final bool micOn;
  final bool cameraOn;
  final bool frontCamera;

  /// Loa ngoài (true) hay loa trong/tai nghe (false).
  final bool speakerOn;

  /// Tắt loa từ lúc vào (đã chọn "Tắt loa" ở màn xem trước).
  final bool outputMuted;

  /// Đường âm thanh đã chọn tay ở màn xem trước (`null` = mặc định).
  final CallAudioRoute? audioPick;

  /// Nhận từ màn hình cuộc gọi của hệ thống (iOS CallKit): CallKit bật/tắt phiên âm thanh, LiveKit chỉ chạy âm thanh trong
  /// khoảng đó (tránh "bắt máy mà không nghe tiếng").
  final bool callKit;
}

abstract class CallRoom {
  Future<void> connect(String url, String token, CallJoinMedia media);
  void disconnect();
  Future<void> setMic(bool on);
  Future<void> setCamera(bool on, {bool frontCamera = true});

  /// Đổi camera trước/sau khi camera đang bật.
  Future<void> switchCamera({required bool frontCamera});

  /// Loa ngoài / loa trong (tai nghe vẫn được ưu tiên khi đang cắm).
  Future<void> setSpeaker(bool on);

  /// Chọn thiết bị phát cụ thể (loa trong, loa ngoài, tai nghe có dây, Bluetooth). Cố gắng hết sức: máy không có thiết bị đó thì bỏ qua.
  Future<void> routeAudio(CallAudioRoute route);

  /// Tắt/bật tiếng phát của mọi người khác (nút "Tắt loa"). Áp cả cho người vào phòng/bật mic về sau.
  Future<void> setOutputMuted(bool muted);
  Future<void> sendChat(CallChatMessage message);

  /// Gửi tệp tới mọi người trong phòng qua byte stream topic `ep.call.file`, thuộc tính `mid` = [messageId].
  Future<void> sendFile({
    required String messageId,
    required String name,
    required String type,
    required Uint8List bytes,
    required void Function(double progress) onProgress,
  });
  List<CallParticipantView> participants();
  List<String> activeSpeakers();
  bool get micEnabled;
  bool get cameraEnabled;
}
