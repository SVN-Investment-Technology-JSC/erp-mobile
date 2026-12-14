import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/report/domain/report_logic.dart';
import 'package:power_quality_analysis/features/report/domain/report_models.dart';

const _units = [
  ReportUnitOption(id: 'root', name: 'Công ty'),
  ReportUnitOption(id: 'kd', name: 'Khối KD', parentId: 'root'),
  ReportUnitOption(id: 'kd1', name: 'Phòng KD1', parentId: 'kd'),
  ReportUnitOption(id: 'kd1a', name: 'Tổ A', parentId: 'kd1'),
  ReportUnitOption(id: 'kt', name: 'Phòng KT', parentId: 'root'),
];

void main() {
  group('Trải đơn vị con', () {
    test('đơn vị đã chọn cộng mọi cấp con, không trùng', () {
      expect(expandReportUnits(['kd'], _units).toSet(), {'kd', 'kd1', 'kd1a'});
      expect(expandReportUnits(['kt'], _units), ['kt']);
      expect(expandReportUnits(['root'], _units).toSet(), {'root', 'kd', 'kd1', 'kd1a', 'kt'});
      expect(expandReportUnits(['kd', 'kd1'], _units).length, 3);
      expect(expandReportUnits([], _units), isEmpty);
    });
  });

  group('Ghép bộ lọc trang (withPageFilters)', () {
    const query = {
      'measures': [
        {'agg': 'count'},
      ],
    };
    const both = ReportSourceDescriptor(
      key: 'hrm.whereabouts',
      module: 'hrm',
      pageFilters: ReportPageFilterSpec(period: 'overlap', unit: true, person: 'employee'),
    );
    const periodOnly = ReportSourceDescriptor(
      key: 'workspace.projects',
      module: 'workspace',
      pageFilters: ReportPageFilterSpec(period: 'created_at'),
    );

    test('nguồn nhận kỳ và đơn vị: gửi cả hai, giữ nguyên câu hỏi gốc', () {
      final q = withReportPageFilters(
        query,
        period: (from: '2026-12-01', to: '2026-12-31'),
        unitIds: ['kd', 'kd1'],
        source: both,
      );
      expect(q['period'], {'from': '2026-12-01', 'to': '2026-12-31'});
      expect(q['unitIds'], ['kd', 'kd1']);
      expect(q['measures'], query['measures']);
      expect(q.containsKey('personIds'), isFalse);
    });

    test('chỉ gửi bộ lọc nguồn nhận', () {
      final q = withReportPageFilters(
        query,
        period: (from: '2026-12-01', to: '2026-12-31'),
        unitIds: ['kd'],
        source: periodOnly,
      );
      expect(q['period'], isNotNull);
      expect(q.containsKey('unitIds'), isFalse);
    });

    test('mọi thời gian / không chọn đơn vị / không biết nguồn thì không gửi', () {
      final none = withReportPageFilters(query, period: (from: null, to: null), unitIds: const [], source: both);
      expect(none.containsKey('period'), isFalse);
      expect(none.containsKey('unitIds'), isFalse);
      final unknown = withReportPageFilters(
        query,
        period: (from: '2026-12-01', to: '2026-12-31'),
        unitIds: ['kd'],
        source: null,
      );
      expect(unknown.keys, ['measures']);
    });
  });

  group('Đổi kỳ (resolveReportPeriod)', () {
    test('các kỳ chọn nhanh', () {
      // 2026-12-16 là thứ Tư.
      const today = '2026-12-16';
      expect(resolveReportPeriod('today', today), (from: today, to: today));
      expect(resolveReportPeriod('this_week', today), (from: '2026-12-14', to: '2026-12-20'));
      expect(resolveReportPeriod('this_month', today), (from: '2026-12-01', to: '2026-12-31'));
      expect(resolveReportPeriod('last_month', today), (from: '2026-11-01', to: '2026-11-30'));
      expect(resolveReportPeriod('this_quarter', today), (from: '2026-10-01', to: '2026-12-31'));
      expect(resolveReportPeriod('this_year', today), (from: '2026-01-01', to: '2026-12-31'));
      expect(resolveReportPeriod('none', today), (from: null, to: null));
    });

    test('tuần bắt đầu thứ Hai, chủ nhật thuộc tuần trước đó; tuần vắt qua tháng/năm', () {
      expect(resolveReportPeriod('this_week', '2026-12-20'), (from: '2026-12-14', to: '2026-12-20'));
      expect(resolveReportPeriod('this_week', '2026-12-14'), (from: '2026-12-14', to: '2026-12-20'));
      expect(resolveReportPeriod('this_week', '2027-01-01'), (from: '2026-12-28', to: '2027-01-03'));
    });

    test('tháng trước của tháng 1, tháng 2 năm nhuận, quý 1', () {
      expect(resolveReportPeriod('last_month', '2026-01-10'), (from: '2025-12-01', to: '2025-12-31'));
      expect(resolveReportPeriod('this_month', '2028-02-03'), (from: '2028-02-01', to: '2028-02-29'));
      expect(resolveReportPeriod('this_quarter', '2026-03-31'), (from: '2026-01-01', to: '2026-03-31'));
    });

    test('kỳ tự chọn lưu sẵn trong báo cáo', () {
      expect(resolveReportPeriod('custom', '2026-12-16', customFrom: '2026-12-01', customTo: ''), (
        from: '2026-12-01',
        to: null,
      ));
      expect(reportPeriodLabel('custom', from: '2026-12-01', to: '2026-12-15'), '01/12/2026 – 15/12/2026');
      expect(reportPeriodLabel('this_month'), 'Tháng này');
    });

    test('hôm nay theo giờ Việt Nam', () {
      expect(reportVietnamToday(DateTime.utc(2026, 12, 15, 16, 59)), '2026-12-15');
      expect(reportVietnamToday(DateTime.utc(2026, 12, 15, 17, 0)), '2026-12-16');
    });
  });

  group('Định dạng ô (formatCell)', () {
    const enumCol = ReportResultColumn(
      key: 'kind',
      label: 'Loại',
      type: 'enum',
      options: [(value: 'leave', label: 'Nghỉ phép'), (value: 'business_trip', label: 'Công tác')],
    );

    test('danh mục, có/không, số, tiền, ngày, giờ, trống', () {
      expect(formatReportCell('leave', enumCol), 'Nghỉ phép');
      expect(formatReportCell('khac', enumCol), 'khac');
      const b = ReportResultColumn(key: 'b', label: 'B', type: 'bool');
      expect(formatReportCell(true, b), 'Có');
      expect(formatReportCell('true', b), 'Có');
      expect(formatReportCell(false, b), 'Không');
      const n = ReportResultColumn(key: 'n', label: 'N', type: 'number');
      expect(formatReportCell(1234567, n), '1.234.567');
      expect(formatReportCell(1234567.5, n), '1.234.567,5');
      expect(formatReportCell(2.345, n), '2,35');
      expect(formatReportCell(-12000, n), '-12.000');
      expect(formatReportCell(0, n), '0');
      expect(formatReportCell('abc', n), 'abc');
      const m = ReportResultColumn(key: 'm', label: 'M', type: 'money');
      expect(formatReportCell(1234567.89, m), '1.234.568');
      const d = ReportResultColumn(key: 'd', label: 'D', type: 'date');
      expect(formatReportCell('2026-12-05', d), '05/12/2026');
      expect(formatReportCell('05/12', d), '05/12');
      const dt = ReportResultColumn(key: 't', label: 'T', type: 'datetime');
      expect(formatReportCell('2026-12-05 08:30', dt), '05/12/2026 08:30');
      const t = ReportResultColumn(key: 'x', label: 'X');
      expect(formatReportCell(null, t), '');
      expect(formatReportCell('', t), '');
      expect(formatReportCell('Nội dung', t), 'Nội dung');
    });

    test('thẻ số lấy ô cuối dòng đầu; không có dòng thì 0', () {
      const cols = [ReportResultColumn(key: 'm0', label: 'Đếm', type: 'number')];
      expect(
        reportKpiValue(
          const ReportResult(
            columns: cols,
            rows: [
              [12345],
            ],
          ),
        ),
        '12.345',
      );
      expect(reportKpiValue(const ReportResult(columns: cols, rows: [])), '0');
    });

    test('lát biểu đồ: ghép cột nhóm, nhãn trống, giá trị chỉ số đầu', () {
      const result = ReportResult(
        columns: [
          ReportResultColumn(key: 'unit_name', label: 'Đơn vị'),
          enumCol,
          ReportResultColumn(key: 'm0', label: 'Số người', type: 'number'),
        ],
        rows: [
          ['Phòng A', 'leave', 3],
          [null, null, 1200],
        ],
      );
      final slices = reportChartSlices(result);
      expect(slices.map((s) => s.label), ['Phòng A · Nghỉ phép', '(trống)']);
      expect(slices.map((s) => s.value), [3, 1200]);
      expect(slices.last.display, '1.200');
      expect(
        reportChartSlices(
          const ReportResult(
            columns: [ReportResultColumn(key: 'a', label: 'A')],
          ),
        ),
        isEmpty,
      );
    });
  });

  group('Sắp xếp bảng và danh sách báo cáo', () {
    test('số theo giá trị, chữ không dấu, ô trống cuối', () {
      final rows = [
        ['Đức', 10],
        ['an', null],
        ['Bình', 2],
      ];
      expect(sortReportRows(rows, 1).map((r) => r[0]), ['Bình', 'Đức', 'an']);
      expect(sortReportRows(rows, 1, ascending: false).map((r) => r[0]), ['Đức', 'Bình', 'an']);
      expect(sortReportRows(rows, 0).map((r) => r[0]), ['an', 'Bình', 'Đức']);
    });

    const reports = [
      ReportSummary(id: '1', name: 'Vắng mặt và công tác', category: 'requests', isTemplate: true),
      ReportSummary(id: '2', name: 'Tiến độ dự án', category: 'workspace', mine: true, pinned: true),
      ReportSummary(id: '3', name: 'Tăng ca', category: 'requests', ownerName: 'Lê Hà'),
    ];

    test('tìm không dấu, ghim lên đầu, lọc theo nhóm', () {
      expect(filterReports(reports, 'all', 'vang mat').map((r) => r.id), ['1']);
      expect(filterReports(reports, 'all', 'le ha').map((r) => r.id), ['3']);
      expect(filterReports(reports, 'all', '').map((r) => r.id), ['2', '1', '3']);
      expect(filterReports(reports, 'shared', '').map((r) => r.id), ['3']);
      expect(filterReports(reports, 'requests', '').map((r) => r.id), ['1', '3']);
    });

    test('chỉ hiện nhóm có báo cáo', () {
      final groups = reportGroups(reports);
      expect(groups.map((g) => g.key), ['all', 'pinned', 'templates', 'mine', 'shared', 'requests', 'workspace']);
      expect(groups.firstWhere((g) => g.key == 'requests').count, 2);
      expect(groups.firstWhere((g) => g.key == 'requests').label, 'Đơn từ & Chấm công');
      expect(reportOriginLabel(reports[2]), 'Lê Hà chia sẻ · Đơn từ & Chấm công');
    });

    test('đọc ReportDetail từ JSON máy chủ', () {
      final d = ReportDetail.fromJson({
        'id': 'tpl-x',
        'name': 'Mẫu',
        'isTemplate': true,
        'category': 'requests',
        'body': {
          'period': 'today',
          'blocks': [
            {
              'id': 'b1',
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
          ],
        },
      });
      expect(d.period, 'today');
      expect(d.blocks.single.tone, 'accent');
      expect(d.blocks.single.query['measures'], isA<List>());
      expect(reportModuleOf(d.blocks.single.source), 'hrm');
    });
  });
}
