import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/utils/money_input_formatter.dart';
import 'package:power_quality_analysis/features/crm/domain/opportunities/crm_opportunity_rules.dart';
import 'package:power_quality_analysis/features/crm/domain/opportunities/crm_tender_models.dart';
import 'package:power_quality_analysis/features/crm/presentation/common/crm_format.dart';
import 'package:power_quality_analysis/features/crm/presentation/quotes/crm_quote_logic.dart';
import 'package:power_quality_analysis/features/finance/presentation/widgets/accounts/finance_money_field.dart';
import 'package:power_quality_analysis/features/inventory/presentation/goods/goods_format.dart';
import 'package:power_quality_analysis/features/inventory/presentation/utils/inventory_number.dart';
import 'package:power_quality_analysis/features/procedure/rcsi/domain/logic/procedure_condition.dart';
import 'package:power_quality_analysis/features/workspace/presentation/widgets/tabs/finance/finance_format.dart';

/// Gõ [keys] vào ô trống qua bộ định dạng, trả chuỗi hiển thị.
String _typed(MoneyInputFormatter f, String keys) {
  var value = TextEditingValue.empty;
  for (final k in keys.split('')) {
    final text = value.text + k;
    value = f.formatEditUpdate(value, TextEditingValue(text: text, selection: TextSelection.collapsed(offset: text.length)));
  }
  return value.text;
}

/// Chuỗi trong ô tiền (đã định dạng khi gõ) phải được mọi hàm đọc số của các phân hệ đọc ra đúng số thuần,
/// để không gửi "1.500.000" hay 1,5 lên máy chủ.
void main() {
  final integer = MoneyInputFormatter();
  final decimal = MoneyInputFormatter(decimalDigits: 2);

  test('Tài chính: phiếu, số dư đầu kỳ', () {
    final text = _typed(integer, '15000000');
    expect(text, '15.000.000');
    expect(financeParseMoneyInput(text), 15000000);
    expect(financeMoneyInputText(15000000), '15.000.000');
    expect(financeMoneyInputText(0), '');
    expect(financeParseMoneyInput(_typed(MoneyInputFormatter(allowNegative: true), '-2500'), allowNegative: true), -2500);
    expect(FinanceMoneyInputFormatter(), isA<MoneyInputFormatter>());
  });

  test('CRM: giá trị, hạn mức, đơn giá, phí báo giá, giá trúng thầu', () {
    expect(parseCrmNumber(_typed(decimal, '2500000')), 2500000);
    expect(parseCrmNumber(_typed(decimal, '1500,5')), 1500.5);
    expect(parseCrmNumber('1.234,'), 1234);
    expect(crmParseMoney(_typed(decimal, '50000')), 50000);
    expect(crmParseMoney(crmMoneyText(1234.5)), 1234.5);
    expect(crmMoneyText(1500000), '1.500.000');
    expect(crmParseMoney(''), isNull);
    expect(CrmTenderRules.parseWinningPrice(_typed(integer, '1200000000')), 1200000000);
    expect(CrmOpportunityRules.parseAmount(_typed(integer, '3000000').replaceAll('.', '')).value, 3000000);
    expect(tryParseMoney(_typed(integer, '500000000'))?.round(), 500000000);
  });

  test('Kho: đơn giá hàng hoá, giá vốn, đơn giá chứng từ', () {
    expect(GoodsFormat.parseVnNumber(_typed(decimal, '125000')), 125000);
    expect(GoodsFormat.parseVnNumber(_typed(decimal, '1250,75')), 1250.75);
    final four = MoneyInputFormatter(decimalDigits: 4);
    expect(parseVnNumber(_typed(four, '98765,4321')), 98765.4321);
    expect(parseVnNumber(formatMoney(12345.678, decimalDigits: 4)), 12345.678);
  });

  test('Dự án: giá trị hợp đồng', () {
    expect(parseVndInput(_typed(decimal, '2500000000')), 2500000000);
    expect(parseVndInput(_typed(decimal, '1000,5')), 1000.5);
  });

  test('Quy trình: ô số / tiền / phần trăm, điều kiện rẽ nhánh', () {
    expect(parseViNumber(_typed(decimal, '7500000')), 7500000);
    expect(parseViNumber(_typed(decimal, '12,5')), 12.5);
    final signed = MoneyInputFormatter(decimalDigits: 3, allowNegative: true);
    expect(parseViNumber(_typed(signed, '-1000')), -1000);
    expect(formatMoney(1234567.891, decimalDigits: 2), formatViNumber(1234567.891));
  });
}
