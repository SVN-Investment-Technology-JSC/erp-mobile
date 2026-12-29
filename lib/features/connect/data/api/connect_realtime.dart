import 'dart:async';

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

/// Kết nối socket `/realtime/socket.io` bằng thẻ doanh nghiệp (`auth.token`), chỉ vào phòng riêng của khách (không phòng tenant/presence).
/// Nối LƯỜI khi có người nghe và đóng khi hết người nghe hoặc đổi thẻ (đổi doanh nghiệp = luồng mới).
class ConnectRealtime {
  ConnectRealtime({required this.tokenProvider, this.tenantProvider, String? baseUrl, sio.Socket Function(String url, String token)? socketFactory})
    : _baseUrl = baseUrl ?? AppEnvironment.connectBaseUrl,
      _factory = socketFactory ?? _defaultFactory;

  final String? Function() tokenProvider;
  final String? Function()? tenantProvider;
  final String _baseUrl;
  final sio.Socket Function(String url, String token) _factory;

  static sio.Socket _defaultFactory(String url, String token) => sio.io(
    url,
    sio.OptionBuilder().setPath('/realtime/socket.io').setTransports(['websocket']).setAuth({'token': token}).disableAutoConnect().enableReconnection().build(),
  );

  /// Socket đang mở (mỗi luồng một socket); gửi tín hiệu lên máy chủ qua socket còn nối.
  final Set<sio.Socket> _open = {};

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
    sio.Socket? socket;
    controller = StreamController<ConnectEvent>.broadcast(
      onListen: () {
        final token = tokenProvider();
        if (token == null || token.isEmpty) return;
        final s = _factory(_baseUrl, token);
        socket = s;
        _open.add(s);
        final tenant = tenantProvider?.call();
        for (final ev in const ['connect.customer.changed', connectTypingEvent]) {
          s.on(ev, (data) {
            final e = connectEventFromSignal(ev, data, tenantCode: tenant);
            if (e != null && !controller.isClosed) controller.add(e);
          });
        }
        s.onConnectError((e) => debugPrint('[ConnectRealtime] connect error: $e'));
        // Nối lại sau khi rớt: phát một nhịp "tải bù" để số chưa đọc và danh sách không lệch.
        final gate = ConnectReconnectGate();
        s.onConnect((_) {
          if (gate.connected() && !controller.isClosed) controller.add(connectResyncEvent(tenantCode: tenant));
        });
        s.connect();
      },
      onCancel: () {
        final s = socket;
        if (s != null) _open.remove(s);
        s?.dispose();
        socket = null;
      },
    );
    return controller.stream;
  }
}
