import 'package:flutter/services.dart';

/// Ô nhập tiền dùng chung toàn app: định dạng NGAY khi gõ theo kiểu Việt Nam.
///
/// - Dấu chấm `.` ngăn nghìn, dấu phẩy `,` ngăn phần lẻ (chỉ ô cho phép phần lẻ).
/// - Giá trị gửi máy chủ luôn là số thuần: đọc ô bằng [parseMoney] / [tryParseMoney].
/// - Giá trị có sẵn khi mở form sửa: ghi vào ô bằng [moneyInputText] để hiện đúng dấu chấm.
///
/// Hành vi số nguyên (tiền VND) khớp web `reformatMoneyInput` (packages/features/finance): bỏ số 0 đầu,
/// tối đa 15 chữ số, dán "1.500.000,50 đ" bỏ phần lẻ. Hành vi có phần lẻ khớp web `formatGroupedInput`
/// (packages/features/procedure-engine): giữ "0,5", dấu phẩy là dấu thập phân.

/// Số chữ số phần nguyên tối đa (web `MONEY_INPUT_MAX_DIGITS` = 999.999.999.999.999).
const int kMoneyInputMaxDigits = 15;

/// "1500000" → "1.500.000" (chỉ nhận chuỗi chữ số; luôn dùng dấu chấm, không phụ thuộc ngôn ngữ).
String groupMoneyDigits(String digits) {
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return out.toString();
}

/// Số → chuỗi kiểu Việt Nam: 1500000 → "1.500.000", -1234.5 (decimalDigits: 2) → "-1.234,5".
/// Phần lẻ được làm tròn tới [decimalDigits] chữ số và bỏ số 0 thừa ở cuối.
String formatMoney(num value, {int decimalDigits = 0}) {
  if (value.isNaN || value.isInfinite) return '0';
  final negative = value < 0;
  final fixed = value.abs().toStringAsFixed(decimalDigits < 0 ? 0 : decimalDigits);
  final dot = fixed.indexOf('.');
  final intPart = dot < 0 ? fixed : fixed.substring(0, dot);
  var frac = dot < 0 ? '' : fixed.substring(dot + 1);
  frac = frac.replaceFirst(RegExp(r'0+$'), '');
  final body = groupMoneyDigits(intPart) + (frac.isEmpty ? '' : ',$frac');
  final isZero = RegExp(r'^[0.,]*$').hasMatch(body);
  return negative && !isZero ? '-$body' : body;
}

/// Chuỗi đặt sẵn vào ô nhập khi mở form: null (và 0 khi [zeroAsEmpty]) → ''.
String moneyInputText(num? value, {int decimalDigits = 0, bool zeroAsEmpty = true}) {
  if (value == null) return '';
  if (zeroAsEmpty && value == 0) return '';
  return formatMoney(value, decimalDigits: decimalDigits);
}

/// Chuỗi người dùng gõ → số; rỗng/không hợp lệ → null.
///
/// Nhận cả chuỗi đã định dạng ("1.500.000", "1.234,5", "-2.000") lẫn chuỗi thô ("1500000", "12.5").
/// Quy tắc: có dấu phẩy → dấu phẩy là phần lẻ, dấu chấm là ngăn nghìn; không có dấu phẩy → nhiều dấu chấm
/// hoặc đúng 3 chữ số sau một dấu chấm là ngăn nghìn, còn lại dấu chấm là phần lẻ.
double? tryParseMoney(String? text) {
  if (text == null) return null;
  var s = text.replaceAll(RegExp(r'[\s đ₫]|VND|vnd', caseSensitive: false), '');
  if (s.isEmpty) return null;
  final negative = s.startsWith('-');
  s = s.replaceAll(RegExp(r'[^\d.,]'), '');
  if (s.isEmpty) return null;
  String normalized;
  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  if (lastComma >= 0 && lastDot > lastComma) {
    // Kiểu en-US "1,234.5".
    normalized = '${s.substring(0, lastDot).replaceAll(RegExp(r'[.,]'), '')}.${s.substring(lastDot + 1)}';
  } else if (lastComma >= 0 && lastDot < 0 && ','.allMatches(s).length > 1) {
    // "1,500,000": dấu phẩy ngăn nghìn.
    normalized = s.replaceAll(',', '');
  } else if (lastComma >= 0) {
    normalized = '${s.substring(0, lastComma).replaceAll(RegExp(r'[.,]'), '')}.${s.substring(lastComma + 1)}';
  } else {
    final dots = '.'.allMatches(s).length;
    if (dots == 0) {
      normalized = s;
    } else if (dots > 1) {
      normalized = s.replaceAll('.', '');
    } else {
      final after = s.length - s.indexOf('.') - 1;
      normalized = after == 3 ? s.replaceAll('.', '') : s;
    }
  }
  if (normalized == '.') return null;
  if (normalized.endsWith('.')) normalized = normalized.substring(0, normalized.length - 1);
  final v = double.tryParse(normalized.startsWith('.') ? '0$normalized' : normalized);
  if (v == null) return null;
  return negative && v != 0 ? -v : v;
}

/// Như [tryParseMoney] nhưng rỗng/không hợp lệ → 0.
double parseMoney(String? text) => tryParseMoney(text) ?? 0;

/// Định dạng ô nhập tiền khi gõ, xoá, dán; giữ con trỏ đúng chỗ.
///
/// [decimalDigits] = 0: chỉ số nguyên (tiền VND). > 0: cho phép phần lẻ sau dấu phẩy, tối đa bấy nhiêu chữ số
/// (gõ "." trên bàn phím số được đổi thành ","). [allowNegative]: cho phép dấu "-" ở đầu.
class MoneyInputFormatter extends TextInputFormatter {
  final bool allowNegative;
  final int decimalDigits;
  final int maxIntegerDigits;

  MoneyInputFormatter({this.allowNegative = false, this.decimalDigits = 0, this.maxIntegerDigits = kMoneyInputMaxDigits});

  bool get _decimal => decimalDigits > 0;

  static bool _isDigit(String c) => c.codeUnitAt(0) >= 48 && c.codeUnitAt(0) <= 57;

  @override
  TextEditingValue formatEditUpdate(TextEditingValue oldValue, TextEditingValue newValue) {
    final oldText = oldValue.text;
    var raw = newValue.text;
    var caret = newValue.selection.isValid ? newValue.selection.end.clamp(0, raw.length) : raw.length;

    // Đoạn vừa thay đổi so với chuỗi cũ (phần đầu và đuôi chung giữ nguyên).
    var prefix = 0;
    final minLen = raw.length < oldText.length ? raw.length : oldText.length;
    while (prefix < minLen && raw[prefix] == oldText[prefix]) {
      prefix++;
    }
    var suffix = 0;
    while (suffix < minLen - prefix && raw[raw.length - 1 - suffix] == oldText[oldText.length - 1 - suffix]) {
      suffix++;
    }
    final inserted = raw.substring(prefix, raw.length - suffix);
    final removed = oldText.substring(prefix, oldText.length - suffix);

    // Xoá đúng một dấu chấm ngăn nghìn: xoá luôn chữ số liền kề (không thì dấu chấm hiện lại, phím xoá như bị liệt).
    if (inserted.isEmpty && removed == '.' && newValue.selection.isCollapsed) {
      final backspace = oldValue.selection.isCollapsed && oldValue.selection.end == prefix + 1;
      if (backspace) {
        if (prefix > 0 && _isDigit(raw[prefix - 1])) {
          raw = raw.substring(0, prefix - 1) + raw.substring(prefix);
          caret = prefix - 1;
        }
      } else if (prefix < raw.length && _isDigit(raw[prefix])) {
        raw = raw.substring(0, prefix) + raw.substring(prefix + 1);
        caret = prefix;
      }
    } else if (inserted.isNotEmpty) {
      final normalized = _normalizeInserted(inserted, hasCommaElsewhere: (raw.substring(0, prefix) + raw.substring(raw.length - suffix)).contains(','));
      if (normalized != inserted) {
        raw = raw.substring(0, prefix) + normalized + raw.substring(raw.length - suffix);
        if (caret >= prefix + inserted.length) {
          caret += normalized.length - inserted.length;
        } else if (caret > prefix) {
          caret = prefix + normalized.length;
        }
        caret = caret.clamp(0, raw.length);
      }
    }

    final negative = allowNegative && raw.trimLeft().startsWith('-');

    // Tách phần nguyên / phần lẻ; đếm ký tự "có nghĩa" (chữ số, dấu phẩy) đứng trước con trỏ.
    final intBuf = StringBuffer();
    final fracBuf = StringBuffer();
    var hasComma = false;
    var sigBefore = 0;
    var intBeforeCaret = 0;
    for (var i = 0; i < raw.length; i++) {
      final c = raw[i];
      if (_isDigit(c)) {
        if (hasComma) {
          fracBuf.write(c);
        } else {
          intBuf.write(c);
          if (i < caret) intBeforeCaret++;
        }
        if (i < caret) sigBefore++;
      } else if (c == ',' && _decimal && !hasComma) {
        hasComma = true;
        if (i < caret) sigBefore++;
      }
    }

    var intDigits = intBuf.toString();
    var frac = fracBuf.toString();

    // Bỏ số 0 đầu. Số nguyên: "0" → "" như web finance; có phần lẻ: giữ một số 0 ("0", "0,5") như web procedure.
    final stripped = intDigits.replaceFirst(RegExp(_decimal ? r'^0+(?=\d)' : r'^0+'), '');
    final leadingZeros = intDigits.length - stripped.length;
    final removedZerosBefore = intBeforeCaret < leadingZeros ? intBeforeCaret : leadingZeros;
    intDigits = stripped;
    var addedZero = false;
    if (_decimal && intDigits.isEmpty && hasComma) {
      intDigits = '0';
      addedZero = true;
    }

    if (intDigits.length > maxIntegerDigits) return oldValue;
    if (frac.length > decimalDigits && hasComma) {
      if (inserted.length <= 1) return oldValue;
      frac = frac.substring(0, decimalDigits);
    }

    final sign = negative ? '-' : '';
    final hasAny = intDigits.isNotEmpty || hasComma;
    if (!hasAny) {
      return TextEditingValue(text: sign, selection: TextSelection.collapsed(offset: sign.length));
    }
    final text = sign + groupMoneyDigits(intDigits) + (hasComma ? ',$frac' : '');

    var target = sigBefore - removedZerosBefore + (addedZero && sigBefore > 0 ? 1 : 0);
    final totalSig = intDigits.length + (hasComma ? 1 + frac.length : 0);
    if (target > totalSig) target = totalSig;
    if (target < 0) target = 0;

    var position = sign.length;
    var seen = 0;
    while (position < text.length && seen < target) {
      final c = text[position];
      if (_isDigit(c) || c == ',') seen++;
      position++;
    }
    return TextEditingValue(text: text, selection: TextSelection.collapsed(offset: position));
  }

  /// Chuẩn hoá đoạn vừa gõ/dán:
  /// - Ô số nguyên: dán "1.500.000,50 đ" → bỏ phần lẻ ",50" (web `reformatMoneyInput`); "1,500,000" → chữ số.
  /// - Ô có phần lẻ: gõ "." → "," (nếu chưa có dấu phẩy); dán "12.5" → "12,5"; dán "1.234,5" giữ nguyên.
  String _normalizeInserted(String inserted, {required bool hasCommaElsewhere}) {
    if (!_decimal) {
      final fraction = RegExp(r',\d{1,2}\s*(?:đ|₫|vnd)?\s*$', caseSensitive: false).firstMatch(inserted);
      if (fraction != null && inserted.length > 1) return inserted.substring(0, fraction.start);
      return inserted;
    }
    if (inserted == '.') return hasCommaElsewhere ? '' : ',';
    if (inserted.length == 1) return inserted;
    // Dán chuỗi dài.
    if (inserted.contains(',')) {
      // Kiểu en-US "1,234.5": dấu chấm cuối cùng là phần lẻ khi đứng sau mọi dấu phẩy.
      final lastDot = inserted.lastIndexOf('.');
      final lastComma = inserted.lastIndexOf(',');
      if (lastDot > lastComma) {
        return '${inserted.substring(0, lastDot).replaceAll(',', '')},${inserted.substring(lastDot + 1)}';
      }
      return inserted;
    }
    final dots = '.'.allMatches(inserted).length;
    if (dots == 1 && !hasCommaElsewhere) {
      final digitsAfter = inserted.substring(inserted.indexOf('.') + 1).replaceAll(RegExp(r'[^\d]'), '').length;
      if (digitsAfter != 3) return inserted.replaceFirst('.', ',');
    }
    return inserted;
  }
}
