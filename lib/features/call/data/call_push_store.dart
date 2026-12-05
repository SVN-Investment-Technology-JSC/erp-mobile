import 'package:shared_preferences/shared_preferences.dart';

import '../domain/call_push_coordinator.dart';
import '../domain/call_push_logic.dart';

/// [CallPushStateStore] lưu ở SharedPreferences: bộ nhớ chung giữa isolate chính và isolate FCM/thông báo nền.
/// Mỗi lần đọc đều `reload()` để thấy bản ghi mới của isolate kia (SharedPreferences giữ bản sao riêng từng isolate).
class SharedPrefsCallPushStore implements CallPushStateStore {
  SharedPrefsCallPushStore._();

  static final SharedPrefsCallPushStore instance = SharedPrefsCallPushStore._();

  static const String key = 'ep_call_push_state_v1';

  Future<void> _tail = Future<void>.value();

  @override
  Future<CallPushState> transact(CallPushState Function(CallPushState current) change) {
    final run = _tail.then((_) async {
      final prefs = await SharedPreferences.getInstance();
      try {
        await prefs.reload();
      } catch (_) {}
      final next = change(CallPushState.fromJsonString(prefs.getString(key)));
      await prefs.setString(key, next.toJsonString());
      return next;
    });
    _tail = run.then<void>((_) {}, onError: (_) {});
    return run;
  }
}
