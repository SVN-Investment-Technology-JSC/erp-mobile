// Dựng thử khối trường thêm nhanh trên màn hẹp (360px): không tràn, sửa tại chỗ, đổi thứ tự, đổi kiểu, ghim Lưu dùng lại.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_fields.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_logic.dart';

void main() {
  // Nạp chuỗi tiếng Việt thật để đo tràn chữ đúng như trên máy.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  testWidgets('trường thêm nhanh: ghim Lưu dùng lại, gõ số định dạng 1.500, đổi thứ tự, đổi kiểu, xoá', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var rows = [
      CrmExtraRow(id: 'a1', label: 'Bảo hành', value: '12 tháng'),
      CrmExtraRow(id: 'b2', label: 'Số lượng dự kiến', type: 'NUMBER'),
      CrmExtraRow(id: 'c3', label: 'Ngày giao', type: 'DATE', value: '2026-12-31'),
    ];
    List<Map<String, dynamic>>? sent;
    final savedFields = CrmQuoteSavedFields(
      fetch: () async => [const CrmQuoteExtraField(id: '', label: 'Bảo hành', value: '6 tháng')],
      save: (fields) async {
        sent = fields;
        return [
          for (final f in fields)
            CrmQuoteExtraField(id: '', label: f['label'] as String, type: f['type'] as String, value: f['value'] as Object),
        ];
      },
    );
    addTearDown(savedFields.dispose);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListView(
              padding: const EdgeInsets.all(12),
              children: [
                CrmQuoteExtraFieldsEditor(
                  rows: rows,
                  definitions: const [],
                  custom: const {},
                  saved: savedFields,
                  onChanged: (next, _) => setState(() => rows = next),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    await tester.pump();

    // Ghim: "Bảo hành" đã lưu (ghim bật); "Số lượng dự kiến" chưa.
    expect(find.byIcon(Icons.push_pin), findsOneWidget);
    expect(find.byIcon(Icons.push_pin_outlined), findsNWidgets(2));
    await tester.tap(find.byIcon(Icons.push_pin_outlined).first);
    await tester.pumpAndSettle();
    expect(sent!.map((f) => f['label']), ['Bảo hành', 'Số lượng dự kiến']);
    expect(find.byIcon(Icons.push_pin), findsNWidgets(2));
    // Bỏ ghim "Bảo hành": gỡ khỏi danh sách đã lưu.
    await tester.tap(find.byIcon(Icons.push_pin).first);
    await tester.pumpAndSettle();
    expect(sent!.map((f) => f['label']), ['Số lượng dự kiến']);

    // Gõ số: định dạng ngay khi gõ.
    final number = find.byWidgetPredicate((w) => w is TextField && w.maxLength == 30);
    expect(number, findsOneWidget);
    await tester.enterText(number, '1500000');
    await tester.pump();
    expect(rows[1].value, '1.500.000');
    expect(crmBuildExtraFields(rows).fields[1]['value'], 1500000);

    // Đưa dòng đầu xuống.
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đưa xuống'));
    await tester.pumpAndSettle();
    expect(rows.map((r) => r.id), ['b2', 'a1', 'c3']);

    // Đổi kiểu dòng "Bảo hành" sang Số: giá trị xoá.
    await tester.tap(find.text('Văn bản'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Số').last);
    await tester.pumpAndSettle();
    expect(rows[1].type, 'NUMBER');
    expect(rows[1].value, '');

    // Xoá dòng cuối.
    await tester.tap(find.byIcon(Icons.more_vert_rounded).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('crm.quotes.remove'.tr()));
    await tester.pumpAndSettle();
    expect(rows.map((r) => r.id), ['b2', 'a1']);
    expect(tester.takeException(), isNull);
  });
}
