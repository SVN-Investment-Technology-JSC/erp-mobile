import '../../data/services/live_location_service.dart';
import 'dart:async';
import 'package:flutter/foundation.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import '../../../../core/realtime/realtime_service.dart';
import '../../data/models/chat_models.dart';
import '../../data/services/chat_service.dart';
import '../thread/chat_names.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../notifications/data/services/app_icon_badge.dart';
import '../../../notifications/domain/chat_push_logic.dart' show ChatNotices;

class ChatProvider extends ChangeNotifier {
  final ChatService _chatService = ChatService();

  static const Duration _peopleTtl = Duration(minutes: 5);

  List<ChatConversation> _conversations = [];
  List<ChatPerson> _people = [];
  Map<String, ChatPerson> _peopleById = {};
  Map<String, String> _aliases = {};
  DateTime? _peopleLoadedAt;
  Future<void>? _peopleLoadingFuture;
  final Map<String, ChatMessagePageData> _threadCache = {};
  PresenceSnapshot? _presence;
  int _unreadTotal = 0;

  /// Đổi tổng chưa đọc, kèm số trên icon app.
  set _unread(int value) {
    _unreadTotal = value;
    AppIconBadge.internal.value = value;
  }

  bool _isLoading = false;
  PollingController? _polling;
  Timer? _realtimeRefreshDebounce;
  VoidCallback? _unsubChatChanged;

  List<ChatConversation> get conversations => _conversations;
  List<ChatPerson> get people => _people;
  PresenceSnapshot? get presence => _presence;
  int get unreadTotal => _unreadTotal;
  bool get isLoading => _isLoading;

  ChatSettings _settings = const ChatSettings();

  /// Đang ẩn trạng thái "Đã xem" với người khác (người khác chỉ thấy "Đã nhận").
  bool get hideReadReceipts => _settings.hideReadReceipts;

  /// Lấy cài đặt chat từ máy chủ (gọi khi mở app, khi nhận `prefs.changed` từ thiết bị khác). Lỗi thì giữ giá trị cũ.
  Future<void> loadSettings() async {
    final next = await fetchSettings();
    if (next == null || next == _settings) return;
    _settings = next;
    notifyListeners();
  }

  /// Đang ẩn trạng thái hoạt động (đồng nghiệp và khách không thấy mình trực tuyến / lần cuối hoạt động).
  bool get hidePresence => _settings.hidePresence;

  /// Gạt "Ẩn trạng thái đã xem": đổi ngay trên giao diện, lưu lên máy chủ; lỗi thì trả lại giá trị cũ và trả `false`.
  Future<bool> setHideReadReceipts(bool hide) {
    if (_settings.hideReadReceipts == hide) return Future.value(true);
    return _saveSettings(_settings.copyWith(hideReadReceipts: hide), hideReadReceipts: hide);
  }

  /// Gạt "Ẩn trạng thái hoạt động": như trên.
  Future<bool> setHidePresence(bool hide) {
    if (_settings.hidePresence == hide) return Future.value(true);
    return _saveSettings(_settings.copyWith(hidePresence: hide), hidePresence: hide);
  }

  Future<bool> _saveSettings(ChatSettings optimistic, {bool? hideReadReceipts, bool? hidePresence}) async {
    final previous = _settings;
    _settings = optimistic;
    _lastSelfPrefsChange = DateTime.now();
    notifyListeners();
    final saved = await pushSettings(hideReadReceipts: hideReadReceipts, hidePresence: hidePresence);
    if (saved == null) {
      _settings = previous;
      notifyListeners();
      return false;
    }
    if (saved != _settings) {
      _settings = saved;
      notifyListeners();
    }
    return true;
  }

  @protected
  Future<ChatSettings?> fetchSettings() => _chatService.getSettings();

  /// Chỉ gửi trường được truyền (null = không đổi).
  @protected
  Future<ChatSettings?> pushSettings({bool? hideReadReceipts, bool? hidePresence}) =>
      _chatService.updateSettings(hideReadReceipts: hideReadReceipts, hidePresence: hidePresence);

  /// Bản sao bảng biệt danh (đổi tham chiếu mỗi lần thay đổi) để `context.select` biết khi nào cần vẽ lại.
  Map<String, String> get aliasesSnapshot => _aliases;

  /// Tên gợi nhớ người dùng đã đặt cho [userId] (chỉ mình thấy).
  String? aliasOf(String? userId) {
    if (userId == null || userId.isEmpty) return null;
    return _aliases[userId.toLowerCase()];
  }

  /// Tên hiển thị ưu tiên tên gợi nhớ nếu có.
  String displayNameOf(String? userId, String fallbackName) {
    final alias = aliasOf(userId);
    if (alias != null && alias.isNotEmpty) return alias;
    return fallbackName;
  }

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
    _aliases = {};
    ChatNames.reset();
    _peopleLoadedAt = null;
    _threadCache.clear();
    _presence = null;
    _unread = 0;
    _settings = const ChatSettings();
    // Đăng xuất / đổi tài khoản: dừng mọi lần chia sẻ vị trí trực tiếp của tài khoản cũ (hết hạn sẽ tự dừng ở máy chủ).
    LiveLocationService.instance.dispose();
    notifyListeners();
  }

  ChatProvider() {
    // Đọc ở nơi khác lúc app ở nền (gói `chat.read`) / quay lại app: số trên icon tải lại tổng chưa đọc rồi mới đặt.
    AppIconBadge.addReloader(_badgeReloader);
    init();
  }

  /// Tải tổng chưa đọc cho số trên icon; lỗi thì ném (không coi là 0).
  Future<void> _badgeReloader() async {
    final count = await _chatService.getUnreadCountOrNull();
    if (count == null) throw StateError('chat unread unavailable');
    if (_unreadTotal != count) {
      _unread = count;
      notifyListeners();
    }
  }

  void init() {
    unawaited(Future.wait([
      loadUnreadCount(),
      loadPeople(),
      loadAliases(),
      loadConversations(),
      loadPresence(),
      loadSettings(),
    ]));
    _subscribeRealtime();
    // Chia sẻ vị trí trực tiếp còn hạn (mở lại app): nối lại theo dõi và gửi vị trí.
    unawaited(LiveLocationService.instance.resume());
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

  DateTime? _realtimeBatchStart;

  /// Mốc lần TỰ đổi tuỳ chọn gần nhất: tín hiệu `prefs.changed` dội về trong ~3 giây thì bỏ qua (đã tải lại rồi).
  DateTime? _lastSelfPrefsChange;

  void _onRealtimeChatChanged(Map<String, dynamic> data) {
    final change = data['change']?.toString() ?? '';
    // Tín hiệu delivered/read ở nhóm lớn đã gộp: không tải lại toàn bộ danh sách hội thoại. Trừ khi CHÍNH MÌNH vừa đọc ở thiết bị
    // khác (web, trợ lý máy tính): số chưa đọc phải đồng bộ ngay.
    if (!chatSignalNeedsRefresh(change, data['actorUserId']?.toString(), AuthProvider.instance?.userId)) {
      return;
    }
    if (change == 'prefs.changed') {
      final last = _lastSelfPrefsChange;
      if (last != null && DateTime.now().difference(last) < const Duration(seconds: 3)) return;
    }
    final convId = data['conversationId']?.toString();
    // Mình đã đọc cuộc này ở máy khác (web, trợ lý máy tính): gỡ thông báo của cuộc còn treo trên máy này.
    if (change == 'read') ChatNotices.dismiss(convId);
    // Mục 4 & 7: `prefs.changed` chỉ tải lại danh sách + tên gợi nhớ + tổng chưa đọc, KHÔNG xoá cache luồng đang mở.
    if (change != 'prefs.changed' && convId != null && convId.isNotEmpty) {
      _threadCache.remove(convId);
    }

    final now = DateTime.now();
    _realtimeBatchStart ??= now;
    final elapsedMs = now.difference(_realtimeBatchStart!).inMilliseconds;
    // Debounce ~300ms nhưng tối đa chờ 2 giây để không bị đói khi tin đến liên tục.
    final delayMs = elapsedMs >= 2000 ? 0 : 300;
    _realtimeRefreshDebounce?.cancel();
    _realtimeRefreshDebounce = Timer(Duration(milliseconds: delayMs), () {
      _realtimeBatchStart = null;
      unawaited(loadUnreadCount());
      unawaited(loadConversations(silent: true));
      if (change == 'prefs.changed') {
        unawaited(loadAliases());
        unawaited(loadSettings());
      }
    });
  }

  /// Đánh dấu đã đọc tất cả hội thoại chat nội bộ (`POST /conversations/read-all`).
  Future<int?> markAllRead() async {
    final count = await _chatService.markAllRead();
    if (count != null) {
      await Future.wait([
        loadUnreadCount(),
        loadConversations(silent: true),
      ]);
    }
    return count;
  }

  void _onRealtimeReconnected() {
    _threadCache.clear();
    unawaited(loadUnreadCount());
    unawaited(loadConversations(silent: true));
    unawaited(loadAliases());
    unawaited(loadSettings());
    unawaited(loadPresence(silent: true));
  }

  void _startPolling() {
    _polling?.dispose();
    // Realtime là kênh chính; polling chỉ là dự phòng: dừng khi app ở nền, 30 giây khi socket mất, 90 giây khi socket tốt.
    // Ba lệnh gọi (chưa đọc, hội thoại, hiện diện) chạy song song để radio mạng chỉ thức một lần mỗi chu kỳ.
    _polling = PollingController(
      name: 'chat',
      interval: const Duration(seconds: 30),
      intervalResolver: () => RealtimeService.instance.isConnected ? const Duration(seconds: 90) : const Duration(seconds: 30),
      rescheduleOn: RealtimeService.instance.connection,
      onTick: () async {
        await Future.wait([
          // Chỉ báo khi số đổi; không báo thì huy hiệu (bong bóng, tab, icon) có thể đứng số cũ khi danh sách không đổi.
          loadUnreadCount(),
          loadConversations(silent: true),
          loadPresence(silent: true),
        ]);
      },
    )..start();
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
      _unread = count;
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
    final fetchedAt = DateTime.now();
    final items = await _chatService.getConversations();
    final changed = _conversationsChanged(_conversations, items);
    _conversations = items;
    // Cuộc đã đọc hết (đọc trên web / trợ lý / máy khác) mà thông báo còn treo trên máy: gỡ.
    ChatNotices.sweep({for (final c in items) c.id: c.unreadCount}, fetchedAt);
    // Mục 1: KHÔNG tự cộng unreadCount ở client — luôn dùng `unreadTotal` từ server (`GET /chat/unread`)
    // vì server đã cộng cuộc `markedUnread` là 1 và trừ các cuộc đang tắt thông báo (`muted`).
    final wasLoading = _isLoading;
    _isLoading = false;
    if (!silent || wasLoading || changed) {
      notifyListeners();
    }
  }

  Future<void> loadAliases() async {
    final map = await _chatService.getAliases();
    if (map == null) return; // lỗi mạng: giữ bảng cũ
    if (!mapEquals(_aliases, map)) {
      _aliases = map;
      ChatNames.setAliases(map);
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
          a.markedUnread != b.markedUnread ||
          a.pinnedAt != b.pinnedAt ||
          a.muted != b.muted ||
          a.mutedUntil != b.mutedUntil ||
          a.lastMessageAt != b.lastMessageAt ||
          a.lastMessage?.id != b.lastMessage?.id ||
          a.lastMessage?.isDeleted != b.lastMessage?.isDeleted ||
          a.title != b.title ||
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

  /// Sau khi đánh dấu đã đọc một hội thoại: lấy lại số chưa đọc và danh sách theo máy chủ (gộp các lần gọi dồn dập trong 400 ms).
  Future<void> refreshAfterRead() {
    _readRefresh?.cancel();
    final done = Completer<void>();
    _readRefresh = Timer(const Duration(milliseconds: 400), () async {
      try {
        await Future.wait([loadUnreadCount(), loadConversations(silent: true)]);
      } finally {
        if (!done.isCompleted) done.complete();
      }
    });
    return done.future;
  }

  Timer? _readRefresh;

  void decrementUnread(int amount) {
    if (amount <= 0) return;
    _unread = (_unreadTotal - amount).clamp(0, 9999);
    notifyListeners();
  }

  /// Cập nhật tuỳ chọn hội thoại (ghim, tắt thông báo có thời hạn, đánh dấu chưa đọc, ẩn)
  Future<bool> updateConversationPrefs(
    String conversationId, {
    bool? pinned,
    bool? muted,
    String? mutedUntil,
    bool clearMutedUntil = false,
    bool? markedUnread,
    bool? hidden,
  }) async {
    final ok = await _chatService.updateConversationPrefs(
      conversationId,
      pinned: pinned,
      muted: muted,
      mutedUntil: mutedUntil,
      clearMutedUntil: clearMutedUntil,
      markedUnread: markedUnread,
      hidden: hidden,
    );
    if (ok) {
      _lastSelfPrefsChange = DateTime.now();
      await Future.wait([
        loadConversations(silent: true),
        loadUnreadCount(),
      ]);
    }
    return ok;
  }

  /// Tắt/bật thông báo cho cuộc trò chuyện (gọi API thực tế, hỗ trợ hạn mutedUntil)
  Future<bool> setMuted(String conversationId, bool muted, {String? mutedUntil}) =>
      updateConversationPrefs(
        conversationId,
        muted: muted,
        mutedUntil: muted ? mutedUntil : null,
        clearMutedUntil: !muted,
      );

  /// Xoá hội thoại phía mình (POST /conversations/:id/delete)
  Future<bool> deleteConversation(String conversationId) async {
    final ok = await _chatService.deleteConversation(conversationId);
    if (ok) {
      _threadCache.remove(conversationId);
      await Future.wait([
        loadConversations(silent: true),
        loadUnreadCount(),
      ]);
    }
    return ok;
  }

  /// Đặt/xoá tên gợi nhớ cho người dùng (tối đa 60 ký tự)
  Future<bool> setAlias(String userId, String? alias) async {
    final ok = await _chatService.setAlias(userId, alias);
    if (ok) {
      final trimmed = alias?.trim();
      _aliases = Map<String, String>.of(_aliases); // bản mới để context.select nhận ra thay đổi
      if (trimmed == null || trimmed.isEmpty) {
        _aliases.remove(userId.toLowerCase());
      } else {
        _aliases[userId.toLowerCase()] = trimmed;
      }
      ChatNames.setAliases(_aliases);
      notifyListeners();
    }
    return ok;
  }

  /// Xóa lịch sử cuộc trò chuyện phía mình (gọi API thực tế POST /clear)
  Future<bool> clearHistory(String conversationId) async {
    final ok = await _chatService.clearHistory(conversationId);
    if (ok) {
      _threadCache.remove(conversationId);
      await Future.wait([
        loadConversations(silent: true),
        loadUnreadCount(),
      ]);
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
    AppIconBadge.removeReloader(_badgeReloader);
    _polling?.dispose();
    _realtimeRefreshDebounce?.cancel();
    _readRefresh?.cancel();
    _unsubChatChanged?.call();
    super.dispose();
  }
}

/// Tín hiệu `core.chat.changed` có cần tải lại danh sách / số chưa đọc không: "đã nhận" thì không; "đã đọc" chỉ khi người đọc là mình
/// (đọc ở web, trợ lý hay máy khác) để số chưa đọc ở mọi nơi khớp nhau; người khác đọc thì danh sách của mình không đổi.
@visibleForTesting
bool chatSignalNeedsRefresh(String change, String? actorUserId, String? myUserId) {
  if (change == 'delivered') return false;
  if (change == 'read') {
    return actorUserId != null && myUserId != null && myUserId.isNotEmpty && actorUserId.toLowerCase() == myUserId.toLowerCase();
  }
  return true;
}
