import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/lifecycle/polling_controller.dart';
import '../../../core/realtime/realtime_service.dart';
import '../domain/connect_models.dart';
import '../domain/connect_repositories.dart';

/// Sự kiện realtime tới NHÂN VIÊN khi một khách vào/rời mạng (`CONNECT_PRESENCE_EVENT`, `data: ConnectPresenceSignal`).
const String connectPresenceEvent = 'connect.presence.changed';

/// Tối đa mã hội thoại mỗi lần hỏi (`CONNECT_PRESENCE_MAX_IDS`).
const int connectPresenceMaxIds = 50;

/// Chữ ở đầu khung như web (`presenceText`): "Đang trực tuyến" / "Hoạt động 5 phút trước"; ngoại tuyến mà chưa biết lần cuối thì null (giữ dòng phụ cũ).
String? connectPresenceText(ConnectPresence? p, {DateTime? now}) {
  if (p == null) return null;
  if (p.online) return 'Đang trực tuyến';
  final seen = p.lastSeenAt;
  if (seen == null) return null;
  final diff = (now ?? DateTime.now()).difference(seen.toLocal());
  if (diff.inMinutes < 1) return 'Hoạt động vừa xong';
  if (diff.inMinutes < 60) return 'Hoạt động ${diff.inMinutes} phút trước';
  if (diff.inHours < 24) return 'Hoạt động ${diff.inHours} giờ trước';
  if (diff.inDays < 30) return 'Hoạt động ${diff.inDays} ngày trước';
  return null;
}

/// Gộp các mục của MỘT hội thoại (phía khách: người phụ trách + nhân viên đã nhắn): đang trực tuyến nếu có ai trực tuyến, không thì lần cuối gần nhất.
ConnectPresence? connectPresenceMerge(List<ConnectPresence>? items) {
  if (items == null || items.isEmpty) return null;
  for (final i in items) {
    if (i.online) return i;
  }
  ConnectPresence? best;
  for (final i in items) {
    final at = i.lastSeenAt;
    if (best == null || (at != null && (best.lastSeenAt == null || at.isAfter(best.lastSeenAt!)))) best = i;
  }
  return best;
}

/// Áp tín hiệu "khách vào/rời mạng" (nhân viên) vào kho: mọi hội thoại có khách đó (`applyConnectPresenceSignal`). Không đổi gì thì trả lại [items].
Map<String, List<ConnectPresence>> applyConnectPresenceSignal(Map<String, List<ConnectPresence>> items, Map<String, dynamic> signal) {
  final id = (signal['participantId'] ?? '').toString().toLowerCase();
  if (id.isEmpty) return items;
  final online = signal['online'] == true;
  final seen = DateTime.tryParse('${signal['lastSeenAt'] ?? ''}');
  var changed = false;
  final next = <String, List<ConnectPresence>>{};
  items.forEach((conversationId, list) {
    next[conversationId] = [
      for (final p in list)
        if (p.participantId.toLowerCase() == id)
          () {
            changed = true;
            return ConnectPresence(conversationId: p.conversationId, participantType: p.participantType, participantId: p.participantId, online: online, lastSeenAt: online ? null : (seen ?? p.lastSeenAt));
          }()
        else
          p,
    ];
  });
  return changed ? next : items;
}

/// Kho trạng thái trực tuyến của MỘT phía (nhân viên; khách của một doanh nghiệp; tài khoản ERP làm khách ở một doanh nghiệp), như web
/// `connect-presence.tsx`: nơi dùng đăng ký mã hội thoại ([watch]); kho gom lại hỏi một lần (≤ 50 mã/lần), hỏi lại định kỳ (nhân viên 60 giây, khách
/// 30 giây) và khi socket nối lại; nhân viên nhận thêm tín hiệu `connect.presence.changed`. Không có mục = không hiện gì (khách tắt hiện trạng thái).
class ConnectPresenceStore extends ChangeNotifier {
  ConnectPresenceStore({
    required this.fetch,
    this.refreshEvery = const Duration(seconds: 30),
    this.batchDelay = const Duration(milliseconds: 250),
    VoidCallback Function(void Function(Map<String, dynamic> data) onData)? signals,
    ValueListenable<bool>? connection,
  }) : _signals = signals,
       _connection = connection;

  final Future<List<ConnectPresence>> Function(List<String> conversationIds) fetch;
  final Duration refreshEvery;
  final Duration batchDelay;
  final VoidCallback Function(void Function(Map<String, dynamic> data) onData)? _signals;
  final ValueListenable<bool>? _connection;

  final Map<String, int> _watched = {};
  Map<String, List<ConnectPresence>> _items = const {};
  /// Hỏi lại định kỳ khi đang có hội thoại được theo dõi; chỉ chạy lúc app ở foreground (ở nền thì tín hiệu đẩy + nối lại lo).
  PollingController? _poll;
  Timer? _pending;
  VoidCallback? _offSignals;
  bool _wasConnected = false;

  static final Map<Object, ConnectPresenceStore> _stores = {};

  /// Kho dùng chung của [repository] (mỗi phía một kho). Nhân viên ([ConnectChatCapabilities.presenceSignals]) nghe thêm tín hiệu socket.
  static ConnectPresenceStore of(ConnectChatRepository repository) => _stores[repository] ??= ConnectPresenceStore(
    fetch: repository.presence,
    refreshEvery: repository.capabilities.presenceSignals ? const Duration(seconds: 60) : const Duration(seconds: 30),
    signals: repository.capabilities.presenceSignals ? (onData) => RealtimeService.instance.listen(connectPresenceEvent, onData) : null,
    connection: RealtimeService.instance.connection,
  );

  @visibleForTesting
  static void resetForTest() {
    for (final s in _stores.values) {
      s._stop();
    }
    _stores.clear();
  }

  /// Trạng thái gộp của hội thoại [conversationId]; null = không hiện gì.
  ConnectPresence? presenceOf(String conversationId) => connectPresenceMerge(_items[conversationId.toLowerCase()]);

  bool onlineOf(String conversationId) => presenceOf(conversationId)?.online ?? false;

  @visibleForTesting
  Set<String> get watched => _watched.keys.toSet();

  /// Đăng ký theo dõi [conversationIds]; trả hàm huỷ đăng ký (hết nơi theo dõi thì kho dừng hỏi).
  VoidCallback watch(Iterable<String> conversationIds) {
    final ids = {for (final id in conversationIds) if (id.isNotEmpty) id.toLowerCase()}.toList();
    if (ids.isEmpty) return () {};
    final fresh = ids.where((id) => !_watched.containsKey(id)).toList();
    if (_watched.isEmpty) _start();
    for (final id in ids) {
      _watched[id] = (_watched[id] ?? 0) + 1;
    }
    if (fresh.isNotEmpty) {
      _pending ??= Timer(batchDelay, () {
        _pending = null;
        unawaited(refresh());
      });
    }
    var done = false;
    return () {
      if (done) return;
      done = true;
      for (final id in ids) {
        final n = (_watched[id] ?? 1) - 1;
        if (n <= 0) {
          _watched.remove(id);
        } else {
          _watched[id] = n;
        }
      }
      if (_watched.isEmpty) _stop();
    };
  }

  void _start() {
    _poll = PollingController(name: 'connect-presence', interval: refreshEvery, onTick: refresh)..start();
    final signals = _signals;
    if (signals != null) {
      _offSignals = signals((data) {
        final next = applyConnectPresenceSignal(_items, data);
        if (!identical(next, _items)) {
          _items = next;
          notifyListeners();
        }
      });
    }
    final c = _connection;
    if (c != null) {
      _wasConnected = c.value;
      c.addListener(_onConnection);
    }
  }

  void _onConnection() {
    final now = _connection?.value ?? false;
    if (now && !_wasConnected) unawaited(refresh());
    _wasConnected = now;
  }

  void _stop() {
    _poll?.dispose();
    _poll = null;
    _pending?.cancel();
    _pending = null;
    _offSignals?.call();
    _offSignals = null;
    _connection?.removeListener(_onConnection);
    if (_items.isNotEmpty) _items = const {};
  }

  /// Hỏi lại mọi mã đang theo dõi (từng phần ≤ 50 mã); phần lỗi giữ trạng thái cũ.
  Future<void> refresh() async {
    final ids = _watched.keys.toList();
    if (ids.isEmpty) return;
    final next = <String, List<ConnectPresence>>{};
    for (var at = 0; at < ids.length; at += connectPresenceMaxIds) {
      final chunk = ids.sublist(at, (at + connectPresenceMaxIds).clamp(0, ids.length));
      try {
        for (final p in await fetch(chunk)) {
          final id = p.conversationId.toLowerCase();
          (next[id] ??= []).add(p);
        }
      } catch (_) {
        for (final id in chunk) {
          final old = _items[id];
          if (old != null) next[id] = List.of(old);
        }
      }
    }
    if (_watched.isEmpty) return;
    _items = next;
    notifyListeners();
  }
}
