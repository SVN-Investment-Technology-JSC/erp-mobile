import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import '../../../notifications/data/services/app_icon_badge.dart';
import '../../../notifications/domain/chat_push_logic.dart' show ChatNotices;
import '../../../../shared/utils/search_highlight.dart' show containsFolded;
import '../../domain/connect_models.dart';
import '../../domain/connect_partner.dart' show kConnectPersonalTenant;
import '../../domain/connect_repositories.dart';

/// Một dòng trong danh sách "Tin nhắn" của khách: hội thoại + nơi chứa nó (doanh nghiệp trong ví, hoặc vùng Cá nhân `ca-nhan`).
class CustomerThread {
  const CustomerThread({required this.session, required this.conversation});
  final CustomerSession session;
  final ConnectConversation conversation;

  String get tenantCode => session.tenantCode;
  String get key => '${session.tenantCode}/${conversation.id}';

  /// Hội thoại của vùng Cá nhân (chat người quen, nhóm cá nhân): mở bằng thẻ cá nhân, không phải thẻ doanh nghiệp.
  bool get isPersonal => session.tenantCode == kConnectPersonalTenant;

  /// Tên hiện ở danh sách / đầu khung chat: tên gợi nhớ (1-1 và chat người quen, chỉ mình thấy), không thì nhóm là tên nhóm, 1-1 là TÊN NGƯỜI
  /// máy chủ đặt sẵn ([realName]). Không còn "Kênh chính" mang tên doanh nghiệp.
  String get title {
    final c = conversation;
    if (c.isGroup) return c.title;
    if (c.hasAlias) return c.alias!.trim();
    return realName;
  }

  /// Tên thật của bên kia (1-1): máy chủ đặt `title` = người phụ trách → nhân viên nhắn gần nhất → tên doanh nghiệp (chat người quen: tên người kia);
  /// thiếu thì tên nhân viên trong hội thoại, rồi tên doanh nghiệp. Dùng làm "tên gốc" khi đặt tên gợi nhớ.
  String get realName {
    final c = conversation;
    if (c.isGroup) return c.title;
    final t = c.title.trim();
    if (t.isNotEmpty) return t;
    final s = staff;
    if (s != null && s.displayName.trim().isNotEmpty) return s.displayName.trim();
    return session.tenantName;
  }

  /// Người đối diện (chat 1-1: nhân viên; chat người quen: người kia theo `peerId`); nhóm: null.
  ConnectParticipant? get staff {
    final c = conversation;
    if (c.isGroup) return null;
    final peer = c.peerId;
    if (peer != null) {
      for (final p in c.participants) {
        if (p.id == peer) return p;
      }
    }
    for (final p in c.participants) {
      if (p.isStaff) return p;
    }
    for (final p in c.participants) {
      if (p.id != session.accountId) return p;
    }
    return null;
  }
}

/// Nguồn hội thoại VÙNG CÁ NHÂN trong danh sách gộp của khách (thẻ cá nhân đổi từ thẻ tài khoản). [ensure] false (chưa có tài khoản, vùng
/// tắt…) thì danh sách chỉ có doanh nghiệp, không báo lỗi.
class CustomerPersonalSource {
  const CustomerPersonalSource({required this.ensure, required this.session, required this.repository});
  final Future<bool> Function() ensure;
  final CustomerSession? Function() session;
  final ConnectChatRepository Function() repository;
}

/// Danh sách tin nhắn GỘP mọi doanh nghiệp trong ví của khách: mỗi doanh nghiệp một repository/thẻ riêng, gộp lại sắp theo ghim rồi thời
/// gian. Lỗi của một doanh nghiệp không làm mất danh sách của doanh nghiệp khác.
///
/// Tải lại: tín hiệu realtime của một doanh nghiệp chỉ tải lại ĐÚNG doanh nghiệp đó; hỏi định kỳ ([pollInterval], giãn dần tới ×8) chỉ khi có
/// socket chưa nối / đã rớt ([ConnectLiveSource.live]); mọi socket đang nối thì không hỏi định kỳ.
class CustomerInboxController extends ChangeNotifier {
  CustomerInboxController({required this.wallet, required ConnectChatRepository Function(String tenantCode) repositoryFor, this.personal, this.pollInterval = const Duration(seconds: 45)})
      : _repositoryFor = repositoryFor;

  final List<CustomerSession> Function() wallet;
  final ConnectChatRepository Function(String tenantCode) _repositoryFor;

  /// Vùng Cá nhân (chat người quen + nhóm cá nhân) gộp chung danh sách; null = chỉ doanh nghiệp.
  final CustomerPersonalSource? personal;
  final Duration pollInterval;

  /// Phiên vùng Cá nhân lần tải gần nhất (null = chưa có / không dùng được).
  CustomerSession? _personalSession;
  CustomerSession? get personalSession => _personalSession;

  /// Repository của doanh nghiệp [tenantCode] trong ví, hoặc của vùng Cá nhân (`ca-nhan`).
  ConnectChatRepository repositoryFor(String tenantCode) {
    final p = personal;
    if (p != null && tenantCode == kConnectPersonalTenant) return p.repository();
    return _repositoryFor(tenantCode);
  }

  final Map<String, List<ConnectConversation>> _byTenant = {};
  final Map<String, StreamSubscription<ConnectEvent>> _subs = {};

  /// Trạng thái socket theo doanh nghiệp (nguồn có [ConnectLiveSource]).
  final Map<String, ValueListenable<bool>> _live = {};

  /// Doanh nghiệp có tín hiệu realtime đang chờ tải lại (gom trong 250 ms).
  final Set<String> _dirty = {};

  /// Số lần hỏi định kỳ liên tiếp từ khi socket rớt: chu kỳ giãn ×2 mỗi lần, tối đa ×8.
  int _downTicks = 0;

  /// Tổng chưa đọc (thanh dưới / thanh bên) — chỉ báo khi số đổi, không dựng lại cả vỏ.
  final ValueNotifier<int> unreadListenable = ValueNotifier<int>(0);

  /// Nhóm cá nhân (Danh bạ › Nhóm) — chỉ báo khi danh sách / tên nhóm đổi.
  final ValueNotifier<List<CustomerThread>> personalGroupsListenable = ValueNotifier<List<CustomerThread>>(const []);
  String _groupsKey = '';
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

  /// Số chưa đọc theo doanh nghiệp trong ví (không gồm vùng Cá nhân).
  Map<String, int> get unreadByTenant {
    final out = <String, int>{};
    for (final t in _items) {
      if (t.isPersonal) continue;
      out[t.tenantCode] = (out[t.tenantCode] ?? 0) + t.conversation.unreadCount;
    }
    return out;
  }

  /// Hội thoại vùng Cá nhân đang có (tên gợi nhớ cho Danh bạ).
  Iterable<CustomerThread> get personalItems => _items.where((t) => t.isPersonal);

  /// Ô tìm: tên đang hiện, tên thật, tên doanh nghiệp, tin cuối (bỏ dấu, không phân biệt hoa thường).
  List<CustomerThread> get visible {
    final q = _query;
    if (q.isEmpty) return _items;
    return [
      for (final t in _items)
        if ([t.title, t.realName, t.conversation.title, if (!t.isPersonal) t.session.tenantName, t.conversation.lastMessage?.body ?? ''].any((n) => containsFolded(n, q))) t,
    ];
  }

  /// Tải lại cho số trên icon app ([AppIconBadge.resync]: đọc ở nơi khác lúc app ở nền, quay lại app).
  Future<void> _badgeReloader() => reload(silent: true);

  void start() {
    AppIconBadge.addReloader(_badgeReloader);
    _poll ??= PollingController(
      name: 'connect_customer_inbox',
      interval: pollInterval,
      intervalResolver: () => pollInterval * (1 << math.min(_downTicks, 3)),
      onTick: () async {
        _downTicks++;
        await reload(silent: true);
      },
    );
    _syncSubscriptions();
    _syncPolling();
    unawaited(reload());
  }

  /// Mọi nguồn đều có socket và đang nối (không cần hỏi định kỳ).
  @visibleForTesting
  bool get realtimeUp {
    if (_subs.isEmpty) return false;
    for (final code in _subs.keys) {
      if (_live[code]?.value != true) return false;
    }
    return true;
  }

  /// Đang hỏi định kỳ không (socket rớt / chưa nối / nguồn không có socket).
  @visibleForTesting
  bool get polling => _poll?.isStarted ?? false;

  void _syncPolling() {
    final poll = _poll;
    if (poll == null || _disposed) return;
    if (realtimeUp) {
      poll.stop();
      _downTicks = 0;
    } else if (!poll.isStarted) {
      poll.start();
    }
  }

  /// Ví đổi (thêm / rời doanh nghiệp): nghe realtime đúng các doanh nghiệp còn lại, bỏ dữ liệu doanh nghiệp đã rời rồi tải lại.
  void walletChanged() {
    final codes = {for (final s in wallet()) s.tenantCode, if (personal != null) kConnectPersonalTenant};
    _byTenant.removeWhere((k, _) => !codes.contains(k));
    _syncSubscriptions();
    _rebuild();
    unawaited(reload(silent: true));
  }

  void _syncSubscriptions() {
    final codes = {for (final s in wallet()) s.tenantCode, if (_personalSession != null) kConnectPersonalTenant};
    for (final k in _subs.keys.where((k) => !codes.contains(k)).toList()) {
      _subs.remove(k)?.cancel();
      _live.remove(k)?.removeListener(_syncPolling);
    }
    for (final code in codes) {
      final repo = repositoryFor(code);
      // "Đang nhập" không đổi danh sách: không tải lại theo từng nhịp gõ. Tín hiệu của doanh nghiệp nào chỉ tải lại doanh nghiệp đó.
      _subs[code] ??= repo.events().where((e) => e.kind != ConnectEventKind.typing).listen((_) => _scheduleReload(code));
      final live = repo is ConnectLiveSource ? (repo as ConnectLiveSource).live : null;
      if (!identical(_live[code], live)) {
        _live.remove(code)?.removeListener(_syncPolling);
        if (live != null) _live[code] = live..addListener(_syncPolling);
      }
    }
    _syncPolling();
  }

  void _scheduleReload(String tenantCode) {
    _dirty.add(tenantCode);
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      final only = {..._dirty};
      _dirty.clear();
      unawaited(reload(silent: true, only: only));
    });
  }

  /// Tải lại danh sách; [only] = chỉ các doanh nghiệp này (tín hiệu realtime), giữ nguyên phần của doanh nghiệp khác.
  Future<void> reload({bool silent = false, Set<String>? only}) async {
    final sessions = [for (final s in wallet()) if (only == null || only.contains(s.tenantCode)) s];
    final withPersonal = personal != null && (only == null || only.contains(kConnectPersonalTenant));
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
      if (withPersonal) _reloadPersonal().then((ok) => ok ? okCount++ : null),
    ]);
    if (_disposed) return;
    if (only == null) _failed = sessions.isNotEmpty && okCount == 0 && _byTenant.isEmpty;
    _loading = false;
    _rebuild();
    // Hội thoại đã đọc hết (ở cổng web / máy khác) mà thông báo `connect:<mã-dn>:<id>` còn treo trên máy: gỡ (chỉ phần vừa tải).
    if (okCount > 0) {
      ChatNotices.sweep({for (final t in _items) if (only == null || only.contains(t.tenantCode)) t.conversation.id: t.conversation.unreadCount}, fetchedAt);
    }
  }

  /// Hội thoại vùng Cá nhân bằng thẻ cá nhân (`chat/conversations` của `ca-nhan`). Lần đầu có thẻ thì nghe realtime luôn.
  Future<bool> _reloadPersonal() async {
    final p = personal;
    if (p == null) return false;
    try {
      if (!await p.ensure()) return false;
      final session = p.session();
      if (session == null) return false;
      final list = await p.repository().listConversations();
      final first = _personalSession == null;
      _personalSession = session;
      _byTenant[kConnectPersonalTenant] = list;
      if (first && !_disposed) _syncSubscriptions();
      return true;
    } catch (_) {
      return false;
    }
  }

  void _rebuild() {
    final sessions = {for (final s in wallet()) s.tenantCode: s, kConnectPersonalTenant: ?_personalSession};
    final list = <CustomerThread>[
      for (final e in _byTenant.entries)
        if (sessions[e.key] != null)
          for (final c in e.value) CustomerThread(session: sessions[e.key]!, conversation: c),
    ];
    // Như chat nội bộ: ghim lên đầu (ghim sau đứng trên), còn lại theo tin mới nhất.
    _items = connectSortPinnedFirst(list, (t) => t.conversation, (t) => t.conversation.lastMessageAt ?? t.conversation.lastMessage?.createdAt);
    // Số trên icon app khách = tổng tin chưa đọc mọi doanh nghiệp (như huy hiệu tab Tin nhắn).
    if (!_disposed) {
      final total = unreadTotal;
      AppIconBadge.customerApp.value = total;
      unreadListenable.value = total;
      final groups = [for (final t in _items) if (t.isPersonal && t.conversation.isGroup) t]..sort((a, b) => a.title.toLowerCase().compareTo(b.title.toLowerCase()));
      final key = [for (final g in groups) '${g.conversation.id}|${g.title}|${g.conversation.avatarVersion}'].join(',');
      if (key != _groupsKey) {
        _groupsKey = key;
        personalGroupsListenable.value = groups;
      }
    }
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
    await reload(silent: true, only: {t.tenantCode});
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
    for (final l in _live.values) {
      l.removeListener(_syncPolling);
    }
    _live.clear();
    _poll?.dispose();
    _debounce?.cancel();
    unreadListenable.dispose();
    personalGroupsListenable.dispose();
    super.dispose();
  }
}
