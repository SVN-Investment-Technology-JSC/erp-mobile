// Dựng thử khối trường thêm nhanh trên màn hẹp (360px): không tràn, sửa tại chỗ, đổi thứ tự, Lưu dùng lại.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_fields.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_logic.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

void main() {
  // Nạp chuỗi tiếng Việt thật để đo tràn chữ đúng như trên máy.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  testWidgets('trường thêm nhanh: Lưu dùng lại có nhãn, giá trị nhiều dòng, đổi thứ tự, thêm, xoá', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var rows = [
      CrmExtraRow(id: 'a1', label: 'Bảo hành', value: '12 tháng'),
      CrmExtraRow(id: 'b2', label: 'Số lượng dự kiến', value: '1500'),
      CrmExtraRow(id: 'c3', label: 'Ngày giao', value: '2026-12-31'),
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
                  saved: savedFields,
                  onChanged: (next) => setState(() => rows = next),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // Không còn chọn kiểu; ô "Lưu dùng lại" có nhãn chữ, không còn chú thích.
    expect(find.text('Văn bản'), findsNothing);
    expect(find.text('Lưu dùng lại'), findsNWidgets(3));
    expect(find.text('Lưu dùng lại chỉ áp cho tài khoản của bạn.'), findsNothing);
    final boxes = find.byType(Checkbox);
    expect(tester.widget<Checkbox>(boxes.at(0)).value, isTrue);
    expect(tester.widget<Checkbox>(boxes.at(1)).value, isFalse);

    // Tick "Số lượng dự kiến": lưu tên + giá trị hiện tại.
    await tester.tap(boxes.at(1));
    await tester.pumpAndSettle();
    expect(sent, [
      {'label': 'Bảo hành', 'type': 'TEXT', 'value': '6 tháng'},
      {'label': 'Số lượng dự kiến', 'type': 'TEXT', 'value': '1500'},
    ]);
    // Bỏ tick "Bảo hành": gỡ khỏi danh sách đã lưu.
    await tester.tap(find.byType(Checkbox).at(0));
    await tester.pumpAndSettle();
    expect(sent!.map((f) => f['label']), ['Số lượng dự kiến']);

    // Giá trị nhiều dòng.
    final value = find.byWidgetPredicate((w) => w is TextField && w.maxLength == kCrmExtraValueMax).first;
    await tester.enterText(value, 'Dòng 1\nDòng 2');
    await tester.pump();
    expect(rows[0].value, 'Dòng 1\nDòng 2');

    // Đưa dòng đầu xuống.
    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Đưa xuống'));
    await tester.pumpAndSettle();
    expect(rows.map((r) => r.id), ['b2', 'a1', 'c3']);

    // Thêm hàng mới chưa có tên: ô "Lưu dùng lại" bị khoá, có lý do.
    await tester.tap(find.text('Thêm trường'));
    await tester.pumpAndSettle();
    expect(rows, hasLength(4));
    expect(tester.widget<Checkbox>(find.byType(Checkbox).last).onChanged, isNull);
    expect(find.text('Nhập tên trước khi lưu dùng lại'), findsOneWidget);

    // Xoá dòng cuối.
    await tester.tap(find.byIcon(LucideIcons.ellipsisVertical).last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('crm.quotes.remove'.tr()));
    await tester.pumpAndSettle();
    expect(rows.map((r) => r.id), ['b2', 'a1', 'c3']);
    expect(tester.takeException(), isNull);
  });
}
