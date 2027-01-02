import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../data/api/connect_http.dart';
import '../../domain/connect_models.dart' show ConnectEvent, ConnectEventKind;
import 'personal_api.dart';

/// Câu lỗi ngắn cho thao tác "Việc cần làm".
String personalTodoErrorText(Object e, {String fallback = 'Không lưu được'}) {
  if (e is ConnectApiException) {
    if (e.network) return 'Không có mạng';
    if (e.code == 'todo_limit') return 'Đã đủ số việc đang mở';
    if (e.code == 'todo_forbidden' || e.status == 403) return 'Không có quyền';
    if (e.code == 'todo_not_found') return 'Việc không còn';
    final m = (e.message ?? '').trim();
    if (m.isNotEmpty && (e.status ?? 500) < 500 && e.status != 404) return m;
  }
  return fallback;
}

/// "Việc cần làm" của MỘT tài khoản cá nhân: danh sách việc đang mở / đã xong của mình (`scope=mine`), việc của từng cuộc trò chuyện, thêm /
/// sửa / đánh dấu xong / xoá. Dùng chung cho Trang chủ, tab To do, màn thông tin hội thoại: đổi ở đâu thì [revision] tăng, nơi khác tải lại.
/// Máy chủ chưa có route (404 không mã riêng): [unavailable], danh sách rỗng, không báo lỗi.
/// Realtime: việc chung đổi thì máy chủ phát `connect.customer.changed {conversationId, change: 'conversation'}` tới các thành viên ([events]):
/// tải lại danh sách của mình và báo [revision] (khối việc của hội thoại đang mở tải lại).
class PersonalTodoStore extends ChangeNotifier {
  PersonalTodoStore({required PersonalApi Function() api, required Future<bool> Function() ensure, Stream<ConnectEvent> Function()? events, DateTime Function()? clock})
    : _api = api,
      _ensure = ensure,
      _events = events,
      clock = clock ?? DateTime.now;

  final PersonalApi Function() _api;
  final Future<bool> Function() _ensure;
  final Stream<ConnectEvent> Function()? _events;
  final DateTime Function() clock;
  StreamSubscription<ConnectEvent>? _sub;

  /// Nghe tín hiệu đổi hội thoại (một lần, khi bắt đầu dùng "Việc cần làm").
  void _watch() {
    final source = _events;
    if (_sub != null || source == null || _disposed) return;
    try {
      _sub = source().where((e) => e.kind == ConnectEventKind.conversation && e.conversationId.isNotEmpty).listen((_) => _onRemoteChange(), onError: (Object _) {});
    } catch (_) {}
  }

  void _onRemoteChange() {
    if (_disposed) return;
    if (_open != null) unawaited(load());
    revision.value++;
  }

  List<ConnectPersonalTodo>? _open;
  List<ConnectPersonalTodo>? _done;
  bool _loading = false;
  String? _error;
  bool _unavailable = false;
  bool _disposed = false;

  /// Tăng mỗi lần có thay đổi (thêm / sửa / xong / xoá), kể cả việc của cuộc trò chuyện.
  final ValueNotifier<int> revision = ValueNotifier<int>(0);

  /// Việc đang mở của mình (null = chưa tải).
  List<ConnectPersonalTodo>? get open => _open;

  /// Việc đã xong của mình (null = chưa tải).
  List<ConnectPersonalTodo>? get done => _done;
  bool get loading => _loading;
  String? get error => _error;

  /// Máy chủ chưa có "Việc cần làm".
  bool get unavailable => _unavailable;

  /// Việc hôm nay cho Trang chủ: quá hạn + hạn hôm nay trước, rồi việc đang mở khác.
  List<ConnectPersonalTodo> get today {
    final now = clock();
    final list = _open ?? const <ConnectPersonalTodo>[];
    final urgent = [for (final t in list) if (t.isOverdue(now) || t.isDueToday(now)) t];
    return [...urgent, for (final t in list) if (!urgent.contains(t)) t];
  }

  bool _isMissingRoute(ConnectApiException e) => e.status == 404 && e.code != 'todo_not_found';

  Future<void> load({bool done = false}) async {
    _watch();
    if (_loading && !done) return;
    if (!done) _loading = true;
    _notify();
    try {
      if (!await _ensure()) return;
      final page = await _api().todos(status: done ? PersonalTodoStatus.done : PersonalTodoStatus.open, limit: 100);
      final items = [...page.items]..sort(comparePersonalTodos);
      if (done) {
        _done = items;
      } else {
        _open = [for (final t in items) if (!t.done) t];
      }
      _error = null;
      _unavailable = false;
    } on ConnectApiException catch (e) {
      if (_isMissingRoute(e)) {
        _unavailable = true;
        if (done) {
          _done = const [];
        } else {
          _open = const [];
        }
      } else {
        _error = personalTodoErrorText(e, fallback: 'Không tải được');
        if (done) {
          _done ??= const [];
        } else {
          _open ??= const [];
        }
      }
    } catch (_) {
      _error = 'Không tải được';
      if (done) {
        _done ??= const [];
      } else {
        _open ??= const [];
      }
    } finally {
      if (!done) _loading = false;
      _notify();
    }
  }

  /// Việc của một cuộc trò chuyện (mọi thành viên thấy). Lỗi / máy chủ chưa có: rỗng.
  Future<List<ConnectPersonalTodo>> forConversation(String conversationId, {PersonalTodoStatus status = PersonalTodoStatus.open}) async {
    _watch();
    try {
      if (!await _ensure()) return const [];
      final page = await _api().todos(scope: PersonalTodoScope.conversation, conversationId: conversationId, status: status, limit: 100);
      return [...page.items]..sort(comparePersonalTodos);
    } on ConnectApiException catch (e) {
      if (_isMissingRoute(e)) _unavailable = true;
      return const [];
    } catch (_) {
      return const [];
    }
  }

  /// Thêm việc. Ném [ConnectApiException] khi máy chủ từ chối (giao diện báo bằng [personalTodoErrorText]).
  Future<ConnectPersonalTodo> create({
    required String title,
    String? note,
    DateTime? dueAt,
    bool allDay = false,
    String? conversationId,
    String? assigneeId,
    String? sourceMessageId,
  }) async {
    if (!await _ensure()) throw const ConnectApiException(code: 'no-session', message: 'Chưa mở được vùng Cá nhân.');
    final created = await _api().createTodo(
      title: title,
      note: note,
      dueAt: dueAt == null ? null : (allDay ? personalTodoDayWire(dueAt) : dueAt.toUtc().toIso8601String()),
      allDay: dueAt == null ? null : allDay,
      conversationId: conversationId,
      assigneeId: assigneeId,
      sourceMessageId: sourceMessageId,
    );
    if (_open != null && !created.done) _open = [..._open!, created]..sort(comparePersonalTodos);
    _changed();
    return created;
  }

  /// Đánh dấu xong / mở lại (ai thấy việc cũng được). Cập nhật ngay trên máy, lỗi thì trả lại như cũ và ném.
  Future<void> setDone(ConnectPersonalTodo todo, bool value) async {
    final before = (_open, _done);
    final next = todo.copyWith(done: value, doneAt: value ? clock() : null);
    _replace(todo, next);
    _notify();
    try {
      if (!await _ensure()) throw const ConnectApiException(code: 'no-session');
      final saved = await _api().updateTodo(todo.id, done: value);
      if (saved != null) _replace(next, saved);
      _changed();
    } catch (_) {
      _open = before.$1;
      _done = before.$2;
      _notify();
      rethrow;
    }
  }

  /// Sửa tên / ghi chú / hạn / người được giao (người tạo). [clearDue] bỏ hạn, [clearAssignee] bỏ người được giao.
  Future<ConnectPersonalTodo> update(
    ConnectPersonalTodo todo, {
    String? title,
    String? note,
    DateTime? dueAt,
    bool? allDay,
    bool clearDue = false,
    String? assigneeId,
    bool clearAssignee = false,
  }) async {
    if (!await _ensure()) throw const ConnectApiException(code: 'no-session');
    final day = allDay ?? todo.allDay;
    final saved = await _api().updateTodo(
      todo.id,
      title: title,
      note: note == null ? kTodoUnchanged : (note.trim().isEmpty ? kTodoClear : note.trim()),
      dueAt: clearDue ? kTodoClear : (dueAt == null ? kTodoUnchanged : (day ? personalTodoDayWire(dueAt) : dueAt.toUtc().toIso8601String())),
      allDay: allDay,
      assigneeId: clearAssignee ? kTodoClear : (assigneeId ?? kTodoUnchanged),
    );
    final next = saved ??
        todo.copyWith(
          title: title,
          note: note?.trim(),
          clearNote: note != null && note.trim().isEmpty,
          dueAt: dueAt,
          clearDue: clearDue,
          allDay: allDay,
          clearAssignee: clearAssignee,
        );
    _replace(todo, next);
    _changed();
    return next;
  }

  /// Xoá (người tạo). Ném khi máy chủ từ chối.
  Future<void> remove(ConnectPersonalTodo todo) async {
    if (!await _ensure()) throw const ConnectApiException(code: 'no-session');
    await _api().deleteTodo(todo.id);
    _open = _open?.where((t) => t.id != todo.id).toList();
    _done = _done?.where((t) => t.id != todo.id).toList();
    _changed();
  }

  void _replace(ConnectPersonalTodo old, ConnectPersonalTodo next) {
    List<ConnectPersonalTodo>? swap(List<ConnectPersonalTodo>? list, bool keepDone) {
      if (list == null) return null;
      final out = [for (final t in list) if (t.id != old.id) t];
      if (next.done == keepDone) out.add(next);
      return out..sort(comparePersonalTodos);
    }

    _open = swap(_open, false);
    _done = swap(_done, true);
  }

  void _changed() {
    if (_disposed) return;
    revision.value++;
    _notify();
  }

  /// Đăng xuất: bỏ dữ liệu đã tải.
  void reset() {
    unawaited(_sub?.cancel());
    _sub = null;
    _open = null;
    _done = null;
    _error = null;
    _unavailable = false;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    unawaited(_sub?.cancel());
    revision.dispose();
    super.dispose();
  }
}
