import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/features/auth/data/models/platform_models.dart';
import 'package:provider/provider.dart';
import 'package:power_quality_analysis/features/connect/data/connect_inbox_access.dart';
import 'package:power_quality_analysis/features/connect/data/connect_services.dart';
import 'package:power_quality_analysis/features/connect/data/mock/mock_connect_backend.dart';
import 'package:power_quality_analysis/features/connect/domain/connect_repositories.dart';
import 'package:power_quality_analysis/features/home/presentation/widgets/components/home_mobile_modules_view.dart';

import 'connect_test_support.dart';

class _ConfigDirectory extends MockConnectDirectoryRepository {
  _ConfigDirectory(super.backend);
  @override
  ConnectDirectoryCaps get caps => const ConnectDirectoryCaps(configure: true);
}

void main() {
  connectTestSetUpAll();
  late MockConnectBackend backend;

  setUp(() async {
    backend = await setUpConnectEnv();
    ConnectInboxAccess.resetCache();
  });

  Future<void> pumpHome(WidgetTester tester, TestAuth auth, {double width = 400}) async {
    await setScreen(tester, width: width, height: 1400);
    await tester.pumpWidget(wrapApp(
      auth: auth,
      home: ChangeNotifierProvider<HrmCapabilities>.value(
        value: HrmCapabilities.instance,
        // Màn chính tự cuộn bên trong (ô tìm ghim trên đầu, PR #63), nên đặt thẳng vào body như HomeScreen, không bọc thêm khung cuộn.
        child: Scaffold(
          body: HomeMobileModulesView(
            modules: [ModuleCatalogItem(key: 'calendar', name: 'Lịch', description: '', launchUrl: '', version: '1', entitlementStatus: 'active')],
            onSelectOrgChart: () {},
            onOpenModule: (_) {},
          ),
        ),
      ),
    ));
    await settle(tester, frames: 15);
  }

  testWidgets('có quyền + công ty đã bật: mục Khách hàng, Danh bạ khách, chấm chưa đọc; Mời khách theo quyền', (tester) async {
    await pumpHome(tester, TestAuth(staff: true, grants: {'connect.inbox.view'}));
    expect(find.text('Danh bạ khách'), findsOneWidget);
    expect(find.byKey(const Key('moduleDot')), findsOneWidget, reason: 'còn hội thoại chưa đọc');
    expect(find.text('Mời khách'), findsNothing, reason: 'thiếu connect.invite.manage');
    expect(find.text('Cài đặt Khách hàng'), findsNothing, reason: 'không phải quản trị');
  });

  testWidgets('quyền mời + quản trị: có thêm Mời khách và Cài đặt Khách hàng', (tester) async {
    ConnectServices.instance.directory = _ConfigDirectory(backend);
    await pumpHome(tester, TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'}));
    expect(find.text('Mời khách'), findsOneWidget);
    expect(find.text('Cài đặt Khách hàng'), findsOneWidget);
  });

  testWidgets('thiếu connect.inbox.view: không hiện gì và không hỏi máy chủ', (tester) async {
    await pumpHome(tester, TestAuth(staff: true, grants: {'connect.invite.manage'}));
    expect(find.text('Danh bạ khách'), findsNothing);
    expect(find.text('Mời khách'), findsNothing);
    expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty);
  });

  testWidgets('công ty chưa bật tính năng: ẩn', (tester) async {
    backend.featureEnabled = false;
    await pumpHome(tester, TestAuth(staff: true, grants: {'connect.inbox.view'}));
    expect(find.text('Danh bạ khách'), findsNothing);
  });

  testWidgets('bấm Danh bạ khách mở danh bạ', (tester) async {
    await pumpHome(tester, TestAuth(staff: true, grants: {'connect.inbox.view'}));
    await tester.tap(find.text('Danh bạ khách'));
    await settle(tester, frames: 15);
    expect(find.text('Phạm Quốc Khách'), findsWidgets);
  });

  for (final w in [320.0, 600.0]) {
    testWidgets('không tràn ở ${w.toInt()}px', (tester) async {
      ConnectServices.instance.directory = _ConfigDirectory(backend);
      await pumpHome(tester, TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'}), width: w);
      expect(tester.takeException(), isNull);
    });
  }
}
