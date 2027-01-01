import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/utils/vn_phone.dart';

void main() {
  group('normalizeVnPhone (cùng luật máy chủ normalizePhone)', () {
    test('mọi kiểu gõ số di động Việt Nam về một khoá +84…', () {
      for (final raw in [
        '0366820736',
        '0366 820 736',
        '0366.820.736',
        '0366-820-736',
        '(036) 682-0736',
        '+84 366 820 736',
        '+84366820736',
        '84366820736',
        '0084366820736',
        '0084 366 820 736',
        '+84 0366 820 736',
        '  0366820736  ',
      ]) {
        expect(normalizeVnPhone(raw), '+84366820736', reason: raw);
      }
    });

    test('đầu số di động 3/5/7/8/9', () {
      expect(normalizeVnPhone('0912345678'), '+84912345678');
      expect(normalizeVnPhone('0812345678'), '+84812345678');
      expect(normalizeVnPhone('0712345678'), '+84712345678');
      expect(normalizeVnPhone('0512345678'), '+84512345678');
      expect(normalizeVnPhone('0312345678'), '+84312345678');
    });

    test('từ chối: số bàn, số nước ngoài, thiếu số 0, thiếu/thừa số, chữ', () {
      for (final raw in [
        '',
        '0212345678',
        '0412345678',
        '0612345678',
        '+14155552671',
        '+6591234567',
        '366820736',
        '036682073',
        '03668207366',
        '8436682073',
        '843668207366',
        'abc0366820736',
        '0366820736x',
        '+84 1234 5678',
      ]) {
        expect(normalizeVnPhone(raw), isNull, reason: raw);
      }
      expect(normalizeVnPhone(null), isNull);
    });
  });

  test('localVnPhone / vnPhoneLabel / maskVnPhone: luôn 0366820736, che 0366***736', () {
    expect(localVnPhone('+84 366 820 736'), '0366820736');
    expect(localVnPhone('84366820736'), '0366820736');
    expect(localVnPhone('+1 415 555 2671'), isNull);
    expect(vnPhoneLabel('+84366820736'), '0366820736');
    expect(vnPhoneLabel('0366 820 736'), '0366820736');
    expect(vnPhoneLabel('12345'), '12345', reason: 'dữ liệu cũ giữ nguyên');
    expect(maskVnPhone('+84366820736'), '0366***736');
    expect(maskVnPhone('12'), '***');
  });
}
