import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_device_id.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Máy chủ giả: ghi lại header từng lần gọi đăng nhập, trả 401 (đăng nhập sai — đúng trường hợp nhật ký cần mã máy).
class _LoginServer implements HttpClientAdapter {
  final List<RequestOptions> calls = [];

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    return ResponseBody.fromString(jsonEncode({'message': 'Sai email hoặc mật khẩu.'}), 401, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    });
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SessionVault.resetForTest(InMemorySecureKeyValueStore());
    LoginDeviceId.resetForTest();
  });

  test('mã máy: tạo một lần, đúng định dạng máy chủ nhận, lưu khoá riêng, lần sau đọc lại đúng mã cũ', () async {
    final id = await LoginDeviceId.get();
    expect(LoginDeviceId.pattern.hasMatch(id), isTrue, reason: id);
    expect(RegExp(r'^[A-Za-z0-9_-]{16,64}$').hasMatch(id), isTrue);
    expect(await LoginDeviceId.get(), id);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('login_device_id'), id);
    expect(prefs.containsKey('push_device_id'), isFalse, reason: 'không dùng chung mã push');

    // Mở lại app (mất bộ nhớ tạm): vẫn mã cũ.
    LoginDeviceId.resetForTest();
    expect(await LoginDeviceId.get(), id);
  });

  test('mã cũ hỏng trong kho thì tạo mã mới hợp lệ', () async {
    SharedPreferences.setMockInitialValues({'login_device_id': 'ngan'});
    final id = await LoginDeviceId.get();
    expect(id, isNot('ngan'));
    expect(LoginDeviceId.pattern.hasMatch(id), isTrue);
  });

  test('đăng nhập gửi header x-ep-device, các lần đăng nhập dùng cùng một mã', () async {
    final auth = AuthProvider();
    await auth.ready;
    final server = _LoginServer();
    auth.dioForTest.httpClientAdapter = server;

    expect(await auth.login(email: 'a@demo.vn', password: 'sai-1'), isFalse);
    expect(await auth.login(email: 'a@demo.vn', password: 'sai-2'), isFalse);

    final logins = server.calls.where((c) => c.path.endsWith('/api/auth/v1/login')).toList();
    expect(logins, hasLength(2));
    final first = logins[0].headers['x-ep-device'] as String?;
    expect(first, isNotNull);
    expect(LoginDeviceId.pattern.hasMatch(first!), isTrue);
    expect(logins[1].headers['x-ep-device'], first);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('login_device_id'), first);
    expect(auth.errorMessage, 'Sai email hoặc mật khẩu.');
  });
}
