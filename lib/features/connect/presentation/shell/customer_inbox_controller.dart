import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import '../../../notifications/data/services/app_icon_badge.dart';
import '../../../notifications/domain/chat_push_logic.dart' show ChatNotices;
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';

/// Một dòng trong danh sách "Tin nhắn" của khách: hội thoại + doanh nghiệp chứa nó.
class CustomerThread {
  const CustomerThread({required this.session, required this.conversation});
  final CustomerSession session;
  final ConnectConversation conversation;

  String get tenantCode => session.tenantCode;
  String get key => '${session.tenantCode}/${conversation.id}';

  /// Tên hiện ở danh sách / đầu khung chat: tên gợi nhớ (1-1, chỉ mình thấy), không thì nhóm là tên nhóm, 1-1 là tên NHÂN VIÊN
  /// phụ trách/đang chat (máy chủ đặt người phụ trách đứng đầu); chưa có ai thì tên doanh nghiệp.
  String get title {
    final c = conversation;
    if (c.isGroup) return c.title;
    if (c.hasAlias) return c.alias!.trim();
    return realName;
  }

  /// Tên thật của bên kia (1-1: nhân viên hoặc doanh nghiệp), dùng làm "tên gốc" khi đặt tên gợi nhớ.
  String get realName {
    final c = conversation;
    if (c.isGroup) return c.title;
    final s = staff;
    return s?.isStaff == true ? s!.displayName : session.tenantName;
  }

  /// Nhân viên đối diện (chat 1-1); nhóm: null.
  ConnectParticipant? get staff {
    if (conversation.isGroup) return null;
    for (final p in conversation.participants) {
      if (p.isStaff) return p;
    }
    for (final p in conversation.participants) {
      if (p.id != session.accountId) return p;
    }
    return null;
  }
}

/// Danh sách tin nhắn GỘP mọi doanh nghiệp trong ví của khách (Zalo-style): mỗi doanh nghiệp một repository/thẻ riêng, gộp lại sắp theo
/// ghim rồi thời gian. Lỗi của một doanh nghiệp không làm mất danh sách của doanh nghiệp khác.
class CustomerInboxController extends ChangeNotifier {
  CustomerInboxController({required this.wallet, required this.repositoryFor, this.pollInterval = const Duration(seconds: 45)});

  final List<CustomerSession> Function() wallet;
  final ConnectChatRepository Function(String tenantCode) repositoryFor;
  final Duration pollInterval;

  final Map<String, List<ConnectConversation>> _byTenant = {};
  final Map<String, StreamSubscription<ConnectEvent>> _subs = {};
  List<CustomerThread> _items = const [];
  bool _loading = true;
  bool _failed = false;
  PollingController? _poll;
  Timer? _debounce;
  bool _disposed = false;
  String _query = '';

  List<CustomerThread> get items => _items;
  bool get loading => _loading;
  bool get failed => _failed;
  String get query => _query;
  int get unreadTotal => _items.fold(0, (sum, t) => sum + t.conversation.unreadCount);

  /// Repository của doanh nghiệp chứa [t] (menu nhấn giữ, màn thông tin).
  ConnectChatRepository repositoryOf(CustomerThread t) => repositoryFor(t.tenantCode);

  /// Số chưa đọc theo doanh nghiệp (chấm trên mục "Doanh nghiệp" ở tab Tôi).
  Map<String, int> get unreadByTenant {
    final out = <String, int>{};
    for (final t in _items) {
      out[t.tenantCode] = (out[t.tenantCode] ?? 0) + t.conversation.unreadCount;
    }
    return out;
  }

  List<CustomerThread> get visible {
    final q = _query.toLowerCase();
    if (q.isEmpty) return _items;
    return [
      for (final t in _items)
        if (t.conversation.title.toLowerCase().contains(q) ||
            t.title.toLowerCase().contains(q) ||
            t.session.tenantName.toLowerCase().contains(q) ||
            (t.conversation.lastMessage?.body.toLowerCase().contains(q) ?? false))
          t,
    ];
  }

  /// Tải lại cho số trên icon app ([AppIconBadge.resync]: đọc ở nơi khác lúc app ở nền, quay lại app).
  Future<void> _badgeReloader() => reload(silent: true);

  void start() {
    AppIconBadge.addReloader(_badgeReloader);
    _syncSubscriptions();
    _poll ??= PollingController(name: 'connect_customer_inbox', interval: pollInterval, onTick: () => reload(silent: true))..start();
    unawaited(reload());
  }

  /// Ví đổi (thêm / rời doanh nghiệp): nghe realtime đúng các doanh nghiệp còn lại, bỏ dữ liệu doanh nghiệp đã rời rồi tải lại.
  void walletChanged() {
    final codes = {for (final s in wallet()) s.tenantCode};
    _byTenant.removeWhere((k, _) => !codes.contains(k));
    _syncSubscriptions();
    _rebuild();
    unawaited(reload(silent: true));
  }

  void _syncSubscriptions() {
    final codes = {for (final s in wallet()) s.tenantCode};
    for (final k in _subs.keys.where((k) => !codes.contains(k)).toList()) {
      _subs.remove(k)?.cancel();
    }
    for (final code in codes) {
      // "Đang nhập" không đổi danh sách: không tải lại theo từng nhịp gõ.
      _subs[code] ??= repositoryFor(code).events().where((e) => e.kind != ConnectEventKind.typing).listen((_) => _scheduleReload());
    }
  }

  void _scheduleReload() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () => reload(silent: true));
  }

  Future<void> reload({bool silent = false}) async {
    final sessions = wallet();
    if (!silent) {
      _loading = _items.isEmpty;
      _failed = false;
      _safeNotify();
    }
    var okCount = 0;
    final fetchedAt = DateTime.now();
    await Future.wait([
      for (final s in sessions)
        repositoryFor(s.tenantCode).listConversations().then((list) {
          _byTenant[s.tenantCode] = list;
          okCount++;
        }).catchError((Object _) {}),
    ]);
    if (_disposed) return;
    _failed = sessions.isNotEmpty && okCount == 0 && _byTenant.isEmpty;
    _loading = false;
    _rebuild();
    // Hội thoại đã đọc hết (ở cổng web / máy khác) mà thông báo `connect:<mã-dn>:<id>` còn treo trên máy: gỡ.
    if (okCount > 0) ChatNotices.sweep({for (final t in _items) t.conversation.id: t.conversation.unreadCount}, fetchedAt);
  }

  void _rebuild() {
    final sessions = {for (final s in wallet()) s.tenantCode: s};
    final list = <CustomerThread>[
      for (final e in _byTenant.entries)
        if (sessions[e.key] != null)
          for (final c in e.value) CustomerThread(session: sessions[e.key]!, conversation: c),
    ];
    // Như chat nội bộ: ghim lên đầu (ghim sau đứng trên), còn lại theo tin mới nhất.
    _items = connectSortPinnedFirst(list, (t) => t.conversation, (t) => t.conversation.lastMessageAt ?? t.conversation.lastMessage?.createdAt);
    // Số trên icon app khách = tổng tin chưa đọc mọi doanh nghiệp (như huy hiệu tab Tin nhắn).
    if (!_disposed) AppIconBadge.customerApp.value = unreadTotal;
    _safeNotify();
  }

  void search(String q) {
    _query = q.trim();
    _safeNotify();
  }

  CustomerThread? find(String tenantCode, String conversationId) {
    for (final t in _items) {
      if (t.tenantCode == tenantCode && t.conversation.id == conversationId) return t;
    }
    return null;
  }

  /// Hội thoại 1-1 mới nhất của một doanh nghiệp (mở lại link mời của doanh nghiệp đã kết nối).
  CustomerThread? latestOf(String tenantCode) {
    CustomerThread? group;
    for (final t in _items) {
      if (t.tenantCode != tenantCode) continue;
      if (!t.conversation.isGroup) return t;
      group ??= t;
    }
    return group;
  }

  Future<void> setPinned(CustomerThread t, bool v) => _act(t, (r) => r.setConversationPinned(t.conversation.id, v));
  Future<void> setMuted(CustomerThread t, bool v, {DateTime? until}) => _act(t, (r) => r.setConversationMuted(t.conversation.id, v, until: until));
  Future<void> hide(CustomerThread t) => _act(t, (r) => r.hideConversation(t.conversation.id));
  Future<void> setMarkedUnread(CustomerThread t, bool v) => _act(t, (r) => r.setConversationMarkedUnread(t.conversation.id, v));

  Future<void> _act(CustomerThread t, Future<void> Function(ConnectChatRepository r) call) async {
    try {
      await call(repositoryFor(t.tenantCode));
    } catch (_) {}
    await reload(silent: true);
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    AppIconBadge.removeReloader(_badgeReloader);
    AppIconBadge.customerApp.value = 0;
    for (final s in _subs.values) {
      s.cancel();
    }
    _subs.clear();
    _poll?.dispose();
    _debounce?.cancel();
    super.dispose();
  }
}
