import 'package:shared_preferences/shared_preferences.dart';

/// Bộ lọc "Tất cả / Chưa đọc / Nhắc tôi" của tab trao đổi công việc mà người dùng chọn lần cuối:
/// mở lại thì giữ nguyên, không quay về mặc định (giống web, khoá `ep-chat.work-filter.v1`).
class WorkChatFilterMemory {
  WorkChatFilterMemory._();

  static const String storageKey = 'chat.work_filter.v1';
  static const List<String> values = ['all', 'unread', 'mentions'];

  /// Giá trị đã đọc/ghi trong phiên chạy app (mở lại tab không phải chờ đọc bộ nhớ).
  static String? _cached;

  static String? get cached => _cached;

  static String _valid(String? raw) => values.contains(raw) ? raw! : 'all';

  static Future<String> load() async {
    if (_cached != null) return _cached!;
    try {
      final prefs = await SharedPreferences.getInstance();
      _cached = _valid(prefs.getString(storageKey));
    } catch (_) {
      _cached = 'all';
    }
    return _cached!;
  }

  static Future<void> save(String value) async {
    final v = _valid(value);
    _cached = v;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (v == 'all') {
        await prefs.remove(storageKey);
      } else {
        await prefs.setString(storageKey, v);
      }
    } catch (_) {
      // Không lưu được thì vẫn lọc bình thường, chỉ không nhớ.
    }
  }

  /// Chỉ dùng trong test.
  static void resetForTest() => _cached = null;
}
