import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/app_root.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:power_quality_analysis/features/auth/presentation/screens/login_screen.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_links.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/device_login_screen.dart';
import 'package:power_quality_analysis/features/connect/presentation/auth/invite_start_screen.dart';

import 'connect_test_support.dart';

void main() {
  connectTestSetUpAll();
  setUp(() => LoginThemeService.instance.resetForTest(fetcher: () async => null));
  tearDown(() {
    ConnectLinkInbox.pending.value = null;
    LoginThemeService.instance.resetForTest();
  });

  test('chưa đăng nhập: luôn MỘT màn đăng nhập chung (không còn màn chọn Nhân viên / Khách hàng)', () {
    expect(rootScreenFor(TestAuth()), isA<LoginScreen>());
  });

  testWidgets('máy đã có app: khách bấm link mời thì màn đăng nhập mở thẳng màn mời, không bắt nhập tài khoản', (tester) async {
    await setUpConnectEnv();
    await setScreen(tester, width: 360, height: 800);
    ConnectLinkInbox.pending.value = const ConnectLink(tenantCode: 'demo', inviteCode: 'KH-ANH');
    final auth = TestAuth();
    await tester.pumpWidget(wrapApp(auth: auth, home: rootScreenFor(auth)));
    await settle(tester);
    expect(find.byType(InviteStartScreen), findsOneWidget);
    expect(ConnectLinkInbox.pending.value, isNull, reason: 'link đã được nhận');
    // Màn 1 của mẫu: doanh nghiệp mời, người mời.
    expect(find.byKey(const Key('inviteLanding')), findsOneWidget);
    expect(find.text('Người mời: Nguyễn Văn An · Phòng Kinh doanh'), findsOneWidget);

    // Quay lại: về màn đăng nhập chung.
    await tester.pageBack();
    await settle(tester);
    expect(find.byType(LoginScreen), findsOneWidget);

    // Link đến khi đang ở màn đăng nhập (app đang mở): QR ghép máy mở màn ghép máy.
    ConnectLinkInbox.pending.value = const ConnectLink(tenantCode: '', deviceCode: 'ABCD1234');
    await settle(tester);
    expect(find.byType(DeviceLoginScreen), findsOneWidget);
  });
}
