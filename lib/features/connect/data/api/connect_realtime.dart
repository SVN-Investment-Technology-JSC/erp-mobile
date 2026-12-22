import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:socket_io_client/socket_io_client.dart' as sio;

import '../../../../core/config/app_environment.dart';
import '../../domain/connect_models.dart';
import 'connect_http.dart';

/// Đổi tín hiệu realtime của backend (`connect.customer.changed`, `connect.typing`; chỉ mang id) thành [ConnectEvent]. Dữ liệu thật luôn lấy lại qua API.
ConnectEvent? connectEventFromSignal(String event, Object? payload, {String? tenantCode}) {
  final j = asMap(payload);
  final conv = str(j['conversationId']);
  if (conv == null) return null;
  if (event == 'connect.typing') {
    return ConnectEvent(ConnectEventKind.typing, conversationId: conv, participantId: str(j['actorId']) ?? str(j['userId']), typing: j['typing'] != false, tenantCode: tenantCode);
  }
  if (event != 'connect.customer.changed' && event != 'connect.staff.changed') return null;
  final kind = switch (j['change']?.toString()) {
    'read' => ConnectEventKind.read,
    'members' || 'conversation' || 'assignment' => ConnectEventKind.conversation,
    _ => ConnectEventKind.message,
  };
  return ConnectEvent(kind, conversationId: conv, messageId: str(j['messageId']), participantId: str(j['actorId']), tenantCode: tenantCode);
}

/// Tín hiệu tới NHÂN VIÊN (`connect.staff.changed`, qua socket ERP chung). Máy chủ gửi cho mọi nhân viên của công ty và cố ý KHÔNG kèm mã hội thoại
/// (khách ngoài phạm vi không được lộ dù chỉ là mã): sự kiện ra có `conversationId` rỗng, nghĩa là "có thay đổi, hãy tải lại qua API".
ConnectEvent connectStaffEventFromSignal(Map<String, dynamic> data) {
  final kind = switch (data['change']?.toString()) {
    'read' => ConnectEventKind.read,
    'members' || 'conversation' || 'assignment' => ConnectEventKind.conversation,
    _ => ConnectEventKind.message,
  };
  return ConnectEvent(kind, conversationId: str(data['conversationId']) ?? '', messageId: str(data['messageId']));
}

/// Tên sự kiện realtime tới nhân viên (web `CONNECT_STAFF_SIGNAL_EVENT`).
const String connectStaffSignalEvent = 'connect.staff.changed';

/// Nguồn tín hiệu realtime của nhân viên: đăng ký [onData] cho sự kiện, trả hàm huỷ. Mặc định socket ERP chung (`RealtimeService`).
typedef ConnectStaffSignalSource = VoidCallback Function(void Function(Map<String, dynamic> data) onData);

/// Luồng [ConnectEvent] của nhân viên từ [source]: nối lười khi có người nghe, huỷ khi hết người nghe.
Stream<ConnectEvent> connectStaffEvents(ConnectStaffSignalSource source) {
  VoidCallback? off;
  late StreamController<ConnectEvent> controller;
  controller = StreamController<ConnectEvent>.broadcast(
    onListen: () => off = source((data) {
      if (!controller.isClosed) controller.add(connectStaffEventFromSignal(data));
    }),
    onCancel: () {
      off?.call();
      off = null;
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

  Stream<ConnectEvent> stream() {
    late StreamController<ConnectEvent> controller;
    sio.Socket? socket;
    controller = StreamController<ConnectEvent>.broadcast(
      onListen: () {
        final token = tokenProvider();
        if (token == null || token.isEmpty) return;
        final s = _factory(_baseUrl, token);
        socket = s;
        final tenant = tenantProvider?.call();
        for (final ev in const ['connect.customer.changed', 'connect.typing']) {
          s.on(ev, (data) {
            final e = connectEventFromSignal(ev, data, tenantCode: tenant);
            if (e != null && !controller.isClosed) controller.add(e);
          });
        }
        s.onConnectError((e) => debugPrint('[ConnectRealtime] connect error: $e'));
        s.connect();
      },
      onCancel: () {
        socket?.dispose();
        socket = null;
      },
    );
    return controller.stream;
  }
}
