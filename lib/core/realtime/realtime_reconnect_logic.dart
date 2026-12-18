/// Logic thuần (không phụ thuộc socket/Flutter) của việc nối lại socket realtime NGAY thay vì chờ nhịp lùi dần.
library;

final RegExp _rejectedStatus = RegExp(r'status code:?\s*(400|401|403)\b');

/// Bắt tay websocket bị máy chủ từ chối vì phiên (cookie `ep_access` hết hạn → `allowRequest` trả 400; 401/403 tương tự).
/// Lỗi mạng / 5xx thì `false` (làm mới phiên không giúp được gì).
bool realtimeHandshakeRejected(Object? error) => _rejectedStatus.hasMatch('$error'.toLowerCase());

/// Được làm mới phiên "cưỡng bức" lúc này không (chống làm mới dồn dập khi máy chủ từ chối liên tục).
bool realtimeMayForceRefresh({required DateTime now, required DateTime? lastAt, Duration minGap = const Duration(seconds: 30)}) =>
    lastAt == null || now.difference(lastAt) >= minGap;

/// Mạng vừa đổi sang một đường có kết nối khác trước (wifi ↔ 4G, mất → có, bật/tắt VPN): socket cũ có thể đã chết mà chưa biết
/// (chờ ping tới ~45 giây), nên nối lại ngay. [previous]/[next] là tên loại kết nối (`wifi`, `mobile`, `none`...).
///
/// Máy bật cả wifi lẫn 4G (nhiều máy Android) báo đổi mạng liên tục khi 4G chập chờn trong lúc wifi vẫn giữ: socket đi qua wifi
/// vẫn sống, dựng lại nó chỉ tạo khoảng hở làm rơi tín hiệu (`call.state` "đã nhận" → người gọi kẹt "Đang gọi..."). Vì vậy chỉ
/// nối lại khi wifi/ethernet xuất hiện hoặc mất, VPN đổi, hay không còn đường nào của lúc trước.
bool realtimeNetworkChanged(Set<String> previous, Set<String> next) {
  final online = next.where((t) => t != 'none').toSet();
  if (online.isEmpty) return false;
  final before = previous.where((t) => t != 'none').toSet();
  if (before.isEmpty) return true;
  if (before.contains('vpn') != online.contains('vpn')) return true;
  const preferred = {'wifi', 'ethernet'};
  final preferredBefore = before.where(preferred.contains).toSet();
  final preferredNow = online.where(preferred.contains).toSet();
  if (preferredBefore.length != preferredNow.length || !preferredBefore.containsAll(preferredNow)) return true;
  return before.intersection(online).isEmpty;
}

/// Nhịp nối lại của socket.io: bắt đầu 1 giây, trần 8 giây (cũ: 2 → 30 giây làm cuộc gọi đến hết chuông trước khi nối lại).
const Duration kRealtimeReconnectDelay = Duration(seconds: 1);
const Duration kRealtimeReconnectDelayMax = Duration(seconds: 8);
