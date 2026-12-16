import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

/// Trạng thái danh sách hội thoại của khách (dùng chung cho tab Trò chuyện, huy hiệu chưa đọc và tab Thông báo).
class CustomerConversationsController extends ChangeNotifier {
  CustomerConversationsController({required this.chat, this.pollInterval = const Duration(seconds: 45)});

  final ConnectChatRepository chat;
  final Duration pollInterval;

  List<ConnectConversation> _items = const [];
  List<ConnectNotification> _notifications = const [];
  bool _loading = true;
  bool _failed = false;
  StreamSubscription<ConnectEvent>? _sub;
  PollingController? _poll;
  Timer? _debounce;
  bool _disposed = false;

  List<ConnectConversation> get items => _items;
  List<ConnectNotification> get notifications => _notifications;
  bool get loading => _loading;
  bool get failed => _failed;
  int get unreadTotal => _items.fold(0, (sum, c) => sum + c.unreadCount);
  int get unreadNotifications => _notifications.where((n) => !n.read).length;

  void start() {
    _sub ??= chat.events().listen((_) => _scheduleReload());
    _poll ??= PollingController(name: 'connect_conversations', interval: pollInterval, onTick: () => reload(silent: true))..start();
    unawaited(reload());
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => reload(silent: true));
  }

  Future<void> reload({bool silent = false}) async {
    if (!silent) {
      _loading = _items.isEmpty;
      _failed = false;
      _safeNotify();
    }
    try {
      final results = await Future.wait([chat.listConversations(), chat.listNotifications()]);
      _items = results[0] as List<ConnectConversation>;
      _searchResults = null;
      _notifications = results[1] as List<ConnectNotification>;
      _failed = false;
    } catch (_) {
      if (!silent || _items.isEmpty) _failed = true;
    } finally {
      _loading = false;
      _safeNotify();
    }
  }

  Future<void> markNotificationsRead() async {
    if (unreadNotifications == 0) return;
    try {
      await chat.markNotificationsRead();
      await reload(silent: true);
    } catch (_) {}
  }

  /// Tìm hội thoại theo tên hoặc nội dung tin (máy chủ); chuỗi rỗng là hiện lại danh sách đầy đủ.
  String _query = '';
  List<ConnectConversation>? _searchResults;
  String get query => _query;
  List<ConnectConversation> get visible => _searchResults ?? _items;

  Future<void> search(String q) async {
    _query = q.trim();
    if (_query.isEmpty) {
      _searchResults = null;
      _safeNotify();
      return;
    }
    try {
      _searchResults = await chat.searchConversations(_query);
    } catch (_) {
      _searchResults = [for (final c in _items) if (c.title.toLowerCase().contains(_query.toLowerCase())) c];
    }
    _safeNotify();
  }

  /// Ghim / tắt tiếng / ẩn / đánh dấu chưa đọc hội thoại, rồi tải lại danh sách.
  Future<void> setPinned(String id, bool v) => _act(() => chat.setConversationPinned(id, v));
  Future<void> setMuted(String id, bool v) => _act(() => chat.setConversationMuted(id, v));
  Future<void> hide(String id) => _act(() => chat.hideConversation(id));
  Future<void> setMarkedUnread(String id, bool v) => _act(() => chat.setConversationMarkedUnread(id, v));

  Future<void> _act(Future<void> Function() call) async {
    try {
      await call();
    } catch (_) {}
    await reload(silent: true);
    if (_query.isNotEmpty) await search(_query);
  }

  ConnectConversation? byId(String id) {
    for (final c in _items) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    _poll?.dispose();
    _debounce?.cancel();
    super.dispose();
  }
}
