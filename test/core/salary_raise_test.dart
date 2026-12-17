import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/utils/salary_raise.dart';

void main() {
  const empty = SalaryRaiseValues();

  test('chỉ dùng mức hiện tại là số dương', () {
    expect(usableCurrentSalary(15000000), 15000000);
    for (final v in <num?>[0, null, -5, double.nan, double.infinity]) {
      expect(usableCurrentSalary(v), isNull);
    }
  });

  test('tăng theo % và làm tròn đến đồng', () {
    expect(salaryFromPercent(10000000, '10'), 11000000);
    expect(salaryFromPercent(10000000, '3,5'), 10350000);
    expect(salaryFromPercent(12345678, '7,77'), 13304937);
    expect(salaryFromPercent(10000001, '0,5'), 10050001);
    expect(salaryFromPercent(10000000, '1,1'), 10110000);
  });

  test('% âm là giảm; giảm quá 100% hoặc ô trống thì không tính', () {
    expect(salaryFromPercent(10000000, '-5'), 9500000);
    expect(salaryFromPercent(10000000, '-100'), 0);
    expect(salaryFromPercent(10000000, '-120'), isNull);
    expect(salaryFromPercent(10000000, ''), isNull);
    expect(salaryFromPercent(10000000, '-'), isNull);
  });

  test('tính % từ mức mới, làm tròn 2 chữ số thập phân', () {
    expect(percentFromSalary(10000000, '11.000.000'), 10);
    expect(percentFromSalary(10000000, '10.350.000'), 3.5);
    expect(percentFromSalary(30000000, '31.000.000'), 3.33);
    expect(percentFromSalary(10000000, '9.500.000'), -5);
    expect(percentFromSalary(10000000, ''), isNull);
  });

  test('tính theo số tiền tăng thêm', () {
    expect(salaryFromDelta(10000000, '500.000'), 10500000);
    expect(salaryFromDelta(10000000, '-500.000'), 9500000);
    expect(salaryFromDelta(10000000, '-20.000.000'), isNull);
  });

  test('nhập % thì mức mới và số tiền tăng tự cập nhật', () {
    expect(linkSalaryFields(10000000, SalaryRaiseField.pct, '5', empty),
        const SalaryRaiseValues(base: '10.500.000', pct: '5', delta: '500.000'));
    expect(linkSalaryFields(10000000, SalaryRaiseField.pct, '2,5', empty),
        const SalaryRaiseValues(base: '10.250.000', pct: '2,5', delta: '250.000'));
    expect(linkSalaryFields(10000000, SalaryRaiseField.pct, '-10', empty),
        const SalaryRaiseValues(base: '9.000.000', pct: '-10', delta: '-1.000.000'));
  });

  test('gõ mức mới thì % và số tiền tự cập nhật (nhập rồi sửa ngược)', () {
    final afterPct = linkSalaryFields(10000000, SalaryRaiseField.pct, '5', empty);
    final afterBase = linkSalaryFields(10000000, SalaryRaiseField.base, '11.000.000', afterPct);
    expect(afterBase, const SalaryRaiseValues(base: '11.000.000', pct: '10', delta: '1.000.000'));
    final afterDelta = linkSalaryFields(10000000, SalaryRaiseField.delta, '300.000', afterBase);
    expect(afterDelta, const SalaryRaiseValues(base: '10.300.000', pct: '3', delta: '300.000'));
    expect(linkSalaryFields(10000000, SalaryRaiseField.base, '10.000.000', afterDelta),
        const SalaryRaiseValues(base: '10.000.000', pct: '0', delta: '0'));
    expect(linkSalaryFields(30000000, SalaryRaiseField.base, '31.000.000', empty).pct, '3,33');
  });

  test('ô trống chỉ xoá chính nó, không đụng ô khác', () {
    final filled = linkSalaryFields(10000000, SalaryRaiseField.pct, '5', empty);
    expect(linkSalaryFields(10000000, SalaryRaiseField.pct, '', filled),
        const SalaryRaiseValues(base: '10.500.000', pct: '', delta: '500.000'));
    expect(linkSalaryFields(10000000, SalaryRaiseField.base, '', filled),
        const SalaryRaiseValues(base: '', pct: '5', delta: '500.000'));
    expect(linkSalaryFields(10000000, SalaryRaiseField.pct, '-', filled).base, '10.500.000');
  });

  test('giảm quá mức hiện tại: giữ ô vừa gõ, không ghi mức mới', () {
    final filled = linkSalaryFields(10000000, SalaryRaiseField.pct, '5', empty);
    expect(linkSalaryFields(10000000, SalaryRaiseField.pct, '-150', filled),
        const SalaryRaiseValues(base: '10.500.000', pct: '-150', delta: '500.000'));
  });

  test('chưa có mức hiện tại: các ô không liên động', () {
    expect(linkSalaryFields(null, SalaryRaiseField.base, '12.000.000', empty),
        const SalaryRaiseValues(base: '12.000.000'));
    expect(linkSalaryFields(null, SalaryRaiseField.pct, '5', empty), const SalaryRaiseValues(pct: '5'));
  });
}
