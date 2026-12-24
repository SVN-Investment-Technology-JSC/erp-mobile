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

  // Màn Khách hàng riêng đã bỏ (24/12, như web): màn hình chính không còn mục Khách hàng / Danh bạ khách / Mời khách / Cài đặt Khách
  // hàng; tất cả nằm ở tab Khách hàng của khung Chat (bộ lọc + nút "⋯"). Màn chính cũng không hỏi máy chủ về hộp thư khách.
  for (final grants in [<String>{'connect.inbox.view'}, <String>{'connect.inbox.view', 'connect.invite.manage', 'connect.inbox.manage'}]) {
    testWidgets('màn hình chính không còn mục Khách hàng (quyền: ${grants.join(', ')})', (tester) async {
      ConnectServices.instance.directory = _ConfigDirectory(backend);
      await pumpHome(tester, TestAuth(staff: true, grants: grants));
      for (final t in ['Danh bạ khách', 'Mời khách', 'Cài đặt Khách hàng']) {
        expect(find.text(t), findsNothing, reason: t);
      }
      expect(backend.calls.where((c) => c.startsWith('inbox.')), isEmpty);
    });
  }

  for (final w in [320.0, 600.0]) {
    testWidgets('không tràn ở ${w.toInt()}px', (tester) async {
      ConnectServices.instance.directory = _ConfigDirectory(backend);
      await pumpHome(tester, TestAuth(staff: true, grants: {'connect.inbox.view', 'connect.invite.manage'}), width: w);
      expect(tester.takeException(), isNull);
    });
  }
}
