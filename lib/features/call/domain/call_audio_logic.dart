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

/// Đường âm thanh thực tế: có tai nghe thì tai nghe thắng (LiveKit không ép loa ngoài), không thì theo lựa chọn loa.
enum CallAudioRoute { speaker, earpiece, wiredHeadset, bluetooth }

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

/// Nhãn (cũng là mô tả cho trình đọc màn hình) của nút Loa ngoài theo đường âm thanh hiện tại.
String callSpeakerButtonLabel(CallAudioRoute route) {
  switch (route) {
    case CallAudioRoute.speaker:
      return 'Loa ngoài đang bật (chạm để chuyển sang loa trong)';
    case CallAudioRoute.earpiece:
      return 'Loa ngoài đang tắt (chạm để bật loa ngoài)';
    case CallAudioRoute.wiredHeadset:
      return 'Đang nghe bằng tai nghe có dây';
    case CallAudioRoute.bluetooth:
      return 'Đang nghe bằng tai nghe Bluetooth';
  }
}
