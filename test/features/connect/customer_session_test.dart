import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/app_root.dart';
import 'package:power_quality_analysis/core/network/api_client_helper.dart';
import 'package:power_quality_analysis/core/storage/secure_key_value_store.dart';
import 'package:power_quality_analysis/core/storage/session_vault.dart';
import 'package:power_quality_analysis/features/auth/domain/session_kind.dart';
import 'package:power_quality_analysis/features/auth/presentation/providers/auth_provider.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/login_choice_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/shell/customer_shell.dart';
import 'package:power_quality_analysis/features/home/presentation/screens/home_screen.dart';
import 'package:power_quality_analysis/features/notifications/data/services/notification_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'connect_test_support.dart';

void main() {
  late RecordingHttpOverrides http;
  late HttpOverrides? previous;

  setUp(() {
    http = RecordingHttpOverrides();
    previous = HttpOverrides.current;
    HttpOverrides.global = http;
  });
  tearDown(() => HttpOverrides.global = previous);

  testWidgets('(1) phiên khách luôn vào CustomerShell, KHÔNG BAO GIỜ dựng HomeScreen ERP', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360);
    final auth = TestAuth();
    await auth.startCustomerSession(kTestSession);
    expect(auth.sessionKind, SessionKind.customer);
    expect(auth.isLoggedIn, isFalse, reason: 'cờ đăng nhập ERP phải tắt để mọi cổng ERP tự đóng');

    await tester.pumpWidget(wrapApp(auth: auth, home: rootScreenFor(auth)));
    await settle(tester);

    expect(find.byType(CustomerShell), findsOneWidget);
    expect(find.byType(HomeScreen), findsNothing);
    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.text('Trò chuyện'), findsWidgets);
    expect(find.text('Thông báo'), findsWidgets);
    expect(find.text('Tài khoản'), findsWidgets);
    // Màn gốc tính lại theo phiên: khách thì không bao giờ ra HomeScreen, chưa đăng nhập thì ra màn chọn lối.
    expect(rootScreenFor(auth), isA<CustomerShell>());
    await auth.logout();
    expect(rootScreenFor(auth), isA<LoginChoiceScreen>());
    expect(rootScreenFor(auth), isNot(isA<HomeScreen>()));
  });

  testWidgets('(2) không gọi API ERP khi là khách: CustomerShell + mọi tab không mở kết nối HTTP nào', (tester) async {
    final backend = await setUpConnectEnv();
    await setScreen(tester, width: 360);
    final auth = TestAuth();
    await auth.startCustomerSession(kTestSession);

    await tester.pumpWidget(wrapApp(auth: auth, home: const CustomerShell()));
    await settle(tester);
    await tester.tap(find.text('Thông báo').last);
    await settle(tester);
    await tester.tap(find.text('Tài khoản').last);
    await settle(tester);
    await tester.tap(find.text('Trò chuyện').last);
    await settle(tester);

    expect(http.requests, isEmpty, reason: 'phiên khách không được mở bất kỳ kết nối nào tới ERP: ${http.requests}');
    expect(backend.calls.any((c) => c.startsWith('inbox.')), isFalse, reason: 'khách không gọi Customer Inbox của nhân viên');
    expect(backend.calls.any((c) => c.contains('.staff.')), isFalse);
    expect(ApiClientHelper.blockedForCustomer, isEmpty);
  });

  test('(2b) mọi Dio của ERP (ApiClientHelper) bị chặn từ gốc khi là phiên khách, không ra mạng', () async {
    await setUpConnectEnv();
    final auth = TestAuth();
    await auth.startCustomerSession(kTestSession);
    ApiClientHelper.blockedForCustomer.clear();

    final dio = Dio(BaseOptions(baseUrl: 'https://erp.svndts.com'));
    ApiClientHelper.configureDio(dio);
    await expectLater(dio.get('/platform/v1/people'), throwsA(isA<DioException>()));
    expect(ApiClientHelper.blockedForCustomer, ['/api/platform/v1/people']);
    expect(http.requests, isEmpty);
  });

  test('(2c) NotificationRouter: phiên khách bấm thông báo ERP thì KHÔNG điều hướng; thông báo kênh khách thì được', () async {
    await setUpConnectEnv();
    final auth = TestAuth();
    await auth.startCustomerSession(kTestSession);
    // Không có Navigator: nếu router đi vào nhánh ERP sẽ chờ/ghi pending và không đụng ConnectLinkInbox.
    NotificationRouter.handleAppNotificationTap({'type': 'chat.message', 'conversationId': 'x', 'deepLink': '/modules/finance'});
    NotificationRouter.handleAppNotificationTap({'type': 'connect.message', 'conversationId': 'conv-group', 'tenantCode': 'demo'});
    await Future<void>.delayed(const Duration(milliseconds: 20));
    final pending = ConnectLinkInbox.pending.value;
    expect(pending?.conversationId, 'conv-group');
    ConnectLinkInbox.take();
  });

  test('(B) phiên khách lưu ở kho an toàn, khôi phục khi mở lại, đăng xuất xoá sạch và gọi hook máy chủ + push', () async {
    final store = InMemorySecureKeyValueStore();
    final backend = await setUpConnectEnv();
    SessionVault.resetForTest(store);

    final auth = TestAuth();
    expect(await auth.startCustomerSession(kTestSession), isTrue);
    expect(store.data.containsKey('connect_customer_session'), isTrue);
    expect((await SharedPreferences.getInstance()).getString(AuthProvider.kConnectLastTenantKey), 'demo');

    // Mở lại app: AuthProvider mới đọc phiên khách từ kho an toàn, không phải phiên nhân viên.
    final reopened = RestoringAuth();
    await reopened.restore();
    expect(reopened.isCustomerSession, isTrue);
    expect(reopened.customerSession!.displayName, 'Phạm Quốc Khách');
    expect(reopened.isLoggedIn, isFalse);
    expect(reopened.permissions, isEmpty);
    expect(reopened.roles, isEmpty);

    await auth.logout();
    expect(auth.isCustomerSession, isFalse);
    expect(store.data.containsKey('connect_customer_session'), isFalse);
    expect(backend.calls, containsAll(['push.unregister', 'auth.logout']));
    // Chỉ còn mã doanh nghiệp công khai để lần sau khỏi nhập lại.
    expect((await SharedPreferences.getInstance()).getString(AuthProvider.kConnectLastTenantKey), 'demo');
  });

  test('(B2) một máy một phiên: đang là khách thì không đăng nhập nhân viên; đang là nhân viên thì không bắt đầu phiên khách', () async {
    await setUpConnectEnv();
    final auth = TestAuth();
    await auth.startCustomerSession(kTestSession);
    expect(await auth.login(email: 'a@demo.vn', password: 'x'), isFalse);

    final staff = TestAuth(staff: true);
    expect(await staff.startCustomerSession(kTestSession), isFalse);
    expect(staff.isCustomerSession, isFalse);
  });

  test('(4) AuthProvider.init chuyển cookie phiên từ SharedPreferences sang kho an toàn, xoá bản cũ và mật khẩu đã lưu', () async {
    final store = InMemorySecureKeyValueStore();
    SharedPreferences.setMockInitialValues({
      'is_logged_in': true,
      'session_cookies': 'ep_access=abc; ep_refresh=r; ep_csrf=c',
      'saved_login_email': 'a@demo.vn',
      'saved_login_password': 'mat-khau-cu',
      'saved_login_portal': 'tenant',
      'user_id': 'u1',
    });
    SessionVault.resetForTest(store);

    final auth = AuthProvider();
    await auth.init();

    expect(auth.isLoggedIn, isTrue);
    expect(auth.cookies, 'ep_access=abc; ep_refresh=r; ep_csrf=c');
    expect(store.data['session_cookies'], 'ep_access=abc; ep_refresh=r; ep_csrf=c');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey('session_cookies'), isFalse);
    expect(prefs.containsKey('saved_login_password'), isFalse);
    expect(prefs.containsKey('saved_login_portal'), isFalse);
    expect(prefs.getString('saved_login_email'), 'a@demo.vn');
  });
}

/// AuthProvider thật (không ghi đè init) để kiểm khôi phục phiên khách từ kho an toàn.
class RestoringAuth extends AuthProvider {
  RestoringAuth() : super();
  Future<void> restore() => init();
}
