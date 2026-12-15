// Port spec web: quotes/quote-form-edit.model.spec.ts (phần trường thêm nhanh), use-my-saved-fields (Lưu dùng lại),
// quote-layout/quote-layout.data.spec.ts và contracts quote-layout (khối tự thêm khi in).
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_layout_models.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_models.dart';
import 'package:power_quality_analysis/features/crm/domain/quotes/crm_quote_support_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_extra_logic.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_logic.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/layout/crm_quote_layout_data.dart';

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

const _defs = [CrmCustomFieldDefinition(id: 'd1', name: 'Điều khoản thanh toán', fieldType: 'TEXT')];

void main() {
  group('đọc báo giá', () {
    test('extraFields theo thứ tự, số là số', () {
      final form = _detail(_form).version.form;
      expect(form.extraFields.map((f) => f.label), ['Bảo hành', 'Số lượng dự kiến', 'Ngày giao', 'Để trống']);
      expect(form.extraFields[1].value, 1500.5);
      expect(_detail(const {}).version.form.extraFields, isEmpty);
    });
  });

  group('trường thêm nhanh', () {
    test('dòng đọc từ server: số gõ kiểu Việt Nam', () {
      final rows = crmExtraRowsOf(_detail(_form).version.form.extraFields);
      expect(rows[1].value, '1.500,5');
      expect(rows[0].id, 'a1b2c3d4e5');
    });

    test('dựng extraFields: bỏ dòng trống, giữ id dòng cũ, số đổi thành số, thứ tự theo dòng', () {
      final built = crmBuildExtraFields([
        CrmExtraRow(id: 'a1b2c3d4e5', label: ' Bảo   hành ', value: '12 tháng'),
        CrmExtraRow(),
        CrmExtraRow(label: 'Số lượng', type: 'NUMBER', value: '1.500,25'),
        CrmExtraRow(label: 'Ngày giao', type: 'DATE', value: '2026-12-31'),
        CrmExtraRow(label: 'Ghi chú thêm'),
      ], _defs);
      expect(built.error, isNull);
      expect(built.fields, [
        {'id': 'a1b2c3d4e5', 'label': 'Bảo hành', 'type': 'TEXT', 'value': '12 tháng'},
        {'label': 'Số lượng', 'type': 'NUMBER', 'value': 1500.25},
        {'label': 'Ngày giao', 'type': 'DATE', 'value': '2026-12-31'},
        {'label': 'Ghi chú thêm', 'type': 'TEXT', 'value': ''},
      ]);
    });

    test('lỗi nhập: thiếu tên, trùng tên (không phân biệt hoa thường), trùng trường cấu hình sẵn, số sai, quá 30', () {
      expect(crmBuildExtraFields([CrmExtraRow(value: 'x')]).error, isNotNull);
      expect(
        crmBuildExtraFields([CrmExtraRow(label: 'Bảo hành'), CrmExtraRow(label: 'BẢO HÀNH')]).error,
        isNotNull,
      );
      expect(crmBuildExtraFields([CrmExtraRow(label: 'điều khoản thanh toán')], _defs).error, isNotNull);
      // Dòng cũ (đã có id) không bị chặn vì trùng trường cấu hình sẵn, như web.
      expect(crmBuildExtraFields([CrmExtraRow(id: 'x1', label: 'Điều khoản thanh toán')], _defs).error, isNull);
      expect(crmBuildExtraFields([CrmExtraRow(label: 'Số', type: 'NUMBER', value: 'abc')]).error, isNotNull);
      expect(
        crmBuildExtraFields(List.generate(31, (i) => CrmExtraRow(label: 'T$i'))).error,
        isNotNull,
      );
      expect(crmBuildExtraFields(List.generate(30, (i) => CrmExtraRow(label: 'T$i'))).error, isNull);
    });

    test('trường cấu hình sẵn theo tên', () {
      expect(crmDefinitionNamed(_defs, '  ĐIỀU khoản   thanh toán ')?.id, 'd1');
      expect(crmDefinitionNamed(_defs, 'Khác'), isNull);
    });

    test('xem trước: chỉ dòng có tên và giá trị', () {
      final preview = crmPreviewExtraFields([
        CrmExtraRow(label: 'A', value: '1'),
        CrmExtraRow(label: 'B'),
        CrmExtraRow(label: 'C', type: 'NUMBER', value: '2.000'),
      ]);
      expect(preview.map((f) => f.label), ['A', 'C']);
      expect(preview[1].value, 2000);
    });
  });

  group('lưu dùng lại', () {
    final saved = [
      const CrmQuoteExtraField(id: '', label: 'Bảo hành', value: '12 tháng'),
      const CrmQuoteExtraField(id: '', label: 'Số lượng', type: 'NUMBER', value: 1500),
    ];

    test('báo giá mới: hàng dựng sẵn đúng thứ tự, dòng mới (không id), số gõ kiểu Việt Nam', () {
      final rows = crmExtraRowsFromSaved(saved);
      expect(rows.map((r) => r.label), ['Bảo hành', 'Số lượng']);
      expect(rows.every((r) => r.id.isEmpty), isTrue);
      expect(rows[1].value, '1.500');
      expect(rows[0].key == rows[1].key, isFalse);
      expect(crmIsSavedRow(saved, rows[0]), isTrue);
      expect(crmIsSavedRow(saved, CrmExtraRow(label: 'BẢO  HÀNH')), isTrue);
      expect(crmIsSavedRow(saved, CrmExtraRow(label: 'Khác')), isFalse);
      expect(crmIsSavedRow(null, rows[0]), isFalse);
      expect(crmIsSavedRow(saved, CrmExtraRow()), isFalse);
    });

    test('tick: thay mục cùng tên bằng giá trị hiện tại hoặc thêm cuối; bỏ tick: gỡ; không gửi id', () {
      final replaced = crmSavedFieldsAfterToggle(saved, CrmExtraRow(id: 'x1', label: 'bảo hành', value: '24 tháng'), true);
      expect(replaced.error, isNull);
      expect(replaced.fields, [
        {'label': 'bảo hành', 'type': 'TEXT', 'value': '24 tháng'},
        {'label': 'Số lượng', 'type': 'NUMBER', 'value': 1500},
      ]);
      final added = crmSavedFieldsAfterToggle(saved, CrmExtraRow(label: 'Ngày giao', type: 'DATE', value: '2026-12-31'), true);
      expect(added.fields.last, {'label': 'Ngày giao', 'type': 'DATE', 'value': '2026-12-31'});
      final removed = crmSavedFieldsAfterToggle(saved, CrmExtraRow(label: 'BẢO HÀNH'), false);
      expect(removed.fields, [
        {'label': 'Số lượng', 'type': 'NUMBER', 'value': 1500},
      ]);
    });

    test('lỗi: chưa có tên, số sai, quá 20 trường', () {
      expect(crmSavedFieldsAfterToggle(saved, CrmExtraRow(value: 'x'), true).error, isNotNull);
      expect(crmSavedFieldsAfterToggle(saved, CrmExtraRow(label: 'N', type: 'NUMBER', value: 'abc'), true).error, isNotNull);
      final full = List.generate(20, (i) => CrmQuoteExtraField(id: '', label: 'T$i'));
      expect(crmSavedFieldsAfterToggle(full, CrmExtraRow(label: 'Mới'), true).error, isNotNull);
      expect(crmSavedFieldsAfterToggle(full, CrmExtraRow(label: 't3', value: 'v'), true).error, isNull);
    });
  });

  group('khối Cập nhật thông tin', () {
    test('đọc, so sánh và dựng PATCH có extraFields, không còn signature', () {
      final detail = _detail(_form);
      final saved = CrmQuoteDetailsState.of(detail.version);
      expect(saved.extra, hasLength(4));
      expect(saved.same(CrmQuoteDetailsState.of(detail.version)), isTrue);

      final renamed = saved.copyWith(extra: [saved.extra[0].copyWith(label: 'Bảo hành (tháng)'), ...saved.extra.skip(1)]);
      expect(renamed.same(saved), isFalse);
      // Thêm một dòng trống không tính là thay đổi (như hàng trống cuối Excel).
      expect(saved.copyWith(extra: [...saved.extra, CrmExtraRow()]).same(saved), isTrue);

      final built = crmBuildQuoteDetailsPatch(renamed, const [], (discount: 'LINE', tax: 'LINE'));
      expect(built.error, isNull);
      final extra = built.patch['extraFields'] as List;
      expect(extra.map((e) => (e as Map)['id']), ['a1b2c3d4e5', 'f6a7b8c9d0', 'd1d1d1d1d1', 'e1e1e1e1e1']);
      expect((extra[0] as Map)['label'], 'Bảo hành (tháng)');
      expect((extra[1] as Map)['value'], 1500.5);
      expect(built.patch.containsKey('signature'), isFalse);

      final cleared = crmBuildQuoteDetailsPatch(saved.copyWith(extra: const []), const [], (discount: 'LINE', tax: 'LINE'));
      expect(cleared.patch['extraFields'], isEmpty);
    });
  });

  group('bản in', () {
    test('trường thêm nhanh (chỉ dòng có giá trị); biến chữ ký cũ in rỗng, owner.* về người phụ trách', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(_form));
      expect(data.values['owner.phone'], '');
      expect(data.values['owner.contact'], '');
      expect(crmBindQuoteText('[{{owner.contact}}][{{owner.title}}]', data.values), '[][]');
      expect(data.extraFieldCount, 3);
      expect(data.values['extra.1.label'], 'Bảo hành');
      expect(data.values['extra.2.value'], '1.500,5');
      expect(data.values['extra.3.value'], '31/12/2026');
      expect(data.values.containsKey('extra.4.label'), isFalse);
      expect(crmIsLayoutVariable('extra.12.value'), isTrue);
      expect(crmIsLayoutVariable('extra.0.value'), isFalse);
      expect(crmBindQuoteText('{{extra.1.label}}: {{extra.1.value}}', data.values), 'Bảo hành: 12 tháng');
    });

    test('khối tự thêm: danh sách không số ngay sau điều khoản, mỗi trường một dòng "Nhãn: giá trị"', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(_form));
      final layout = data.layoutFor(crmDefaultQuoteLayout());
      final ids = layout.blocks.map((b) => b.id).toList();
      expect(ids.indexOf('extra-terms'), ids.indexOf('terms') + 1);
      expect(ids.contains('contact-terms'), isFalse);
      final extra = layout.blocks.firstWhere((b) => b.id == 'extra-terms');
      expect(extra.type, 'terms');
      expect(extra.numbered, isFalse);
      expect(extra.items, hasLength(3));
    });

    test('không có trường: giữ nguyên bố cục; không có điều khoản thì sau khối tổng', () {
      final base = crmDefaultQuoteLayout();
      final plain = crmBuildQuoteLayoutData(detail: _detail(const {}));
      expect(plain.extraFieldCount, 0);
      expect(identical(plain.layoutFor(base), base), isTrue);
      expect(crmWithQuoteExtraFieldsBlock(const CrmQuoteLayout(), 2).blocks.single.id, 'extra-terms');
      const noTerms = CrmQuoteLayout(
        blocks: [
          CrmLayoutBlock(id: 't', type: 'totals'),
          CrmLayoutBlock(id: 's', type: 'signature'),
        ],
      );
      expect(crmWithQuoteExtraFieldsBlock(noTerms, 1).blocks.map((b) => b.id), ['t', 'extra-terms', 's']);
    });
  });
}
