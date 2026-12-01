import 'dart:async';
import 'package:flutter/foundation.dart';
import '../core/realtime/realtime_service.dart';
import '../models/chat_models.dart';
import '../services/chat_service.dart';

class ChatProvider extends ChangeNotifier {
  final ChatService _chatService = ChatService();

  static const Duration _peopleTtl = Duration(minutes: 5);

  List<ChatConversation> _conversations = [];
  List<ChatPerson> _people = [];
  Map<String, ChatPerson> _peopleById = {};
  DateTime? _peopleLoadedAt;
  Future<void>? _peopleLoadingFuture;
  final Map<String, ChatMessagePageData> _threadCache = {};
  PresenceSnapshot? _presence;
  int _unreadTotal = 0;
  bool _isLoading = false;
  Timer? _pollingTimer;
  Timer? _realtimeRefreshDebounce;
  VoidCallback? _unsubChatChanged;

  List<ChatConversation> get conversations => _conversations;
  List<ChatPerson> get people => _people;
  PresenceSnapshot? get presence => _presence;
  int get unreadTotal => _unreadTotal;
  bool get isLoading => _isLoading;

  /// O(1) lookup for a person by userId (case-insensitive).
  ChatPerson? personById(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    return _peopleById[userId.toLowerCase()];
  }

  /// Cached message page for instant 0ms open when revisiting a thread.
  ChatMessagePageData? getCachedThread(String conversationId) => _threadCache[conversationId];

  void setCachedThread(String conversationId, ChatMessagePageData data) {
    _threadCache[conversationId] = data;
  }

  void invalidateThreadCache(String conversationId) {
    _threadCache.remove(conversationId);
  }

  void clearCache() {
    _conversations = [];
    _people = [];
    _peopleById = {};
    _peopleLoadedAt = null;
    _threadCache.clear();
    _presence = null;
    _unreadTotal = 0;
    notifyListeners();
  }

  ChatProvider() {
    init();
  }

  void init() {
    unawaited(Future.wait([
      loadUnreadCount(),
      loadPeople(),
      loadConversations(),
      loadPresence(),
    ]));
    _subscribeRealtime();
    _startPolling();
  }

  void _subscribeRealtime() {
    _unsubChatChanged?.call();
    _unsubChatChanged = RealtimeService.instance.listen(
      'core.chat.changed',
      _onRealtimeChatChanged,
      onReconnected: _onRealtimeReconnected,
    );
  }

  void _onRealtimeChatChanged(Map<String, dynamic> data) {
    final convId = data['conversationId']?.toString();
    if (convId != null && convId.isNotEmpty) {
      _threadCache.remove(convId);
    }
    _realtimeRefreshDebounce?.cancel();
    _realtimeRefreshDebounce = Timer(const Duration(milliseconds: 250), () {
      unawaited(loadUnreadCount(notify: false));
      unawaited(loadConversations(silent: true));
    });
  }

  void _onRealtimeReconnected() {
    _threadCache.clear();
    unawaited(loadUnreadCount(notify: false));
    unawaited(loadConversations(silent: true));
    unawaited(loadPresence(silent: true));
  }

  void _startPolling() {
    _pollingTimer?.cancel();
    // Realtime là kênh chính; polling 30s làm dự phòng khi socket tạm ngắt
    _pollingTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      loadUnreadCount(notify: false);
      loadConversations(silent: true);
      loadPresence(silent: true);
      if (_people.isEmpty) {
        loadPeople();
      }
    });
  }

  /// Kiểm tra một người dùng có đang trực tuyến không
  bool isUserOnline(String? userId) {
    if (userId == null || userId.isEmpty) return false;
    return _presence?.onlineUserIds.contains(userId.toLowerCase()) ?? false;
  }

  /// Lấy mốc thời gian hoạt động cuối cùng của người dùng
  String? lastSeenOf(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    return _presence?.lastSeen[userId.toLowerCase()];
  }

  /// Nhãn hiển thị trạng thái hoạt động đồng bộ 1:1 với Web React
  String formatLastSeen(String? lastSeenAt, {DateTime? now}) {
    if (lastSeenAt == null || lastSeenAt.isEmpty) return 'Ngoại tuyến';
    try {
      final parsed = DateTime.parse(lastSeenAt).toUtc();
      final current = (now ?? DateTime.now()).toUtc();
      final diffMinutes = current.difference(parsed).inMinutes;

      if (diffMinutes < 1) return 'Vừa mới hoạt động';
      if (diffMinutes < 60) return 'Hoạt động $diffMinutes phút trước';
      final diffHours = current.difference(parsed).inHours;
      if (diffHours < 24) return 'Hoạt động $diffHours giờ trước';
      final diffDays = current.difference(parsed).inDays;
      if (diffDays == 1) return 'Hoạt động hôm qua';
      if (diffDays < 30) return 'Hoạt động $diffDays ngày trước';
      return 'Ngoại tuyến';
    } catch (_) {
      return 'Ngoại tuyến';
    }
  }

  Future<void> loadPresence({bool silent = false}) async {
    final snapshot = await _chatService.getPresence();
    if (snapshot == null) return;
    if (_presenceChanged(_presence, snapshot)) {
      _presence = snapshot;
      notifyListeners();
    }
  }

  bool _presenceChanged(PresenceSnapshot? prev, PresenceSnapshot next) {
    if (prev == null) return true;
    if (prev.onlineUserIds.length != next.onlineUserIds.length ||
        !prev.onlineUserIds.containsAll(next.onlineUserIds)) {
      return true;
    }
    if (prev.lastSeen.length != next.lastSeen.length) return true;
    for (final entry in next.lastSeen.entries) {
      if (prev.lastSeen[entry.key] != entry.value) return true;
    }
    return false;
  }

  Future<void> loadUnreadCount({bool notify = true}) async {
    final count = await _chatService.getUnreadCount();
    if (_unreadTotal != count) {
      _unreadTotal = count;
      if (notify) notifyListeners();
    }
  }

  Future<void> loadConversations({bool silent = false}) async {
    if (!silent) {
      _isLoading = true;
      notifyListeners();
    }
    if (_people.isEmpty) {
      unawaited(loadPeople());
    }
    final items = await _chatService.getConversations();
    final changed = _conversationsChanged(_conversations, items);
    _conversations = items;
    // Calculate unread sum if needed
    int sum = 0;
    for (final c in items) {
      sum += c.unreadCount;
    }
    final prevUnread = _unreadTotal;
    if (sum > 0 || _unreadTotal == 0) {
      _unreadTotal = sum;
    }
    final wasLoading = _isLoading;
    _isLoading = false;
    if (!silent || wasLoading || changed || prevUnread != _unreadTotal) {
      notifyListeners();
    }
  }

  bool _conversationsChanged(List<ChatConversation> prev, List<ChatConversation> next) {
    if (prev.length != next.length) return true;
    for (int i = 0; i < prev.length; i++) {
      final a = prev[i];
      final b = next[i];
      if (a.id != b.id ||
          a.unreadCount != b.unreadCount ||
          a.lastMessageAt != b.lastMessageAt ||
          a.lastMessage?.id != b.lastMessage?.id ||
          a.lastMessage?.isDeleted != b.lastMessage?.isDeleted ||
          a.title != b.title ||
          a.muted != b.muted ||
          a.avatarVersion != b.avatarVersion ||
          a.memberCount != b.memberCount) {
        return true;
      }
    }
    return false;
  }

  Future<void> loadPeople({bool force = false}) {
    final loadedAt = _peopleLoadedAt;
    if (!force &&
        _people.isNotEmpty &&
        loadedAt != null &&
        DateTime.now().difference(loadedAt) < _peopleTtl) {
      return Future.value();
    }
    return _peopleLoadingFuture ??= _fetchPeople().whenComplete(() {
      _peopleLoadingFuture = null;
    });
  }

  Future<void> _fetchPeople() async {
    final list = await _chatService.getPeopleDirectory();
    if (list.isEmpty && _people.isNotEmpty) return;
    _people = list;
    _peopleById = {
      for (final p in list) p.id.toLowerCase(): p,
    };
    _peopleLoadedAt = DateTime.now();
    notifyListeners();
  }

  void decrementUnread(int amount) {
    if (amount <= 0) return;
    _unreadTotal = (_unreadTotal - amount).clamp(0, 9999);
    notifyListeners();
  }

  /// Tắt/bật thông báo cho cuộc trò chuyện (gọi API thực tế)
  Future<bool> setMuted(String conversationId, bool muted) async {
    final ok = await _chatService.setMuted(conversationId, muted);
    if (ok) {
      await loadConversations(silent: true);
    }
    return ok;
  }

  /// Xóa lịch sử cuộc trò chuyện phía mình (gọi API thực tế POST /clear)
  Future<bool> clearHistory(String conversationId) async {
    final ok = await _chatService.clearHistory(conversationId);
    if (ok) {
      _threadCache.remove(conversationId);
      await loadConversations(silent: true);
    }
    return ok;
  }

  /// Đặt ảnh đại diện nhóm từ ảnh đã gửi trong nhóm
  Future<ChatConversation?> setGroupAvatar(String conversationId, String attachmentId) async {
    final updated = await _chatService.setGroupAvatar(conversationId, attachmentId);
    if (updated != null) {
      await loadConversations(silent: true);
    }
    return updated;
  }

  /// Gỡ ảnh đại diện nhóm
  Future<ChatConversation?> removeGroupAvatar(String conversationId) async {
    final updated = await _chatService.removeGroupAvatar(conversationId);
    if (updated != null) {
      await loadConversations(silent: true);
    }
    return updated;
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
    _realtimeRefreshDebounce?.cancel();
    _unsubChatChanged?.call();
    super.dispose();
  }
}

