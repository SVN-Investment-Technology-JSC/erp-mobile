import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Hai tab con của danh sách chat nội bộ: hội thoại nội bộ | hội thoại với khách (SVN Connect).
enum ChatListTab { internal, customers }

/// Tab con "Nội bộ / Khách hàng" người dùng chọn lần cuối (mở lại giữ nguyên, kể cả khởi động lại app).
/// Bấm thông báo tin khách / link hội thoại khách thì [select] tab Khách hàng: danh sách đang mở đổi tab ngay (nghe [selected]).
class ChatListTabMemory {
  ChatListTabMemory._();

  static const String storageKey = 'chat.list_tab.v1';

  /// Tab đang chọn (dùng chung toàn app).
  static final ValueNotifier<ChatListTab> selected = ValueNotifier<ChatListTab>(ChatListTab.internal);

  /// Đã biết giá trị (đọc xong bộ nhớ, hoặc đã chọn trong phiên): không đọc lại, không để giá trị cũ đè lựa chọn mới.
  static bool _known = false;

  static ChatListTab _parse(String? raw) => raw == ChatListTab.customers.name ? ChatListTab.customers : ChatListTab.internal;

  static Future<ChatListTab> load() async {
    if (_known) return selected.value;
    try {
      final prefs = await SharedPreferences.getInstance();
      // Trong lúc đọc mà đã có lựa chọn mới (vd. bấm thông báo tin khách) thì giữ lựa chọn đó.
      if (!_known) selected.value = _parse(prefs.getString(storageKey));
    } catch (_) {
      // Không đọc được thì mặc định Nội bộ.
    }
    _known = true;
    return selected.value;
  }

  static Future<void> select(ChatListTab tab) async {
    _known = true;
    selected.value = tab;
    try {
      final prefs = await SharedPreferences.getInstance();
      if (tab == ChatListTab.internal) {
        await prefs.remove(storageKey);
      } else {
        await prefs.setString(storageKey, tab.name);
      }
    } catch (_) {
      // Không lưu được thì vẫn đổi tab, chỉ không nhớ.
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _known = false;
    selected.value = ChatListTab.internal;
  }
}
