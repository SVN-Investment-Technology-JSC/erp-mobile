import 'package:power_quality_analysis/core/utils/money_input_formatter.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

TextEditingValue _v(String text, [int? caret]) =>
    TextEditingValue(text: text, selection: TextSelection.collapsed(offset: caret ?? text.length));

/// Gõ từng ký tự vào cuối ô (như bàn phím).
TextEditingValue _typeAll(MoneyInputFormatter f, String keys, {TextEditingValue? start}) {
  var value = start ?? _v('');
  for (final k in keys.split('')) {
    final caret = value.selection.end;
    final next = value.text.substring(0, caret) + k + value.text.substring(caret);
    value = f.formatEditUpdate(value, _v(next, caret + 1));
  }
  return value;
}

/// Chèn [insert] tại [caret] của [old] (gõ giữa chuỗi hoặc dán).
TextEditingValue _insert(MoneyInputFormatter f, TextEditingValue old, String insert) {
  final caret = old.selection.end;
  final next = old.text.substring(0, caret) + insert + old.text.substring(caret);
  return f.formatEditUpdate(old, _v(next, caret + insert.length));
}

/// Phím xoá lùi tại con trỏ của [old].
TextEditingValue _backspace(MoneyInputFormatter f, TextEditingValue old) {
  final caret = old.selection.end;
  final next = old.text.substring(0, caret - 1) + old.text.substring(caret);
  return f.formatEditUpdate(old, _v(next, caret - 1));
}

void main() {
  group('formatMoney / groupMoneyDigits', () {
    test('ngăn nghìn bằng dấu chấm', () {
      expect(groupMoneyDigits('1500000'), '1.500.000');
      expect(formatMoney(0), '0');
      expect(formatMoney(999), '999');
      expect(formatMoney(1000), '1.000');
      expect(formatMoney(10000), '10.000');
      expect(formatMoney(-2500000), '-2.500.000');
      expect(formatMoney(999999999999999), '999.999.999.999.999');
      expect(formatMoney(1234567.4), '1.234.567');
      expect(formatMoney(1234567.6), '1.234.568');
    });

    test('phần lẻ dùng dấu phẩy, bỏ số 0 thừa', () {
      expect(formatMoney(1234.5, decimalDigits: 2), '1.234,5');
      expect(formatMoney(1234.567, decimalDigits: 2), '1.234,57');
      expect(formatMoney(1234, decimalDigits: 2), '1.234');
      expect(formatMoney(-0.5, decimalDigits: 2), '-0,5');
      expect(formatMoney(-0.001, decimalDigits: 2), '0');
    });

    test('moneyInputText cho ô mở form sửa', () {
      expect(moneyInputText(null), '');
      expect(moneyInputText(0), '');
      expect(moneyInputText(0, zeroAsEmpty: false), '0');
      expect(moneyInputText(15000000), '15.000.000');
      expect(moneyInputText(2.5, decimalDigits: 2), '2,5');
    });
  });

  group('parseMoney', () {
    test('chuỗi đã định dạng → số thuần', () {
      expect(parseMoney('10.000'), 10000);
      expect(parseMoney('1.500.000'), 1500000);
      expect(parseMoney('-2.000'), -2000);
      expect(parseMoney('1.234,5'), 1234.5);
      expect(parseMoney('0,25'), 0.25);
      expect(parseMoney('999.999.999.999.999'), 999999999999999);
    });

    test('chuỗi thô và có đơn vị', () {
      expect(parseMoney('1500000'), 1500000);
      expect(parseMoney('12.5'), 12.5);
      expect(parseMoney('1,500,000'), 1500000);
      expect(parseMoney('1,234.5'), 1234.5);
      expect(parseMoney('1.500.000 đ'), 1500000);
      expect(parseMoney('2.000 VND'), 2000);
    });

    test('rỗng hoặc không hợp lệ', () {
      expect(tryParseMoney(''), isNull);
      expect(tryParseMoney(null), isNull);
      expect(tryParseMoney('-'), isNull);
      expect(tryParseMoney('abc'), isNull);
      expect(parseMoney(''), 0);
      expect(parseMoney('-'), 0);
    });
  });

  group('MoneyInputFormatter số nguyên (VND)', () {
    final f = MoneyInputFormatter();

    test('gõ 10000 hiện 10.000 ngay', () {
      expect(_typeAll(f, '1').text, '1');
      expect(_typeAll(f, '1000').text, '1.000');
      final v = _typeAll(f, '10000');
      expect(v.text, '10.000');
      expect(v.selection.end, 6);
      expect(parseMoney(v.text), 10000);
    });

    test('không cho chữ, dấu phẩy, dấu trừ', () {
      expect(_typeAll(f, '1a2b3').text, '123');
      expect(_typeAll(f, '12,5').text, '125');
      expect(_typeAll(f, '-5').text, '5');
    });

    test('số 0 đầu bị bỏ', () {
      expect(_typeAll(f, '0').text, '');
      expect(_typeAll(f, '0005').text, '5');
      // Xoá chữ số đầu để lộ số 0: "1.005" xoá "1" → "5", con trỏ về đầu.
      final v = _backspace(f, _v('1.005', 1));
      expect(v.text, '5');
      expect(v.selection.end, 0);
    });

    test('chèn giữa chuỗi giữ con trỏ sau chữ số vừa gõ', () {
      // "1.000" con trỏ sau "1" → gõ "2" → "12.000", con trỏ sau "2".
      final v = _insert(f, _v('1.000', 1), '2');
      expect(v.text, '12.000');
      expect(v.selection.end, 2);
      // "123.456" con trỏ sau "123." → gõ "9" → "1.239.456", con trỏ sau "9".
      final w = _insert(f, _v('123.456', 4), '9');
      expect(w.text, '1.239.456');
      expect(w.text.substring(0, w.selection.end), '1.239');
    });

    test('xoá giữa chuỗi giữ con trỏ', () {
      // "1.234.567" con trỏ sau "4" → xoá "4" → "123.567", con trỏ sau "3".
      final v = _backspace(f, _v('1.234.567', 5));
      expect(v.text, '123.567');
      expect(v.text.substring(0, v.selection.end), '123');
      // Xoá hết.
      expect(_backspace(f, _v('5', 1)).text, '');
    });

    test('xoá lùi qua dấu chấm thì xoá chữ số trước nó', () {
      // "1.234" con trỏ sau dấu chấm → xoá → "234".
      final v = _backspace(f, _v('1.234', 2));
      expect(v.text, '234');
      expect(v.selection.end, 0);
      final w = _backspace(f, _v('12.345', 3));
      expect(w.text, '1.345');
      expect(w.selection.end, 1);
    });

    test('dán chuỗi có dấu vẫn nhận', () {
      expect(_insert(f, _v(''), '1.500.000').text, '1.500.000');
      expect(_insert(f, _v(''), '1,500,000').text, '1.500.000');
      expect(_insert(f, _v(''), '1 500 000 đ').text, '1.500.000');
      // Phần lẻ ",50" bị bỏ như web.
      expect(_insert(f, _v(''), '1.500.000,50').text, '1.500.000');
      expect(_insert(f, _v(''), '1.500.000,5 đ').text, '1.500.000');
    });

    test('số rất lớn tới hàng trăm nghìn tỷ, giới hạn 15 chữ số', () {
      final v = _typeAll(f, '999999999999999');
      expect(v.text, '999.999.999.999.999');
      expect(parseMoney(v.text), 999999999999999);
      // Chữ số thứ 16 bị chặn, giữ nguyên số cũ.
      final w = _typeAll(f, '9', start: v);
      expect(w.text, '999.999.999.999.999');
      // Dán chuỗi quá dài cũng giữ nguyên giá trị cũ.
      expect(_insert(f, _v('12', 2), '12345678901234567').text, '12');
      expect(_typeAll(f, '1000000000000').text, '1.000.000.000.000');
    });

    test('giới hạn số chữ số tuỳ chỉnh', () {
      final g = MoneyInputFormatter(maxIntegerDigits: 4);
      expect(_typeAll(g, '12345').text, '1.234');
    });
  });

  group('MoneyInputFormatter số âm', () {
    final f = MoneyInputFormatter(allowNegative: true);

    test('dấu trừ ở đầu', () {
      expect(_typeAll(f, '-').text, '-');
      final v = _typeAll(f, '-1500');
      expect(v.text, '-1.500');
      expect(v.selection.end, 6);
      expect(parseMoney(v.text), -1500);
    });

    test('dấu trừ giữa chuỗi bị bỏ', () {
      expect(_typeAll(f, '12-3').text, '123');
    });

    test('thêm dấu trừ vào đầu số có sẵn', () {
      final v = _insert(f, _v('1.000', 0), '-');
      expect(v.text, '-1.000');
      expect(v.selection.end, 1);
    });
  });

  group('MoneyInputFormatter có phần lẻ', () {
    final f = MoneyInputFormatter(decimalDigits: 2);

    test('dấu phẩy thập phân', () {
      final v = _typeAll(f, '1234,5');
      expect(v.text, '1.234,5');
      expect(parseMoney(v.text), 1234.5);
      expect(_typeAll(f, '1234,56').text, '1.234,56');
    });

    test('gõ "." được đổi thành ","', () {
      final v = _typeAll(f, '1234.5');
      expect(v.text, '1.234,5');
      // Đã có dấu phẩy thì "." bị bỏ.
      expect(_typeAll(f, '1,2.').text, '1,2');
    });

    test('phần lẻ quá số chữ số cho phép bị chặn', () {
      expect(_typeAll(f, '1,234').text, '1,23');
    });

    test('giữ "0,5" và gõ "," trước thì tự thêm 0', () {
      expect(_typeAll(f, '0,5').text, '0,5');
      expect(_typeAll(f, '0').text, '0');
      expect(_typeAll(f, '05').text, '5');
      final v = _typeAll(f, ',');
      expect(v.text, '0,');
      expect(v.selection.end, 2);
      expect(_typeAll(f, ',5').text, '0,5');
    });

    test('dán chuỗi thập phân', () {
      expect(_insert(f, _v(''), '12.5').text, '12,5');
      expect(_insert(f, _v(''), '1.234,5').text, '1.234,5');
      expect(_insert(f, _v(''), '1,234.5').text, '1.234,5');
      expect(_insert(f, _v(''), '1.500').text, '1.500');
      expect(_insert(f, _v(''), '1,239').text, '1,23');
    });

    test('dấu phẩy thứ hai bị bỏ', () {
      expect(_typeAll(f, '1,2,3').text, '1,23');
    });
  });
}
