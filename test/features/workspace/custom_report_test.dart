import 'package:excel/excel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/workspace/domain/models/custom_report_models.dart';
import 'package:power_quality_analysis/features/workspace/presentation/utils/custom_report_excel.dart';

Map<String, dynamic> _savinaJson({bool withContractValue = true}) => {
      'key': 'savina-du-an',
      'title': 'Báo cáo Savina',
      'subtitle': 'Phạm vi: toàn bộ dự án · Ngày nhắn tin: 01/12/2026 – 31/12/2026',
      'generatedAt': '2026-12-05T03:00:00Z',
      'blocks': [
        {
          'type': 'kpis',
          'screenOnly': true,
          'items': [
            {'label': 'Số dự án', 'value': '2'},
            {'label': 'Chưa báo cáo', 'value': '1', 'tone': 'bad'},
          ],
        },
        {
          'type': 'table',
          'columns': [
            {'key': 'projectName', 'label': 'Tên dự án', 'wrap': true, 'width': 40},
            {'key': 'projectCode', 'label': 'Mã dự án'},
            if (withContractValue) {'key': 'contractValue', 'label': 'Giá trị hợp đồng', 'format': 'money', 'align': 'right'},
            {'key': 'reportedAt', 'label': 'Ngày báo cáo', 'format': 'date'},
            {'key': 'content', 'label': 'Nội dung báo cáo', 'wrap': true},
          ],
          'rows': [
            {
              'projectName': 'Dự án A',
              'projectCode': 'DA-01',
              if (withContractValue) 'contractValue': 1250000000,
              'reportedAt': '2026-12-03',
              'content': 'Dòng 1\nDòng 2',
            },
            {'projectName': 'Dự án B', 'projectCode': 'DA-02', 'reportedAt': null, 'content': null},
          ],
        },
        {'type': 'unknown-future-block'},
        {'type': 'text', 'title': 'Ghi chú', 'text': 'Chỉ lấy kênh Chung của dự án'},
      ],
    };

void main() {
  group('CustomReportDocument', () {
    test('đọc khối, bỏ qua loại khối lạ', () {
      final doc = CustomReportDocument.fromJson(_savinaJson());
      expect(doc.key, 'savina-du-an');
      expect(doc.subtitle, startsWith('Phạm vi:'));
      expect(doc.blocks.length, 3);
      expect(doc.blocks.first, isA<CustomReportKpisBlock>());
      expect((doc.blocks.first as CustomReportKpisBlock).screenOnly, isTrue);
      final table = doc.blocks[1] as CustomReportTableBlock;
      expect(table.columns.map((c) => c.key), contains('contractValue'));
      expect(table.columns.first.wrap, isTrue);
    });

    test('danh sách báo cáo: bộ lọc, nhãn kỳ, trạng thái mặc định', () {
      final item = CustomReportListItem.fromJson({
        'key': 'savina-du-an',
        'name': 'Báo cáo Savina',
        'filters': ['project', 'projectPeriod', 'projectType', 'projectStatus', 'person', 'latestOnly'],
        'periodLabel': 'Ngày nhắn tin báo cáo',
        'defaultStatus': 'active',
      });
      expect(item.uses(CustomReportFilters.latestOnly), isTrue);
      expect(item.uses('other'), isFalse);
      expect(item.periodLabel, 'Ngày nhắn tin báo cáo');
      expect(item.defaultStatus, 'active');
    });
  });

  group('CustomReportParams.toQuery', () {
    test('chỉ gửi tham số có giá trị, latest=1', () {
      const params = CustomReportParams(
        from: '2026-11-30T17:00:00.000Z',
        to: '2026-12-31T16:59:59.000Z',
        projectFrom: '2026-01-01',
        projectTo: '2026-12-31',
        projectId: 'p1',
        group: '__none__',
        status: 'active',
        userId: 'u1',
        latest: true,
      );
      expect(params.toQuery(), {
        'from': '2026-11-30T17:00:00.000Z',
        'to': '2026-12-31T16:59:59.000Z',
        'projectFrom': '2026-01-01',
        'projectTo': '2026-12-31',
        'projectIds': 'p1',
        'groups': '__none__',
        'statuses': 'active',
        'userId': 'u1',
        'latest': '1',
      });
      expect(const CustomReportParams(status: '').toQuery(), isEmpty);
    });
  });

  group('Cột hiển thị', () {
    test('gộp cột theo key, ẩn cột nhưng giữ bảng khi tắt hết', () {
      final doc = CustomReportDocument.fromJson(_savinaJson());
      final choices = CustomReportLogic.columnChoices(doc);
      expect(choices.map((c) => c.key).toList(), ['projectName', 'projectCode', 'contractValue', 'reportedAt', 'content']);

      final shown = CustomReportLogic.withVisibleColumns(doc, {'contractValue', 'content'});
      final table = shown.blocks.whereType<CustomReportTableBlock>().single;
      expect(table.columns.map((c) => c.key).toList(), ['projectName', 'projectCode', 'reportedAt']);

      final all = CustomReportLogic.withVisibleColumns(doc, choices.map((c) => c.key).toSet());
      expect(all.blocks.whereType<CustomReportTableBlock>().single.columns.length, 5);
    });

    test('luôn giữ ít nhất một cột', () {
      const choices = [CustomReportColumnChoice('a', 'A'), CustomReportColumnChoice('b', 'B')];
      final one = CustomReportLogic.toggleColumn({}, 'a', choices);
      expect(one, {'a'});
      expect(CustomReportLogic.toggleColumn(one, 'b', choices), {'a'});
      expect(CustomReportLogic.toggleColumn(one, 'a', choices), isEmpty);
    });

    test('máy chủ không trả cột Giá trị hợp đồng thì không có lựa chọn đó', () {
      final doc = CustomReportDocument.fromJson(_savinaJson(withContractValue: false));
      expect(CustomReportLogic.columnChoices(doc).map((c) => c.key), isNot(contains('contractValue')));
    });

    test('khoá ghi nhớ riêng từng báo cáo', () {
      expect(CustomReportLogic.hiddenColumnsStorageKey('savina-du-an'),
          'ep.workspace.customReport.hiddenColumns.savina-du-an');
    });
  });

  group('Định dạng ô', () {
    test('tiền, số, phần trăm, ngày, rỗng', () {
      expect(CustomReportLogic.formatCell(1250000000, 'money'), '1.250.000.000');
      expect(CustomReportLogic.formatCell(12.4, 'percent'), '12%');
      expect(CustomReportLogic.formatCell('2026-12-03T10:00:00Z', 'date'), '03/12/2026');
      expect(CustomReportLogic.formatCell(null, 'money'), '');
      expect(CustomReportLogic.formatCell('Nội dung', 'text'), 'Nội dung');
      expect(CustomReportLogic.formatCell(7, 'text'), '7');
    });

    test('tên tệp Excel', () {
      final doc = CustomReportDocument.fromJson(_savinaJson());
      expect(CustomReportLogic.fileName(doc, DateTime(2026, 12, 5)), 'bao-cao-savina-du-an-20261205.xlsx');
    });
  });

  group('Xuất Excel', () {
    test('đầu tệp có tiêu đề, Phạm vi, ghi chú; bỏ số liệu screenOnly; tiền là số thật', () {
      final doc = CustomReportDocument.fromJson(_savinaJson());
      final rows = CustomReportExcel.buildRows(doc);
      final intro = rows.where((r) => r.kind == CustomReportSheetRowKind.intro).map((r) => r.cells.first).toList();
      expect(intro, ['Báo cáo Savina', startsWith('Phạm vi:'), 'Ghi chú: Chỉ lấy kênh Chung của dự án']);
      expect(rows.where((r) => r.kind == CustomReportSheetRowKind.title).length, 1);
      final header = rows.firstWhere((r) => r.kind == CustomReportSheetRowKind.header);
      expect(header.cells, ['Tên dự án', 'Mã dự án', 'Giá trị hợp đồng', 'Ngày báo cáo', 'Nội dung báo cáo']);
      final body = rows.where((r) => r.kind == CustomReportSheetRowKind.body).toList();
      expect(body.first.cells[2], 1250000000);
      expect(body.first.cells[3], '03/12/2026');
      expect(body.first.cells[4], 'Dòng 1\nDòng 2');
      expect(body.first.money, [false, false, true, false, false]);
      expect(body[1].cells[2], '');
    });

    test('cột đã tắt không vào tệp', () {
      final doc = CustomReportLogic.withVisibleColumns(CustomReportDocument.fromJson(_savinaJson()), {'contractValue'});
      final header = CustomReportExcel.buildRows(doc).firstWhere((r) => r.kind == CustomReportSheetRowKind.header);
      expect(header.cells, isNot(contains('Giá trị hợp đồng')));
    });

    test('mã hoá được tệp xlsx đọc lại được', () {
      final bytes = CustomReportExcel.encode(CustomReportDocument.fromJson(_savinaJson()));
      final book = Excel.decodeBytes(bytes);
      expect(book.tables.keys, contains('Báo cáo Savina'));
      final sheet = book.tables['Báo cáo Savina']!;
      expect(sheet.rows.first.first?.value.toString(), 'Báo cáo Savina');
    });
  });
}
