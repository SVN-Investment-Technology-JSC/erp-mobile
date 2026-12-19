// Dựng thử mục "Cột" và khung "Dòng tự do" trên màn hẹp (360px): không tràn, thao tác lưu ngay, Nhớ dòng.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_line_tools.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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

  testWidgets(
    'mục Cột: một danh sách mọi cột; bật/tắt, ↑ ↓, thêm cột chèn sau cột chọn, Lưu dùng lại, lưu bố cục đều lưu ngay',
    (tester) async {
      final patches = <Map<String, dynamic>>[];
      var form = <String, dynamic>{
        'lineColumns': [
          {'id': 'abcd123456', 'label': 'Xuất xứ', 'type': 'TEXT', 'visible': true},
        ],
        'hiddenLineColumns': <String>[],
      };
      List<CrmQuoteSavedLayoutItem>? layoutSent;
      final saved = CrmQuoteSavedLayout(fetch: () async => const [], save: (items) async => layoutSent = items);
      final legacy = CrmQuoteSavedColumns(fetch: () async => const [], save: (c) async => c);
      addTearDown(saved.dispose);
      addTearDown(legacy.dispose);
      await _open(
        tester,
        (context) => showCrmQuoteColumnsSheet(
          context,
          detail: _detail(form),
          costHidden: true,
          saved: saved,
          legacy: legacy,
          apply: (patch) async {
            patches.add(patch);
            form = {...form, ...patch};
            return _detail(form);
          },
        ),
      );
      // Một danh sách: cột bắt buộc và cột chuẩn cùng cột thêm nhanh; người không xem giá vốn không thấy hai cột giá vốn.
      expect(find.text('STT'), findsOneWidget);
      expect(find.text('Mặt hàng'), findsOneWidget);
      expect(find.text('Xuất xứ'), findsOneWidget);
      expect(find.text('Giá vốn ước tính'), findsNothing);
      final stt = tester.widget<Checkbox>(find.byType(Checkbox).first);
      expect(stt.onChanged, isNull); // cột bắt buộc không tắt được

      // Tắt VAT.
      await tester.ensureVisible(find.text('VAT'));
      await tester.pumpAndSettle();
      final vatRow = find.ancestor(of: find.text('VAT'), matching: find.byType(Row)).first;
      await tester.tap(find.descendant(of: vatRow, matching: find.byType(Checkbox)).first);
      await tester.pumpAndSettle();
      expect(patches.last, {
        'hiddenLineColumns': ['vat'],
      });

      // ↑ trên cột thêm nhanh (đang ở cuối): đứng trước hàng hiện kề trên (VAT).
      await tester.ensureVisible(find.text('Xuất xứ'));
      final originRow = find.ancestor(of: find.text('Xuất xứ'), matching: find.byType(Row)).first;
      await tester.tap(find.descendant(of: originRow, matching: find.byIcon(LucideIcons.arrowUp)));
      await tester.pumpAndSettle();
      final order = patches.last['lineColumnOrder'] as List;
      expect(order.indexOf('abcd123456'), order.indexOf('std:vat') - 1);

      // Thêm cột sau "Mặt hàng".
      await tester.ensureVisible(find.text('Mặt hàng'));
      await tester.pumpAndSettle();
      final materialCard = find.ancestor(of: find.text('Mặt hàng'), matching: find.byType(Column)).first;
      await tester.tap(find.descendant(of: materialCard, matching: find.text('Thêm cột sau cột này')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Bảo hành');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Thêm'));
      await tester.tap(find.widgetWithText(FilledButton, 'Thêm'));
      await tester.pumpAndSettle();
      final added = (patches.last['lineColumns'] as List).last as Map;
      expect(added['label'], 'Bảo hành');
      expect(added['id'], matches(RegExp(r'^[a-z0-9]{10}$')));
      final ord = patches.last['lineColumnOrder'] as List;
      expect(ord.take(3), ['std:lineNo', 'std:material', added['id']]);

      // Tên trùng cột có sẵn: báo lỗi, không gửi.
      final count = patches.length;
      await tester.ensureVisible(find.text('Thêm cột'));
      await tester.tap(find.text('Thêm cột'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Thành tiền');
      await tester.ensureVisible(find.widgetWithText(FilledButton, 'Thêm'));
      await tester.tap(find.widgetWithText(FilledButton, 'Thêm'));
      await tester.pumpAndSettle();
      expect(patches.length, count);

      // Lưu làm mặc định của tôi: gửi bố cục hiện tại (cột chuẩn đủ thứ tự, VAT tắt, chưa tick cột thêm nhanh nào).
      await tester.ensureVisible(find.text('Lưu làm mặc định của tôi'));
      await tester.tap(find.text('Lưu làm mặc định của tôi'));
      await tester.pumpAndSettle();
      expect(layoutSent!.where((i) => !i.isStd), isEmpty);
      expect(layoutSent!.first.key, 'lineNo');
      expect(layoutSent!.firstWhere((i) => i.key == 'vat').visible, isFalse);

      // Khôi phục mặc định: thứ tự null, hiện hết.
      await tester.ensureVisible(find.text('Khôi phục mặc định'));
      await tester.tap(find.text('Khôi phục mặc định'));
      await tester.pumpAndSettle();
      expect(patches.last['lineColumnOrder'], isNull);
      expect(patches.last['hiddenLineColumns'], isEmpty);
      expect(tester.takeException(), isNull);
    },
  );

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
