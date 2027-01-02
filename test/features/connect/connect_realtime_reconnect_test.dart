import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_http.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_realtime.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';

import 'connect_test_support.dart';
import 'personal_test_support.dart';

/// Socket realtime giả: ghi thẻ, giữ các hàm nghe để test bắn sự kiện.
class _Sock implements ConnectRealtimeSocket {
  _Sock(this.token);
  final String token;
  final Map<String, void Function(dynamic)> handlers = {};
  void Function()? onUp;
  void Function(String?)? disconnected;
  int connects = 0;
  bool disposed = false;
  bool isConnected = false;

  @override
  void on(String event, void Function(dynamic data) handler) => handlers[event] = handler;
  @override
  void onConnect(void Function() handler) => onUp = handler;
  @override
  void onConnectError(void Function(Object? error) handler) {}
  @override
  void onDisconnect(void Function(String? reason) handler) => disconnected = handler;
  @override
  bool get connected => isConnected;
  @override
  void emit(String event, Object data) {}
  @override
  void connect() => connects++;
  @override
  void dispose() => disposed = true;

  void up() {
    isConnected = true;
    onUp?.call();
  }

  void down(String reason) {
    isConnected = false;
    disconnected?.call(reason);
  }
}

class _Access implements ConnectSessionAccess {
  _Access(this.active);
  @override
  CustomerSession? active;
  int refreshes = 0;
  CustomerSession? Function(CustomerSession expired)? next;

  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async {
    refreshes++;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    final fresh = next?.call(expired);
    if (fresh != null) active = fresh;
    return fresh;
  }
}

Future<void> _tick() => Future<void>.delayed(const Duration(milliseconds: 10));

void main() {
  connectTestSetUpAll();

  group('ConnectRealtime: máy chủ ngắt socket (io server disconnect)', () {
    test('làm mới thẻ, mở socket mới bằng thẻ mới, phát nhịp tải bù; rớt mạng thường thì để socket.io tự nối', () async {
      final made = <_Sock>[];
      final asked = <String>[];
      var token = 'cx1.a';
      final rt = ConnectRealtime(
        tokenProvider: () => token,
        tenantProvider: () => 'demo',
        refreshToken: (expired) async {
          asked.add(expired);
          return token = 'cx1.b';
        },
        socketFactory: (url, t) => _Sock(t).also(made.add),
        recoveryDelay: (_) => Duration.zero,
      );
      final events = <ConnectEvent>[];
      final sub = rt.stream().listen(events.add);
      expect(made.map((s) => s.token), ['cx1.a']);
      made.first.up();

      made.first.down('transport close');
      await _tick();
      expect(asked, isEmpty);
      expect(made, hasLength(1));

      made.first.up();
      made.first.down(kSocketServerDisconnect);
      await _tick();
      expect(asked, ['cx1.a']);
      expect(made.first.disposed, isTrue);
      expect(made.map((s) => s.token), ['cx1.a', 'cx1.b']);
      expect(made.last.connects, 1);

      events.clear();
      made.last.up();
      await _tick();
      expect(events.single.tenantCode, 'demo', reason: 'nối lại bằng socket mới: tải bù');
      made.last.handlers['connect.customer.changed']!({'conversationId': 'c1'});
      await _tick();
      expect(events, hasLength(2), reason: 'tin mới đi qua socket mới');
      await sub.cancel();
      expect(made.last.disposed, isTrue);
    });

    test('mất mạng lúc làm mới thì thử lại; thẻ bị bỏ (null) thì thôi; vừa nối đã bị ngắt thì tối đa 3 lần', () async {
      final made = <_Sock>[];
      var calls = 0;
      final rt = ConnectRealtime(
        tokenProvider: () => 'cx1.a',
        refreshToken: (expired) async {
          calls++;
          if (calls == 1) throw const ConnectApiException(network: true);
          return 'cx1.$calls';
        },
        socketFactory: (url, t) => _Sock(t).also(made.add),
        recoveryDelay: (_) => Duration.zero,
      );
      final sub = rt.stream().listen((_) {});
      made.last.up();
      made.last.down(kSocketServerDisconnect);
      await _tick();
      expect(calls, 2, reason: 'lần 1 mất mạng, lần 2 được');
      expect(made.map((s) => s.token), ['cx1.a', 'cx1.2']);

      // Máy chủ vẫn ngắt ngay sau khi nối (không đếm lại): còn đúng 1 lần thử trong 3.
      made.last.up();
      made.last.down(kSocketServerDisconnect);
      await _tick();
      expect(made.map((s) => s.token), ['cx1.a', 'cx1.2', 'cx1.3']);
      made.last.up();
      made.last.down(kSocketServerDisconnect);
      await _tick();
      expect(calls, 3, reason: 'hết 3 lần thử: không làm mới nữa');
      expect(made, hasLength(3));
      await sub.cancel();
    });

    test('làm mới không được (null) thì không mở lại; huỷ nghe giữa chừng thì không mở socket mới', () async {
      final made = <_Sock>[];
      final gate = Completer<String?>();
      final rt = ConnectRealtime(
        tokenProvider: () => 'cx1.a',
        refreshToken: (_) => gate.future,
        socketFactory: (url, t) => _Sock(t).also(made.add),
        recoveryDelay: (_) => Duration.zero,
      );
      final sub = rt.stream().listen((_) {});
      made.last.up();
      made.last.down(kSocketServerDisconnect);
      await _tick();
      await sub.cancel();
      gate.complete('cx1.b');
      await _tick();
      expect(made, hasLength(1));

      final rt2 = ConnectRealtime(
        tokenProvider: () => 'cx1.a',
        refreshToken: (_) async => null,
        socketFactory: (url, t) => _Sock(t).also(made.add),
        recoveryDelay: (_) => Duration.zero,
      );
      final sub2 = rt2.stream().listen((_) {});
      made.last.up();
      made.last.down(kSocketServerDisconnect);
      await _tick();
      expect(made, hasLength(2));
      await sub2.cancel();
    });
  });

  group('ConnectApiClient.refreshAfterReject', () {
    CustomerSession s(String token) => CustomerSession(accountId: 'cust-1', tenantCode: 'demo', tenantName: 'Demo', displayName: 'An', accessToken: token, refreshToken: 'r');

    test('thẻ đang mở đã khác (làm mới ở nơi khác) thì trả luôn; cùng thẻ thì làm mới MỘT lần; hỏng thì không gọi lại', () async {
      final access = _Access(s('cx1.b'));
      final client = ConnectApiClient(access: access, baseUrl: 'https://connect.test');
      expect(await client.refreshAfterReject('cx1.a'), 'cx1.b');
      expect(access.refreshes, 0);

      access.next = (e) => s('cx1.c');
      final both = await Future.wait([client.refreshAfterReject('cx1.b'), client.refreshAfterReject('cx1.b')]);
      expect(both, ['cx1.c', 'cx1.c']);
      expect(access.refreshes, 1, reason: 'chung một lần làm mới');

      access.next = (_) => null;
      expect(await client.refreshAfterReject('cx1.c'), isNull);
      expect(await client.refreshAfterReject('cx1.c'), isNull);
      expect(access.refreshes, 2, reason: 'thẻ đã hỏng: không làm mới dồn');
    });

    test('vùng Cá nhân: làm mới bằng refreshToken cá nhân', () async {
      final backend = MockConnectBackend();
      final p = personalTestController(backend);
      await p.controller.ensureSession();
      p.server.reply('POST /api/connect/v1/auth/refresh', {...personalSessionJson(), 'accessToken': 'cx1.personal.2', 'refreshToken': 'r.personal.2'});
      expect(await p.controller.refreshAfterReject('cx1.personal'), 'cx1.personal.2');
      final req = p.server.requests.lastWhere((r) => r.uri.path == '/api/connect/v1/auth/refresh');
      expect((req.body as Map)['refreshToken'], 'r.personal');
      expect(p.controller.session?.accessToken, 'cx1.personal.2');
      expect(await p.controller.refreshAfterReject('cx1.personal'), 'cx1.personal.2', reason: 'đã làm mới: không gọi lại');
    });
  });
}

extension<T> on T {
  T also(void Function(T) f) {
    f(this);
    return this;
  }
}
