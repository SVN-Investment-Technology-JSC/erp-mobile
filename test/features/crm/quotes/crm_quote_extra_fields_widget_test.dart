// Dựng thử khối trường thêm nhanh và mục chữ ký trên màn hẹp (360px): không tràn, sửa tại chỗ, đổi thứ tự, đổi kiểu.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_fields.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_logic.dart';

void main() {
  // Nạp chuỗi tiếng Việt thật để đo tràn chữ đúng như trên máy.
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await AppI18n.instance.init();
  });

  testWidgets('trường thêm nhanh: gõ số định dạng 1.500, đổi thứ tự, đổi kiểu, xoá; chữ ký thu gọn rồi mở', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    var rows = [
      CrmExtraRow(id: 'a1', label: 'Bảo hành', value: '12 tháng'),
      CrmExtraRow(id: 'b2', label: 'Số lượng dự kiến', type: 'NUMBER'),
      CrmExtraRow(id: 'c3', label: 'Ngày giao', type: 'DATE', value: '2026-12-31'),
    ];
    var signature = 'Nguyễn Văn An\nTrưởng phòng\nĐT: 0912';

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ListView(
              padding: const EdgeInsets.all(12),
              children: [
                CrmQuoteSignatureSection(
                  value: signature,
                  editable: true,
                  onChanged: (next) => setState(() => signature = next),
                ),
                CrmQuoteExtraFieldsEditor(
                  rows: rows,
                  definitions: const [],
                  custom: const {},
                  onChanged: (next, _) => setState(() => rows = next),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    // Chữ ký thu gọn: tóm tắt là dòng đầu.
    expect(find.text('Nguyễn Văn An'), findsOneWidget);
    expect(find.text('Lưu làm chữ ký của tôi'), findsNothing);
    await tester.tap(find.text('Chữ ký báo giá'));
    await tester.pump();
    expect(find.text('Lưu làm chữ ký của tôi'), findsOneWidget);
    // Mở ra: một ô nhiều dòng, sửa là đổi cả chữ ký.
    final box = find.byWidgetPredicate((w) => w is TextField && w.maxLines == kCrmSignatureRows);
    expect(box, findsOneWidget);
    await tester.enterText(box, 'Trần Bình\nGiám đốc');
    await tester.pump();
    expect(signature, 'Trần Bình\nGiám đốc');
    await tester.tap(find.text('Chữ ký báo giá'));
    await tester.pump();
    expect(find.text('Trần Bình'), findsOneWidget);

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
