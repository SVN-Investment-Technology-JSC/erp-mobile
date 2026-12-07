import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/workspace/data/datasources/workspace_report_center_api.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/report_center_models.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/report_center/report_center_view.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/report_center/report_document_view.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/report_center/report_params_form.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/report_center/report_table_view.dart';

/// Máy chủ giả theo (phương thức, đuôi đường dẫn); không khớp thì 404.
class _Server implements HttpClientAdapter {
  final Map<String, ({int status, Object body, Map<String, List<String>> headers})> routes;
  final List<RequestOptions> calls = [];
  _Server(this.routes);

  @override
  Future<ResponseBody> fetch(RequestOptions options, Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    calls.add(options);
    final key = routes.keys.firstWhere((k) => '${options.method} ${options.path}'.endsWith(k), orElse: () => '');
    final r = key.isEmpty ? (status: 404, body: <String, dynamic>{'statusCode': 404}, headers: <String, List<String>>{}) : routes[key]!;
    final body = r.body;
    if (body is Uint8List) {
      return ResponseBody.fromBytes(body, r.status, headers: r.headers);
    }
    return ResponseBody.fromString(jsonEncode(body), r.status, headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      ...r.headers,
    });
  }

  @override
  void close({bool force = false}) {}
}

WorkspaceReportCenterApi _api(_Server s) =>
    WorkspaceReportCenterApi(dio: Dio(BaseOptions(baseUrl: 'https://erp.test'))..httpClientAdapter = s);

({int status, Object body, Map<String, List<String>> headers}) _r(int status, Object body, [Map<String, List<String>>? h]) =>
    (status: status, body: body, headers: h ?? {});

Map<String, dynamic> _catalogJson({bool money = true}) => {
      'canSeeMoney': money,
      'items': [
        {'key': 'my-tasks', 'name': 'Công việc của tôi', 'description': 'Việc được giao', 'audience': 'staff', 'params': ['period', 'project', 'taskStatus'], 'required': [], 'hasMoney': false, 'formats': ['xlsx', 'pdf', 'csv']},
        {'key': 'project-detail', 'name': 'Báo cáo chi tiết dự án', 'description': 'Một dự án', 'audience': 'manager', 'params': ['project'], 'required': ['project'], 'hasMoney': true, 'formats': ['xlsx', 'pdf']},
        {'key': 'revenue-collection', 'name': 'Doanh thu và thu tiền', 'description': 'Theo kỳ', 'audience': 'executive', 'params': ['period', 'granularity', 'unit'], 'required': [], 'hasMoney': true, 'formats': ['xlsx', 'pdf', 'csv']},
      ],
    };

Map<String, dynamic> _docJson() => {
      'key': 'portfolio',
      'title': 'Tổng quan danh mục dự án',
      'subtitle': 'Toàn bộ dự án',
      'audience': 'executive',
      'header': {
        'company': 'Công ty ABC',
        'periodText': '01/12/2026 - 31/12/2026',
        'scopeText': 'Toàn bộ dự án',
        'filters': [
          {'label': 'Phòng ban', 'value': 'Kỹ thuật'}
        ],
        'generatedBy': 'Nguyễn Văn A',
        'generatedAt': '2026-12-05T03:00:00Z',
      },
      'fileName': 'TongQuan_20261205',
      'orientation': 'landscape',
      'notices': ['Phần tài chính bị ẩn do không đủ quyền.'],
      'generatedAt': '2026-12-05T03:00:00Z',
      'blocks': [
        {
          'type': 'kpis',
          'title': 'Chỉ số chính',
          'items': [
            {'label': 'Giá trị hợp đồng', 'value': 21100000000, 'format': 'money', 'tone': 'good', 'hint': 'Tổng'},
            {'label': 'Tiến độ', 'value': 57.5, 'format': 'percent'},
            {'label': 'Ghi chú', 'value': null},
          ],
        },
        {
          'type': 'facts',
          'title': 'Thông tin chung',
          'items': [
            {'label': 'Bắt đầu', 'value': '2026-02-02', 'format': 'date'},
            {'label': 'Khách hàng', 'value': 'Công ty XYZ'},
          ],
        },
        {
          'type': 'table',
          'title': 'Danh sách dự án',
          'columns': [
            {'key': 'name', 'label': 'Tên dự án', 'wrap': true, 'width': 30},
            {'key': 'value', 'label': 'Giá trị', 'format': 'money'},
            {'key': 'end', 'label': 'Kết thúc', 'format': 'date'},
            {'key': 'progress', 'label': 'Tiến độ', 'format': 'percent', 'bar': true},
            {'key': 'health', 'label': 'Sức khoẻ'},
          ],
          'rows': [
            {'name': 'Dự án B', 'value': 2400000000, 'end': '2026-12-31', 'progress': 57, 'health': {'v': 'Đỏ', 'tone': 'bad'}},
            {'name': 'Dự án A', 'value': 1200000, 'end': '2026-03-01', 'progress': 100, 'health': {'v': 'Xanh', 'tone': 'good'}},
          ],
          'totals': {'name': 'Tổng', 'value': 2401200000},
        },
        {
          'type': 'chart',
          'title': 'Theo trạng thái',
          'kind': 'pie',
          'labels': ['Xanh', 'Vàng', 'Đỏ'],
          'series': [
            {'name': 'Số dự án', 'values': [5, 2, 1], 'pointTones': ['good', 'warn', 'bad']},
          ],
        },
        {
          'type': 'chart',
          'kind': 'bar',
          'labels': ['T1', 'T2'],
          'format': 'money',
          'series': [
            {'name': 'Doanh thu', 'values': [1500000000, 2000000000]},
            {'name': 'Đã thu', 'values': [1000000000, 1800000000]},
          ],
        },
        {
          'type': 'chart',
          'kind': 'line',
          'labels': ['T1', 'T2', 'T3'],
          'series': [
            {'name': 'Việc', 'values': [1, 4, 2]}
          ],
        },
        {
          'type': 'chart',
          'kind': 'hbar',
          'labels': ['A', 'B'],
          'series': [
            {'name': 'Giờ', 'values': [10, 25]}
          ],
        },
        {
          'type': 'chart',
          'kind': 'stacked',
          'labels': ['A', 'B'],
          'series': [
            {'name': 'Xong', 'values': [3, 4], 'tone': 'good'},
            {'name': 'Mở', 'values': [1, 2]},
          ],
        },
        {
          'type': 'gantt',
          'title': 'Tiến độ',
          'start': '2026-01-01',
          'end': '2026-12-31',
          'today': '2026-06-15',
          'rows': [
            {'label': 'Giai đoạn 1', 'kind': 'phase', 'start': '2026-01-01', 'end': '2026-06-30', 'percent': 80, 'tone': 'good'},
            {'label': 'Việc 1', 'kind': 'task', 'start': '2026-02-01', 'end': '2026-03-01', 'percent': 100, 'tone': 'info'},
            {'label': 'Nghiệm thu', 'kind': 'milestone', 'start': '2026-12-01', 'end': '2026-12-01', 'percent': 0, 'tone': 'warn'},
          ],
        },
        {'type': 'text', 'title': 'Ghi chú', 'text': 'Số liệu tính đến hết ngày hôm qua.'},
        {'type': 'hologram', 'title': 'Khối lạ'},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async => AppI18n.instance.init());

  group('định dạng', () {
    test('tiền, số, phần trăm, ngày', () {
      expect(ReportFormat.value(10000, 'money'), '10.000');
      expect(ReportFormat.value(-1234567.4, 'money'), '-1.234.567');
      expect(ReportFormat.value(57.5, 'percent'), '57,5%');
      expect(ReportFormat.value(100, 'percent'), '100%');
      expect(ReportFormat.value(3, 'days'), '3 ngày');
      expect(ReportFormat.value(2.25, 'hours'), '2,3 giờ');
      expect(ReportFormat.value(2.5, 'number'), '2,5');
      expect(ReportFormat.value(1500, 'number'), '1.500');
      expect(ReportFormat.value('2026-12-05', 'date'), '05/12/2026');
      expect(ReportFormat.value(null, 'money'), '');
      expect(ReportFormat.value('Chữ', 'money'), 'Chữ');
    });

    test('tiền gọn', () {
      expect(ReportFormat.moneyCompact(21100000000), '21,1 tỷ');
      expect(ReportFormat.moneyCompact(8330000), '8,3 triệu');
      expect(ReportFormat.moneyCompact(950000), '950.000');
    });

    test('ô có màu nghĩa', () {
      final cell = ReportCell.parse({'v': 'Đỏ', 'tone': 'bad'});
      expect(cell.value, 'Đỏ');
      expect(cell.tone, ReportTone.bad);
      expect(ReportCell.parse(5).tone, isNull);
      expect(ReportCell.parse({'v': null}).isEmpty, isTrue);
    });
  });

  group('parse ReportDocument', () {
    final doc = ReportDocument.fromJson(_docJson());

    test('đầu báo cáo, lưu ý, bỏ khối lạ', () {
      expect(doc.title, 'Tổng quan danh mục dự án');
      expect(doc.audience, ReportAudience.executive);
      expect(doc.header.company, 'Công ty ABC');
      expect(doc.header.filters.single.value, 'Kỹ thuật');
      expect(doc.notices, hasLength(1));
      expect(doc.blocks, hasLength(10));
    });

    test('kpis, facts, text', () {
      final kpis = doc.blocks[0] as ReportKpisBlock;
      expect(kpis.items[0].text, '21,1 tỷ đ');
      expect(kpis.items[0].tone, ReportTone.good);
      expect(kpis.items[1].text, '57,5%');
      expect(kpis.items[2].text, '-');
      final facts = doc.blocks[1] as ReportFactsBlock;
      expect(facts.items[0].text, '02/02/2026');
      expect((doc.blocks[9] as ReportTextBlock).text, contains('hôm qua'));
    });

    test('table, totals', () {
      final t = doc.blocks[2] as ReportTableBlock;
      expect(t.columns, hasLength(5));
      expect(t.columns[1].alignment, 'right');
      expect(t.columns[2].alignment, 'center');
      expect(t.rows[0]['health']!.tone, ReportTone.bad);
      expect(ReportFormat.cell(t.rows[0]['value'], t.columns[1]), '2.400.000.000');
      expect(t.totals!['name']!.value, 'Tổng');
    });

    test('chart, gantt', () {
      final pie = doc.blocks[3] as ReportChartBlock;
      expect(pie.kind, 'pie');
      expect(pie.series.single.pointTones, [ReportTone.good, ReportTone.warn, ReportTone.bad]);
      expect((doc.blocks[4] as ReportChartBlock).series[1].values, [1000000000.0, 1800000000.0]);
      final g = doc.blocks[8] as ReportGanttBlock;
      expect(g.rows.map((r) => r.kind), ['phase', 'task', 'milestone']);
      expect(g.today, '2026-06-15');
    });

    test('nhận cả tài liệu bọc data', () {
      final wrapped = ReportDocument.fromJson({'data': _docJson()});
      expect(wrapped.blocks, hasLength(10));
    });

    test('sắp bảng: số, ngày, chữ, ô trống xuống cuối', () {
      final t = doc.blocks[2] as ReportTableBlock;
      final byValue = sortReportRows(t.rows, t.columns[1], ascending: true);
      expect(byValue.first['name']!.value, 'Dự án A');
      final byEnd = sortReportRows(t.rows, t.columns[2], ascending: false);
      expect(byEnd.first['name']!.value, 'Dự án B');
      final byName = sortReportRows(t.rows, t.columns[0], ascending: true);
      expect(byName.first['name']!.value, 'Dự án A');
      final withEmpty = sortReportRows([
        {'v': const ReportCell(null)},
        {'v': const ReportCell(3)},
        {'v': const ReportCell(1)},
      ], const ReportColumn(key: 'v', label: 'v'), ascending: false);
      expect(withEmpty.map((r) => r['v']!.value), [3, 1, null]);
    });
  });

  group('catalog, nhóm, quyết định hiện mục', () {
    test('nhóm theo đối tượng đúng thứ tự', () {
      final cat = ReportCenterCatalog.fromJson(_catalogJson());
      expect(cat.canSeeMoney, isTrue);
      expect(cat.groups().map((g) => g.audience), [ReportAudience.staff, ReportAudience.manager, ReportAudience.executive]);
      expect(cat.items[1].required, ['project']);
      expect(cat.items[1].canExport('csv'), isFalse);
      expect(ReportCenterCatalog.fromJson({'items': []}).groups(), isEmpty);
    });

    test('404 và 403 ẩn mục, lỗi mạng vẫn hiện', () {
      expect(availabilityOfStatus(200), ReportCenterAvailability.available);
      expect(availabilityOfStatus(404), ReportCenterAvailability.unavailable);
      expect(availabilityOfStatus(403), ReportCenterAvailability.unavailable);
      expect(availabilityOfStatus(500), ReportCenterAvailability.error);
      expect(availabilityOfStatus(null), ReportCenterAvailability.error);
      expect(shouldShowReportCenter(ReportCenterAvailability.unavailable), isFalse);
      expect(shouldShowReportCenter(ReportCenterAvailability.available), isTrue);
      expect(shouldShowReportCenter(ReportCenterAvailability.error), isTrue);
    });

    test('nút Cài đặt chỉ cho quản trị hoặc workspace.manage', () {
      expect(canOpenReportCenterSettings(isAdmin: false, hasManagePermission: false), isFalse);
      expect(canOpenReportCenterSettings(isAdmin: false, hasManagePermission: true), isTrue);
      expect(canOpenReportCenterSettings(isAdmin: true, hasManagePermission: false), isTrue);
    });
  });

  group('tham số và kiểm kỳ', () {
    final today = DateTime(2026, 12, 6); // Chủ nhật
    final cat = ReportCenterCatalog.fromJson(_catalogJson());

    test('kỳ chọn nhanh', () {
      expect(periodRange(ReportPeriodChoice.week, today), (from: '2026-11-30', to: '2026-12-06'));
      expect(periodRange(ReportPeriodChoice.week, DateTime(2026, 12, 7)), (from: '2026-12-07', to: '2026-12-13'));
      expect(periodRange(ReportPeriodChoice.month, today), (from: '2026-12-01', to: '2026-12-31'));
      expect(periodRange(ReportPeriodChoice.lastMonth, today), (from: '2026-11-01', to: '2026-11-30'));
      expect(periodRange(ReportPeriodChoice.quarter, today), (from: '2026-10-01', to: '2026-12-31'));
      expect(periodRange(ReportPeriodChoice.year, today), (from: '2026-01-01', to: '2026-12-31'));
      expect(periodRange(ReportPeriodChoice.all, today), isNull);
      expect(periodRange(ReportPeriodChoice.lastMonth, DateTime(2026, 1, 10)), (from: '2025-12-01', to: '2025-12-31'));
    });

    test('kỳ mặc định theo báo cáo', () {
      expect(defaultPeriodFor('my-tasks'), ReportPeriodChoice.all);
      expect(defaultPeriodFor('revenue-collection'), ReportPeriodChoice.year);
      expect(periodChoicesFor('my-tasks').first, ReportPeriodChoice.all);
      expect(periodChoicesFor('member-progress').contains(ReportPeriodChoice.all), isFalse);
    });

    test('dựng query chỉ gồm tham số báo cáo khai báo', () {
      final tasks = cat.items[0];
      final form = ReportCenterForm.initial('my-tasks', today).copyWith(
        preset: ReportPeriodChoice.month,
        projectId: 'p1',
        taskStatuses: ['todo', 'blocked'],
        unitIds: ['u1'], // báo cáo này không khai báo unit
        granularity: 'year', // không khai báo granularity
      );
      expect(form.toQuery(tasks, today), {
        'from': '2026-12-01',
        'to': '2026-12-31',
        'projectId': 'p1',
        'taskStatuses': 'todo,blocked',
      });
      final revenue = cat.items[2];
      final f2 = ReportCenterForm.initial('revenue-collection', today).copyWith(unitIds: ['a', 'b'], granularity: 'quarter');
      expect(f2.toQuery(revenue, today), {
        'from': '2026-01-01',
        'to': '2026-12-31',
        'unitIds': 'a,b',
        'granularity': 'quarter',
      });
      // "Tất cả" thì không gửi kỳ.
      expect(ReportCenterForm.initial('my-tasks', today).toQuery(tasks, today), isEmpty);
    });

    test('kỳ tuỳ chọn gửi đúng ngày đã chọn', () {
      final form = const ReportCenterForm().copyWith(preset: ReportPeriodChoice.custom, customFrom: '2026-05-01', customTo: '2026-05-31');
      expect(form.toQuery(cat.items[0]), {'from': '2026-05-01', 'to': '2026-05-31'});
    });

    test('projectId bắt buộc với project-detail', () {
      final detail = cat.items[1];
      expect(const ReportCenterForm().validate(detail), 'Hãy chọn dự án cần báo cáo.');
      expect(const ReportCenterForm().copyWith(projectId: 'p1').validate(detail), isNull);
    });

    test('kiểm kỳ: thứ tự, tối đa 800 ngày, ngày sai', () {
      final item = cat.items[0];
      ReportCenterForm custom(String a, String b) =>
          const ReportCenterForm().copyWith(preset: ReportPeriodChoice.custom, customFrom: a, customTo: b);
      expect(custom('2026-06-02', '2026-06-01').validate(item), 'Đến ngày phải sau hoặc bằng Từ ngày.');
      expect(custom('2026-01-01', '2026-01-01').validate(item), isNull);
      // 800 ngày đúng vẫn được, 801 thì không.
      expect(custom('2024-01-01', '2026-03-10').validate(item), isNull); // 799 ngày
      expect(custom('2024-01-01', '2026-03-12').validate(item), 'Kỳ báo cáo tối đa 800 ngày.');
      expect(custom('abc', '2026-01-01').validate(item), 'Ngày không hợp lệ.');
      // Báo cáo không dùng kỳ thì không kiểm.
      expect(custom('2020-01-01', '2026-12-31').validate(cat.items[1].copyForTest()), isNull);
    });
  });

  group('tệp xuất', () {
    test('tên tệp từ Content-Disposition', () {
      expect(fileNameFromDisposition('attachment; filename="BaoCao_ToanBo_20261205.xlsx"', 'x.xlsx'), 'BaoCao_ToanBo_20261205.xlsx');
      expect(fileNameFromDisposition("attachment; filename*=UTF-8''B%C3%A1o%20c%C3%A1o.pdf", 'x.pdf'), 'Báo cáo.pdf');
      expect(fileNameFromDisposition(null, 'bao-cao.csv'), 'bao-cao.csv');
      expect(fileNameFromDisposition('attachment', 'bao-cao.csv'), 'bao-cao.csv');
      expect(fileNameFromDisposition('attachment; filename="../../etc/passwd"', 'x'), isNot(contains('/')));
    });

    test('mime theo định dạng', () {
      expect(mimeOfFormat('pdf'), 'application/pdf');
      expect(mimeOfFormat('csv'), 'text/csv');
      expect(mimeOfFormat('xlsx'), contains('spreadsheetml'));
    });
  });

  group('API (máy chủ giả)', () {
    test('catalog: 200 có danh sách; 404 là chưa triển khai', () async {
      final ok = await _api(_Server({'GET /api/workspace/v1/report-center/catalog': _r(200, _catalogJson())})).catalog();
      expect(ok.availability, ReportCenterAvailability.available);
      expect(ok.catalog!.items, hasLength(3));
      final missing = await _api(_Server({})).catalog();
      expect(missing.availability, ReportCenterAvailability.unavailable);
      expect(missing.catalog, isNull);
    });

    test('xem báo cáo gửi đúng URL và tham số, parse tài liệu', () async {
      final server = _Server({'GET /api/workspace/v1/report-center/reports/portfolio': _r(200, _docJson())});
      final res = await _api(server).run('portfolio', {'unitIds': 'a,b', 'from': '2026-12-01'});
      expect(res.ok, isTrue);
      expect(res.data!.blocks, hasLength(10));
      final call = server.calls.single;
      expect(call.path, '/api/workspace/v1/report-center/reports/portfolio');
      expect(call.queryParameters, {'unitIds': 'a,b', 'from': '2026-12-01'});
    });

    test('lỗi 400, 403, 504 hiện thông báo của server hoặc câu mặc định tiếng Việt', () async {
      for (final entry in {
        400: 'Kỳ báo cáo tối đa 800 ngày.',
        403: 'Báo cáo này đã bị tắt.',
      }.entries) {
        final server = _Server({
          'GET /api/workspace/v1/report-center/reports/portfolio':
              _r(entry.key, {'statusCode': entry.key, 'code': 'X', 'message': entry.value}),
        });
        final res = await _api(server).run('portfolio', {});
        expect(res.ok, isFalse);
        expect(res.error, entry.value);
      }
      final timeout = await _api(_Server({'GET /api/workspace/v1/report-center/reports/portfolio': _r(504, {'statusCode': 504})})).run('portfolio', {});
      expect(timeout.error, contains('quá lâu'));
      final forbidden = await _api(_Server({'GET /api/workspace/v1/report-center/reports/portfolio': _r(403, {'statusCode': 403})})).run('portfolio', {});
      expect(forbidden.error, 'Bạn không có quyền xem báo cáo này.');
    });

    test('xuất tệp: gửi format, lấy tên từ Content-Disposition', () async {
      final bytes = Uint8List.fromList(utf8.encode('%PDF-1.4 demo'));
      final server = _Server({
        '/export': _r(200, bytes, {
          'content-disposition': ['attachment; filename="TongQuan_ToanBo_20261205.pdf"'],
          'content-type': ['application/pdf'],
        }),
      });
      final res = await _api(server).export('portfolio', 'pdf', {'unitIds': 'a'});
      expect(res.ok, isTrue);
      expect(res.data!.fileName, 'TongQuan_ToanBo_20261205.pdf');
      expect(res.data!.bytes, bytes);
      expect(res.data!.mime, 'application/pdf');
      expect(server.calls.single.path, '/api/workspace/v1/report-center/reports/portfolio/export');
      expect(server.calls.single.queryParameters, {'format': 'pdf', 'unitIds': 'a'});
    });

    test('xuất tệp lỗi: đọc message từ thân byte', () async {
      final server = _Server({
        '/export': _r(400, Uint8List.fromList(utf8.encode(jsonEncode({'message': 'Hãy chọn dự án cần báo cáo.'})))),
      });
      final res = await _api(server).export('project-detail', 'xlsx', {});
      expect(res.ok, isFalse);
      expect(res.error, 'Hãy chọn dự án cần báo cáo.');
    });

    test('cài đặt: đọc và lưu', () async {
      final view = {
        'canEdit': true,
        'catalog': [
          {'key': 'my-tasks', 'name': 'Công việc của tôi', 'description': '', 'audience': 'staff', 'params': [], 'required': [], 'hasMoney': false, 'formats': []},
        ],
        'settings': [
          {'key': 'my-tasks', 'enabled': false, 'viewers': 'admins'}
        ],
      };
      final server = _Server({
        'GET /api/workspace/v1/report-center/settings': _r(200, view),
        'PUT /api/workspace/v1/report-center/settings': _r(200, view),
      });
      final api = _api(server);
      final got = await api.settings();
      expect(got.data!.canEdit, isTrue);
      expect(got.data!.settingOf('my-tasks').enabled, isFalse);
      expect(got.data!.settingOf('other').enabled, isTrue); // chưa có bản ghi: mặc định bật
      final saved = await api.saveSettings([const ReportCenterSetting(key: 'my-tasks', enabled: false, viewers: 'admins')]);
      expect(saved.ok, isTrue);
      final put = server.calls.last;
      expect(put.method, 'PUT');
      expect(put.data, {
        'settings': [
          {'key': 'my-tasks', 'enabled': false, 'viewers': 'admins'}
        ]
      });
    });
  });

  group('giao diện', () {
    Future<void> pump(WidgetTester tester, Widget child) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(home: Scaffold(body: child)));
      await tester.pump();
    }

    testWidgets('thư viện: nhóm theo đối tượng, thẻ báo cáo, thẻ "Không gồm số tiền"', (tester) async {
      final api = _api(_Server({}));
      await pump(
        tester,
        ReportCenterView(
          catalog: ReportCenterCatalog.fromJson(_catalogJson(money: false)),
          api: api,
          projects: const [],
          showSettings: false,
        ),
      );
      expect(find.text('Nhân viên'), findsOneWidget);
      expect(find.text('Quản lý dự án và trưởng phòng'), findsOneWidget);
      expect(find.text('Lãnh đạo'), findsOneWidget);
      expect(find.text('Công việc của tôi'), findsOneWidget);
      expect(find.text('Báo cáo chi tiết dự án'), findsOneWidget);
      expect(find.text('Không gồm số tiền'), findsNWidgets(2));
      expect(find.text('Cài đặt'), findsNothing);
    });

    testWidgets('thư viện rỗng và lỗi tải', (tester) async {
      final api = _api(_Server({}));
      await pump(tester, ReportCenterView(catalog: const ReportCenterCatalog(), api: api, projects: const [], showSettings: false));
      expect(find.textContaining('chưa có báo cáo nào'), findsOneWidget);
      await pump(tester, ReportCenterView(catalog: null, error: 'Lỗi máy chủ', api: api, projects: const [], onReload: () async {}));
      expect(find.text('Lỗi máy chủ'), findsOneWidget);
      expect(find.text('Thử lại'), findsOneWidget);
    });

    testWidgets('nút Cài đặt hiện khi có quyền', (tester) async {
      await pump(
        tester,
        ReportCenterView(
          catalog: ReportCenterCatalog.fromJson(_catalogJson()),
          api: _api(_Server({})),
          projects: const [],
          showSettings: true,
        ),
      );
      expect(find.text('Cài đặt'), findsOneWidget);
    });

    testWidgets('bảng: định dạng tiền, ngày, % và dòng tổng', (tester) async {
      final doc = ReportDocument.fromJson(_docJson());
      await pump(tester, SingleChildScrollView(child: ReportTableView(block: doc.blocks[2] as ReportTableBlock)));
      expect(find.text('2.400.000.000'), findsOneWidget);
      expect(find.text('31/12/2026'), findsOneWidget);
      expect(find.text('57%'), findsOneWidget);
      expect(find.text('Đỏ'), findsOneWidget);
      expect(find.text('Tổng'), findsOneWidget);
      expect(find.text('2 dòng'), findsOneWidget);
      // Bấm tiêu đề cột Giá trị để sắp tăng dần: Dự án A (1.200.000) lên trước.
      await tester.tap(find.text('Giá trị'));
      await tester.pump();
      final a = tester.getTopLeft(find.text('Dự án A')).dy;
      final b = tester.getTopLeft(find.text('Dự án B')).dy;
      expect(a, lessThan(b));
    });

    testWidgets('bảng rỗng hiện emptyText', (tester) async {
      await pump(
        tester,
        const ReportTableView(
          block: ReportTableBlock('T', columns: [ReportColumn(key: 'a', label: 'A')], rows: [], emptyText: 'Không có dự án nào.'),
        ),
      );
      expect(find.text('Không có dự án nào.'), findsOneWidget);
    });

    testWidgets('KPI: tiền gọn, phần trăm, ghi chú', (tester) async {
      final kpis = (ReportDocument.fromJson(_docJson()).blocks[0] as ReportKpisBlock).items;
      await pump(tester, SingleChildScrollView(child: ReportKpiGrid(items: kpis)));
      expect(find.text('21,1 tỷ đ'), findsOneWidget);
      expect(find.text('57,5%'), findsOneWidget);
      expect(find.text('Tổng'), findsOneWidget);
      expect(find.text('-'), findsOneWidget);
    });

    testWidgets('cả tài liệu: đầu báo cáo, lưu ý, mọi loại khối không lỗi', (tester) async {
      await pump(tester, SingleChildScrollView(child: ReportDocumentView(doc: ReportDocument.fromJson(_docJson()))));
      expect(find.text('Công ty ABC'), findsOneWidget);
      expect(find.text('Nguyễn Văn A'), findsOneWidget);
      expect(find.text('Phần tài chính bị ẩn do không đủ quyền.'), findsOneWidget);
      expect(find.text('Thông tin chung'), findsOneWidget);
      expect(find.text('02/02/2026'), findsOneWidget);
      expect(find.text('Theo trạng thái'), findsOneWidget);
      expect(find.text('Giai đoạn 1'), findsOneWidget);
      expect(find.text('Số liệu tính đến hết ngày hôm qua.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('form tham số: dự án bắt buộc, chọn nhanh kỳ, gộp theo quý', (tester) async {
      final cat = ReportCenterCatalog.fromJson(_catalogJson());
      var form = ReportCenterForm.initial('revenue-collection');
      Widget build() => ReportParamsForm(
            item: cat.items[2],
            form: form,
            lookups: const ReportParamLookups(units: [ReportOption('u1', 'Phòng Kỹ thuật')]),
            onChanged: (f) => form = f,
          );
      await pump(tester, SingleChildScrollView(child: build()));
      expect(find.text('Kỳ báo cáo'), findsOneWidget);
      expect(find.text('Theo quý'), findsOneWidget);
      expect(find.text('Phòng ban'), findsOneWidget);
      await tester.tap(find.text('Theo quý'));
      expect(form.granularity, 'quarter');
      await tester.tap(find.text('Tháng trước'));
      expect(form.preset, ReportPeriodChoice.lastMonth);

      await pump(tester, SingleChildScrollView(child: ReportParamsForm(item: cat.items[1], form: const ReportCenterForm(), lookups: const ReportParamLookups(), onChanged: (_) {})));
      expect(find.text('Dự án (bắt buộc)'), findsOneWidget);
    });
  });
}

extension on ReportCenterCatalogItem {
  /// Bản sao không dùng kỳ, để kiểm tra "báo cáo không khai báo kỳ thì không kiểm".
  ReportCenterCatalogItem copyForTest() => const ReportCenterCatalogItem(key: 'x', name: 'x', params: ['project']);
}
