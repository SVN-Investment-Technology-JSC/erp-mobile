import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late InMemorySecureKeyValueStore secure;

  setUp(() {
    secure = InMemorySecureKeyValueStore();
    SessionVault.resetForTest(secure);
  });

  test('migrate: cookie cũ trong SharedPreferences chuyển sang kho an toàn rồi bị xoá', () async {
    SharedPreferences.setMockInitialValues({
      'session_cookies': 'ep_access=abc; ep_refresh=xyz; ep_csrf=c1',
      'saved_login_email': 'a@b.vn',
      'saved_login_password': 'matkhau-cu',
      'saved_login_portal': 'tenant',
    });

    await SessionVault.migrateLegacy();

    expect(secure.data['session_cookies'], 'ep_access=abc; ep_refresh=xyz; ep_csrf=c1');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('session_cookies'), isFalse);
    // Mật khẩu thô bị xoá; email (không bí mật) vẫn giữ để nút "Ghi nhớ tài khoản" hoạt động.
    expect(prefs.containsKey('saved_login_password'), isFalse);
    expect(prefs.containsKey('saved_login_portal'), isFalse);
    expect(prefs.getString('saved_login_email'), 'a@b.vn');
  });

  test('migrate chạy lần hai không làm gì và không ghi đè cookie mới hơn trong kho an toàn', () async {
    SharedPreferences.setMockInitialValues({'session_cookies': 'ep_access=old'});
    secure.data['session_cookies'] = 'ep_access=moi';

    await SessionVault.migrateLegacy();
    await SessionVault.migrateLegacy();

    expect(secure.data['session_cookies'], 'ep_access=moi');
    expect((await SharedPreferences.getInstance()).containsKey('session_cookies'), isFalse);
  });

  test('migrate: ghi kho an toàn lỗi thì GIỮ bản cũ để lần sau thử lại', () async {
    SharedPreferences.setMockInitialValues({'session_cookies': 'ep_access=abc'});
    secure.failWrites = true;

    await SessionVault.migrateLegacy();
    expect((await SharedPreferences.getInstance()).getString('session_cookies'), 'ep_access=abc');

    secure.failWrites = false;
    SessionVault.resetForTest(secure);
    await SessionVault.migrateLegacy();
    expect(secure.data['session_cookies'], 'ep_access=abc');
    expect((await SharedPreferences.getInstance()).containsKey('session_cookies'), isFalse);
  });

  test('readCookies đọc trượt thì tự chuyển từ bản cũ (isolate nền chạy trước khi mở app)', () async {
    SharedPreferences.setMockInitialValues({'session_cookies': 'ep_access=abc'});
    expect(await SessionVault.readCookies(), 'ep_access=abc');
    expect(secure.data['session_cookies'], 'ep_access=abc');
  });

  test('writeCookies chỉ ghi vào kho an toàn, không để lại bản thô; clear xoá cả hai', () async {
    SharedPreferences.setMockInitialValues({});
    await SessionVault.writeCookies('ep_access=1');
    expect(secure.data['session_cookies'], 'ep_access=1');
    expect((await SharedPreferences.getInstance()).containsKey('session_cookies'), isFalse);

    await SessionVault.clearCookies();
    expect(secure.data.containsKey('session_cookies'), isFalse);
    expect(await SessionVault.readCookies(), isNull);
  });

  test('ghi lỗi không rơi về SharedPreferences', () async {
    SharedPreferences.setMockInitialValues({});
    secure.failWrites = true;
    await SessionVault.writeCookies('ep_access=1');
    expect((await SharedPreferences.getInstance()).containsKey('session_cookies'), isFalse);
  });
}
