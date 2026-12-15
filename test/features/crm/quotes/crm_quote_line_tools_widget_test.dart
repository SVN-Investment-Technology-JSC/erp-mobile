// Dựng thử mục "Cột" và khung "Dòng tự do" trên màn hẹp (360px): không tràn, thao tác lưu ngay, Nhớ dòng.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_line_tools.dart';

CrmQuoteDetail _detail(Map<String, dynamic> form) => CrmQuoteDetail.fromJson({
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
    'lines': const [],
  },
  'history': const [],
});

Future<void> _open(WidgetTester tester, void Function(BuildContext) open) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Builder(
          builder: (context) => Center(child: TextButton(onPressed: () => open(context), child: const Text('Mở'))),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Mở'));
  await tester.pumpAndSettle();
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  testWidgets('mục Cột: tắt cột có sẵn, thêm cột, Lưu dùng lại đều lưu ngay', (tester) async {
    final patches = <Map<String, dynamic>>[];
    var form = <String, dynamic>{
      'lineColumns': [
        {'id': 'c1', 'label': 'Xuất xứ', 'type': 'TEXT', 'visible': true},
      ],
      'hiddenLineColumns': <String>[],
    };
    List<CrmQuoteSavedColumn>? savedSent;
    final saved = CrmQuoteSavedColumns(
      fetch: () async => const [],
      save: (columns) async => savedSent = columns,
    );
    addTearDown(saved.dispose);
    await _open(
      tester,
      (context) => showCrmQuoteColumnsSheet(
        context,
        detail: _detail(form),
        costHidden: true,
        saved: saved,
        apply: (patch) async {
          patches.add(patch);
          form = {...form, ...patch};
          final cols = form['lineColumns'] as List;
          form['lineColumns'] = [
            for (var i = 0; i < cols.length; i++) {'id': 'c${i + 1}', ...(cols[i] as Map)},
          ];
          return _detail(form);
        },
      ),
    );
    expect(find.text('Giá vốn ước tính'), findsNothing);
    await tester.tap(find.widgetWithText(SwitchListTile, 'VAT'));
    await tester.pumpAndSettle();
    expect(patches.last, {
      'hiddenLineColumns': ['vat'],
    });

    await tester.enterText(find.byType(TextField).last, 'Bảo hành');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Thêm'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Thêm'));
    await tester.pumpAndSettle();
    expect((patches.last['lineColumns'] as List).last, {'label': 'Bảo hành', 'type': 'TEXT', 'visible': true});
    expect(find.text('Bảo hành'), findsOneWidget);

    // Tên trùng cột có sẵn: báo lỗi, không gửi.
    final count = patches.length;
    await tester.enterText(find.byType(TextField).last, 'Thành tiền');
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Thêm'));
    await tester.tap(find.widgetWithText(FilledButton, 'Thêm'));
    await tester.pumpAndSettle();
    expect(patches.length, count);

    await tester.ensureVisible(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    await tester.tap(find.byType(Checkbox).first);
    await tester.pumpAndSettle();
    expect(savedSent?.map((c) => c.label), ['Xuất xứ']);
    expect(tester.takeException(), isNull);
  });

  testWidgets('dòng tự do: gõ tên đã nhớ tự điền ĐVT, đơn giá; thêm rồi nhớ', (tester) async {
    Map<String, dynamic>? added;
    List<CrmQuoteSavedItem>? remembered;
    final saved = CrmQuoteSavedItems(
      fetch: () async => const [CrmQuoteSavedItem(name: 'Công lắp đặt', unit: 'Gói', unitPrice: 500000, vatRate: 8)],
      save: (items) async => remembered = items,
    );
    addTearDown(saved.dispose);
    await _open(
      tester,
      (context) => showCrmFreeLineSheet(
        context,
        taxByOrder: false,
        saved: saved,
        add: (line) async {
          added = line;
          return null;
        },
      ),
    );
    await tester.enterText(find.byType(TextField).first, 'Công lắp đặt');
    await tester.pumpAndSettle();
    final texts = tester.widgetList<TextField>(find.byType(TextField)).map((t) => t.controller?.text).toList();
    expect(texts, containsAll(['Gói', '500.000', '8']));
    await tester.tap(find.text('Thêm').last);
    await tester.pumpAndSettle();
    expect(added, {'freeName': 'Công lắp đặt', 'unit': 'Gói', 'quantity': 1, 'overrideUnitPrice': 500000, 'overrideVatRate': 8});
    expect(remembered?.single.unitPrice, 500000);
    expect(tester.takeException(), isNull);
  });
}
