import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/assistant/presentation/forms/assistant_forms_finance.dart';
import 'package:power_quality_analysis/features/assistant/presentation/forms/assistant_form_registry.dart';

void main() {
  test('assistantVoucherForm: mã không có trong danh mục bị bỏ, số tiền dạng chuỗi có dấu để trống', () {
    final form = assistantVoucherForm(
      {
        'content': ' Mua vật tư ',
        'voucherDate': '2026-12-01',
        'reasonId': 'r1',
        'accountId': 'ghost',
        'counterpartyName': 'Công ty A',
        'allocation': 'p1',
        'taxRate': 8,
        'lines': [
          {'description': 'Cáp', 'quantity': 2, 'unitAmount': 1500000},
          {'description': 'Ống', 'unitAmount': '540.000'},
        ],
        'invoices': [
          {'invoiceNo': 'HD01', 'invoiceDate': '01/12/2026', 'taxCode': '0101', 'amount': 3000000},
        ],
      },
      reasonIds: {'r1'},
      accountIds: {'a1'},
      projectIds: {'p1'},
    );
    expect(form.content, 'Mua vật tư');
    expect(form.voucherDate, '2026-12-01');
    expect(form.reasonId, 'r1');
    expect(form.accountId, '');
    expect(form.allocProjectId, 'p1');
    expect(form.taxIncluded, isTrue);
    expect(form.taxRate, 8);
    expect(form.lines.length, 2);
    expect(form.lines.first.quantity, 2);
    expect(form.lines.last.quantity, 1);
    expect(form.lines.last.unitAmount, 0);
    expect(form.invoices.single.invoiceDate, '');
    expect(form.invoices.single.amount, 3000000);
  });

  test('assistantVoucherForm: bản nháp rỗng giữ mặc định', () {
    final form = assistantVoucherForm({}, reasonIds: {}, accountIds: {}, projectIds: {});
    expect(form.content, '');
    expect(form.lines.length, 1);
    expect(form.taxIncluded, isFalse);
  });

  test('registry có phiếu thu và phiếu chi', () {
    expect(assistantFormOpeners.keys, containsAll(['finance.receipt.create', 'finance.payment.create']));
    expect(assistantFormOpeners.length, 14);
  });
}
