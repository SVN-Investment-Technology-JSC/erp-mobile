import 'package:power_quality_analysis/features/workspace/domain/models/related_object_create_models.dart';
import 'package:flutter_test/flutter_test.dart';

RelatedCreateForm _form() => RelatedCreateForm.fromJson({
      'kind': 'crm.contract',
      'title': 'Tạo hợp đồng',
      'fields': [
        {'key': 'customerId', 'label': 'Khách hàng', 'type': 'reference', 'reference': 'crm.customer', 'requiredUnless': 'quoteId'},
        {
          'key': 'quoteId', 'label': 'Báo giá', 'type': 'reference', 'reference': 'crm.quote', 'preview': true,
          'filters': [
            {'param': 'customerId', 'fromField': 'customerId'},
            {'param': 'status', 'value': 'approved'},
          ],
        },
        {'key': 'value', 'label': 'Giá trị', 'type': 'money', 'required': true, 'min': 0, 'defaultValue': 2500000},
        {'key': 'qty', 'label': 'Số lượng', 'type': 'number', 'min': 1, 'max': 10},
        {'key': 'note', 'label': 'Ghi chú', 'type': 'textarea'},
      ],
    });

void main() {
  test('giá trị ban đầu: tiền có dấu chấm ngăn nghìn', () {
    final d = RelatedCreateLogic.initialDraft(_form());
    expect(d.values['value'], '2.500.000');
    expect(d.values['note'], '');
  });

  test('requiredUnless: khách bắt buộc khi chưa chọn báo giá', () {
    final form = _form();
    final customer = form.fields.first;
    expect(RelatedCreateLogic.isRequired(customer, {'quoteId': ''}), isTrue);
    expect(RelatedCreateLogic.isRequired(customer, {'quoteId': 'q1'}), isFalse);
  });

  test('bộ lọc ô tham chiếu: lấy từ ô nguồn và giá trị cố định, bỏ ô nguồn trống', () {
    final quote = _form().fields[1];
    expect(RelatedCreateLogic.referenceFilters(quote, {'customerId': 'c1'}), {'customerId': 'c1', 'status': 'approved'});
    expect(RelatedCreateLogic.referenceFilters(quote, {'customerId': ' '}), {'status': 'approved'});
    expect(RelatedCreateLogic.dependentReferenceKeys(_form(), 'customerId'), ['quoteId']);
  });

  test('draftError: ô bắt buộc, số không đọc được, ngoài khoảng', () {
    final form = _form();
    expect(RelatedCreateLogic.draftError(form, {'value': '1.000'}), 'Vui lòng chọn khách hàng.');
    expect(RelatedCreateLogic.draftError(form, {'customerId': 'c', 'value': ''}), 'Vui lòng nhập giá trị.');
    expect(RelatedCreateLogic.draftError(form, {'customerId': 'c', 'value': '5.000', 'qty': '11'}), 'Số lượng không được lớn hơn 10.');
    expect(RelatedCreateLogic.draftError(form, {'customerId': 'c', 'value': '5.000', 'qty': '0'}), 'Số lượng không được nhỏ hơn 1.');
    expect(RelatedCreateLogic.draftError(form, {'customerId': 'c', 'value': '5.000', 'qty': '3'}), isNull);
  });

  test('thân request: tiền và số thành số, ô trống thành null, có confirm khi xác nhận', () {
    final form = _form();
    final body = RelatedCreateLogic.requestBody(form, {'customerId': ' c1 ', 'value': '1.500.000', 'qty': '3', 'note': ''});
    expect(body['values'], {'customerId': 'c1', 'quoteId': null, 'value': 1500000.0, 'qty': 3, 'note': null});
    expect(body.containsKey('confirm'), isFalse);
    expect(RelatedCreateLogic.requestBody(form, {}, confirm: true)['confirm'], isTrue);
  });

  test('điền từ bản xem trước chỉ vào ô trống, không đè chữ đã nhập', () {
    final form = _form();
    final preview = RelatedCreatePreview.fromJson({
      'field': 'quoteId',
      'value': 'q1',
      'fill': {
        'customerId': {'value': 'c9', 'label': 'Khách 9'},
        'value': {'value': 7000000},
      },
    });
    final r = RelatedCreateLogic.applyPreviewFill(form, preview, {'value': '1.000'}, {});
    expect(r.values['customerId'], 'c9');
    expect(r.labels['customerId'], 'Khách 9');
    expect(r.values['value'], '1.000');
    expect(r.filled, ['customerId']);
  });

  test('confirmationOf nhận lỗi 409 cần xác nhận', () {
    final c = RelatedCreateLogic.confirmationOf({'code': kRelatedObjectConfirmRequired, 'message': 'Trùng MST', 'warnings': ['A', ' ', 'B']});
    expect(c!.message, 'Trùng MST');
    expect(c.warnings, ['A', 'B']);
    expect(RelatedCreateLogic.confirmationOf({'code': 'OTHER'}), isNull);
  });

  test('định dạng ô xem trước', () {
    expect(RelatedCreateLogic.formatPreviewCell(1500000, 'money'), '1.500.000');
    expect(RelatedCreateLogic.formatPreviewCell('abc', 'number'), 'abc');
    expect(RelatedCreateLogic.formatPreviewCell(null, 'text'), '');
  });
}
