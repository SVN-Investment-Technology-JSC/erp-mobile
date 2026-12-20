import 'dart:math';

final RegExp _uuid = RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$');
final Map<String, String> _wire = {};
final Random _rng = Random.secure();

String _randomUuidV4() {
  final b = List<int>.generate(16, (_) => _rng.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}

/// Máy chủ Connect chỉ nhận mã tin của máy khách dạng UUID (`clientId`), còn màn chat dùng chung tạo mã dạng `mob-...`.
/// Đổi sang UUID, cùng một mã gốc luôn ra cùng UUID (gửi lại sau lỗi mạng không tạo tin trùng). Giữ tối đa 500 mã gần nhất.
String connectWireClientId(String clientId) {
  if (_uuid.hasMatch(clientId)) return clientId;
  final hit = _wire[clientId];
  if (hit != null) return hit;
  if (_wire.length >= 500) _wire.remove(_wire.keys.first);
  return _wire[clientId] = _randomUuidV4();
}
