import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/account/presentation/widgets/staff_contact_gate.dart';
import 'package:power_quality_analysis/features/auth/data/services/password_recovery_api.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../auth/recovery_test_support.dart';
import '../connect/connect_test_support.dart' show setScreen, settle;
import '../connect/fake_connect_server.dart';
import 'recovery_email_section_test.dart' show StaffAuth;

/// Nhân viên BẮT BUỘC có số di động (Hồ sơ cá nhân) + email cá nhân đã xác nhận (docs/connect-chat-nhu-zalo.md mục 7).
void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
    await AppI18n.instance.setLocale(const Locale('vi'));
  });
  tearDown(() {
    StaffContactGate.debugReset();
    StaffContactGateApi.debugOverride = null;
    PasswordRecoveryApi.debugOverride = null;
  });

  Finder field(String key) => find.descendant(of: find.byKey(Key(key)), matching: find.byType(TextField), matchRoot: true);

  /// HRM giả: `GET/PATCH /api/hrm/v1/my-profile`.
  FakeConnectServer hrm({int getStatus = 200, String? phone, int patchStatus = 200, String? patchMessage}) {
    final server = FakeConnectServer()
      ..reply('GET /api/hrm/v1/my-profile', getStatus == 200 ? {'data': {'id': 'p1', 'fullName': 'Nguyễn Văn An', 'phone': phone}} : {'statusCode': getStatus}, status: getStatus)
      ..on('PATCH /api/hrm/v1/my-profile', (r) => patchStatus == 200 ? FakeReply(200, {'data': {'phone': (r.body as Map)['phone']}}) : FakeReply(patchStatus, {'statusCode': patchStatus, 'message': patchMessage}));
    StaffContactGateApi.debugOverride = StaffContactGateApi(dio: Dio(BaseOptions(baseUrl: 'https://erp.test', validateStatus: (s) => s != null && s < 500))..httpClientAdapter = server);
    return server;
  }

  Future<void> pumpHome(WidgetTester tester) async {
    await setScreen(tester, width: 360, height: 800);
    final auth = StaffAuth();
    await tester.pumpWidget(MaterialApp(
      home: Builder(builder: (ctx) => Scaffold(body: TextButton(key: const Key('start'), onPressed: () => StaffContactGate.check(ctx, auth: auth), child: const Text('start')))),
    ));
    await tester.tap(find.byKey(const Key('start')));
    await settle(tester, frames: 10);
  }

  test('StaffProfilePhone: thiếu / không phải di động VN thì cần cập nhật; không có hồ sơ thì không', () {
    expect(const StaffProfilePhone(applicable: true).missing, isTrue);
    expect(const StaffProfilePhone(applicable: true, phone: '12345').missing, isTrue);
    expect(const StaffProfilePhone(applicable: true, phone: '0366 820 736').missing, isFalse);
    expect(const StaffProfilePhone(applicable: false).missing, isFalse);
  });

  testWidgets('thiếu số + chưa có email: hộp "Cập nhật thông tin" không đóng được; số sai báo ngắn; Lưu số 0366820736; email nhập → mã → xác nhận → Tiếp tục', (tester) async {
    final server = hrm();
    final recovery = FakeRecoveryServer();
    PasswordRecoveryApi.debugOverride = fakeRecoveryApi(recovery);
    await pumpHome(tester);
    expect(find.byKey(const Key('staffContactGate')), findsOneWidget);
    expect(find.text('Cập nhật thông tin'), findsOneWidget);
    expect(find.text('Số di động'), findsOneWidget);
    expect(find.text('Email cá nhân'), findsWidgets);
    expect(find.byKey(const Key('staffGateContinue')), findsNothing, reason: 'chưa đủ thì không đi tiếp');
    await tester.state<NavigatorState>(find.byType(Navigator).first).maybePop();
    await settle(tester);
    expect(find.byKey(const Key('staffContactGate')), findsOneWidget, reason: 'không đóng được');

    await tester.enterText(field('staffGatePhone'), '+1 415 555 2671');
    await tester.tap(find.byKey(const Key('staffGatePhoneSave')));
    await settle(tester);
    expect(find.text('Số điện thoại không hợp lệ'), findsOneWidget);
    expect(server.requests.where((r) => r.method == 'PATCH'), isEmpty);
    await tester.enterText(field('staffGatePhone'), '+84 366 820 736');
    await tester.tap(find.byKey(const Key('staffGatePhoneSave')));
    await settle(tester);
    expect((server.requests.lastWhere((r) => r.method == 'PATCH').body as Map)['phone'], '0366820736');
    expect(find.text('0366820736'), findsOneWidget);

    await tester.enterText(field('recovery.email'), 'an.ca.nhan@gmail.com');
    await tester.tap(find.byKey(const Key('recovery.send')));
    await settle(tester);
    await tester.enterText(field('recovery.code'), '123456');
    await tester.pump();
    await tester.ensureVisible(find.byKey(const Key('recovery.verify')));
    await tester.tap(find.byKey(const Key('recovery.verify')));
    await settle(tester);
    expect(find.byKey(const Key('staffGateContinue')), findsOneWidget);
    await tester.tap(find.byKey(const Key('staffGateContinue')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('staffContactGate')), findsNothing);
    await tester.pump(const Duration(minutes: 2));
  });

  testWidgets('đã có số + email đã xác nhận: không chặn', (tester) async {
    hrm(phone: '0366820736');
    final recovery = FakeRecoveryServer()..status = {'email': 'an@gmail.com', 'verified': true, 'verifiedAt': '2026-12-24T08:00:00.000Z', 'pendingEmail': null};
    PasswordRecoveryApi.debugOverride = fakeRecoveryApi(recovery);
    await pumpHome(tester);
    expect(find.byKey(const Key('staffContactGate')), findsNothing);
  });

  testWidgets('không có phân hệ / hồ sơ Nhân sự (404): bỏ qua phần số, chỉ hỏi email', (tester) async {
    hrm(getStatus: 404);
    PasswordRecoveryApi.debugOverride = fakeRecoveryApi(FakeRecoveryServer());
    await pumpHome(tester);
    expect(find.byKey(const Key('staffContactGate')), findsOneWidget);
    expect(find.byKey(const Key('staffGatePhone')), findsNothing);
    expect(find.text('Email cá nhân'), findsWidgets);
  });

  testWidgets('không quyền tự sửa hồ sơ (403 khi lưu): báo "Liên hệ bộ phận nhân sự…", cho đi tiếp; máy chủ cũ không có email cá nhân: không chặn phần email', (tester) async {
    hrm(patchStatus: 403);
    final recovery = FakeRecoveryServer()..status = {'email': 'an@gmail.com', 'verified': true, 'verifiedAt': '2026-12-24T08:00:00.000Z', 'pendingEmail': null};
    PasswordRecoveryApi.debugOverride = fakeRecoveryApi(recovery);
    await pumpHome(tester);
    expect(find.byKey(const Key('staffContactGate')), findsOneWidget);
    await tester.enterText(field('staffGatePhone'), '0366820736');
    await tester.tap(find.byKey(const Key('staffGatePhoneSave')));
    await settle(tester);
    expect(find.text('Liên hệ bộ phận nhân sự để cập nhật số'), findsOneWidget);
    await tester.tap(find.byKey(const Key('staffGateContinue')));
    await settle(tester, frames: 10);
    expect(find.byKey(const Key('staffContactGate')), findsNothing);
  });

  testWidgets('400 khi lưu: hiện câu máy chủ', (tester) async {
    hrm(patchStatus: 400, patchMessage: 'Số điện thoại đã được dùng');
    final recovery = FakeRecoveryServer()..status = {'email': 'an@gmail.com', 'verified': true, 'verifiedAt': '2026-12-24T08:00:00.000Z', 'pendingEmail': null};
    PasswordRecoveryApi.debugOverride = fakeRecoveryApi(recovery);
    await pumpHome(tester);
    await tester.enterText(field('staffGatePhone'), '0366820736');
    await tester.tap(find.byKey(const Key('staffGatePhoneSave')));
    await settle(tester);
    expect(find.text('Số điện thoại đã được dùng'), findsOneWidget);
    expect(find.byKey(const Key('staffGateContinue')), findsNothing);
  });
}
