// Port spec web: quotes/quote-line-extras.model.spec.ts, contracts quote-line-extras.spec.ts, quote-layout-view.spec
// (cột thêm nhanh nối cuối bảng, cột chuẩn tắt không in), use-my-saved-lines (Nhớ dòng tự do, cột dùng lại).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_layout_models.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_line_extras_logic.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_logic.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_lines.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/layout/crm_quote_layout_data.dart';

const _freeId = '00000000-0000-4000-8000-0123456789ab';

Map<String, dynamic> _line(String id, int no, {String materialId = 'm1', Map<String, dynamic>? extra}) => {
  'id': id,
  'lineNo': no,
  'materialId': materialId,
  'materialCode': materialId == _freeId ? '' : 'VT$no',
  'materialName': materialId == _freeId ? 'Công lắp đặt' : 'Cáp điện $no',
  'unit': 'm',
  'materialKind': materialId == _freeId ? 'SERVICE' : 'STOCK',
  'quantity': 2,
  'listPrice': 100000,
  'unitPrice': 100000,
  'lineAmount': 200000,
  'vatRate': 10,
  'vatAmount': 20000,
  'lineTotal': 220000,
  'availableStock': 5,
  'extraValues': ?extra,
};

CrmQuoteDetail _detail({List<Map<String, dynamic>> lines = const [], Map<String, dynamic> form = const {}}) =>
    CrmQuoteDetail.fromJson({
      'id': 'q1',
      'code': 'BG1',
      'customerId': 'c1',
      'customerCode': 'KH1',
      'customerName': 'Khách 1',
      'ownerUserId': 'u1',
      'status': 'DRAFT',
      'currentVersion': 1,
      'createdAt': '2026-11-01T00:00:00Z',
      'version': {
        'id': 'v1',
        'versionNo': 1,
        'status': 'DRAFT',
        'revision': 3,
        'createdAt': '2026-11-01T00:00:00Z',
        'shipping': {'amount': 0, 'vatRate': 10, 'cost': 0},
        'totals': const {},
        'form': form,
        'lines': lines,
      },
      'history': const [],
    });

const _columnsForm = {
  'lineColumns': [
    {'id': 'c1', 'label': 'Xuất xứ', 'type': 'TEXT', 'visible': true},
    {'id': 'c2', 'label': 'Mã số', 'type': 'TEXT', 'visible': true},
    {'id': 'c3', 'label': 'Đơn giá cũ', 'type': 'MONEY', 'visible': true},
    {'id': 'c4', 'label': 'Ẩn', 'type': 'TEXT', 'visible': false},
  ],
  'hiddenLineColumns': ['vat', 'stock', 'lạ', 'vat'],
};

void main() {
  group('đọc báo giá', () {
    test('lineColumns, hiddenLineColumns (bỏ khoá lạ, theo thứ tự khai báo), extraValues, dòng tự do', () {
      final d = _detail(
        form: _columnsForm,
        lines: [
          _line('l1', 1, extra: {'c1': 'Việt Nam', 'c2': '12', 'c3': 1500000, 'x': true}),
          _line('l2', 2, materialId: _freeId),
        ],
      );
      final form = d.version.form;
      expect(form.lineColumns.map((c) => c.id), ['c1', 'c2', 'c3', 'c4']);
      expect(form.lineColumns[3].visible, isFalse);
      expect(form.hiddenLineColumns, ['stock', 'vat']);
      expect(d.version.lines[0].extraValues, {'c1': 'Việt Nam', 'c2': '12', 'c3': 1500000});
      expect(d.version.lines[0].isFree, isFalse);
      expect(d.version.lines[1].isFree, isTrue);
      expect(crmFreeLineCount(d.version.lines), 1);
      expect(form.lineColumns[2].toSave(), {'id': 'c3', 'label': 'Đơn giá cũ', 'type': 'MONEY', 'visible': true});
    });
  });

  group('ô cột thêm nhanh', () {
    const text = CrmQuoteLineColumn(id: 'c1', label: 'Xuất xứ');
    const money = CrmQuoteLineColumn(id: 'c3', label: 'Đơn giá cũ', type: 'MONEY');
    const date = CrmQuoteLineColumn(id: 'c5', label: 'Ngày', type: 'DATE');

    test('hiển thị và chữ nhập theo kiểu cũ', () {
      expect(crmLineCellDisplay(money, 1500000), '1.500.000');
      expect(crmLineCellDisplay(date, '2026-12-31'), '31/12/2026');
      expect(crmLineCellDisplay(text, ''), '');
      expect(crmCellEditText(money, 1500.5), '1.500,5');
      expect(crmCellEditText(text, null), '');
    });

    test('đọc chữ gõ: rỗng là xoá ô, số sai báo lỗi, văn bản quá dài báo lỗi', () {
      expect(crmParseCellText(text, '  ').value, isNull);
      expect(crmParseCellText(text, ' Nhật ').value, 'Nhật');
      expect(crmParseCellText(money, '1.500.000').value, 1500000);
      expect(crmParseCellText(money, 'abc').error, isNotNull);
      expect(crmParseCellText(text, 'x' * 1001).error, isNotNull);
    });

    test('lineCells chỉ gửi ô đã đổi (null là xoá)', () {
      final line = CrmQuoteLine.fromJson(_line('l1', 1, extra: {'c1': 'Việt Nam', 'c3': 1000}));
      final changed = crmChangedCells(line, [text, money, date], {'c1': 'Việt Nam', 'c3': '', 'c5': '2026-01-02'});
      expect(changed.error, isNull);
      expect(changed.cells, {'c3': null, 'c5': '2026-01-02'});
      expect(crmChangedCells(line, [money], {'c3': 'x'}).error, isNotNull);
    });

    test('canh lề: số, tiền phải; ngày giữa; chữ phải khi mọi ô trông như số', () {
      expect(crmLineColumnAlign('MONEY', const []), 'right');
      expect(crmLineColumnAlign('DATE', const []), 'center');
      expect(crmLineColumnAlign('TEXT', const ['1.500.000', '', '10%']), 'right');
      expect(crmLineColumnAlign('TEXT', const ['12', 'Nhật']), 'left');
      expect(crmLineColumnAlign('TEXT', const ['', ' ']), 'left');
    });
  });

  group('định nghĩa cột', () {
    const columns = [
      CrmQuoteLineColumn(id: 'c1', label: 'Xuất xứ'),
      CrmQuoteLineColumn(id: 'c2', label: 'Thành tiền'),
    ];

    test('tên cột: rỗng, quá dài, trùng cột khác, trùng cột có sẵn (trừ chính nó)', () {
      expect(crmCheckColumnLabel(' ', columns), isNotNull);
      expect(crmCheckColumnLabel('x' * 101, columns), isNotNull);
      expect(crmCheckColumnLabel('xuất  XỨ', columns), isNotNull);
      expect(crmCheckColumnLabel('Xuất xứ', columns, 'c1'), isNull);
      expect(crmCheckColumnLabel('Đơn giá', columns), isNotNull);
      expect(crmCheckColumnLabel('thành tiền', columns, 'c2'), isNull);
      expect(crmCheckColumnLabel('Bảo hành', columns), isNull);
    });

    test('cột chuẩn bật/tắt: giá vốn, biên chỉ cho người xem giá vốn', () {
      expect(crmStandardColumnKeys(costHidden: false), contains('cost'));
      expect(crmStandardColumnKeys(costHidden: true), isNot(contains('margin')));
      expect(crmNormalizeHiddenLineColumns(['margin', 'stock']), ['stock', 'margin']);
      expect(crmNormalizeHiddenLineColumns(null), isEmpty);
    });

    test('Lưu dùng lại cột: tick thêm/cập nhật theo tên, bỏ tick gỡ, tối đa 20', () {
      const current = [CrmQuoteSavedColumn(label: 'Xuất xứ')];
      const col = CrmQuoteLineColumn(id: 'c9', label: 'Bảo hành');
      expect(crmSavedColumnsAfterToggle(current, col, true).next.map((c) => c.label), ['Xuất xứ', 'Bảo hành']);
      expect(
        crmSavedColumnsAfterToggle(current, const CrmQuoteLineColumn(id: 'c1', label: 'XUẤT XỨ'), false).next,
        isEmpty,
      );
      expect(crmIsSavedColumn(current, 'xuất xứ'), isTrue);
      final full = List.generate(20, (i) => CrmQuoteSavedColumn(label: 'C$i'));
      expect(crmSavedColumnsAfterToggle(full, col, true).error, isNotNull);
    });
  });

  group('dòng tự do', () {
    test('kiểm ô nhập và dựng thân thêm dòng', () {
      final ok = crmBuildFreeLine(
        const CrmFreeLineText(name: ' Công  lắp đặt ', unit: 'Gói', quantity: '2', price: '1.500.000', vat: '8'),
        taxByOrder: false,
      );
      expect(ok.error, isNull);
      expect(ok.line, {'freeName': 'Công lắp đặt', 'unit': 'Gói', 'quantity': 2, 'overrideUnitPrice': 1500000, 'overrideVatRate': 8});
      final noVat = crmBuildFreeLine(
        const CrmFreeLineText(name: 'A', unit: 'Gói', price: '0', vat: '8'),
        taxByOrder: true,
      );
      expect(noVat.line!.containsKey('overrideVatRate'), isFalse);
      expect(crmBuildFreeLine(const CrmFreeLineText(unit: 'G', price: '1'), taxByOrder: false).field, 'name');
      expect(crmBuildFreeLine(const CrmFreeLineText(name: 'A', price: '1'), taxByOrder: false).field, 'unit');
      expect(crmBuildFreeLine(const CrmFreeLineText(name: 'A', unit: 'G', quantity: '0', price: '1'), taxByOrder: false).field, 'quantity');
      expect(crmBuildFreeLine(const CrmFreeLineText(name: 'A', unit: 'G'), taxByOrder: false).field, 'price');
      expect(crmBuildFreeLine(const CrmFreeLineText(name: 'A', unit: 'G', price: '1', vat: '120'), taxByOrder: false).field, 'vat');
    });

    test('nhớ dòng: theo tên + ĐVT, đưa xuống cuối; bỏ gợi ý; tự điền ô còn trống', () {
      const a = CrmQuoteSavedItem(name: 'Công lắp đặt', unit: 'Gói', unitPrice: 500000, vatRate: 8);
      const b = CrmQuoteSavedItem(name: 'Vận chuyển', unit: 'Chuyến', unitPrice: 300000);
      final next = crmRememberItem([a, b], const CrmQuoteSavedItem(name: 'CÔNG LẮP ĐẶT', unit: 'gói', unitPrice: 600000));
      expect(next.map((i) => i.unitPrice), [300000, 600000]);
      expect(crmForgetItem([a, b], a), [b]);
      expect(crmMatchSavedItem([a, b], 'vận chuyển'), b);
      final filled = crmFillFromSaved(const CrmFreeLineText(name: 'Công lắp đặt'), a, taxByOrder: false);
      expect((filled.unit, filled.price, filled.vat), ('Gói', '500.000', '8'));
      final kept = crmFillFromSaved(const CrmFreeLineText(unit: 'Lần'), a, taxByOrder: true);
      expect((kept.unit, kept.vat), ('Lần', ''));
    });
  });

  group('bản in', () {
    test('cột thêm nhanh đang hiện nối cuối bảng (10% mỗi cột, tổng ≤ 45%); cột chuẩn tắt không in', () {
      final d = _detail(
        form: _columnsForm,
        lines: [
          _line('l1', 1, extra: {'c1': 'Việt Nam', 'c2': '12', 'c3': 1500000}),
          _line('l2', 2, extra: {'c2': '1.500'}),
        ],
      );
      final data = crmBuildQuoteLayoutData(detail: d);
      expect(data.lineExtraColumns.map((c) => (c.id, c.align)), [('c1', 'left'), ('c2', 'right'), ('c3', 'right')]);
      expect(data.lineHiddenColumns, ['vatRate', 'vatAmount']);
      expect(data.lines[0].extras, {'c1': 'Việt Nam', 'c2': '12', 'c3': '1.500.000'});
      expect(data.lines[1].extras['c1'], '');

      final block = crmDefaultQuoteLayout().blocks.firstWhere((b) => b.type == 'lineTable');
      final columns = crmVisibleLineColumns(block, data);
      expect(columns.where((c) => c.key == 'vatRate'), isEmpty);
      final extras = columns.where((c) => c.extraId != null).toList();
      expect(extras.map((c) => c.label), ['Xuất xứ', 'Mã số', 'Đơn giá cũ']);
      expect(extras.first.widthPct, closeTo(10, 1e-9));
      expect(columns.fold<double>(0, (s, c) => s + c.widthPct), closeTo(100, 1e-9));
      expect(crmLineCellText(data.lines[0], extras[2]), '1.500.000');

      // Không có cột thêm nhanh, không tắt cột: y như trước.
      final plain = crmVisibleLineColumns(block, crmBuildQuoteLayoutData(detail: _detail()));
      expect(plain.map((c) => c.key), block.lineColumns.where((c) => c.visible).map((c) => c.key));
    });

    test('tổng các cột thêm nhanh không quá 45%', () {
      final many = {
        'lineColumns': [for (var i = 0; i < 6; i++) {'id': 'k$i', 'label': 'Cột $i', 'type': 'TEXT', 'visible': true}],
      };
      final data = crmBuildQuoteLayoutData(detail: _detail(form: many, lines: [_line('l1', 1)]));
      final block = crmDefaultQuoteLayout().blocks.firstWhere((b) => b.type == 'lineTable');
      final extras = crmVisibleLineColumns(block, data).where((c) => c.extraId != null);
      expect(extras.fold<double>(0, (s, c) => s + c.widthPct), closeTo(45, 1e-9));
    });
  });

  group('thẻ dòng', () {
    setUpAll(() async {
      TestWidgetsFlutterBinding.ensureInitialized();
      await AppI18n.instance.init();
    });

    testWidgets('cột chuẩn tắt không hiện; ô cột thêm nhanh dạng "nhãn: giá trị"; dòng tự do', (tester) async {
      tester.view.physicalSize = const Size(360, 1200);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final d = _detail(
        form: _columnsForm,
        lines: [
          _line('l1', 1, extra: {'c1': 'Việt Nam', 'c4': 'không hiện'}),
          _line('l2', 2, materialId: _freeId),
        ],
      );
      CrmQuoteLine? cells;
      var freeTapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                CrmQuoteLinesSection(
                  title: 'Dòng hàng',
                  lines: d.version.lines,
                  editable: true,
                  columns: d.version.form.lineColumns,
                  hidden: d.version.form.hiddenLineColumns,
                  onFreeLine: () => freeTapped = true,
                  onColumns: () {},
                  onEditCells: (line) => cells = line,
                  onAdd: (_) {},
                  onInsert: (_) {},
                  onEdit: (_) {},
                  onView: (_) {},
                  onRemove: (_) async {},
                ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Xuất xứ: Việt Nam'), findsOneWidget);
      expect(find.textContaining('không hiện'), findsNothing);
      expect(find.textContaining('VAT:'), findsNothing);
      expect(find.textContaining('Tồn khả dụng'), findsNothing);
      expect(find.text('Dòng tự do'), findsNWidgets(2)); // nút + nhãn dòng
      expect(find.text('Công lắp đặt'), findsOneWidget);
      expect(find.text('Cột (4)'), findsOneWidget);
      await tester.tap(find.text('Xuất xứ: Việt Nam'));
      expect(cells?.id, 'l1');
      await tester.tap(find.widgetWithText(OutlinedButton, 'Dòng tự do'));
      expect(freeTapped, isTrue);
      expect(tester.takeException(), isNull);
    });
  });

  group('thứ tự cột', () {
    const std = [
      'std:lineNo',
      'std:material',
      'std:quantity',
      'std:stock',
      'std:listPrice',
      'std:priceSource',
      'std:policies',
      'std:discount',
      'std:unitPrice',
      'std:lineAmount',
      'std:vat',
      'std:cost',
      'std:margin',
    ];

    test('chuẩn hoá: mặc định, mã lạ và trùng bỏ, cột thiếu thêm cuối; nhận biết mặc định', () {
      expect(crmResolveLineColumnOrder(null, ['c1']), [...std, 'c1']);
      final custom = crmResolveLineColumnOrder(['c1', 'std:vat', 'c1', 'x', 'std:khong-co'], ['c1']);
      expect(custom.take(2), ['c1', 'std:vat']);
      expect(custom, hasLength(14));
      expect(crmIsDefaultLineColumnOrder([...std, 'c1'], ['c1']), isTrue);
      expect(crmIsDefaultLineColumnOrder(custom, ['c1']), isFalse);
    });

    test('biểu mẫu đọc thứ tự từ server, báo giá cũ không có thì mặc định', () {
      final old = CrmQuoteForm.fromJson({
        'lineColumns': [
          {'id': 'c1', 'label': 'A'},
        ],
      });
      expect(old.lineColumnOrder, [...std, 'c1']);
      final custom = CrmQuoteForm.fromJson({
        'lineColumns': [
          {'id': 'c1', 'label': 'A'},
        ],
        'lineColumnOrder': ['std:lineNo', 'c1', 'std:material'],
      });
      expect(custom.lineColumnOrder.take(3), ['std:lineNo', 'c1', 'std:material']);
      expect(custom.lineColumnOrder, hasLength(14));
    });

    test('hàng, dời lên xuống, chèn sau, bố cục lưu', () {
      final cols = [
        const CrmQuoteLineColumn(id: 'c1', label: 'Xuất xứ'),
        const CrmQuoteLineColumn(id: 'c2', label: 'Khác'),
      ];
      final order = [...std, 'c1', 'c2'];
      final rows = crmColumnRows(order, cols, ['vat'], costHidden: true);
      expect(rows.length, 13);
      expect(rows.firstWhere((r) => r.id == 'vat').visible, isFalse);
      expect(rows.firstWhere((r) => r.id == 'lineNo').fixed, isTrue);
      final shown = [for (final r in rows) r.token];
      // Giá vốn, biên không hiện nên c1 đi lên đứng trước VAT.
      expect(crmMoveToken(order, shown, 'c1', -1).indexOf('c1'), order.indexOf('std:vat'));
      expect(crmMoveToken(order, shown, 'std:lineNo', -1), order);
      expect(crmMoveBefore(order, 'zz', null, 'std:material').indexOf('zz'), 2);
      expect(crmMoveBefore(order, 'std:lineNo', null).last, 'std:lineNo');
      expect(crmNewColumnId(), matches(RegExp(r'^[a-z0-9]{10}$')));
      final layout = crmBuildSavedLayout(order, cols, ['vat'], {crmFoldExtraLabel('Xuất xứ')});
      expect(layout.where((i) => !i.isStd).map((i) => i.label), ['Xuất xứ']);
      expect(layout.firstWhere((i) => i.key == 'vat').visible, isFalse);
      expect(layout.first.toJson(), {'kind': 'std', 'key': 'lineNo', 'visible': true});
      final back = CrmQuoteSavedLayoutItem.fromJson({'kind': 'col', 'label': 'X', 'type': 'DATE', 'visible': false});
      expect((back!.label, back.type, back.visible), ('X', 'DATE', false));
      expect(CrmQuoteSavedLayoutItem.fromJson({'kind': 'x'}), isNull);
    });

    test(
      'in theo thứ tự: mặc định giữ thứ tự mẫu; tuỳ chỉnh đặt cột thêm nhanh xen giữa, cột mẫu theo cột chuẩn tương ứng',
      () {
        final block = crmDefaultQuoteLayout().blocks.firstWhere((b) => b.type == 'lineTable');
        final base = {
          'lineColumns': [
            {'id': 'c1', 'label': 'Xuất xứ', 'type': 'TEXT', 'visible': true},
          ],
        };
        final plain = crmBuildQuoteLayoutData(
          detail: _detail(
            form: {
              ...base,
              'lineColumnOrder': [...std, 'c1'],
            },
            lines: [_line('l1', 1)],
          ),
        );
        expect(plain.lineColumnOrder, isEmpty);
        expect(crmVisibleLineColumns(block, plain).last.extraId, 'c1');
        final order = ['std:lineNo', 'c1', 'std:material', ...std.skip(2)];
        final data = crmBuildQuoteLayoutData(
          detail: _detail(form: {...base, 'lineColumnOrder': order}, lines: [_line('l1', 1)]),
        );
        final keys = crmVisibleLineColumns(block, data).map((c) => c.extraId ?? c.key).toList();
        expect(keys.take(3), ['index', 'c1', 'materialName']);
        expect(crmVisibleLineColumns(block, data).fold<double>(0, (s, c) => s + c.widthPct), closeTo(100, 1e-9));
      },
    );
  });
}
