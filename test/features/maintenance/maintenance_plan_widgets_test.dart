// Dựng thử các màn Lịch bảo trì, Ma trận, Lịch sử với dữ liệu mẫu để bắt lỗi bố cục và luồng chạm cơ bản.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/maintenance/data/services/maintenance_incident_api.dart';
import 'package:power_quality_analysis/features/maintenance/domain/maintenance_plan.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/screens/maintenance_matrix_asset_screen.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/widgets/maintenance_matrix_controller.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/widgets/tabs/maintenance_history_tab_view.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/widgets/tabs/maintenance_matrix_tab_view.dart';
import 'package:power_quality_analysis/features/maintenance/presentation/widgets/tabs/maintenance_schedules_tab_view.dart';

final _catalog = [
  const MaintProcedureEntry(definitionId: 'p1', code: 'QT-01', name: 'Bảo dưỡng', status: 'published'),
  const MaintProcedureEntry(definitionId: 'p2', code: 'QT-02', name: 'Cũ', status: 'archived'),
];

final _schedules = [
  MaintSchedule.fromJson({
    'id': 's1',
    'code': 'LBT-1',
    'assetCode': 'MBA-01',
    'frequency': 'month',
    'priority': 'High',
    'status': 'active',
    'startDate': '2026-11-01',
    'nextDueAt': DateTime.now().add(const Duration(days: 3)).toIso8601String(),
    'procedureDefinitionId': 'p1',
    'procedureDefinitionName': 'Bảo dưỡng',
    'assigneeName': 'An',
  }),
  MaintSchedule.fromJson({
    'id': 's2',
    'code': 'LBT-2',
    'assetCode': 'MC-901',
    'frequency': 'week',
    'priority': 'Normal',
    'status': 'paused',
    'pausedReason': 'MANUAL',
    'startDate': '2026-11-01',
    'procedureDefinitionId': 'p2',
  }),
];

final _matrix = MaintMatrix.fromJson({
  'assetDirectoryAvailable': true,
  'availableAssets': [
    {'code': 'TU-5', 'name': 'Tủ điện 5'},
  ],
  'rows': [
    {
      'asset': {'code': 'MBA-01', 'name': 'Máy biến áp 1', 'orgUnitId': 'u1'},
      'priority': 'High',
      'cells': {
        'month': {'scheduleId': 's1', 'status': 'active', 'nextDueAt': '2026-12-20T00:00:00.000Z'},
      },
    },
    {
      'asset': {'code': 'MC-901', 'name': 'Máy cắt 901'},
      'priority': 'Normal',
      'pausedReason': 'ASSET_DISPOSED',
      'cells': <String, dynamic>{},
    },
  ],
  'procedureCatalog': [
    {'definitionId': 'p1', 'code': 'QT-01', 'name': 'Bảo dưỡng', 'status': 'published'},
  ],
});

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await AppI18n.instance.init();
  });

  _assetScreenTests();

  testWidgets('Lịch bảo trì: hiện lịch, lọc theo trạng thái, mở thao tác', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(MaintenanceSchedulesTabView(
      schedules: _schedules,
      matrix: _matrix,
      frequencies: defaultMaintFrequencies,
      procedureCatalog: _catalog,
      members: const [MaintenanceMember(userId: 'u1', displayName: 'An')],
      canManage: true,
      canDelete: true,
      onRefresh: () async {},
    )));
    await tester.pumpAndSettle();

    expect(find.text('Máy biến áp 1'), findsOneWidget);
    expect(find.text('Máy cắt 901'), findsOneWidget);
    // Lịch gắn quy trình đã ngừng dùng phải có cảnh báo và chip "Cần chú ý".
    expect(find.textContaining('Cần chú ý'), findsWidgets);

    await tester.tap(find.textContaining('Cần chú ý').first);
    await tester.pumpAndSettle();
    expect(find.text('Máy biến áp 1'), findsNothing);
    expect(find.text('Máy cắt 901'), findsOneWidget);

    await tester.tap(find.text('Máy cắt 901'));
    await tester.pumpAndSettle();
    // Lịch đang tạm dừng: có chạy lại/sửa/xoá, không có "Bảo trì ngay".
    expect(find.text('Sửa lịch'), findsOneWidget);
    expect(find.text('Xoá lịch'), findsOneWidget);
    expect(find.text('Bảo trì ngay'), findsNothing);
  });

  testWidgets('Lịch bảo trì: không có quyền thì không có nút tạo', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(MaintenanceSchedulesTabView(
      schedules: _schedules,
      matrix: _matrix,
      frequencies: defaultMaintFrequencies,
      procedureCatalog: _catalog,
      members: const [],
      canManage: false,
      canDelete: false,
      onRefresh: () async {},
    )));
    await tester.pumpAndSettle();
    expect(find.text('Tạo lịch bảo trì'), findsNothing);
  });

  testWidgets('Lịch bảo trì: mở biểu mẫu tạo lịch', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(MaintenanceSchedulesTabView(
      schedules: _schedules,
      matrix: _matrix,
      frequencies: defaultMaintFrequencies,
      procedureCatalog: _catalog,
      members: const [MaintenanceMember(userId: 'u1', displayName: 'An')],
      canManage: true,
      canDelete: false,
      onRefresh: () async {},
    )));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tạo lịch bảo trì'));
    await tester.pumpAndSettle();
    expect(find.text('Chọn thiết bị...'), findsOneWidget);
    // Bấm tạo khi chưa chọn thiết bị: báo lỗi tại ô, không gọi máy chủ.
    await tester.tap(find.text('Tạo lịch').last);
    await tester.pumpAndSettle();
    expect(find.text('Chọn thiết bị cần bảo trì.'), findsOneWidget);
  });

  testWidgets('Ma trận: chạm ô chu kỳ tạo bản nháp và hiện thanh Lưu thay đổi', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(MaintenanceMatrixTabView(
      matrix: _matrix,
      frequencies: defaultMaintFrequencies,
      members: const [],
      unitNames: const {'u1': 'Phòng kỹ thuật'},
      canManage: true,
      canDelete: true,
      onRefresh: () async {},
      onOpenAssetHistory: (_) {},
      onOpenOccurrence: (_) {},
    )));
    await tester.pumpAndSettle();

    expect(find.text('Máy biến áp 1'), findsOneWidget);
    expect(find.textContaining('Lưu thay đổi ('), findsNothing);
    expect(find.text('Thiết bị đã thanh lý'), findsOneWidget);

    // Bật chu kỳ "Tuần" của thiết bị đầu tiên.
    await tester.tap(find.text('Tuần').first);
    await tester.pumpAndSettle();
    expect(find.text('Chưa lưu'), findsWidgets);
    expect(find.textContaining('Lưu thay đổi (1 thiết bị)'), findsOneWidget);

    await tester.tap(find.text('Bỏ thay đổi'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Lưu thay đổi ('), findsNothing);
  });

  testWidgets('Ma trận: lọc theo ô tìm kiếm và mở chi tiết thiết bị', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(MaintenanceMatrixTabView(
      matrix: _matrix,
      frequencies: defaultMaintFrequencies,
      members: const [],
      unitNames: const {},
      canManage: true,
      canDelete: true,
      onRefresh: () async {},
      onOpenAssetHistory: (_) {},
      onOpenOccurrence: (_) {},
    )));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'cat 901');
    await tester.pumpAndSettle();
    expect(find.text('Máy biến áp 1'), findsNothing);
    expect(find.text('Máy cắt 901'), findsOneWidget);
  });
}

void _assetScreenTests() {
  testWidgets('Lịch sử: dựng được thanh lọc theo thiết bị, loại, trạng thái, khoảng ngày', (tester) async {
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(const MaintenanceHistoryTabView(initialAssetCode: 'MBA-01')));
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('Lịch sử bảo trì thiết bị'), findsOneWidget);
    expect(find.text('Thiết bị MBA-01'), findsOneWidget);
    expect(find.text('Mọi loại'), findsOneWidget);
    expect(find.text('Hạn từ ngày'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('Chi tiết thiết bị trên ma trận: dựng được, hiện chu kỳ và nút thao tác', (tester) async {
    tester.view.physicalSize = const Size(420, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final ctrl = MatrixDraftController()..sync(_matrix.rows);
    await tester.pumpWidget(MaterialApp(
      home: MaintenanceMatrixAssetScreen(
        controller: ctrl,
        rowOf: () => _matrix.rows.first,
        assetCode: 'MBA-01',
        unitName: 'Phòng kỹ thuật',
        frequencies: defaultMaintFrequencies,
        procedureCatalog: _matrix.procedureCatalog,
        members: const [MaintenanceMember(userId: 'u1', displayName: 'An')],
        canManage: true,
        canDelete: true,
        actions: MatrixAssetActions(
          save: (_) async {},
          runNow: (_) async {},
          remove: (_) async => true,
          openHistory: (_) {},
          changeStart: (_, _) {},
          openOccurrence: (_) {},
        ),
      ),
    ));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Máy biến áp 1'), findsOneWidget);
    expect(find.text('Chu kỳ đang bật'), findsOneWidget);
    expect(find.text('Gỡ khỏi ma trận'), findsOneWidget);
    // Bật thêm chu kỳ ở chi tiết thì nút lưu sáng lên.
    await tester.tap(find.text('Tuần'));
    await tester.pump();
    expect(find.text('Lưu thiết bị này'), findsOneWidget);
    ctrl.dispose();
  });
}
