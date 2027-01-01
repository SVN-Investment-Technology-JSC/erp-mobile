import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show ValueListenable, setEquals;
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import '../../../../core/realtime/realtime_service.dart';
import '../../../notifications/data/services/app_icon_badge.dart';
import '../../../notifications/domain/chat_push_logic.dart' show ChatActiveConversation, ChatInAppAlert, ChatInAppAlerts, ChatNotices;
import '../../domain/connect_staff_signal.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_presence.dart';
import '../../data/connect_services.dart';
import '../../../../core/config/app_environment.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_partner.dart';
import '../../domain/connect_repositories.dart';
import '../connect_list_tile.dart';
import '../inbox/connect_case_banner.dart';
import '../inbox/connect_inbox_view.dart' show ConnectInboxScope;
import '../../../chat/presentation/thread/chat_search_rank.dart';
import '../chat/connect_group_avatar.dart';
import '../../../../core/theme/colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Khách CỦA MÌNH ở tab con "Khách hàng" của danh sách chat nội bộ (web: tab Khách hàng của khung Chat): hội thoại riêng với khách mình mời/phụ trách, hội thoại mình là thành viên
/// (`GET chat-list`). Chỉ chạy khi đủ quyền (`connect.inbox.view` hoặc `connect.invite.manage`) VÀ máy chủ bật tính năng. Tải lại khi có sự kiện
/// realtime của kênh khách (gom nhịp) và theo chu kỳ dự phòng; lỗi mạng giữ danh sách cũ.
///
/// Hội thoại mình là KHÁCH ở doanh nghiệp khác bằng tài khoản ERP (`GET partner/conversations`) nằm lẫn trong danh sách này ([partners]), chỉ tên,
/// không nhãn riêng; người không có quyền Khách hàng ở công ty mình mà đang là khách của doanh nghiệp khác vẫn có tab (chỉ các hội thoại đó).
class ConnectChatListController extends ChangeNotifier {
  ConnectChatListController({
    ConnectInboxRepository? inbox,
    ConnectChatRepository? chat,
    ConnectPartnerRepository? partner,
    this.pollInterval = const Duration(seconds: 60),
    this.syncInboxUnread = false,
    this.announceAlerts = false,
    this.connectedPollInterval = const Duration(minutes: 5),
    ValueListenable<bool>? connection,
    bool Function(String conversationId)? viewing,
    math.Random? random,
  }) : _inboxOverride = inbox,
       _chatOverride = chat,
       _partnerOverride = partner,
       _connectionOverride = connection,
       _viewing = viewing ?? ((id) => ChatActiveConversation.current?.toLowerCase() == id.toLowerCase()),
       _random = random ?? math.Random();

  /// Socket đang sống: tín hiệu realtime đã đủ, hỏi lại dự phòng thưa hơn (web 5 phút); socket rớt: [pollInterval].
  final Duration connectedPollInterval;
  final ValueListenable<bool>? _connectionOverride;
  final bool Function(String conversationId) _viewing;

  ValueListenable<bool> get _connection => _connectionOverride ?? RealtimeService.instance.connection;

  /// Gom các tín hiệu cần tải lại trong khoảng này thành một lần gọi API (web `RELOAD_BATCH_MS`).
  static const Duration reloadBatch = Duration(milliseconds: 1200);

  final ConnectInboxRepository? _inboxOverride;
  final ConnectChatRepository? _chatOverride;
  final ConnectPartnerRepository? _partnerOverride;
  final math.Random _random;
  final Duration pollInterval;

  /// Mỗi lần tải lại thì làm mới luôn số của tab/mục "Khách hàng" ([ConnectInboxAccess.unread], `GET unread`). Chỉ bộ đếm nền bật
  /// (một nơi duy nhất gọi, không mỗi danh sách một lần).
  final bool syncInboxUnread;

  /// Báo trong app (banner / âm như tin nội bộ, [ChatInAppAlerts]) tin máy chủ đánh dấu `alert` mà "Của tôi" không tự báo: hội thoại ở "Chờ nhận",
  /// nhóm nhờ "Thêm người", cuộc gọi nhỡ của khách. Chỉ bộ đếm nền bật (một nơi duy nhất báo, không mỗi danh sách một lần).
  final bool announceAlerts;
  AuthProvider? _auth;

  /// Tổng tin chưa đọc của khách (cộng vào huy hiệu tab Nội bộ).
  static final ValueNotifier<int> unread = ValueNotifier<int>(0);

  List<ConnectInboxItem> _items = const [];

  /// Khách CỦA MÌNH (`chat-list`): số chưa đọc, menu "Thêm vào nhóm"… luôn theo danh sách này, không theo bộ lọc.
  List<ConnectInboxItem> get items => _items;

  /// Bộ lọc của danh sách khách (thay cho màn Khách hàng riêng đã bỏ): Của tôi | Chờ nhận | Tất cả | Đã xong. "Chờ nhận" / "Tất cả"
  /// chỉ khi có quyền quản lý hộp thư (`connect.inbox.manage`); "Đã xong" khi xem được hộp thư (`connect.inbox.view`).
  ConnectInboxScope _scope = ConnectInboxScope.mine;
  ConnectInboxScope get scope => _scope;
  List<ConnectInboxItem> _scoped = const [];
  int _waitingCount = 0;
  bool _scopeLoading = false;

  /// Đang tải lần đầu của bộ lọc vừa chọn (chưa vẽ "trống").
  bool get scopeLoading => _scopeLoading;

  /// Số hội thoại chưa ai nhận (chip "Chờ nhận"); 0 khi không có quyền quản lý.
  int get waitingCount => _waitingCount;
  bool _canManage = false;
  bool _canView = false;

  /// Các bộ lọc người này dùng được (luôn có "Của tôi"). Chat với khách là RIÊNG TƯ (01/01/2027, máy chủ luôn `canViewAll: false`): không còn
  /// "Tất cả" khách của công ty; còn "Chờ nhận" (hộp thư chung) và "Đã xong" (của mình).
  List<ConnectInboxScope> get scopes => [
    ConnectInboxScope.mine,
    if (_staffEnabled && _canManage) ConnectInboxScope.waiting,
    if (_staffEnabled && (_canView || _canManage)) ConnectInboxScope.done,
  ];

  /// Danh sách đang hiện theo bộ lọc (ô tìm lọc tiếp trong danh sách này).
  List<ConnectInboxItem> get visibleItems => !_staffEnabled ? const [] : (_scope == ConnectInboxScope.mine ? _items : _scoped);

  List<ConnectPartnerConversation> _partners = const [];

  /// Hội thoại mình là khách ở doanh nghiệp khác (tài khoản ERP).
  List<ConnectPartnerConversation> get partners => _partners;

  /// Hội thoại phía khách hiện theo bộ lọc: lẫn trong "Của tôi" và "Tất cả" (như web), không ở "Chờ nhận" / "Đã xong".
  List<ConnectPartnerConversation> get visiblePartners => _scope == ConnectInboxScope.mine || _scope == ConnectInboxScope.all ? _partners : const [];

  /// Có chat với khách của công ty mình (quyền + máy chủ bật). false mà [enabled] = chỉ có hội thoại phía khách ở doanh nghiệp khác.
  bool _staffEnabled = false;
  bool get staffEnabled => _staffEnabled;

  /// Đổi bộ lọc rồi tải lại; bộ lọc không được phép thì bỏ qua.
  Future<void> setScope(ConnectInboxScope next) async {
    if (next == _scope || !scopes.contains(next)) return;
    _scope = next;
    _scoped = const [];
    _scopeLoading = next != ConnectInboxScope.mine;
    notifyListeners();
    await reload();
  }

  bool _enabled = false;
  bool get enabled => _enabled;
  bool _canInvite = false;

  /// Nút "Mời khách" ở thanh công cụ (đã bật tính năng và có quyền mời).
  bool get canInvite => _staffEnabled && _canInvite;

  StreamSubscription<ConnectEvent>? _sub;
  StreamSubscription<void>? _partnerSub;
  Timer? _partnerDebounce;
  int _partnerSeq = 0;
  PollingController? _poll;
  Timer? _debounce;
  bool _disposed = false;
  int _seq = 0;

  ConnectInboxRepository get _inbox => _inboxOverride ?? (ConnectServices.instance..ensureReady()).inbox;
  ConnectChatRepository get _chat => _chatOverride ?? (ConnectServices.instance..ensureReady()).staffChat;
  ConnectInboxRepository get inbox => _inbox;
  ConnectChatRepository get chat => _chat;
  ConnectPartnerRepository get partner => _partnerOverride ?? (ConnectServices.instance..ensureReady()).partner;

  /// Khung chat phía khách của doanh nghiệp [tenantCode] (cầu nối, phiên ERP).
  ConnectChatRepository partnerChat(String tenantCode) => partner.chatFor(tenantCode);

  /// Được dùng tài khoản ERP làm khách của doanh nghiệp khác (nhân viên đang đăng nhập, kênh khách bật ở bản build).
  static bool partnerAllowed(AuthProvider auth) => AppEnvironment.connectStaffEnabled && auth.isLoggedIn && !auth.isCustomerSession;

  /// Bật theo quyền của [auth]; không đủ quyền thì không gọi máy chủ.
  Future<void> start(AuthProvider auth) async {
    // Số chưa đọc là chung toàn app (huy hiệu tab Nội bộ). Người không được chat với khách thì về 0; người được thì giữ số hiện có
    // tới khi tải xong (mở màn Chat không làm huy hiệu nháy về 0). Đổi người/đăng xuất đã về 0 ở [ConnectUnreadWatcher.unbind].
    final partnerOk = partnerAllowed(auth);
    if (!ConnectInboxAccess.canChat(auth) && !partnerOk) {
      unread.value = 0;
      return;
    }
    _auth = auth;
    _canInvite = ConnectInboxAccess.canInvite(auth);
    _canManage = ConnectInboxAccess.canManage(auth);
    _canView = ConnectInboxAccess.canView(auth);
    var ok = false;
    if (ConnectInboxAccess.canChat(auth)) {
      final known = ConnectInboxAccess.cachedChat(auth);
      ok = known ?? await ConnectInboxAccess.resolveChat(auth, repository: _inboxOverride);
    }
    if (_disposed) return;
    // Không có chat với khách của công ty mình: vẫn có tab khi đang là khách của doanh nghiệp khác bằng tài khoản ERP (web chat-tab).
    var partnerOnly = false;
    if (!ok && partnerOk) {
      try {
        partnerOnly = (await partner.tenants()).isNotEmpty;
      } catch (_) {
        partnerOnly = false;
      }
      // Công ty bật Connect: mọi nhân viên có tab Khách hàng (chat người quen qua vùng Cá nhân, nút Danh bạ), kể cả chưa là khách ở đâu.
      if (!partnerOnly && !_disposed) {
        try {
          partnerOnly = await _inbox.isConnectEnabled();
        } catch (_) {
          partnerOnly = false;
        }
      }
      if (_disposed) return;
    }
    if (!ok && !partnerOnly) {
      unread.value = 0;
      return;
    }
    _staffEnabled = ok;
    _enabled = true;
    notifyListeners();
    // "Đang nhập" không đổi danh sách: bỏ qua (không tải lại theo từng nhịp gõ).
    // Tín hiệu của khách công ty mình tới rất dày: chỉ tải lại phần đó (không kéo theo các doanh nghiệp khác).
    // Tín hiệu kèm mã + dòng xem trước: sửa dòng tại chỗ; chỉ tải lại khi dòng chưa có / đổi thành viên, phụ trách / bản không mã.
    if (ok) _sub = _chat.events().where((e) => e.kind != ConnectEventKind.typing).listen(_onStaffEvent, onError: (_) {});
    // `connect.customer.changed` (socket nhân viên đã vào phòng khách của mình ở doanh nghiệp khác): chỉ tải lại phần đó.
    if (partnerOk) _partnerSub = partner.changes().listen((_) => _schedulePartnerReload(), onError: (_) {});
    ConnectInboxAccess.refreshPulse.addListener(_onRefreshPulse);
    _wasConnected = _connection.value;
    _connection.addListener(_onConnection);
    _poll = PollingController(
      name: 'connect_chat_list',
      interval: pollInterval,
      intervalResolver: () => _connection.value ? connectedPollInterval : pollInterval,
      rescheduleOn: _connection,
      onTick: reload,
    )..start();
    await reload();
  }

  bool _wasConnected = false;

  /// Socket nối lại sau khi rớt: tải bù một lần (có thể đã lỡ tín hiệu).
  void _onConnection() {
    final now = _connection.value;
    if (now && !_wasConnected && !_disposed) unawaited(reload());
    _wasConnected = now;
  }

  void _onStaffEvent(ConnectEvent e) {
    if (_disposed) return;
    final signal = e.staffSignal;
    final me = _auth?.userId ?? '';
    // Mình đã đọc hội thoại khách này ở máy khác (web, trợ lý): gỡ thông báo tin khách còn treo trên máy này.
    if (signal != null && signal.change == 'read' && signal.actorType == 'staff' && me.isNotEmpty && signal.actorId?.toLowerCase() == me.toLowerCase()) {
      ChatNotices.dismiss(signal.conversationId);
    }
    if (announceAlerts && connectStaffSignalNeedsAlert(signal, _items, viewing: _viewing)) unawaited(_announce(signal!));
    final items = applyConnectStaffSignal(_items, signal, me: me, viewing: _viewing);
    final scoped = _scope == ConnectInboxScope.mine ? null : applyConnectStaffSignal(_scoped, signal, me: me, viewing: _viewing);
    if (items.changed || scoped?.changed == true) {
      _items = items.items;
      if (scoped != null) _scoped = scoped.items;
      _syncUnread();
      notifyListeners();
    }
    // Dòng có tin mới chưa có ở bộ lọc "Đã xong": không kéo cuộc vào (cuộc mới vì có tin không thuộc "Đã xong").
    final scopedReload = scoped?.reload == true && (signal?.change != 'message' || _scope != ConnectInboxScope.done);
    if (items.reload || scopedReload) _scheduleReload(staffOnly: true);
  }

  /// Báo tin [signal] trong app: tên khách / nhóm lấy từ dòng đã tải (bộ lọc đang xem) hoặc tải hội thoại theo mã (API kiểm quyền); lỗi vẫn báo
  /// với chữ chung (thông báo đẩy của máy chủ cùng thẻ sẽ thay nếu tới sau).
  Future<void> _announce(ConnectStaffSignal signal) async {
    final at = DateTime.now();
    final id = signal.conversationId.toLowerCase();
    ConnectInboxItem? item;
    for (final i in [..._scoped, ..._items]) {
      if (i.conversation.id.toLowerCase() == id) {
        item = i;
        break;
      }
    }
    if (item == null) {
      try {
        item = await _inbox.conversation(signal.conversationId);
      } catch (_) {
        item = null;
      }
    }
    if (_disposed) return;
    final text = connectStaffAlertText(signal, item);
    ChatInAppAlerts.announce(
      ChatInAppAlert(conversationId: id, title: text.title, body: text.body, call: signal.alert == 'call', messageId: signal.messageId, at: at),
    );
  }

  /// Tín hiệu phía khách tới mọi máy của mình: lệch nhịp ngẫu nhiên (400–1300 ms) rồi gom thành một lần tải danh sách doanh nghiệp khác.
  void _schedulePartnerReload() {
    if (_disposed) return;
    _partnerDebounce?.cancel();
    _partnerDebounce = Timer(Duration(milliseconds: 400 + _random.nextInt(900)), reloadPartners);
  }

  /// Tải lại hội thoại phía khách ở doanh nghiệp khác; lỗi thì giữ danh sách cũ.
  Future<void> reloadPartners() async {
    final auth = _auth;
    if (!_enabled || _disposed || auth == null || !partnerAllowed(auth)) return;
    final seq = ++_partnerSeq;
    final fetchedAt = DateTime.now();
    try {
      final r = await partner.conversations();
      if (_disposed || seq != _partnerSeq) return;
      _partners = r.items;
      // Hội thoại phía khách đã đọc hết (ở web / máy khác): gỡ thông báo `connect:<mã-dn>:<id>` còn treo.
      ChatNotices.sweep({for (final p in r.items) p.conversation.id: p.conversation.unreadCount}, fetchedAt);
      _syncUnread();
      notifyListeners();
      _watchPartnerPresence();
    } catch (_) {
      // giữ danh sách cũ
    }
  }

  // ---- trạng thái trực tuyến ở dòng 1-1 (svn-connect.md 4.3.15): khách của mình (máy chủ áp cài đặt riêng tư của khách) và nhân viên của
  // doanh nghiệp mình là khách. Trạng thái là phụ: lỗi thì không hiện chấm, danh sách vẫn chạy.
  ConnectPresenceStore? _staffPresence;
  VoidCallback? _offStaffPresence;
  Set<String> _staffPresenceIds = const {};
  final Map<String, (ConnectPresenceStore, VoidCallback, Set<String>)> _partnerPresence = {};

  void _onPresence() {
    if (!_disposed) notifyListeners();
  }

  void _watchStaffPresence() {
    final ids = {for (final i in visibleItems) if (!i.conversation.isGroup) i.conversation.id.toLowerCase()}.take(connectPresenceMaxIds * 2).toSet();
    if (setEquals(ids, _staffPresenceIds)) return;
    try {
      final store = _staffPresence ??= ConnectPresenceStore.of(_chat)..addListener(_onPresence);
      final off = store.watch(ids);
      _offStaffPresence?.call();
      _offStaffPresence = off;
      _staffPresenceIds = ids;
    } catch (_) {}
  }

  void _watchPartnerPresence() {
    final byTenant = <String, Set<String>>{};
    for (final p in _partners) {
      if (!p.conversation.isGroup) (byTenant[p.tenantCode] ??= {}).add(p.conversation.id.toLowerCase());
    }
    for (final code in _partnerPresence.keys.toList()) {
      if (byTenant.containsKey(code)) continue;
      final (store, off, _) = _partnerPresence.remove(code)!;
      store.removeListener(_onPresence);
      off();
    }
    byTenant.forEach((code, ids) {
      final old = _partnerPresence[code];
      if (old != null && setEquals(old.$3, ids)) return;
      try {
        final store = old?.$1 ?? (ConnectPresenceStore.of(partnerChat(code))..addListener(_onPresence));
        final off = store.watch(ids);
        old?.$2();
        _partnerPresence[code] = (store, off, ids);
      } catch (_) {}
    });
  }

  /// Người bên kia của dòng 1-1 đang trực tuyến (chấm xanh ở ảnh).
  bool onlineOf(ConnectChatListEntry entry) {
    final c = entry.conversation;
    if (c.isGroup) return false;
    final p = entry.partner;
    if (p != null) return _partnerPresence[p.tenantCode]?.$1.onlineOf(c.id) ?? false;
    return _staffPresence?.onlineOf(c.id) ?? false;
  }

  void _stopPresence() {
    _staffPresence?.removeListener(_onPresence);
    _offStaffPresence?.call();
    _offStaffPresence = null;
    for (final (store, off, _) in _partnerPresence.values) {
      store.removeListener(_onPresence);
      off();
    }
    _partnerPresence.clear();
  }

  void _syncUnread() => unread.value = connectChatListUnread(_items) + connectPartnerListUnread(_partners);

  /// Gom mọi tín hiệu trong một nhịp ([reloadBatch] + lệch ngẫu nhiên tới 400 ms) thành MỘT lần tải; tín hiệu tới thêm trong nhịp không dời lịch.
  /// [staffOnly]: tín hiệu `connect.staff.changed` chỉ tải lại khách của công ty mình; nhịp làm mới chung tải cả hai phần.
  ///
  /// [soon]: yêu cầu làm mới của chính máy này (vừa đọc / vừa thao tác, [ConnectInboxAccess.refreshPulse]): tải sau 400 ms, kéo sớm lịch đang chờ.
  void _scheduleReload({bool staffOnly = false, bool soon = false}) {
    if (_disposed) return;
    _pendingBoth = !staffOnly || _pendingBoth;
    final delay = soon ? const Duration(milliseconds: 400) : reloadBatch + Duration(milliseconds: _random.nextInt(400));
    final due = DateTime.now().add(delay);
    if (_debounce?.isActive == true && !due.isBefore(_debounceDue ?? due)) return;
    _debounce?.cancel();
    _debounceDue = due;
    _debounce = Timer(delay, () {
      _debounceDue = null;
      final both = _pendingBoth;
      _pendingBoth = false;
      unawaited(reload(staffOnly: !both));
    });
  }

  DateTime? _debounceDue;

  void _onRefreshPulse() => _scheduleReload(soon: true);

  bool _pendingBoth = false;

  /// Lần tải danh sách khách gần nhất lỗi (giữ danh sách cũ): số trên icon không đặt theo số cũ ([ConnectUnreadWatcher]).
  bool _lastReloadFailed = false;

  /// Tải lại danh sách; [staffOnly] bỏ phần hội thoại ở doanh nghiệp khác.
  Future<void> reload({bool staffOnly = false}) async {
    if (!_enabled || _disposed) return;
    final auth = _auth;
    if (!staffOnly && auth != null && partnerAllowed(auth)) unawaited(reloadPartners());
    if (!_staffEnabled) return;
    final seq = ++_seq;
    if (syncInboxUnread && auth != null) unawaited(ConnectInboxAccess.refreshUnread(auth, repository: _inboxOverride));
    final scope = _scope;
    final fetchedAt = DateTime.now();
    try {
      final results = await Future.wait([
        _inbox.chatList(),
        if (scope != ConnectInboxScope.mine) _inbox.listConversations(filter: connectInboxScopeFilter(scope, canManage: _canManage)),
        // Số trên chip "Chờ nhận": hội thoại chưa ai phụ trách và chưa xong.
        if (_canManage && scope != ConnectInboxScope.waiting) _inbox.listConversations(filter: const ConnectInboxFilter(onlyUnassigned: true)),
      ]);
      if (_disposed || seq != _seq) return;
      _lastReloadFailed = false;
      _items = results[0];
      _syncUnread();
      // Hội thoại khách đã đọc hết (đọc trên web / trợ lý / máy khác) mà thông báo còn treo: gỡ.
      ChatNotices.sweep({for (final i in _items) i.conversation.id: i.conversation.unreadCount}, fetchedAt);
      if (scope != ConnectInboxScope.mine && scope == _scope) {
        final list = results[1];
        _scoped = scope == ConnectInboxScope.waiting ? [for (final i in list) if (connectCaseStateOf(i) == ConnectCaseState.waiting) i] : list;
        _scopeLoading = false;
      }
      if (_canManage) {
        final waiting = scope == ConnectInboxScope.waiting ? _scoped : results.last;
        _waitingCount = waiting.where((i) => connectCaseStateOf(i) == ConnectCaseState.waiting).length;
      }
      notifyListeners();
      _watchStaffPresence();
    } catch (_) {
      // giữ danh sách cũ
      if (seq == _seq) _lastReloadFailed = true;
      if (!_disposed && seq == _seq && _scopeLoading) {
        _scopeLoading = false;
        notifyListeners();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _connection.removeListener(_onConnection);
    _stopPresence();
    _sub?.cancel();
    _partnerSub?.cancel();
    ConnectInboxAccess.refreshPulse.removeListener(_onRefreshPulse);
    _poll?.dispose();
    _debounce?.cancel();
    _partnerDebounce?.cancel();
    super.dispose();
  }
}

/// Giữ số tin chưa đọc của KHÁCH ([ConnectChatListController.unread]) cập nhật cho cả app (bong bóng chat, huy hiệu), kể cả khi chưa
/// mở màn Chat: một bộ đếm nền theo người dùng/doanh nghiệp đang đăng nhập; đăng xuất hoặc đổi người thì dừng và về 0.
class ConnectUnreadWatcher {
  ConnectUnreadWatcher._();

  static ConnectChatListController? _controller;
  static String? _key;
  static AppLifecycleListener? _lifecycle;

  static void bind(AuthProvider auth) {
    final key = auth.isLoggedIn && !auth.isCustomerSession ? '${auth.tenantId ?? auth.tenantSlug ?? ''}|${auth.userId ?? ''}' : null;
    if (key == _key) return;
    unbind();
    if (key == null) return;
    _key = key;
    _controller = ConnectChatListController(pollInterval: const Duration(seconds: 45), syncInboxUnread: true, announceAlerts: true);
    // Quay lại app (tin khách tới lúc ở nền): làm mới số ngay, không chờ hết chu kỳ.
    _lifecycle = AppLifecycleListener(onResume: ConnectInboxAccess.requestRefresh);
    // Đọc ở nơi khác lúc app ở nền (gói `chat.read`): số trên icon tải lại tin khách rồi mới đặt.
    AppIconBadge.addReloader(_reloadForBadge);
    unawaited(_controller!.start(auth));
  }

  static Future<void> _reloadForBadge() async {
    final controller = _controller;
    if (controller == null) return;
    await controller.reload();
    if (controller._lastReloadFailed) throw StateError('connect unread unavailable');
  }

  /// Vừa vào doanh nghiệp khác bằng tài khoản ERP: dựng lại bộ đếm (người chưa có tab Khách hàng giờ có hội thoại phía khách để đếm).
  static void rebind(AuthProvider auth) {
    if (_key == null) return;
    final controller = _controller;
    // Đã chạy (có tab): chỉ tải lại phần doanh nghiệp khác.
    if (controller != null && controller.enabled) {
      unawaited(controller.reloadPartners());
      return;
    }
    unbind();
    bind(auth);
  }

  static void unbind() {
    AppIconBadge.removeReloader(_reloadForBadge);
    _controller?.dispose();
    _controller = null;
    _lifecycle?.dispose();
    _lifecycle = null;
    _key = null;
    ConnectChatListController.unread.value = 0;
    ConnectInboxAccess.unread.value = 0;
  }
}

/// Số chưa đọc một hội thoại khách đóng góp vào chấm đỏ / số trên icon, cùng luật với cuộc nội bộ và máy chủ (web `unreadWeight`, máy chủ
/// `connectStaffUnreadTotals`): đang tắt thông báo (tắt có hạn đã hết hạn thì tính lại) chỉ tính tin NHẮC mình (đích danh hoặc `@all`); còn lại
/// số chưa đọc; không có tin chưa đọc mà đánh dấu "chưa đọc" thì tính 1.
int connectConversationUnreadWeight(ConnectConversation c, DateTime at) {
  final unread = c.unreadCount < 0 ? 0 : c.unreadCount;
  if (c.isMutedAt(at)) return math.min(c.unreadMentionCount < 0 ? 0 : c.unreadMentionCount, unread);
  if (unread > 0) return unread;
  return c.markedUnread ? 1 : 0;
}

/// Số tin chưa đọc của khách cộng vào biểu tượng chat / tab Nội bộ, đúng như `unreadTotal` của máy chủ và web: cộng
/// [connectConversationUnreadWeight] của từng hội thoại, mỗi hội thoại chỉ tính một lần.
int connectChatListUnread(List<ConnectInboxItem> items, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final seen = <String>{};
  var total = 0;
  for (final i in items) {
    final c = i.conversation;
    if (!seen.add(c.id)) continue;
    total += connectConversationUnreadWeight(c, at);
  }
  return total;
}

/// Số tin chưa đọc của các hội thoại phía khách ở doanh nghiệp khác (cùng luật với [connectChatListUnread]).
int connectPartnerListUnread(List<ConnectPartnerConversation> items, {DateTime? now}) {
  final at = now ?? DateTime.now();
  final seen = <String>{};
  var total = 0;
  for (final p in items) {
    if (!seen.add(p.itemId)) continue;
    total += connectConversationUnreadWeight(p.conversation, at);
  }
  return total;
}

/// Một dòng của tab Khách hàng: hội thoại với khách của công ty mình ([staff]) hoặc hội thoại mình là khách ở doanh nghiệp khác ([partner]).
/// Hai loại nằm lẫn, xếp chung (ghim trước, rồi mới nhất), cùng một khung dòng; không nhãn phân biệt.
class ConnectChatListEntry {
  const ConnectChatListEntry.staff(ConnectInboxItem this.staff) : partner = null;
  const ConnectChatListEntry.partner(ConnectPartnerConversation this.partner) : staff = null;
  final ConnectInboxItem? staff;
  final ConnectPartnerConversation? partner;

  ConnectConversation get conversation => staff?.conversation ?? partner!.conversation;

  /// Mã dòng (không trùng giữa hai loại).
  String get key => staff?.conversation.id ?? partner!.itemId;

  DateTime? get activityAt => staff != null ? connectChatActivityAt(staff!) : (partner!.conversation.lastMessageAt ?? partner!.conversation.createdAt)?.toUtc();
}

/// Ô tìm khớp hội thoại phía khách: tên đang hiện, tên thật (khi có tên gợi nhớ), tên doanh nghiệp (bỏ dấu).
bool connectPartnerListMatches(ConnectPartnerConversation p, String query) {
  final q = query.trim();
  if (q.isEmpty) return true;
  final needle = foldVietnamese(q);
  return [p.title, p.realTitle, p.tenant.tenantName].any((n) => foldVietnamese(n).contains(needle));
}

/// Gộp hai loại dòng của tab Khách hàng theo ô tìm [query], xếp như chat nội bộ (ghim trước, rồi hoạt động mới nhất).
List<ConnectChatListEntry> mergeConnectChatEntries(List<ConnectInboxItem> staff, List<ConnectPartnerConversation> partners, {String query = ''}) => connectSortPinnedFirst<ConnectChatListEntry>(
  [
    for (final i in staff)
      if (connectChatListMatches(i, query)) ConnectChatListEntry.staff(i),
    for (final p in partners)
      if (connectPartnerListMatches(p, query)) ConnectChatListEntry.partner(p),
  ],
  (e) => e.conversation,
  (e) => e.activityAt,
);

/// Mốc xếp thứ tự của hội thoại khách: tin cuối, chưa có tin thì lúc mời (tạo khách).
/// Mốc "mới nhất" của một dòng khách: tin cuối; chưa có tin thì lúc khách vào; khách chưa mở link mời thì lúc mời (lúc tạo hội thoại),
/// để khách vừa mời không bị dồn xuống cuối danh sách.
DateTime? connectChatActivityAt(ConnectInboxItem item) =>
    (item.conversation.lastMessageAt ?? item.customer?.joinedAt ?? item.conversation.createdAt)?.toUtc();

/// Ô tìm chung khi đang ở tab "Khách hàng": khớp tên hội thoại/tên khách/nhóm của khách (bỏ dấu), hoặc số điện thoại
/// (gõ 0912..., 912..., 84912... đều ra; cần ít nhất 3 chữ số).
bool connectChatListMatches(ConnectInboxItem item, String query) {
  final q = query.trim();
  if (q.isEmpty) return true;
  final needle = foldVietnamese(q);
  final customer = item.customer;
  final names = [item.conversation.title, item.conversation.alias ?? '', customer?.displayName ?? '', ...?customer?.groupTitles];
  if (names.any((n) => foldVietnamese(n).contains(needle))) return true;
  final digits = q.replaceAll(RegExp(r'\D'), '');
  final phone = (customer?.phone ?? '').replaceAll(RegExp(r'\D'), '');
  if (digits.length < 3 || phone.isEmpty) return false;
  final local = phone.startsWith('84') ? '0${phone.substring(2)}' : phone;
  return phone.contains(digits) || local.contains(digits);
}

/// Xếp hội thoại khách như chat nội bộ: ghim lên đầu (ghim sau đứng trên), còn lại theo hoạt động mới nhất (tin cuối, chưa có tin thì lúc
/// mời); cùng mốc giữ thứ tự máy chủ.
List<ConnectInboxItem> sortConnectChatItemsByLatest(List<ConnectInboxItem> items) => connectSortPinnedFirst(items, (i) => i.conversation, connectChatActivityAt);

/// Dòng phụ: tin cuối ("Bạn: ..."), chưa có tin thì trạng thái lời mời.
String connectChatListPreview(ConnectInboxItem item, {required String selfId}) {
  final text = connectPreviewText(item.conversation, selfId: selfId);
  if (text.isNotEmpty) return text;
  return item.customer?.pending == true ? 'connect.chat.list_pending'.tr() : 'connect.chat.list_joined'.tr();
}

/// Bộ lọc máy chủ của từng nhóm xem (trừ "Của tôi" dùng `chat-list`). "Đã xong" của người không quản lý hộp thư: chỉ khách mình phụ trách.
ConnectInboxFilter connectInboxScopeFilter(ConnectInboxScope scope, {required bool canManage}) => switch (scope) {
  ConnectInboxScope.mine => const ConnectInboxFilter(onlyMine: true),
  ConnectInboxScope.waiting => const ConnectInboxFilter(onlyUnassigned: true),
  ConnectInboxScope.all => const ConnectInboxFilter(),
  // Chat riêng tư: "Đã xong" chỉ của mình (không còn xem mọi khách của công ty).
  ConnectInboxScope.done => const ConnectInboxFilter(status: ConnectInboxStatus.resolved, onlyMine: true),
};

String connectInboxScopeLabel(ConnectInboxScope s) => switch (s) {
  ConnectInboxScope.mine => 'connect.inbox.filter.mine'.tr(),
  ConnectInboxScope.waiting => 'connect.case.waiting'.tr(),
  ConnectInboxScope.all => 'connect.inbox.filter.all'.tr(),
  ConnectInboxScope.done => 'connect.case.done'.tr(),
};

/// Icon (và vị trí icon web gán được) của từng nhóm xem.
({String slot, IconData icon}) connectInboxScopeIcon(ConnectInboxScope s) => switch (s) {
  ConnectInboxScope.mine => (slot: MobileIconSlots.connectInboxMine, icon: LucideIcons.user),
  ConnectInboxScope.waiting => (slot: MobileIconSlots.connectInboxWaiting, icon: LucideIcons.inbox),
  ConnectInboxScope.all => (slot: MobileIconSlots.connectInboxAll, icon: LucideIcons.users),
  ConnectInboxScope.done => (slot: MobileIconSlots.connectInboxDone, icon: LucideIcons.circleCheck),
};

/// Trạng thái trống (một dòng) của từng nhóm xem.
String connectInboxScopeEmpty(ConnectInboxScope s) => switch (s) {
  ConnectInboxScope.mine => 'connect.inbox.empty_mine'.tr(),
  ConnectInboxScope.waiting => 'connect.inbox.empty_waiting'.tr(),
  ConnectInboxScope.all => 'connect.inbox.empty'.tr(),
  ConnectInboxScope.done => 'connect.inbox.empty_done'.tr(),
};

/// Hàng chip bộ lọc ở ĐẦU danh sách khách (không nằm trong thanh tab, nên tab Khách hàng nào dựng danh sách này cũng có): Của tôi |
/// Chờ nhận (số) | Tất cả | Đã xong. Cuộn ngang khi hẹp / chữ to. Chỉ một bộ lọc thì không vẽ.
class ConnectCustomerScopeBar extends StatelessWidget {
  const ConnectCustomerScopeBar({super.key, required this.controller, this.trailing});
  final ConnectChatListController controller;

  /// Nút thêm cuối hàng (nút "Danh bạ" người quen, cạnh bộ lọc).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scopes = controller.scopes;
    final extra = trailing;
    if (scopes.length < 2 && extra == null) return const SizedBox.shrink();
    Widget chip(ConnectInboxScope s) {
      final selected = controller.scope == s;
      final count = s == ConnectInboxScope.waiting ? controller.waitingCount : 0;
      return Padding(
        padding: const EdgeInsets.only(right: 5),
        child: ChoiceChip(
          key: Key('customerScope_${s.name}'),
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6),
          selected: selected,
          showCheckmark: false,
          onSelected: (_) => controller.setScope(s),
          selectedColor: AppColors.emerald,
          backgroundColor: WebPalette.neutral100,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          visualDensity: VisualDensity.compact,
          labelPadding: const EdgeInsets.symmetric(horizontal: 2),
          materialTapTargetSize: MaterialTapTargetSize.padded,
          label: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              BrandSlotIcon.lucide(connectInboxScopeIcon(s).slot, connectInboxScopeIcon(s).icon, size: 14, color: selected ? Colors.white : WebPalette.neutral500),
              const SizedBox(width: 4),
              Text(connectInboxScopeLabel(s), maxLines: 1, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: selected ? Colors.white : WebPalette.neutral700)),
              if (count > 0) ...[
                const SizedBox(width: 5),
                Container(
                  key: const Key('customerScopeWaitingCount'),
                  height: 18,
                  constraints: const BoxConstraints(minWidth: 18),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: selected ? Colors.white : Colors.redAccent, borderRadius: BorderRadius.circular(9)),
                  child: Text(count > 99 ? '99+' : '$count', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: selected ? AppColors.emerald : Colors.white)),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      key: const Key('customerScopeBar'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(16, 0, 10, 2),
      child: Row(children: [if (scopes.length >= 2) for (final s in scopes) chip(s), ?extra]),
    );
  }
}

/// Dòng hội thoại khách trong tab con "Khách hàng" của danh sách chat: cùng khung với dòng chat nội bộ (đã nằm riêng một tab nên không cần nhãn "Khách").
class ConnectChatListRow extends StatelessWidget {
  const ConnectChatListRow({
    super.key,
    required this.item,
    required this.selfId,
    required this.onTap,
    this.onLongPress,
    this.timeText,
    this.repository,
    this.showCase = false,
    this.preview,
    this.online = false,
  });

  /// Hội thoại mình là khách ở doanh nghiệp khác bằng tài khoản ERP: cùng khung dòng, chỉ tên (không nhãn riêng).
  factory ConnectChatListRow.partner({
    Key? key,
    required ConnectPartnerConversation partner,
    required VoidCallback onTap,
    VoidCallback? onLongPress,
    String? timeText,
    ConnectChatRepository? repository,
    bool online = false,
  }) => ConnectChatListRow(
        key: key,
        online: online,
        item: ConnectInboxItem(conversation: partner.conversation.copyWith(title: partner.realTitle), status: ConnectInboxStatus.open),
        selfId: partner.customerId,
        onTap: onTap,
        onLongPress: onLongPress,
        timeText: timeText,
        repository: repository,
        // Chưa có tin: để trống (không có trạng thái lời mời như khách của công ty mình).
        preview: connectPreviewText(partner.conversation, selfId: partner.customerId),
      );

  /// Dòng phụ dựng sẵn; null = theo [connectChatListPreview].
  final String? preview;

  /// Người bên kia (1-1) đang trực tuyến: chấm xanh ở ảnh như dòng chat nội bộ.
  final bool online;

  /// Hiện nhãn Chờ nhận / Đã xong cạnh tên (bộ lọc "Tất cả").
  final bool showCase;
  final ConnectInboxItem item;
  final String selfId;
  final VoidCallback onTap;

  /// Kênh chat để tải ảnh nhóm (nhóm có ảnh); null thì vẽ biểu tượng.
  final ConnectChatRepository? repository;

  /// Nhấn giữ: menu thao tác với khách (phụ trách, giao trao đổi, mời đồng nghiệp, tạo nhóm...), như menu nhấn giữ của chat nội bộ.
  final VoidCallback? onLongPress;

  /// Giờ đã định dạng như dòng chat nội bộ (truyền từ danh sách để giống hệt).
  final String? timeText;

  @override
  Widget build(BuildContext context) {
    final c = item.conversation;
    final unread = c.unreadCount > 0 || c.markedUnread;
    final title = c.displayTitle;
    // Nền trắng nằm trên Material riêng của dòng (không phải DecoratedBox bọc ListTile): hiệu ứng chạm của ListTile vẽ lên được.
    return Material(
      key: Key('connectChatRow_${c.id}'),
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        // Ghim: viền xanh như dòng chat nội bộ đã ghim.
        side: BorderSide(color: c.pinned ? AppColors.emerald.withValues(alpha: 0.35) : WebPalette.neutral100),
      ),
      child: ListTile(
        onTap: onTap,
        onLongPress: onLongPress,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        leading: ConnectOnlineDot(
          online: online && !c.isGroup,
          child: ConnectConversationAvatar(name: title, conversationId: c.id, group: c.isGroup, avatarVersion: c.avatarVersion, repository: repository, size: 40),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: unread ? FontWeight.w800 : FontWeight.w600, color: WebPalette.neutral900),
              ),
            ),
            // Dòng NHÓM (web trả `kind:'group'` trong chat-list): nhãn "Nhóm" + biểu tượng nhóm (avatar bên trái đã là nhóm).
            if (c.isGroup)
              Padding(
                key: Key('connectChatGroup_${c.id}'),
                padding: const EdgeInsets.only(left: 6),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.connectInboxGroupBadge, LucideIcons.users, size: 11, color: WebPalette.neutral500),
                      const SizedBox(width: 3),
                      Text('Nhóm', style: TextStyle(fontSize: 10.5, color: WebPalette.neutral500, fontWeight: FontWeight.w600)),
                    ],
                  ),
                ),
              ),
            if (c.pinned)
              Padding(
                key: Key('connectChatPinned_${c.id}'),
                padding: const EdgeInsets.only(left: 4),
                child: BrandSlotIcon.lucide(MobileIconSlots.connectConversationPin, LucideIcons.pin, size: 13.5, color: AppColors.emerald),
              ),
            if (c.isMutedNow)
              Padding(
                key: Key('connectChatMuted_${c.id}'),
                padding: const EdgeInsets.only(left: 4),
                child: BrandSlotIcon.lucide(MobileIconSlots.connectConversationMute, LucideIcons.bellOff, size: 13.5, color: WebPalette.neutral400),
              ),
          ],
        ),
        subtitle: Row(
          children: [
            // Bộ lọc "Tất cả": nhãn Chờ nhận / Đã xong đầu dòng phụ (dòng tên giữ chỗ cho tên dài).
            if (showCase && connectCaseStateOf(item) != ConnectCaseState.handling) ...[
              ConnectCasePill(connectCaseStateOf(item), key: Key('connectChatCase_${c.id}')),
              const SizedBox(width: 6),
            ],
            Expanded(
              child: Text(
                preview ?? connectChatListPreview(item, selfId: selfId),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: unread ? WebPalette.neutral900 : WebPalette.neutral500, fontWeight: unread ? FontWeight.w600 : FontWeight.normal),
              ),
            ),
          ],
        ),
        trailing: unread
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                child: Text(c.unreadCount > 99 ? '99+' : '${c.unreadCount > 0 ? c.unreadCount : 1}', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
              )
            : (timeText == null || timeText!.isEmpty ? null : Text(timeText!, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400))),
      ),
    );
  }
}
