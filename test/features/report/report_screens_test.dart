import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/report/data/report_api.dart';
import 'package:power_quality_analysis/features/report/domain/report_models.dart';
import 'package:power_quality_analysis/features/report/presentation/screens/report_list_screen.dart';
import 'package:power_quality_analysis/features/report/presentation/screens/report_view_screen.dart';

/// API giả: trả dữ liệu cố định và ghi lại câu hỏi gửi cho nguồn.
class _FakeReportApi implements ReportApi {
  final List<({String source, Map<String, dynamic> query})> runs = [];
  final List<bool> pins = [];

  @override
  Future<ReportCapabilities?> capabilities() async => const ReportCapabilities(sourceModules: ['hrm', 'workspace']);

  @override
  Future<List<ReportSummary>> list() async => const [
    ReportSummary(
      id: 'tpl-vang-mat-cong-tac',
      name: 'Vắng mặt và công tác',
      description: 'Ai đang nghỉ, đi công tác',
      category: 'requests',
      isTemplate: true,
      blockKinds: ['kpi', 'table'],
    ),
    ReportSummary(id: 'r2', name: 'Tiến độ dự án', category: 'workspace', mine: true, pinned: true),
    ReportSummary(id: 'r3', name: 'Tăng ca phòng KT', category: 'requests', ownerName: 'Lê Hà'),
  ];

  @override
  Future<ReportDetail> detail(String id) async => ReportDetail.fromJson({
    'id': id,
    'name': 'Vắng mặt và công tác',
    'description': 'Mặc định hôm nay',
    'category': 'requests',
    'isTemplate': true,
    'pinned': false,
    'body': {
      'period': 'today',
      'blocks': [
        {
          'id': 'trip',
          'title': 'Đang công tác',
          'kind': 'kpi',
          'tone': 'accent',
          'source': 'hrm.whereabouts',
          'query': {
            'measures': [
              {'agg': 'count'},
            ],
          },
        },
        {
          'id': 'broken',
          'title': 'Giờ tăng ca',
          'kind': 'kpi',
          'source': 'hrm.overtime',
          'query': {
            'measures': [
              {'agg': 'sum', 'field': 'hours'},
            ],
          },
        },
        {
          'id': 'list',
          'title': 'Danh sách',
          'kind': 'table',
          'source': 'hrm.whereabouts',
          'query': {
            'columns': ['employee_name', 'kind', 'from_date'],
          },
        },
        {
          'id': 'by-unit',
          'title': 'Theo đơn vị',
          'kind': 'bar',
          'source': 'hrm.whereabouts',
          'query': {
            'groupBy': ['unit_name'],
            'measures': [
              {'agg': 'count'},
            ],
          },
        },
        {
          'id': 'by-kind',
          'title': 'Theo loại',
          'kind': 'donut',
          'source': 'workspace.projects',
          'query': {
            'groupBy': ['status'],
            'measures': [
              {'agg': 'count'},
            ],
          },
        },
      ],
    },
  });

  @override
  Future<bool> pin(String id, bool pinned) async {
    pins.add(pinned);
    return pinned;
  }

  @override
  Future<ReportOptions> options() async => const ReportOptions(
    units: [
      ReportUnitOption(id: 'root', name: 'Công ty', path: 'Công ty'),
      ReportUnitOption(id: 'kd', name: 'Khối Kinh doanh', parentId: 'root', path: 'Công ty / Khối Kinh doanh'),
      ReportUnitOption(id: 'kd1', name: 'Phòng KD1', parentId: 'kd', path: 'Công ty / Khối Kinh doanh / Phòng KD1'),
    ],
  );

  @override
  Future<List<ReportSourceDescriptor>> sources(List<String> modules) async => const [
    ReportSourceDescriptor(
      key: 'hrm.whereabouts',
      module: 'hrm',
      pageFilters: ReportPageFilterSpec(period: 'overlap', unit: true, person: 'employee'),
    ),
    ReportSourceDescriptor(
      key: 'hrm.overtime',
      module: 'hrm',
      pageFilters: ReportPageFilterSpec(period: 'overlap', unit: true),
    ),
    ReportSourceDescriptor(
      key: 'workspace.projects',
      module: 'workspace',
      pageFilters: ReportPageFilterSpec(period: 'created'),
    ),
  ];

  @override
  Future<ReportResult> run(String sourceKey, Map<String, dynamic> query) async {
    runs.add((source: sourceKey, query: query));
    if (sourceKey == 'hrm.overtime') {
      throw const ReportApiException('Bạn không có quyền xem giờ tăng ca.', status: 403);
    }
    if (query['measures'] != null && query['groupBy'] == null) {
      return const ReportResult(
        columns: [ReportResultColumn(key: 'm0', label: 'Đếm', type: 'number')],
        rows: [
          [1234],
        ],
        scope: 'Nhánh: VPĐD miền Nam',
      );
    }
    if (query['groupBy'] != null) {
      return const ReportResult(
        columns: [
          ReportResultColumn(key: 'g', label: 'Nhóm'),
          ReportResultColumn(key: 'm0', label: 'Đếm', type: 'number'),
        ],
        rows: [
          ['Phòng KD1', 3],
          ['Phòng KT', 1],
        ],
        scope: 'Toàn công ty',
      );
    }
    return const ReportResult(
      columns: [
        ReportResultColumn(key: 'employee_name', label: 'Nhân viên'),
        ReportResultColumn(
          key: 'kind',
          label: 'Loại',
          type: 'enum',
          options: [(value: 'leave', label: 'Nghỉ phép'), (value: 'business_trip', label: 'Công tác')],
        ),
        ReportResultColumn(key: 'from_date', label: 'Từ ngày', type: 'date'),
      ],
      rows: [
        ['Trần Bình', 'leave', '2026-12-16'],
        ['Nguyễn An', 'business_trip', '2026-12-15'],
      ],
      scope: 'Nhánh: VPĐD miền Nam',
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void bigScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(800, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  testWidgets('Danh sách: nhóm có báo cáo, tìm không dấu, lọc theo nhóm', (tester) async {
    bigScreen(tester);
    final api = _FakeReportApi();
    await tester.pumpWidget(MaterialApp(home: ReportListScreen(api: api)));
    await tester.pumpAndSettle();

    expect(find.text('Tất cả (3)'), findsOneWidget);
    expect(find.text('Đã ghim (1)'), findsOneWidget);
    expect(find.text('Mẫu hệ thống (1)'), findsOneWidget);
    expect(find.text('Tôi tạo (1)'), findsOneWidget);
    expect(find.text('Được chia sẻ (1)'), findsOneWidget);
    expect(find.text('Đơn từ & Chấm công (2)'), findsOneWidget);
    expect(find.text('Lương (0)'), findsNothing);
    expect(find.text('Mẫu hệ thống · Đơn từ & Chấm công · Thẻ số · Bảng'), findsOneWidget);

    await tester.enterText(find.byType(TextField), 'tang ca');
    await tester.pumpAndSettle();
    expect(find.text('Tăng ca phòng KT'), findsOneWidget);
    expect(find.text('Vắng mặt và công tác'), findsNothing);

    await tester.enterText(find.byType(TextField), '');
    await tester.tap(find.text('Mẫu hệ thống (1)'));
    await tester.pumpAndSettle();
    expect(find.text('Vắng mặt và công tác'), findsOneWidget);
    expect(find.text('Tiến độ dự án'), findsNothing);
  });

  testWidgets('Xem báo cáo: thẻ số, bảng, cột, tròn, lỗi từng khối, phạm vi, bộ lọc trang, ghim', (tester) async {
    bigScreen(tester);
    final api = _FakeReportApi();
    await tester.pumpWidget(
      MaterialApp(
        home: ReportViewScreen(
          reportId: 'tpl-vang-mat-cong-tac',
          api: api,
          // 2026-12-16 09:00 giờ Việt Nam.
          clock: () => DateTime.utc(2026, 12, 16, 2),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Thẻ số: số kiểu Việt Nam, tên khối; khối lỗi hiện câu máy chủ trả.
    expect(find.text('1.234'), findsOneWidget);
    expect(find.text('Đang công tác'), findsOneWidget);
    expect(find.text('Bạn không có quyền xem giờ tăng ca.'), findsOneWidget);
    // Phạm vi lấy từ khối đầu.
    expect(find.text('Phạm vi: Nhánh: VPĐD miền Nam'), findsOneWidget);
    // Bảng: enum ra nhãn, ngày dd/MM/yyyy.
    expect(find.text('Nghỉ phép'), findsOneWidget);
    expect(find.text('16/12/2026'), findsOneWidget);
    // Cột và tròn: nhãn, số, phần trăm.
    expect(find.text('Phòng KD1'), findsWidgets);
    expect(find.text('75%'), findsOneWidget);
    expect(find.text('25%'), findsOneWidget);

    // Kỳ mặc định "Hôm nay" gửi cho nguồn nhận kỳ; chưa chọn đơn vị thì không gửi unitIds.
    final first = api.runs.firstWhere((r) => r.source == 'hrm.whereabouts');
    expect(first.query['period'], {'from': '2026-12-16', 'to': '2026-12-16'});
    expect(first.query.containsKey('unitIds'), isFalse);

    // Chạm tiêu đề cột để sắp xếp: "Nguyễn An" lên trước "Trần Bình".
    double y(String text) => tester.getTopLeft(find.text(text)).dy;
    expect(y('Trần Bình') < y('Nguyễn An'), isTrue);
    await tester.tap(find.text('Nhân viên'));
    await tester.pumpAndSettle();
    expect(y('Nguyễn An') < y('Trần Bình'), isTrue);

    // Chọn đơn vị: gửi đơn vị cùng đơn vị con cho nguồn nhận đơn vị, nguồn không nhận thì không gửi.
    api.runs.clear();
    await tester.tap(find.text('Mọi đơn vị'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'kinh doanh');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Khối Kinh doanh'));
    await tester.pumpAndSettle();
    final unitRun = api.runs.firstWhere((r) => r.source == 'hrm.whereabouts');
    expect((unitRun.query['unitIds'] as List).toSet(), {'kd', 'kd1'});
    final projectRun = api.runs.firstWhere((r) => r.source == 'workspace.projects');
    expect(projectRun.query.containsKey('unitIds'), isFalse);
    expect(projectRun.query['period'], isNotNull);

    // Đổi kỳ sang "Tháng trước".
    api.runs.clear();
    await tester.tap(find.text('Hôm nay'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tháng trước'));
    await tester.pumpAndSettle();
    expect(api.runs.first.query['period'], {'from': '2026-11-01', 'to': '2026-11-30'});

    // Ghim / bỏ ghim.
    await tester.tap(find.byTooltip('Ghim lên đầu'));
    await tester.pumpAndSettle();
    expect(api.pins, [true]);
    expect(find.byTooltip('Bỏ ghim'), findsOneWidget);
  });
}
