// Phiếu lương của nhân viên (`GET /hrm/v1/my-payslips`): `lines`, phiếu điều chỉnh, tổng chênh lệch, cách hiện dòng.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/utils/payslip_view.dart';

String _fmt(num v) => v.toStringAsFixed(0);

void main() {
  test('phiếu của máy chủ cũ: không có lines, không phải phiếu điều chỉnh, tổng như cũ', () {
    final p = {
      'id': 'p1',
      'payslipNo': 'PS-1',
      'snapshotJson': {
        'total': {'net_salary': 10000000, 'gross_salary': 12000000},
        'items': [
          {'description': 'Lương', 'amount': 12000000, 'calculation_snapshot': {'formula': 'x'}},
        ],
      },
    };
    expect(parsePayslipLines(p), isEmpty);
    expect(isAdjustmentPayslip(p), isFalse);
    expect(adjustsPayslipIdOf(p), isNull);
    final t = PayslipTotals.of(p);
    expect(t.net, 10000000);
    expect(t.gross, 12000000);
    expect(t.fullNet, isNull);
  });

  test('phiếu thường mới: lines {name, type, amount, explanation}, khoản trừ theo type', () {
    final p = {
      'kind': 'REGULAR',
      'adjustsPayslipId': null,
      'lines': [
        {'name': 'Lương cơ bản', 'type': 'EARNING', 'amount': 12000000, 'explanation': '26/26 ngày công'},
        {'name': 'BHXH', 'type': 'STATUTORY_DEDUCTION', 'amount': 1260000, 'explanation': ''},
        {'type': 'EARNING', 'amount': 5},
        'rác',
      ],
    };
    final lines = parsePayslipLines(p);
    expect(lines, hasLength(2));
    expect(lines[0].name, 'Lương cơ bản');
    expect(lines[0].amount, 12000000);
    expect(lines[0].explanation, '26/26 ngày công');
    expect(lines[0].isDeduction, isFalse);
    expect(lines[0].change, isNull);
    expect(lines[1].isDeduction, isTrue);
    expect(lines[1].explanation, isNull);
    expect(isAdjustmentPayslip(p), isFalse);

    final earning = payslipLineDisplay(lines[0], _fmt);
    expect(earning.typeKey, 'pdf.income');
    expect(earning.amountText, '12000000');
    expect(earning.negative, isFalse);
    final deduction = payslipLineDisplay(lines[1], _fmt);
    expect(deduction.typeKey, 'pdf.deduction');
    expect(deduction.negative, isTrue);
  });

  test('phiếu điều chỉnh: change/delta, tổng là chênh lệch, số đầy đủ ở full_*', () {
    final p = {
      'id': 'p2',
      'kind': 'ADJUSTMENT',
      'adjustsPayslipId': 'p1',
      'lines': [
        {
          'name': 'Phụ cấp',
          'type': 'ALLOWANCE',
          'amount': 500000,
          'explanation': 'Tăng so với phiếu trước',
          'change': 'INCREASE',
          'delta': 500000,
        },
        {
          'name': 'Thuế TNCN',
          'type': 'DEDUCTION',
          'amount': 200000,
          'explanation': 'Giảm so với phiếu trước',
          'change': 'DECREASE',
          'delta': -200000,
        },
      ],
      'snapshotJson': {
        'kind': 'ADJUSTMENT',
        'total': {
          'net_salary': -300000,
          'gross_salary': '500000',
          'full_net_salary': 9700000,
          'full_gross_salary': 12500000,
          'beneficiary_snapshot': {'bank_name': 'VCB', 'bank_account_last4': '1234'},
        },
        'items': [
          {'description': 'Phụ cấp', 'amount': 500000},
          {'description': 'Thuế TNCN', 'amount': -200000},
        ],
      },
    };
    expect(isAdjustmentPayslip(p), isTrue);
    expect(adjustsPayslipIdOf(p), 'p1');
    final lines = parsePayslipLines(p);
    expect(lines[0].change, PayslipLineChange.increase);
    expect(lines[0].signedDelta, 500000);
    expect(lines[1].change, PayslipLineChange.decrease);
    expect(lines[1].signedDelta, -200000);

    final up = payslipLineDisplay(lines[0], _fmt);
    expect(up.typeKey, 'pdf.increase');
    expect(up.amountText, '+500000');
    expect(up.negative, isFalse);
    final down = payslipLineDisplay(lines[1], _fmt);
    expect(down.typeKey, 'pdf.decrease');
    expect(down.amountText, '-200000');
    expect(down.negative, isTrue);

    final t = PayslipTotals.of(p);
    expect(t.net, -300000);
    expect(t.gross, 500000);
    expect(t.fullNet, 9700000);
    expect(t.fullGross, 12500000);
    expect(signedMoney(t.net!, _fmt), '-300000');
    expect(signedMoney(0, _fmt), '0');
  });

  test('chịu lỗi: thiếu change thì suy từ delta; kind chỉ có trong snapshot vẫn nhận', () {
    final line = PayslipLine.tryParse({'name': 'A', 'type': 'EARNING', 'amount': -100, 'delta': -100});
    expect(line!.amount, 100);
    expect(line.change, PayslipLineChange.decrease);
    expect(PayslipLine.tryParse({'name': 'B', 'amount': 1, 'change': 'DECREASE'})!.signedDelta, -1);
    expect(isAdjustmentPayslip({'snapshotJson': {'kind': 'ADJUSTMENT'}}), isTrue);
    expect(parsePayslipLines({'lines': 'không phải danh sách'}), isEmpty);
  });

  test('chữ tiếng Việt của phiếu điều chỉnh', () {
    final vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
    expect(vi['hrm_modals.payslip.adjustment_badge'], 'Phiếu điều chỉnh');
    expect(vi['pdf.increase'], 'Tăng');
    expect(vi['pdf.decrease'], 'Giảm');
    expect(vi['hrm_modals.payslip.adjustment_net_delta'], 'CHÊNH LỆCH THỰC LĨNH');
  });
}
