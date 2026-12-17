/// Danh thiếp gửi trong chat (giống "Gửi danh thiếp" của Zalo).
///
/// Hợp đồng chat chỉ có tin `text`, nên danh thiếp đi như một tin văn bản có khuôn cố định để web
/// và các bản app cũ vẫn đọc được; bản mới nhận ra khuôn này rồi vẽ thành thẻ.
///
/// ```
/// 📇 Danh thiếp
/// Tên: Nguyễn Văn A
/// SĐT: 0901 234 567
/// ```
class ChatContactCard {
  const ChatContactCard({required this.name, required this.phone});

  final String name;
  final String phone;

  static const String header = '📇 Danh thiếp';
  static const String _namePrefix = 'Tên: ';
  static const String _phonePrefix = 'SĐT: ';

  /// Nội dung tin nhắn gửi đi.
  String toMessageBody() => '$header\n$_namePrefix${_oneLine(name)}\n$_phonePrefix${_oneLine(phone)}';

  /// Nhận ra tin nhắn danh thiếp; null nếu không đúng khuôn (khi đó vẽ như tin thường).
  static ChatContactCard? tryParse(String body) {
    final lines = body.trim().split('\n').map((l) => l.trimRight()).toList();
    if (lines.length != 3 || lines[0].trim() != header) return null;
    if (!lines[1].startsWith(_namePrefix) || !lines[2].startsWith(_phonePrefix)) return null;
    final name = lines[1].substring(_namePrefix.length).trim();
    final phone = lines[2].substring(_phonePrefix.length).trim();
    if (phone.isEmpty || !RegExp(r'\d').hasMatch(phone)) return null;
    return ChatContactCard(name: name.isEmpty ? phone : name, phone: phone);
  }

  /// Số để gọi / lưu: bỏ khoảng trắng, dấu chấm, gạch, ngoặc; giữ `+` đầu.
  String get dialNumber => normalizeDialNumber(phone);

  static String normalizeDialNumber(String raw) {
    final trimmed = raw.trim();
    final digits = trimmed.replaceAll(RegExp(r'[^0-9]'), '');
    return trimmed.startsWith('+') ? '+$digits' : digits;
  }

  static String _oneLine(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();

  @override
  bool operator ==(Object other) => other is ChatContactCard && other.name == name && other.phone == phone;

  @override
  int get hashCode => Object.hash(name, phone);
}
