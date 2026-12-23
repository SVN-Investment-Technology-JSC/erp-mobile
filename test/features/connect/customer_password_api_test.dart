import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_api_client.dart';
import 'package:power_quality_analysis/features/connect/data/api/connect_password_api.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_models.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_password.dart';

import 'fake_connect_server.dart';

const _base = 'https://connect.test';
const _session = CustomerSession(accountId: 'acc-1', displayName: 'Chị Lan', tenantCode: 'abc', tenantName: 'Công ty ABC', accessToken: 'cx1.tok', refreshToken: 'r.tok');

class _Access implements ConnectSessionAccess {
  int refreshCalls = 0;
  @override
  CustomerSession? get active => _session;
  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async {
    refreshCalls++;
    return null;
  }
}

Map<String, dynamic> _sessionJson({String? tenant = 'abc'}) => {
  'profile': {'id': 'acc-1', 'verification': 'guest', 'displayName': 'Chị Lan', 'tenantCode': tenant, 'tenantName': 'Công ty ABC', 'logoUrl': null},
  'csrfToken': 'csrf',
  'accessToken': 'cx1.pw',
  'refreshToken': 'r.pw',
  'accessExpiresAt': '2026-12-24T10:00:00Z',
  'joinedConversationId': null,
};

Future<ConnectPasswordError?> _errorOf(Future<Object?> Function() call) async {
  try {
    await call();
    return null;
  } on ConnectPasswordException catch (e) {
    return e.error;
  }
}

void main() {
  test('ô đăng nhập chung nhận ra số điện thoại của khách (cùng luật máy chủ)', () {
    for (final yes in ['0901234567', ' 0901 234 567 ', '+84 901 234 567', '(090) 123-4567', '090.123.4567', '84901234567', '123456789', '123456789012345']) {
      expect(looksLikeCustomerPhone(yes), isTrue, reason: yes);
    }
    for (final no in ['', 'an@demo.com', '0901234567@demo', 'abc', 'an', '12345678', '1234567890123456', '0901 234 567a', '++84901234567', '0901_234_567']) {
      expect(looksLikeCustomerPhone(no), isFalse, reason: no);
    }
  });

  group('API mật khẩu (bản thật)', () {
    late FakeConnectServer server;
    late _Access access;
    late ApiConnectPasswordApi api;

    setUp(() {
      server = FakeConnectServer();
      access = _Access();
      api = ApiConnectPasswordApi(client: ConnectApiClient(access: access, dio: server.dio(_base)));
    });

    test('GET me/password bằng thẻ của doanh nghiệp', () async {
      server.reply('GET /api/connect/v1/me/password', {'hasPassword': true, 'loginPhone': '+84901234567', 'suggestedPhone': null, 'canResetWithoutCurrent': false});
      final st = await api.status(_session);
      expect(st.hasPassword, isTrue);
      expect(st.loginPhone, '+84901234567');
      expect(st.needsCurrent, isTrue);
      expect(st.prefillPhone, '+84901234567');
      expect(server.requests.single.header('authorization'), 'Bearer cx1.tok');
    });

    test('PUT me/password: số chuẩn hoá +84, mật khẩu cũ chỉ khi có; lỗi 409/401/403/400/429/mạng đổi đúng loại', () async {
      server.on('PUT /api/connect/v1/me/password', (r) => FakeReply(200, {'hasPassword': true, 'loginPhone': '+84901234567', 'suggestedPhone': null, 'canResetWithoutCurrent': true}));
      final st = await api.setPassword(_session, phone: '0901 234 567', newPassword: 'matkhau123');
      expect(st.hasPassword, isTrue);
      expect(server.requests.last.body, {'phone': '+84901234567', 'newPassword': 'matkhau123'});

      await api.setPassword(_session, newPassword: 'matkhau456', currentPassword: 'matkhau123');
      expect(server.requests.last.body, {'newPassword': 'matkhau456', 'currentPassword': 'matkhau123'});

      Future<ConnectPasswordError?> put(int status, [Object? json]) {
        server.reply('PUT /api/connect/v1/me/password', json ?? {'statusCode': status, 'message': 'x'}, status: status);
        return _errorOf(() => api.setPassword(_session, newPassword: 'matkhau123'));
      }

      expect(await put(409), ConnectPasswordError.phoneTaken);
      // Máy chủ trả SAI/THIẾU mật khẩu hiện tại bằng 400 (không phải 401/403); 401 là phiên hết hạn (đã thử làm mới).
      expect(await put(403), ConnectPasswordError.invalid);
      expect(await put(401), ConnectPasswordError.unavailable);
      expect(await put(429), ConnectPasswordError.rateLimited);
      expect(await put(503), ConnectPasswordError.unavailable);
      Future<ConnectPasswordException> put400(String message) async {
        server.reply('PUT /api/connect/v1/me/password', {'statusCode': 400, 'message': message}, status: 400);
        try {
          await api.setPassword(_session, newPassword: 'matkhau123', currentPassword: 'sai');
        } on ConnectPasswordException catch (e) {
          return e;
        }
        fail('phải lỗi');
      }

      var e = await put400('Mật khẩu cần ít nhất 8 ký tự.');
      expect((e.error, e.message), (ConnectPasswordError.invalid, 'Mật khẩu cần ít nhất 8 ký tự.'));
      e = await put400('Mật khẩu hiện tại không đúng.');
      expect((e.error, e.message), (ConnectPasswordError.wrongCurrent, 'Mật khẩu hiện tại không đúng.'));
      e = await put400('Nhập mật khẩu hiện tại.');
      expect((e.error, e.message), (ConnectPasswordError.invalid, 'Nhập mật khẩu hiện tại.'));
      e = await put400('Nhập số điện thoại dùng để đăng nhập.');
      expect((e.error, e.message), (ConnectPasswordError.invalid, 'Nhập số điện thoại dùng để đăng nhập.'));
      server.reply('PUT /api/connect/v1/me/password', {'statusCode': 503, 'message': 'Tính năng đăng nhập bằng mật khẩu chưa sẵn sàng.'}, status: 503);
      try {
        await api.setPassword(_session, newPassword: 'matkhau123');
        fail('phải lỗi');
      } on ConnectPasswordException catch (e) {
        expect((e.error, e.message), (ConnectPasswordError.unavailable, 'Tính năng đăng nhập bằng mật khẩu chưa sẵn sàng.'));
      }
      server.offline = true;
      expect(await _errorOf(() => api.setPassword(_session, newPassword: 'matkhau123')), ConnectPasswordError.network);
    });

    test('POST auth/password: "ok" trả thẻ như lối vào bằng link; "choose" trả danh sách doanh nghiệp; lỗi là thông báo chung', () async {
      server.reply('POST /api/connect/v1/auth/password', {'status': 'ok', 'tenantCode': 'abc', 'session': _sessionJson()});
      final ok = await api.login(phone: '0901 234 567', password: 'matkhau123');
      expect(ok, isA<ConnectPasswordLoginOk>());
      final s = (ok as ConnectPasswordLoginOk).session;
      expect(s.tenantCode, 'abc');
      expect(s.accessToken, 'cx1.pw');
      expect(s.refreshToken, 'r.pw');
      final body = server.requests.last.body as Map;
      expect(body['phone'], '+84901234567');
      expect(body['password'], 'matkhau123');
      expect(body.containsKey('tenantCode'), isFalse);
      expect(['android', 'ios'], contains(body['platform']));
      expect(server.requests.last.header('authorization'), isNull, reason: 'gọi công khai, không thẻ');

      // Hồ sơ thiếu mã doanh nghiệp: lấy mã ở ngoài.
      server.reply('POST /api/connect/v1/auth/password', {'status': 'ok', 'tenantCode': 'XYZ', 'session': _sessionJson(tenant: null)});
      expect(((await api.login(phone: '0901234567', password: 'p', tenantCode: 'xyz')) as ConnectPasswordLoginOk).session.tenantCode, 'xyz');
      expect((server.requests.last.body as Map)['tenantCode'], 'xyz');

      server.reply('POST /api/connect/v1/auth/password', {
        'status': 'choose',
        'tenants': [
          {'tenantCode': 'abc', 'tenantName': 'Công ty ABC'},
          {'tenantCode': 'demo', 'tenantName': 'Công ty Demo'},
        ],
      });
      final choose = await api.login(phone: '0901234567', password: 'matkhau123');
      expect((choose as ConnectPasswordLoginChoose).tenants.map((t) => t.tenantName), ['Công ty ABC', 'Công ty Demo']);

      Future<ConnectPasswordError?> post(int status) {
        server.reply('POST /api/connect/v1/auth/password', {'statusCode': status, 'message': 'Số điện thoại hoặc mật khẩu không đúng.'}, status: status);
        return _errorOf(() => api.login(phone: '0901234567', password: 'sai'));
      }

      expect(await post(401), ConnectPasswordError.invalidCredentials);
      expect(await post(400), ConnectPasswordError.invalidCredentials);
      expect(await post(429), ConnectPasswordError.rateLimited);
      expect(await post(500), ConnectPasswordError.unavailable);
      expect(access.refreshCalls, 0, reason: 'đăng nhập không làm mới thẻ nào');
    });
  });

  test('bản giả (dev): đặt mật khẩu rồi đăng nhập bằng số; số trùng; cần mật khẩu cũ khi đăng nhập bằng mật khẩu; nhiều doanh nghiệp thì chọn', () async {
    final api = MockConnectPasswordApi(MockConnectBackend());
    const demo = CustomerSession(accountId: 'me-demo', displayName: 'Khách', tenantCode: 'demo', tenantName: 'Công ty Demo', accessToken: 'link-1');
    const abc = CustomerSession(accountId: 'me-abc', displayName: 'Khách', tenantCode: 'abc', tenantName: 'ABC Logistics', accessToken: 'link-2');
    expect((await api.status(demo)).hasPassword, isFalse);
    expect(await _errorOf(() => api.login(phone: '0901234567', password: 'matkhau123')), ConnectPasswordError.invalidCredentials);

    await api.setPassword(demo, phone: '0901 234 567', newPassword: 'matkhau123');
    final ok = await api.login(phone: '+84 901 234 567', password: 'matkhau123');
    final pwSession = (ok as ConnectPasswordLoginOk).session;
    expect(pwSession.tenantCode, 'demo');
    expect((await api.status(pwSession)).needsCurrent, isTrue);
    expect(await _errorOf(() => api.setPassword(pwSession, newPassword: 'matkhau999')), ConnectPasswordError.wrongCurrent);
    await api.setPassword(pwSession, newPassword: 'matkhau999', currentPassword: 'matkhau123');

    await api.setPassword(abc, phone: '0901234567', newPassword: 'matkhau999');
    final choose = await api.login(phone: '0901234567', password: 'matkhau999');
    expect((choose as ConnectPasswordLoginChoose).tenants.map((t) => t.tenantCode).toSet(), {'demo', 'abc'});
    expect(((await api.login(phone: '0901234567', password: 'matkhau999', tenantCode: 'abc')) as ConnectPasswordLoginOk).session.tenantCode, 'abc');
  });
}
