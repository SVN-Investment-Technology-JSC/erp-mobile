import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

import '../../../../core/config/app_environment.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_staff_signal.dart';
import 'connect_http.dart';

/// Đổi tín hiệu realtime của backend (`connect.customer.changed`, `connect.typing`; chỉ mang id) thành [ConnectEvent]. Dữ liệu thật luôn lấy lại qua API.
ConnectEvent? connectEventFromSignal(String event, Object? payload, {String? tenantCode}) {
  // Socket có thể gửi (bao thư, offset) hoặc bao thư `{event, data}`: lấy phần dữ liệu.
  final first = payload is List ? (payload.isEmpty ? null : payload.first) : payload;
  final outer = asMap(first);
  final j = outer['conversationId'] == null && outer['data'] is Map ? asMap(outer['data']) : outer;
  final conv = str(j['conversationId']);
  if (conv == null) return null;
  if (event == connectTypingEvent) {
    // `ConnectTypingSignal {conversationId, actorType, actorId, customerId, name, typing}`. `actorId: null` (nhân viên mà khách chưa được biết)
    // là CỐ Ý không lộ ai: không lấy mã từ trường khác. Máy chủ cũ không có `actorType`/`actorId`: người gõ là khách (`customerId`).
    final hasActor = j.containsKey('actorId') || j.containsKey('actorType');
    final who = hasActor ? str(j['actorId']) : (str(j['participantId']) ?? str(j['customerId']) ?? str(j['staffUserId']) ?? str(j['userId']));
    final type = str(j['actorType']) ?? (hasActor ? null : 'customer');
    return ConnectEvent(
      ConnectEventKind.typing,
      conversationId: conv,
      participantId: who,
      typing: j['typing'] != false,
      tenantCode: tenantCode,
      actorType: type,
      actorName: str(j['name']),
    );
  }
  if (event != 'connect.customer.changed' && event != 'connect.staff.changed') return null;
  final kind = switch (j['change']?.toString()) {
    'read' => ConnectEventKind.read,
    'members' || 'conversation' || 'assignment' => ConnectEventKind.conversation,
    _ => ConnectEventKind.message,
  };
  return ConnectEvent(kind, conversationId: conv, messageId: str(j['messageId']), participantId: str(j['actorId']), tenantCode: tenantCode);
}

/// Tín hiệu tới NHÂN VIÊN (`connect.staff.changed`, qua socket ERP chung). Nhân viên thấy được hội thoại nhận qua phòng riêng, kèm mã hội thoại và (tin
/// mới) dòng xem trước; bản dự phòng tới cả công ty có `conversationId` rỗng, nghĩa là "có thay đổi, hãy tải lại qua API".
ConnectEvent connectStaffEventFromSignal(Map<String, dynamic> data) {
  final kind = switch (data['change']?.toString()) {
    'read' => ConnectEventKind.read,
    'members' || 'conversation' || 'assignment' => ConnectEventKind.conversation,
    _ => ConnectEventKind.message,
  };
  return ConnectEvent(
    kind,
    conversationId: str(data['conversationId']) ?? '',
    messageId: str(data['messageId']),
    participantId: str(data['actorId']),
    actorType: str(data['actorType']),
    staffSignal: ConnectStaffSignal.fromJson(data),
  );
}

/// Sự kiện "tải bù" sau khi socket của khách nối lại (mạng chập chờn, đổi wifi ↔ 4G): trong lúc rớt có thể đã lỡ tín hiệu tin mới / đã đọc nên
/// danh sách tin nhắn và khung chat đang mở tải lại qua API (mã hội thoại rỗng = "có thay đổi, hãy tải lại"), không chờ chu kỳ hỏi lại.
ConnectEvent connectResyncEvent({String? tenantCode}) => ConnectEvent(ConnectEventKind.conversation, conversationId: '', tenantCode: tenantCode);

/// Đếm lần nối của một socket: lần đầu không cần tải bù (màn vừa tải xong), các lần sau là NỐI LẠI.
class ConnectReconnectGate {
  bool _connectedOnce = false;

  /// Gọi mỗi lần socket báo đã nối; `true` = nối lại sau khi rớt (cần tải bù).
  bool connected() {
    final again = _connectedOnce;
    _connectedOnce = true;
    return again;
  }
}

/// Tên sự kiện realtime tới nhân viên (web `CONNECT_STAFF_SIGNAL_EVENT`).
const String connectStaffSignalEvent = 'connect.staff.changed';

/// "Đang nhập" của kênh khách (web `CONNECT_TYPING_EVENT`): gửi `{conversationId}` lên socket; nhận về kèm người đang nhập.
const String connectTypingEvent = 'connect.typing';

/// Nguồn tín hiệu realtime của nhân viên: đăng ký [onData] cho sự kiện, trả hàm huỷ. Mặc định socket ERP chung (`RealtimeService`).
typedef ConnectStaffSignalSource = VoidCallback Function(void Function(Map<String, dynamic> data) onData);

/// Luồng [ConnectEvent] của nhân viên từ [source] (+ "đang nhập" từ [typing]): nối lười khi có người nghe, huỷ khi hết người nghe.
Stream<ConnectEvent> connectStaffEvents(ConnectStaffSignalSource source, {ConnectStaffSignalSource? typing}) {
  VoidCallback? off;
  VoidCallback? offTyping;
  late StreamController<ConnectEvent> controller;
  controller = StreamController<ConnectEvent>.broadcast(
    onListen: () {
      off = source((data) {
        if (!controller.isClosed) controller.add(connectStaffEventFromSignal(data));
      });
      offTyping = typing?.call((data) {
        final e = connectEventFromSignal(connectTypingEvent, data);
        if (e != null && !controller.isClosed) controller.add(e);
      });
    },
    onCancel: () {
      off?.call();
      offTyping?.call();
      off = null;
      offTyping = null;
    },
  );
  return controller.stream;
}

/// Socket realtime của khách (`/realtime/socket.io`, thẻ trong `auth.token`); thay được trong test.
abstract class ConnectRealtimeSocket {
  void on(String event, void Function(dynamic data) handler);
  void onConnect(void Function() handler);
  void onConnectError(void Function(Object? error) handler);

  /// [reason] như socket.io: `io server disconnect` = máy chủ chủ động ngắt (thẻ hết hạn lúc nối lại) — socket.io KHÔNG tự nối lại.
  void onDisconnect(void Function(String? reason) handler);
  bool get connected;
  void emit(String event, Object data);
  void connect();
  void dispose();
}

class _IoRealtimeSocket implements ConnectRealtimeSocket {
  _IoRealtimeSocket(String url, String token)
    : _s = sio.io(
        url,
        sio.OptionBuilder().setPath('/realtime/socket.io').setTransports(['websocket']).setAuth({'token': token}).disableAutoConnect().enableReconnection().build(),
      );

  final sio.Socket _s;

  @override
  void on(String event, void Function(dynamic data) handler) => _s.on(event, handler);
  @override
  void onConnect(void Function() handler) => _s.onConnect((_) => handler());
  @override
  void onConnectError(void Function(Object? error) handler) => _s.onConnectError((e) => handler(e));
  @override
  void onDisconnect(void Function(String? reason) handler) => _s.onDisconnect((reason) => handler(reason?.toString()));
  @override
  bool get connected => _s.connected;
  @override
  void emit(String event, Object data) => _s.emit(event, data);
  @override
  void connect() => _s.connect();
  @override
  void dispose() => _s.dispose();
}

/// Lý do socket.io khi máy chủ chủ động ngắt (thẻ hết hạn lúc nối lại / phiên bị thu hồi): socket.io không tự nối lại.
const String kSocketServerDisconnect = 'io server disconnect';

/// Kết nối socket `/realtime/socket.io` bằng thẻ doanh nghiệp (`auth.token`), chỉ vào phòng riêng của khách (không phòng tenant/presence).
/// Nối LƯỜI khi có người nghe và đóng khi hết người nghe hoặc đổi thẻ (đổi doanh nghiệp = luồng mới).
/// Máy chủ ngắt vì thẻ hết hạn (`io server disconnect`): làm mới thẻ qua [refreshToken] (dùng chung lần làm mới với API) rồi nối lại bằng socket
/// mới mang thẻ mới, phát nhịp "tải bù"; thử tối đa [maxServerRecoveries] lần liên tiếp (nối ổn quá [stableAfter] thì đếm lại).
class ConnectRealtime {
  ConnectRealtime({
    required this.tokenProvider,
    this.tenantProvider,
    this.refreshToken,
    String? baseUrl,
    ConnectRealtimeSocket Function(String url, String token)? socketFactory,
    Duration Function(int attempt)? recoveryDelay,
  }) : _baseUrl = baseUrl ?? AppEnvironment.connectBaseUrl,
       _factory = socketFactory ?? _IoRealtimeSocket.new,
       recoveryDelay = recoveryDelay ?? _jitterDelay;

  final String? Function() tokenProvider;
  final String? Function()? tenantProvider;

  /// Thẻ dùng được sau khi [expiredToken] bị máy chủ từ chối: đã làm mới ở nơi khác thì trả luôn thẻ mới, không thì làm mới; null = thôi.
  final Future<String?> Function(String expiredToken)? refreshToken;

  /// Chờ trước lần nối lại thứ [attempt] (từ 1) sau khi máy chủ ngắt. Mặc định rải 0,5–3 giây × số lần thử (như web) để nhiều máy cùng hết hạn
  /// không dồn vào máy chủ một nhịp.
  final Duration Function(int attempt) recoveryDelay;
  static const int maxServerRecoveries = 3;
  static const Duration stableAfter = Duration(minutes: 1);

  static final math.Random _rng = math.Random();
  static Duration _jitterDelay(int attempt) => Duration(milliseconds: (500 + _rng.nextInt(2500)) * attempt);

  final String _baseUrl;
  final ConnectRealtimeSocket Function(String url, String token) _factory;

  /// Socket đang mở (mỗi luồng một socket); gửi tín hiệu lên máy chủ qua socket còn nối.
  final Set<ConnectRealtimeSocket> _open = {};

  /// Socket đã nối (sự kiện `connect`, chưa `disconnect`).
  final Set<ConnectRealtimeSocket> _live = {};

  /// Có socket nào đang nối không: danh sách chat chỉ hỏi định kỳ khi socket rớt (realtime lo phần còn lại).
  final ValueNotifier<bool> live = ValueNotifier<bool>(false);

  void _setLive(ConnectRealtimeSocket s, bool on) {
    on ? _live.add(s) : _live.remove(s);
    live.value = _live.isNotEmpty;
  }

  /// Gửi tín hiệu (vd. `connect.typing`) qua socket đang mở; chưa có socket nào nối thì bỏ qua (tín hiệu tạm).
  void emit(String event, Object data) {
    for (final s in _open) {
      if (!s.connected) continue;
      try {
        s.emit(event, data);
      } catch (e) {
        debugPrint('[ConnectRealtime] emit $event failed: $e');
      }
      return;
    }
  }

  Stream<ConnectEvent> stream() {
    late StreamController<ConnectEvent> controller;
    ConnectRealtimeSocket? socket;
    // Nối lại sau khi rớt (kể cả bằng socket mới sau khi làm mới thẻ): phát một nhịp "tải bù" để số chưa đọc và danh sách không lệch.
    var gate = ConnectReconnectGate();
    var recoveries = 0;
    DateTime? connectedAt;
    String? tenant;

    late void Function(String token) attach;
    // Máy chủ ngắt socket (thẻ hết hạn lúc nối lại): socket.io không tự nối lại -> làm mới thẻ rồi mở socket mới. Lỗi tạm (mất mạng lúc làm mới)
    // thì thử lại lần sau; làm mới hẳn không được (thẻ bị bỏ khỏi ví) thì thôi.
    Future<void> recover(ConnectRealtimeSocket old, String usedToken) async {
      while (recoveries < maxServerRecoveries) {
        recoveries++;
        await Future<void>.delayed(recoveryDelay(recoveries));
        if (controller.isClosed || !identical(socket, old)) return;
        String? fresh;
        try {
          fresh = refreshToken == null ? tokenProvider() : await refreshToken!(usedToken);
        } catch (e) {
          debugPrint('[ConnectRealtime] refresh after server disconnect failed: $e');
          continue;
        }
        if (controller.isClosed || !identical(socket, old)) return;
        if (fresh == null || fresh.isEmpty) return;
        _open.remove(old);
        _setLive(old, false);
        old.dispose();
        attach(fresh);
        return;
      }
    }

    attach = (token) {
      final s = _factory(_baseUrl, token);
      socket = s;
      _open.add(s);
      for (final ev in const ['connect.customer.changed', connectTypingEvent]) {
        s.on(ev, (data) {
          final e = connectEventFromSignal(ev, data, tenantCode: tenant);
          if (e != null && !controller.isClosed) controller.add(e);
        });
      }
      s.onConnectError((e) => debugPrint('[ConnectRealtime] connect error: $e'));
      s.onConnect(() {
        _setLive(s, true);
        connectedAt = DateTime.now();
        if (gate.connected() && !controller.isClosed) controller.add(connectResyncEvent(tenantCode: tenant));
      });
      s.onDisconnect((reason) {
        _setLive(s, false);
        if (reason != kSocketServerDisconnect) return;
        // Đã nối ổn một lúc rồi mới bị ngắt (thẻ hết hạn giữa chừng) thì đếm lại; vừa nối đã bị ngắt thì tính tiếp (tránh vòng lặp nối-ngắt).
        final at = connectedAt;
        if (at != null && DateTime.now().difference(at) > stableAfter) recoveries = 0;
        connectedAt = null;
        unawaited(recover(s, token));
      });
      s.connect();
    };

    controller = StreamController<ConnectEvent>.broadcast(
      onListen: () {
        final token = tokenProvider();
        if (token == null || token.isEmpty) return;
        gate = ConnectReconnectGate();
        recoveries = 0;
        connectedAt = null;
        tenant = tenantProvider?.call();
        attach(token);
      },
      onCancel: () {
        final s = socket;
        if (s != null) {
          _open.remove(s);
          _setLive(s, false);
        }
        s?.dispose();
        socket = null;
      },
    );
    return controller.stream;
  }
}
