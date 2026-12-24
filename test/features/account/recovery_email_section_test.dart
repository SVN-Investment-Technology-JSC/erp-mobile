import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/features/account/presentation/screens/account_screen.dart';
import 'package:power_quality_analysis/features/account/presentation/widgets/recovery_email_section.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/recovery_test_support.dart';
import '../connect/connect_test_support.dart' show setScreen, settle;

/// Nhân viên đã đăng nhập (không đọc kho, không gọi mạng).
class StaffAuth extends AuthProvider {
  @override
  Future<void> init() async {}

  @override
  bool get isLoggedIn => true;

  @override
  String? get userId => 'u-1';

  @override
  String? get fullName => 'Nguyễn Văn An';

  @override
  String? get email => 'an.nguyen@savina.com.vn';

  @override
  String? get tenantSlug => 'savina';
}

Finder _field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

Future<void> _pumpSection(WidgetTester tester, FakeRecoveryServer server, {double width = 390}) async {
  await setScreen(tester, width: width, height: 844);
  await tester.pumpWidget(MaterialApp(
    home: Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: RecoveryEmailSection(api: fakeRecoveryApi(server)),
      ),
    ),
  ));
  await settle(tester);
}

Future<void> pumpAccount(WidgetTester tester, FakeRecoveryServer server, {double width = 390, double height = 844}) async {
  await setScreen(tester, width: width, height: height);
  await tester.pumpWidget(MultiProvider(
    providers: [
      ChangeNotifierProvider<AuthProvider>.value(value: StaffAuth()),
      ChangeNotifierProvider<AppI18n>.value(value: AppI18n.instance),
    ],
    child: MaterialApp(home: AccountScreen(recoveryApi: fakeRecoveryApi(server))),
  ));
  await settle(tester);
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
    await AppI18n.instance.setLocale(const Locale('vi'));
  });
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SessionVault.resetForTest(InMemorySecureKeyValueStore());
  });

  testWidgets('chưa có: nhập → Gửi mã → ô 6 số tự focus, dán được → Xác nhận → "Đã xác nhận"', (tester) async {
    final server = FakeRecoveryServer();
    await _pumpSection(tester, server);
    expect(find.text('Email cá nhân'), findsOneWidget);
    expect(find.byKey(const Key('recovery.email')), findsOneWidget);

    await tester.enterText(_field('recovery.email'), 'sai-dinh-dang');
    await tester.tap(find.byKey(const Key('recovery.send')));
    await tester.pump();
    expect(find.text('account.recovery.email_invalid'.tr()), findsOneWidget);
    expect(server.callsTo('PUT', PasswordRecoveryApiPaths.me), isEmpty);

    await tester.enterText(_field('recovery.email'), 'an.ca.nhan@gmail.com');
    await tester.tap(find.byKey(const Key('recovery.send')));
    await settle(tester);
    expect(server.callsTo('PUT', PasswordRecoveryApiPaths.me).single.body, {'email': 'an.ca.nhan@gmail.com'});
    expect(find.text('Đã gửi mã xác nhận'), findsOneWidget);
    final code = tester.widget<TextField>(_field('recovery.code'));
    expect(code.focusNode!.hasFocus, isTrue);
    expect(find.text('Gửi lại sau 60s'), findsOneWidget);

    await tester.enterText(_field('recovery.code'), 'Mã: 123-456');
    await tester.pump();
    expect(code.controller!.text, '123456');
    await tester.tap(find.byKey(const Key('recovery.verify')));
    await settle(tester);
    expect(server.callsTo('POST', '${PasswordRecoveryApiPaths.me}/verify').single.body, {'requestId': 'req-1', 'code': '123456'});
    expect(find.text('Đã xác nhận'), findsOneWidget);
    expect(find.text(breakableEmail('an.ca.nhan@gmail.com')), findsOneWidget);
    expect(find.byKey(const Key('recovery.change')), findsOneWidget);
    expect(find.byKey(const Key('recovery.remove')), findsOneWidget);
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('mã sai: hiện nguyên câu máy chủ; gửi lại sau đếm ngược', (tester) async {
    final server = FakeRecoveryServer()..resendAfter = 2;
    await _pumpSection(tester, server);
    await tester.enterText(_field('recovery.email'), 'an@gmail.com');
    await tester.tap(find.byKey(const Key('recovery.send')));
    await settle(tester);
    await tester.enterText(_field('recovery.code'), '000000');
    await tester.pump();
    await tester.tap(find.byKey(const Key('recovery.verify')));
    await settle(tester);
    expect(find.text('Mã không đúng hoặc đã hết hạn.'), findsOneWidget);
    expect(tester.widget<TextField>(_field('recovery.code')).controller!.text, isEmpty);

    expect(tester.widget<TextButton>(find.byKey(const Key('recovery.resend'))).onPressed, isNull);
    await tester.pump(const Duration(seconds: 3));
    expect(tester.widget<TextButton>(find.byKey(const Key('recovery.resend'))).onPressed, isNotNull);
    await tester.tap(find.byKey(const Key('recovery.resend')));
    await settle(tester);
    expect(server.callsTo('POST', '${PasswordRecoveryApiPaths.me}/resend').single.body, {'requestId': 'req-1'});
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('đã xác nhận: Đổi (Huỷ quay lại) và Xoá (hỏi lại, DELETE)', (tester) async {
    final server = FakeRecoveryServer()
      ..status = {'email': 'cu@gmail.com', 'verified': true, 'verifiedAt': '2026-12-20T00:00:00Z', 'pendingEmail': null};
    await _pumpSection(tester, server);
    expect(find.text(breakableEmail('cu@gmail.com')), findsOneWidget);
    expect(find.text('Đã xác nhận'), findsOneWidget);
    expect(find.byKey(const Key('recovery.email')), findsNothing);

    await tester.tap(find.byKey(const Key('recovery.change')));
    await settle(tester);
    expect(tester.widget<TextField>(_field('recovery.email')).controller!.text, 'cu@gmail.com');
    await tester.tap(find.byKey(const Key('recovery.cancel')));
    await settle(tester);
    expect(find.text('Đã xác nhận'), findsOneWidget);

    await tester.tap(find.byKey(const Key('recovery.remove')));
    await settle(tester);
    expect(find.text('account.recovery.remove_title'.tr()), findsOneWidget);
    await tester.tap(find.byKey(const Key('recovery.remove.confirm')));
    await settle(tester);
    expect(server.callsTo('DELETE', PasswordRecoveryApiPaths.me), hasLength(1));
    expect(find.byKey(const Key('recovery.email')), findsOneWidget);
    expect(find.text('Đã xác nhận'), findsNothing);
  });

  testWidgets('mã còn hạn từ lần trước (pendingRequestId): Nhập mã, không gửi thư mới', (tester) async {
    final server = FakeRecoveryServer()
      ..status = {
        'email': 'cu@gmail.com',
        'verified': true,
        'verifiedAt': '2026-12-20T00:00:00Z',
        'pendingEmail': 'moi@gmail.com',
        'pendingRequestId': 'req-cho',
        'expiresInSeconds': 420,
        'resendAfterSeconds': 0,
      };
    await _pumpSection(tester, server);
    expect(find.text('Chờ xác nhận: moi@gmail.com'), findsOneWidget);
    await tester.tap(find.byKey(const Key('recovery.enter_code')));
    await settle(tester);
    expect(server.callsTo('PUT', PasswordRecoveryApiPaths.me), isEmpty);
    expect(tester.widget<TextButton>(find.byKey(const Key('recovery.resend'))).onPressed, isNotNull);
    await tester.enterText(_field('recovery.code'), '123456');
    await tester.pump();
    await tester.tap(find.byKey(const Key('recovery.verify')));
    await settle(tester);
    expect(server.callsTo('POST', '${PasswordRecoveryApiPaths.me}/verify').single.body, {'requestId': 'req-cho', 'code': '123456'});
    expect(find.text(breakableEmail('moi@gmail.com')), findsOneWidget);
    expect(find.text('Đã xác nhận'), findsOneWidget);
  });

  testWidgets('chưa cấu hình email: câu gọn của hệ thống', (tester) async {
    final server = FakeRecoveryServer()..makeMailNotConfigured();
    await _pumpSection(tester, server);
    await tester.enterText(_field('recovery.email'), 'an@gmail.com');
    await tester.tap(find.byKey(const Key('recovery.send')));
    await settle(tester);
    expect(find.text('Hệ thống chưa cấu hình email'), findsOneWidget);
    expect(find.byKey(const Key('recovery.code')), findsNothing);
  });

  testWidgets('lỗi tiếng Việt của máy chủ hiện nguyên câu (trùng email đăng nhập)', (tester) async {
    final server = FakeRecoveryServer();
    server.routes['PUT ${PasswordRecoveryApiPaths.me}'] = (_) => (400, {'message': 'Email cá nhân phải khác email đăng nhập.'});
    await _pumpSection(tester, server);
    await tester.enterText(_field('recovery.email'), 'an.nguyen@savina.com.vn');
    await tester.tap(find.byKey(const Key('recovery.send')));
    await settle(tester);
    expect(find.text('Email cá nhân phải khác email đăng nhập.'), findsOneWidget);
  });

  testWidgets('tải lỗi (mạng / 500): nút Thử lại, tải lại được', (tester) async {
    final server = FakeRecoveryServer();
    final ok = server.routes['GET ${PasswordRecoveryApiPaths.me}']!;
    server.routes['GET ${PasswordRecoveryApiPaths.me}'] = (_) => (500, {'statusCode': 500});
    await _pumpSection(tester, server);
    expect(find.byKey(const Key('recovery.retry')), findsOneWidget);
    expect(find.byKey(const Key('recovery.email')), findsNothing);
    server.routes['GET ${PasswordRecoveryApiPaths.me}'] = ok;
    await tester.tap(find.byKey(const Key('recovery.retry')));
    await settle(tester);
    expect(find.byKey(const Key('recovery.retry')), findsNothing);
    expect(find.byKey(const Key('recovery.email')), findsOneWidget);
  });

  testWidgets('máy chủ cũ (404): không hiện gì', (tester) async {
    final server = FakeRecoveryServer()..makeLegacy();
    await _pumpSection(tester, server);
    expect(find.byKey(const Key('recovery.section')), findsNothing);
    expect(find.text('Email cá nhân'), findsNothing);
  });

  group('màn Tài khoản', () {
    testWidgets('hiện Email đăng nhập (chỉ đọc) và Email cá nhân; bỏ các dòng mô tả', (tester) async {
      final server = FakeRecoveryServer()
        ..status = {'email': 'an.ca.nhan@gmail.com', 'verified': true, 'verifiedAt': '2026-12-20T00:00:00Z', 'pendingEmail': null};
      await pumpAccount(tester, server);
      expect(tester.takeException(), isNull);
      expect(find.text('Email đăng nhập'), findsOneWidget);
      expect(find.text('an.nguyen@savina.com.vn'), findsOneWidget);
      expect(find.text('Email cá nhân'), findsOneWidget);
      expect(find.text(breakableEmail('an.ca.nhan@gmail.com')), findsOneWidget);
      expect(find.text('Đã xác nhận'), findsOneWidget);
      expect(find.textContaining('quản trị viên'), findsNothing);
      expect(find.textContaining('Để bảo mật tài khoản'), findsNothing);
    });

    for (final w in [320.0, 390.0]) {
      for (final scale in [1.0, 1.3]) {
        testWidgets('không tràn ở ${w.toInt()}px, chữ ${scale}x (nhập email, nhập mã, đã xác nhận)', (tester) async {
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          final server = FakeRecoveryServer();
          await pumpAccount(tester, server, width: w, height: 1400);
          expect(tester.takeException(), isNull);
          await tester.enterText(_field('recovery.email'), 'nguyen.van.an.rat.dai.ca.nhan@gmail.com');
          await tester.tap(find.byKey(const Key('recovery.send')));
          await settle(tester);
          expect(tester.takeException(), isNull);
          final section = tester.getRect(find.byKey(const Key('recovery.section')));
          expect(section.right, lessThanOrEqualTo(w));
          await tester.enterText(_field('recovery.code'), '123456');
          await tester.pump();
          await tester.tap(find.byKey(const Key('recovery.verify')));
          await settle(tester);
          expect(tester.takeException(), isNull);
          expect(find.text('Đã xác nhận'), findsOneWidget);
          await tester.pump(const Duration(minutes: 2));
        });
      }
    }
  });
}

abstract final class PasswordRecoveryApiPaths {
  static const me = '/api/platform/v1/me/recovery-email';
}
