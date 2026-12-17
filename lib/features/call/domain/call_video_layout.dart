import 'call_room.dart';

/// Bố cục cuộc gọi video 1-1 kiểu Zalo: người kia toàn màn hình, mình là khung nhỏ góc trên bên phải.
class CallPairLayout {
  const CallPairLayout({required this.main, required this.pip});

  final CallParticipantView main;
  final CallParticipantView pip;
}

/// Chọn khung chính/phụ cho cuộc gọi video 1-1; `null` nghĩa là dùng lưới/diễn giả như cũ
/// (họp, thoại, nhóm từ 3 người, hoặc người kia chưa vào phòng).
/// `swapped` = người dùng chạm khung nhỏ để hoán đổi. Màn hình chia sẻ của người kia luôn là khung chính.
CallPairLayout? pickPairLayout(
  List<CallParticipantView> views, {
  required bool isVideo,
  required bool isMeeting,
  bool swapped = false,
}) {
  if (!isVideo || isMeeting || views.length != 2) return null;
  final locals = views.where((v) => v.isLocal).toList();
  if (locals.length != 1) return null;
  final me = locals.first;
  final other = views.firstWhere((v) => !v.isLocal);
  final flip = swapped && !other.screenOn;
  return flip ? CallPairLayout(main: me, pip: other) : CallPairLayout(main: other, pip: me);
}

/// Góc của khung nhỏ.
enum PipCorner { topRight, topLeft, bottomRight, bottomLeft }

/// Góc gần nhất với tâm khung nhỏ khi thả tay (toạ độ trong vùng `area`).
PipCorner nearestPipCorner(double centerX, double centerY, double areaWidth, double areaHeight) {
  final right = centerX >= areaWidth / 2;
  final bottom = centerY >= areaHeight / 2;
  if (bottom) return right ? PipCorner.bottomRight : PipCorner.bottomLeft;
  return right ? PipCorner.topRight : PipCorner.topLeft;
}
