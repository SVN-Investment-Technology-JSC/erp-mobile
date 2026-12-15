// Port spec web: quotes/quote-form-edit.model.spec.ts (trường thêm nhanh là văn bản tự do), use-my-saved-fields
// (Lưu dùng lại), quote-details-block (Ghi chú, trường cấu hình sẵn chỉ khi đã có giá trị), quote-layout.data.spec.ts và
// contracts quote-layout (trường thêm nhanh nối số của khối điều khoản; mục điều khoản rỗng không in).
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_layout_models.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_support_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_logic.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_logic.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/layout/crm_quote_layout_data.dart';

CrmQuoteDetail _detail(Map<String, dynamic> form, {String? note}) => CrmQuoteDetail.fromJson({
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
    'note': note,
    'createdAt': '2026-11-01T00:00:00Z',
    'shipping': {'amount': 0, 'vatRate': 10, 'cost': 0},
    'totals': const {},
    'form': form,
    'lines': const [],
  },
  'history': const [],
});

const _form = {
  'extraFields': [
    {'id': 'a1b2c3d4e5', 'label': 'Bảo hành', 'type': 'TEXT', 'value': '12 tháng'},
    {'id': 'f6a7b8c9d0', 'label': 'Số lượng dự kiến', 'type': 'NUMBER', 'value': 1500.5},
    {'id': 'd1d1d1d1d1', 'label': 'Ngày giao', 'type': 'DATE', 'value': '2026-12-31'},
    {'id': 'e1e1e1e1e1', 'label': 'Để trống', 'type': 'TEXT', 'value': ''},
  ],
  // Chữ ký đã bỏ: server cũ còn trả thì bỏ qua.
  'signature': 'Nguyễn Văn An',
};

const _defs = [
  CrmCustomFieldDefinition(id: 'd1', name: 'Điều khoản thanh toán', fieldType: 'TEXT', required: true),
  CrmCustomFieldDefinition(id: 'd2', name: 'Liên hệ', fieldType: 'TEXT'),
];

void main() {
  group('đọc báo giá', () {
    test('extraFields theo thứ tự, dữ liệu cũ số vẫn là số', () {
      final form = _detail(_form).version.form;
      expect(form.extraFields.map((f) => f.label), ['Bảo hành', 'Số lượng dự kiến', 'Ngày giao', 'Để trống']);
      expect(form.extraFields[1].value, 1500.5);
      expect(_detail(const {}).version.form.extraFields, isEmpty);
    });
  });

  group('trường thêm nhanh (văn bản tự do)', () {
    test('dòng đọc từ server: mọi giá trị thành chữ (String(value))', () {
      final rows = crmExtraRowsOf(_detail(_form).version.form.extraFields);
      expect(rows.map((r) => r.value), ['12 tháng', '1500.5', '2026-12-31', '']);
      expect(rows[0].id, 'a1b2c3d4e5');
      expect(crmExtraValueText(5), '5');
    });

    test('dựng extraFields: bỏ dòng trống, giữ id, kiểu luôn TEXT, giá trị nhiều dòng giữ nguyên', () {
      final built = crmBuildExtraFields([
        CrmExtraRow(id: 'a1b2c3d4e5', label: ' Bảo   hành ', value: '12 tháng'),
        CrmExtraRow(),
        CrmExtraRow(label: 'Ghi chú giao hàng', value: 'Dòng 1\nDòng 2'),
        CrmExtraRow(label: 'Để trống'),
      ]);
      expect(built.error, isNull);
      expect(built.fields, [
        {'id': 'a1b2c3d4e5', 'label': 'Bảo hành', 'type': 'TEXT', 'value': '12 tháng'},
        {'label': 'Ghi chú giao hàng', 'type': 'TEXT', 'value': 'Dòng 1\nDòng 2'},
        {'label': 'Để trống', 'type': 'TEXT', 'value': ''},
      ]);
    });

    test('lỗi: thiếu tên, trùng tên (không phân biệt hoa thường), quá dài, quá 30; trùng trường cấu hình sẵn được phép', () {
      expect(crmBuildExtraFields([CrmExtraRow(value: 'x')]).error, isNotNull);
      expect(crmBuildExtraFields([CrmExtraRow(label: 'Bảo hành'), CrmExtraRow(label: 'BẢO HÀNH')]).error, isNotNull);
      expect(crmBuildExtraFields([CrmExtraRow(label: 'A', value: 'x' * 1001)]).error, isNotNull);
      expect(crmBuildExtraFields(List.generate(31, (i) => CrmExtraRow(label: 'T$i'))).error, isNotNull);
      expect(crmBuildExtraFields(List.generate(30, (i) => CrmExtraRow(label: 'T$i'))).error, isNull);
      expect(crmBuildExtraFields([CrmExtraRow(label: 'Điều khoản thanh toán', value: '30 ngày')]).error, isNull);
    });

    test('xem trước: chỉ dòng có tên và giá trị', () {
      final preview = crmPreviewExtraFields([
        CrmExtraRow(label: 'A', value: '1'),
        CrmExtraRow(label: 'B'),
        CrmExtraRow(label: 'C', value: '2.000'),
      ]);
      expect(preview.map((f) => f.label), ['A', 'C']);
      expect(preview[1].value, '2.000');
    });
  });

  group('lưu dùng lại', () {
    final saved = [
      const CrmQuoteExtraField(id: '', label: 'Bảo hành', value: '12 tháng'),
      const CrmQuoteExtraField(id: '', label: 'Số lượng', type: 'NUMBER', value: 1500),
    ];

    test('báo giá mới: hàng dựng sẵn đúng thứ tự, dòng mới (không id)', () {
      final rows = crmExtraRowsFromSaved(saved);
      expect(rows.map((r) => r.label), ['Bảo hành', 'Số lượng']);
      expect(rows.every((r) => r.id.isEmpty), isTrue);
      expect(rows[1].value, '1500');
      expect(crmIsSavedRow(saved, CrmExtraRow(label: 'BẢO  HÀNH')), isTrue);
      expect(crmIsSavedRow(saved, CrmExtraRow(label: 'Khác')), isFalse);
      expect(crmIsSavedRow(null, rows[0]), isFalse);
      expect(crmIsSavedRow(saved, CrmExtraRow()), isFalse);
    });

    test('tick: thay mục cùng tên bằng giá trị hiện tại hoặc thêm cuối; bỏ tick: gỡ; mọi mục là TEXT', () {
      final replaced = crmSavedFieldsAfterToggle(saved, CrmExtraRow(id: 'x1', label: 'bảo hành', value: '24 tháng'), true);
      expect(replaced.error, isNull);
      expect(replaced.fields, [
        {'label': 'bảo hành', 'type': 'TEXT', 'value': '24 tháng'},
        {'label': 'Số lượng', 'type': 'TEXT', 'value': '1500'},
      ]);
      final added = crmSavedFieldsAfterToggle(saved, CrmExtraRow(label: 'Ngày giao', value: '31/12'), true);
      expect(added.fields.last, {'label': 'Ngày giao', 'type': 'TEXT', 'value': '31/12'});
      expect(crmSavedFieldsAfterToggle(saved, CrmExtraRow(label: 'BẢO HÀNH'), false).fields.map((f) => f['label']), [
        'Số lượng',
      ]);
    });

    test('lỗi: chưa có tên, quá 20 trường', () {
      expect(crmSavedFieldsAfterToggle(saved, CrmExtraRow(value: 'x'), true).error, isNotNull);
      final full = List.generate(20, (i) => CrmQuoteExtraField(id: '', label: 'T$i'));
      expect(crmSavedFieldsAfterToggle(full, CrmExtraRow(label: 'Mới'), true).error, isNotNull);
      expect(crmSavedFieldsAfterToggle(full, CrmExtraRow(label: 't3', value: 'v'), true).error, isNull);
    });
  });

  group('khối Cập nhật thông tin', () {
    test('PATCH có extraFields (TEXT), không còn signature', () {
      final detail = _detail(_form);
      final saved = CrmQuoteDetailsState.of(detail.version);
      expect(saved.extra, hasLength(4));
      expect(saved.same(CrmQuoteDetailsState.of(detail.version)), isTrue);
      final renamed = saved.copyWith(extra: [saved.extra[0].copyWith(label: 'Bảo hành (tháng)'), ...saved.extra.skip(1)]);
      expect(renamed.same(saved), isFalse);
      expect(saved.copyWith(extra: [...saved.extra, CrmExtraRow()]).same(saved), isTrue);

      final built = crmBuildQuoteDetailsPatch(renamed, const [], (discount: 'LINE', tax: 'LINE'));
      expect(built.error, isNull);
      final extra = built.patch['extraFields'] as List;
      expect(extra.map((e) => (e as Map)['id']), ['a1b2c3d4e5', 'f6a7b8c9d0', 'd1d1d1d1d1', 'e1e1e1e1e1']);
      expect(extra.map((e) => (e as Map)['type']).toSet(), {'TEXT'});
      expect((extra[1] as Map)['value'], '1500.5');
      expect(built.patch.containsKey('signature'), isFalse);
    });

    test('trường cấu hình sẵn chỉ hiện khi báo giá đã có giá trị; không ép bắt buộc', () {
      expect(crmLegacyCustomFields(_defs, const {}), isEmpty);
      expect(crmLegacyCustomFields(_defs, const {'d2': 'Anh An', 'd1': ' '}).map((f) => f.id), ['d2']);
      final built = crmBuildQuoteDetailsPatch(const CrmQuoteDetailsState(), _defs, (discount: 'LINE', tax: 'LINE'));
      expect(built.error, isNull);
    });
  });

  group('bản in', () {
    test('trường thêm nhanh (chỉ dòng có giá trị); biến chữ ký cũ in rỗng', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(_form));
      expect(data.values['owner.contact'], '');
      expect(crmBindQuoteText('[{{owner.contact}}][{{owner.title}}]', data.values), '[][]');
      expect(data.extraFieldCount, 3);
      expect(data.values['extra.1.label'], 'Bảo hành');
      expect(data.values['extra.2.value'], '1.500,5');
      expect(data.values['extra.3.value'], '31/12/2026');
      expect(data.values.containsKey('extra.4.label'), isFalse);
      expect(crmIsLayoutVariable('extra.12.value'), isTrue);
      expect(crmIsLayoutVariable('extra.0.value'), isFalse);
    });

    test('mẫu có điều khoản đánh số: trường thêm nhanh nối vào cuối khối đó (đánh số tiếp)', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(_form));
      final base = crmDefaultQuoteLayout();
      final terms = base.blocks.firstWhere((b) => b.id == 'terms');
      final layout = data.layoutFor(base);
      expect(layout.blocks.length, base.blocks.length);
      final merged = layout.blocks.firstWhere((b) => b.id == 'terms');
      expect(merged.numbered, isTrue);
      expect(merged.items.length, terms.items.length + 3);
      expect(merged.items.last.label, '{{extra.3.label}}');
    });

    test('mẫu không có điều khoản đánh số: danh sách không số sau khối tổng', () {
      const noTerms = CrmQuoteLayout(
        blocks: [
          CrmLayoutBlock(id: 't', type: 'totals'),
          CrmLayoutBlock(id: 's', type: 'signature'),
        ],
      );
      expect(crmWithQuoteExtraFieldsBlock(noTerms, 1).blocks.map((b) => b.id), ['t', 'extra-terms', 's']);
      expect(crmWithQuoteExtraFieldsBlock(const CrmQuoteLayout(), 2).blocks.single.numbered, isFalse);
      final base = crmDefaultQuoteLayout();
      expect(identical(crmWithQuoteExtraFieldsBlock(base, 0), base), isTrue);
    });

    test('mục điều khoản rỗng sau khi thay biến không in (số nối liền)', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(const {}));
      final terms = crmDefaultQuoteLayout().blocks.firstWhere((b) => b.id == 'terms');
      String bind(String t) => crmBindQuoteText(t, data.values);
      expect(crmPrintableTermItems(terms.items, bind).map((i) => i.label), isNot(contains('Ghi chú')));
      final withNote = crmBuildQuoteLayoutData(detail: _detail(const {}, note: 'Giao trong tuần'));
      expect(
        crmPrintableTermItems(terms.items, (t) => crmBindQuoteText(t, withNote.values)).map((i) => i.label),
        contains('Ghi chú'),
      );
      expect(crmPrintableTermItems(const [CrmLayoutLabelValue('Cố định', 'Chữ của mẫu')], bind), hasLength(1));
    });
  });
}
