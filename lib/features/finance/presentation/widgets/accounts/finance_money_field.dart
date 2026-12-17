import '../../../../../core/utils/money_input_formatter.dart';

/// Số chữ số tối đa của ô nhập tiền (web `MONEY_INPUT_MAX_DIGITS`, khớp `kFinanceMaxAmount`).
const int kFinanceMoneyInputMaxDigits = kMoneyInputMaxDigits;

/// "1500000" → "1.500.000" (luôn dùng dấu chấm như web `groupDigits`).
String financeGroupDigits(String digits) => groupMoneyDigits(digits);

/// Giá trị số → chuỗi hiển thị trong ô nhập ("-1.500.000"; 0 → "").
String financeMoneyInputText(num value) => moneyInputText(value.round());

/// Chuỗi trong ô nhập → số (web `parseMoneyInput`, giữ dấu âm khi cho phép).
double financeParseMoneyInput(String text, {bool allowNegative = false}) {
  final digits = text.replaceAll(RegExp(r'[^\d]'), '');
  if (digits.isEmpty) return 0;
  final value = double.tryParse(digits) ?? 0;
  return allowNegative && text.trimLeft().startsWith('-') ? -value : value;
}

/// Định dạng ô nhập tiền khi gõ: dùng bộ chung [MoneyInputFormatter] (nhóm nghìn bằng dấu chấm, tối đa 15 chữ số).
class FinanceMoneyInputFormatter extends MoneyInputFormatter {
  FinanceMoneyInputFormatter({super.allowNegative});
}
