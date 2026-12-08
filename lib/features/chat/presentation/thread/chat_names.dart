import '../../../../core/utils/user_resolver.dart';

/// MỘT chỗ giải tên người trong chat: tên gợi nhớ (biệt danh, lưu trên máy chủ theo từng người dùng, dùng chung với web và Trợ lý
/// máy tính) > tên trong hồ sơ > tên tra theo danh bạ. Mọi nơi hiển thị tên trong chat (danh sách, tiêu đề, bong bóng, @nhắc, xem trước,
/// tìm kiếm) gọi hàm này, nên đổi biệt danh ở đâu thì đây cũng đúng theo. `ChatProvider` cập nhật bảng biệt danh mỗi lần tải lại.
class ChatNames {
  ChatNames._();

  static Map<String, String> _aliases = const {};

  /// Thay toàn bộ bảng biệt danh (khoá là id người dùng, chữ thường).
  static void setAliases(Map<String, String> aliases) {
    _aliases = {
      for (final e in aliases.entries)
        if (e.key.trim().isNotEmpty && e.value.trim().isNotEmpty) e.key.toLowerCase(): e.value.trim(),
    };
  }

  static String? aliasOf(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    return _aliases[userId.toLowerCase()];
  }

  /// Tên để hiển thị. [personName] là tên trong hồ sơ nếu đã biết; thiếu thì tra danh bạ; không có thì [fallback] (không bao giờ là UUID).
  static String name(String? userId, {String? personName, String fallback = ''}) {
    final alias = aliasOf(userId);
    if (alias != null) return alias;
    final person = (personName ?? '').trim();
    if (person.isNotEmpty && person != 'Người dùng') return person;
    return UserResolver.resolveName(userId, fallback: fallback);
  }

  /// Chuỗi dùng để TÌM theo người: tên hồ sơ và biệt danh (khớp cái nào cũng ra).
  static String searchText(String? userId, String? personName) => '${personName ?? ''} ${aliasOf(userId) ?? ''}'.trim();

  static void reset() => _aliases = const {};
}
