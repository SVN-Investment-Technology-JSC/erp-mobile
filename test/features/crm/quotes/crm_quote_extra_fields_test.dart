// Port spec web: quotes/quote-form-edit.model.spec.ts (phần trường thêm nhanh), quotes/quote-signature.model.spec.ts,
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
  'signature': 'Nguyễn Văn An\nTrưởng phòng\nĐiện thoại: 0912 345 678\nEmail: an@congty.vn\nZalo 0912\n',
};

const _defs = [CrmCustomFieldDefinition(id: 'd1', name: 'Điều khoản thanh toán', fieldType: 'TEXT')];

void main() {
  group('đọc báo giá', () {
    test('extraFields theo thứ tự, số là số; signature null khi trống', () {
      final form = _detail(_form).version.form;
      expect(form.extraFields.map((f) => f.label), ['Bảo hành', 'Số lượng dự kiến', 'Ngày giao', 'Để trống']);
      expect(form.extraFields[1].value, 1500.5);
      expect(form.signature, 'Nguyễn Văn An\nTrưởng phòng\nĐiện thoại: 0912 345 678\nEmail: an@congty.vn\nZalo 0912');
      expect(_detail({'signature': null}).version.form.signature, isNull);
      expect(_detail({'signature': '  \n '}).version.form.signature, isNull);
      expect(_detail({'signature': {'name': ' ', 'lines': []}}).version.form.signature, isNull);
      // Dữ liệu cũ dạng object: ghép thành nhiều dòng.
      expect(
        _detail({
          'signature': {'name': 'An', 'title': 'TP', 'phone': '09', 'email': 'a@b.vn', 'lines': ['Zalo', ' ']},
        }).version.form.signature,
        'An\nTP\nĐiện thoại: 09\nEmail: a@b.vn\nZalo',
      );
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

  group('chữ ký', () {
    test('một ô nhiều dòng: cắt khoảng trắng, trống là null, giới hạn 1000 ký tự và 10 dòng', () {
      expect(crmBuildSignature('').signature, isNull);
      expect(crmBuildSignature('  \n ').error, isNull);
      expect(crmBuildSignature('  An\nTP  ').signature, 'An\nTP');
      expect(crmBuildSignature('x' * 1000).error, isNull);
      expect(crmBuildSignature('x' * 1001).error, isNotNull);
      expect(crmBuildSignature(List.filled(10, 'a').join('\n')).error, isNull);
      expect(crmBuildSignature(List.filled(11, 'a').join('\n')).error, isNotNull);
    });

    test('so sánh bỏ khoảng trắng, tóm tắt là dòng đầu có chữ', () {
      expect(crmSameSignature('An\n', ' An'), isTrue);
      expect(crmSameSignature('An', 'Bình'), isFalse);
      expect(crmSignatureSummary('\n  Nguyễn Văn An \nTP'), 'Nguyễn Văn An');
    });

    test('đoán họ tên, điện thoại, email cho mẫu in cũ', () {
      final c = crmSignatureContacts('Nguyễn Văn An\nTrưởng phòng\nĐT: 0912 345 678\nEmail: an@congty.vn');
      expect(c.name, 'Nguyễn Văn An');
      expect(c.phone, '0912 345 678');
      expect(c.email, 'an@congty.vn');
      expect(crmSignatureContacts('0912345678\nan@x.vn').name, '');
    });
  });

  group('khối Cập nhật thông tin', () {
    test('đọc, so sánh và dựng PATCH có extraFields và signature', () {
      final detail = _detail(_form);
      final saved = CrmQuoteDetailsState.of(detail.version);
      expect(saved.extra, hasLength(4));
      expect(saved.signature, startsWith('Nguyễn Văn An\n'));
      expect(saved.same(CrmQuoteDetailsState.of(detail.version)), isTrue);

      final renamed = saved.copyWith(extra: [saved.extra[0].copyWith(label: 'Bảo hành (tháng)'), ...saved.extra.skip(1)]);
      expect(renamed.same(saved), isFalse);
      final signed = saved.copyWith(signature: 'Nguyễn Văn An\nGiám đốc');
      expect(signed.same(saved), isFalse);
      // Thêm một dòng trống không tính là thay đổi (như hàng trống cuối Excel).
      expect(saved.copyWith(extra: [...saved.extra, CrmExtraRow()]).same(saved), isTrue);

      final built = crmBuildQuoteDetailsPatch(signed, const [], (discount: 'LINE', tax: 'LINE'));
      expect(built.error, isNull);
      final extra = built.patch['extraFields'] as List;
      expect(extra.map((e) => (e as Map)['id']), ['a1b2c3d4e5', 'f6a7b8c9d0', 'd1d1d1d1d1', 'e1e1e1e1e1']);
      expect((extra[1] as Map)['value'], 1500.5);
      expect(built.patch['signature'], 'Nguyễn Văn An\nGiám đốc');
      expect(saved.copyWith(signature: '${saved.signature}\n ').same(saved), isTrue);

      final cleared = crmBuildQuoteDetailsPatch(
        saved.copyWith(extra: const [], signature: '  '),
        const [],
        (discount: 'LINE', tax: 'LINE'),
      );
      expect(cleared.patch['extraFields'], isEmpty);
      expect(cleared.patch.containsKey('signature'), isTrue);
      expect(cleared.patch['signature'], isNull);
    });
  });

  group('bản in', () {
    test('biến chữ ký và trường thêm nhanh (chỉ dòng có giá trị)', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(_form));
      expect(data.values['owner.name'], 'Nguyễn Văn An');
      expect(data.values['owner.phone'], '0912 345 678');
      expect(data.values['owner.email'], 'an@congty.vn');
      expect(
        data.values['owner.contact'],
        'Nguyễn Văn An\nTrưởng phòng\nĐiện thoại: 0912 345 678\nEmail: an@congty.vn\nZalo 0912',
      );
      expect(data.extraFieldCount, 3);
      expect(data.values['extra.1.label'], 'Bảo hành');
      expect(data.values['extra.2.value'], '1.500,5');
      expect(data.values['extra.3.value'], '31/12/2026');
      expect(data.values.containsKey('extra.4.label'), isFalse);
      expect(data.contactBlock, isTrue);
      expect(crmIsLayoutVariable('extra.12.value'), isTrue);
      expect(crmIsLayoutVariable('extra.0.value'), isFalse);
      expect(crmBindQuoteText('{{owner.phone}} - {{extra.1.value}}', data.values), '0912 345 678 - 12 tháng');
    });

    test('khối tự thêm: trường thêm nhanh ngay sau điều khoản, Người liên hệ trước khối chữ ký, cùng lề (terms không số)', () {
      final data = crmBuildQuoteLayoutData(detail: _detail(_form));
      final layout = data.layoutFor(crmDefaultQuoteLayout());
      final ids = layout.blocks.map((b) => b.id).toList();
      expect(ids.indexOf('extra-terms'), ids.indexOf('terms') + 1);
      expect(ids.indexOf('contact-terms'), ids.indexOf('signature') - 1);
      final extra = layout.blocks.firstWhere((b) => b.id == 'extra-terms');
      expect(extra.type, 'terms');
      expect(extra.numbered, isFalse);
      expect(extra.items, hasLength(3));
      final contact = layout.blocks.firstWhere((b) => b.id == 'contact-terms');
      expect(contact.numbered, isFalse);
      expect(crmBindQuoteText(contact.items.single.value, data.values), startsWith('Nguyễn Văn An\nTrưởng phòng'));
    });

    test('không có trường, không chữ ký: giữ nguyên bố cục; mẫu đã in owner.contact thì không thêm khối liên hệ', () {
      final base = crmDefaultQuoteLayout();
      final plain = crmBuildQuoteLayoutData(detail: _detail(const {}));
      expect(plain.extraFieldCount, 0);
      expect(plain.contactBlock, isFalse);
      expect(identical(plain.layoutFor(base), base), isTrue);

      const custom = CrmQuoteLayout(
        blocks: [
          CrmLayoutBlock(id: 'x', type: 'text', runs: [CrmLayoutTextRun('{{owner.contact}}')]),
        ],
      );
      expect(crmWithQuoteContactBlock(custom, true).blocks, hasLength(1));
      expect(crmWithQuoteContactBlock(const CrmQuoteLayout(), true).blocks.single.id, 'contact-terms');
      expect(crmWithQuoteExtraFieldsBlock(const CrmQuoteLayout(), 2).blocks.single.id, 'extra-terms');
    });
  });
}
