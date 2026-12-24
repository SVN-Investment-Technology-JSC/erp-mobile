import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/call/domain/call_models.dart';
import 'package:power_quality_analysis/features/connect/call/connect_call_api.dart';
import 'package:power_quality_analysis/features/connect/call/connect_goi_hop_api.dart';
import 'package:power_quality_analysis/features/connect/personal/data/personal_space_controller.dart';

import '../connect_test_support.dart';
import '../fake_connect_server.dart';

const _base = 'https://connect.test';

Map<String, dynamic> _sessionJson({bool calls = true, int callMax = 0}) => {
      'profile': {'id': 'acc-1', 'displayName': 'Chị Lan', 'tenantCode': 'ca-nhan', 'tenantName': 'Cá nhân'},
      'accessToken': 'cx1.personal',
      'refreshToken': 'r.personal',
      'accessExpiresAt': '2099-01-01T00:00:00Z',
      'settings': {'callsEnabled': calls, 'callMax': callMax},
    };

PersonalSpaceController _controller(FakeConnectServer server) =>
    PersonalSpaceController(dio: server.dio(_base), accountTokenProvider: () => 'cid1.account');

void main() {
  connectTestSetUpAll();
  late FakeConnectServer server;

  setUp(() {
    server = FakeConnectServer();
    PersonalSpaceController.instance = null;
  });

  group('gọi vùng cá nhân: chọn base + thẻ', () {
    test('settings.callsEnabled + callMax đọc từ phiên cá nhân', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson(calls: true, callMax: 8));
      final c = _controller(server);
      await c.ensureSession();
      expect(c.callsEnabled, true);
      expect(c.settings.callMax, 8);
      c.dispose();
    });

    test('callsEnabled=false khi máy chủ tắt gọi', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson(calls: false));
      final c = _controller(server);
      await c.ensureSession();
      expect(c.callsEnabled, false);
      c.dispose();
    });

    test('REST cuộc gọi đi /api/connect/v1/calls bằng thẻ CÁ NHÂN (cx1)', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      server.reply('POST /api/connect/v1/calls', {'ok': true});
      final c = _controller(server);
      await c.ensureSession();

      // Dựng y hệt ConnectCallBinding.forPersonal: ConnectCustomerCallApi gắn send của vùng cá nhân.
      final api = ConnectCustomerCallApi(tenantCode: 'ca-nhan', send: c.callApiSend, tenants: () => ['ca-nhan']);
      await api.invite('conv-1', CallMedia.audio);

      final req = server.requests.firstWhere((r) => r.method == 'POST' && r.path == '/api/connect/v1/calls');
      expect(req.header('authorization'), 'Bearer cx1.personal');
      expect((req.body as Map)['conversationId'], 'conv-1');
      expect((req.body as Map)['media'], 'audio');
      c.dispose();
    });

    test('cổng gọi/họp (call-candidates) cũng dùng thẻ cá nhân', () async {
      server.reply('POST /api/connect/v1/personal/session', _sessionJson());
      server.reply('GET /api/connect/v1/chat/conversations/conv-1/call-candidates', {'members': [], 'others': []});
      final c = _controller(server);
      await c.ensureSession();

      final goiHop = ConnectCustomerGoiHopApi(tenantCode: 'ca-nhan', send: c.goiHopSend);
      await goiHop.candidates('conv-1');

      final req = server.requests.firstWhere((r) => r.path.endsWith('/call-candidates'));
      expect(req.header('authorization'), 'Bearer cx1.personal');
      c.dispose();
    });
  });
}
