/// Logic thuần chọn đường âm thanh của cuộc gọi: loa ngoài mặc định theo loại cuộc gọi, nhận ra tai nghe có dây/Bluetooth từ
/// danh sách thiết bị phát của WebRTC, và trạng thái hiển thị của nút Loa ngoài.
library;

import 'call_models.dart';

/// Loa ngoài mặc định: gọi video, gọi nhóm và họp → loa ngoài; gọi thoại 1-1 → loa trong (áp tai nghe như điện thoại).
bool callDefaultSpeakerOn({required CallMedia media, bool group = false, bool meeting = false}) =>
    meeting || group || media == CallMedia.video;

/// Cuộc gọi có từ ba người trở lên (hoặc đã chuyển sang phòng nhiều người).
bool callIsGroup(CallState call) => call.isMeeting || call.mode == 'room' || call.participants.length > 2;

/// Một thiết bị phát âm thanh do WebRTC liệt kê (`kind == audiooutput`).
/// Android (`flutter_webrtc`): `deviceId` là `speaker` / `earpiece` / `wired-headset` / `bluetooth`.
/// iOS: `groupId` là loại cổng AVAudioSession (`Headphones`, `BluetoothHFP`, `BluetoothA2DPOutput`, `BluetoothLE`, `Speaker`...).
class CallAudioOutput {
  const CallAudioOutput({required this.deviceId, this.groupId = '', this.label = ''});

  final String deviceId;
  final String groupId;
  final String label;
}

enum CallHeadsetKind { none, wired, bluetooth }

CallHeadsetKind headsetKindOf(CallAudioOutput output) {
  final id = output.deviceId.toLowerCase();
  final group = output.groupId.toLowerCase();
  if (id == 'bluetooth' || group.startsWith('bluetooth') || group == 'caraudio') return CallHeadsetKind.bluetooth;
  if (id == 'wired-headset' || group == 'headphones' || group == 'headsetmic' || group == 'usbaudio') return CallHeadsetKind.wired;
  return CallHeadsetKind.none;
}

/// Tai nghe đang cắm/kết nối (ưu tiên Bluetooth nếu có cả hai, giống Android).
CallHeadsetKind connectedHeadset(Iterable<CallAudioOutput> outputs) {
  var result = CallHeadsetKind.none;
  for (final output in outputs) {
    final kind = headsetKindOf(output);
    if (kind == CallHeadsetKind.bluetooth) return kind;
    if (kind == CallHeadsetKind.wired) result = kind;
  }
  return result;
}

/// Đường âm thanh của cuộc gọi: loa trong (tai nghe thoại), loa ngoài, tai nghe có dây, tai nghe Bluetooth, hoặc tắt loa
/// (không phát tiếng người khác; mic vẫn theo nút Micro).
enum CallAudioRoute { speaker, earpiece, wiredHeadset, bluetooth, off }

/// Đường âm thanh theo mặc định (chưa ai chọn tay): có tai nghe thì tai nghe thắng (LiveKit không ép loa ngoài), không thì theo
/// lựa chọn loa mặc định của loại cuộc gọi.
CallAudioRoute callAudioRoute({required bool speakerOn, required CallHeadsetKind headset}) {
  switch (headset) {
    case CallHeadsetKind.bluetooth:
      return CallAudioRoute.bluetooth;
    case CallHeadsetKind.wired:
      return CallAudioRoute.wiredHeadset;
    case CallHeadsetKind.none:
      return speakerOn ? CallAudioRoute.speaker : CallAudioRoute.earpiece;
  }
}

/// Đường âm thanh thực tế đang dùng, tính từ lựa chọn của người dùng ([muted], [pick]) và thiết bị đang cắm:
/// - tắt loa → [CallAudioRoute.off];
/// - người dùng đã chọn loa ngoài / loa trong → đúng cái đó (kể cả khi đang cắm tai nghe);
/// - đã chọn tai nghe nhưng tai nghe đã rút → về mặc định (không treo ở tai nghe không còn);
/// - chưa chọn → [callAudioRoute].
CallAudioRoute resolveCallAudioRoute({
  required bool speakerOn,
  required CallHeadsetKind headset,
  CallAudioRoute? pick,
  bool muted = false,
}) {
  if (muted) return CallAudioRoute.off;
  switch (pick) {
    case CallAudioRoute.speaker:
    case CallAudioRoute.earpiece:
      return pick!;
    case CallAudioRoute.wiredHeadset:
    case CallAudioRoute.bluetooth:
      if (headset != CallHeadsetKind.none) return callAudioRoute(speakerOn: speakerOn, headset: headset);
    case CallAudioRoute.off:
    case null:
      break;
  }
  return callAudioRoute(speakerOn: speakerOn, headset: headset);
}

/// Các mục của menu Loa theo thiết bị: Loa trong, Loa ngoài, (Tai nghe có dây / Bluetooth nếu đang cắm), Tắt loa.
List<CallAudioRoute> callAudioOptions({required CallHeadsetKind headset}) => [
      CallAudioRoute.earpiece,
      CallAudioRoute.speaker,
      if (headset == CallHeadsetKind.wired) CallAudioRoute.wiredHeadset,
      if (headset == CallHeadsetKind.bluetooth) CallAudioRoute.bluetooth,
      CallAudioRoute.off,
    ];

/// Khoá i18n tên mục (hiện trong menu và nhãn nút).
String callAudioRouteLabelKey(CallAudioRoute route) => switch (route) {
      CallAudioRoute.earpiece => 'call.audio.earpiece',
      CallAudioRoute.speaker => 'call.audio.speaker',
      CallAudioRoute.wiredHeadset => 'call.audio.wired',
      CallAudioRoute.bluetooth => 'call.audio.bluetooth',
      CallAudioRoute.off => 'call.audio.off',
    };

/// Kết quả chọn một mục menu: cách đổi [CallPrefs] (loa ngoài, tắt loa, lựa chọn tay).
class CallAudioChoice {
  const CallAudioChoice({required this.speakerOn, required this.muted, required this.pick});

  final bool speakerOn;
  final bool muted;
  final CallAudioRoute? pick;
}

/// Áp một mục menu lên trạng thái hiện tại. Chọn "Tắt loa" chỉ tắt tiếng đầu ra (giữ lựa chọn loa cũ để bật lại);
/// chọn mục khác thì bật tiếng lại và ghi nhớ mục đó.
CallAudioChoice applyCallAudioRoute(CallAudioRoute route, {required bool speakerOn, required CallAudioRoute? pick}) {
  if (route == CallAudioRoute.off) return CallAudioChoice(speakerOn: speakerOn, muted: true, pick: pick);
  return CallAudioChoice(speakerOn: route == CallAudioRoute.speaker, muted: false, pick: route);
}

/// Khoá i18n mô tả cho trình đọc màn hình / chú thích của nút Loa theo [route] (nói rõ chạm sẽ mở menu chọn đường âm thanh).
String callSpeakerButtonLabelKey(CallAudioRoute route) => 'call.audio.button.${route.name}';
