import 'money_input_formatter.dart';

/// Tính nhanh mức lương mới từ mức hiện tại (khớp web `salary-raise.ts`): nhập % tăng, hoặc số tiền tăng,
/// hoặc gõ thẳng mức mới; hai ô còn lại tự cập nhật để kế toán không phải tính tay.
/// Mọi ô là chuỗi người dùng gõ kiểu Việt Nam ("10.500.000", "2,5", "-3").
enum SalaryRaiseField { base, pct, delta }

class SalaryRaiseValues {
  final String base;
  final String pct;
  final String delta;

  const SalaryRaiseValues({this.base = '', this.pct = '', this.delta = ''});

  SalaryRaiseValues copyWith({String? base, String? pct, String? delta}) =>
      SalaryRaiseValues(base: base ?? this.base, pct: pct ?? this.pct, delta: delta ?? this.delta);

  @override
  bool operator ==(Object other) =>
      other is SalaryRaiseValues && other.base == base && other.pct == pct && other.delta == delta;

  @override
  int get hashCode => Object.hash(base, pct, delta);

  @override
  String toString() => 'SalaryRaiseValues($base, $pct, $delta)';
}

/// Mức hiện tại dùng được để tính: số hữu hạn lớn hơn 0; ngược lại null (khi đó ẩn các ô tăng).
double? usableCurrentSalary(num? value) {
  if (value == null) return null;
  final v = value.toDouble();
  return v.isFinite && v > 0 ? v : null;
}

/// Tăng [pct] % trên [current], làm tròn đến đồng; null nếu ô trống hoặc kết quả âm.
int? salaryFromPercent(double current, String pct) {
  final p = tryParseMoney(pct);
  if (p == null) return null;
  // Nhân trước, chia sau để tránh sai số số thực.
  final result = (current * (100 + p) / 100).roundToDouble();
  return result >= 0 ? result.toInt() : null;
}

/// Mức mới cộng thêm [delta] đồng; null nếu ô trống hoặc kết quả âm.
int? salaryFromDelta(double current, String delta) {
  final d = tryParseMoney(delta);
  if (d == null) return null;
  final result = (current + d).roundToDouble();
  return result >= 0 ? result.toInt() : null;
}

/// % chênh giữa mức mới và [current], làm tròn 2 chữ số thập phân; null nếu mức mới trống.
double? percentFromSalary(double current, String base) {
  final b = tryParseMoney(base);
  if (b == null) return null;
  return ((b - current) / current * 10000).roundToDouble() / 100;
}

String _pctText(double? v) => v == null ? '' : formatMoney(v, decimalDigits: 2);

/// Cập nhật ba ô liên động sau khi người dùng sửa [edited]. Ô trống chỉ xoá chính nó (không đụng hai ô còn lại);
/// không có mức hiện tại thì chỉ ghi ô vừa sửa.
SalaryRaiseValues linkSalaryFields(
  double? current,
  SalaryRaiseField edited,
  String value,
  SalaryRaiseValues prev,
) {
  final next = switch (edited) {
    SalaryRaiseField.base => prev.copyWith(base: value),
    SalaryRaiseField.pct => prev.copyWith(pct: value),
    SalaryRaiseField.delta => prev.copyWith(delta: value),
  };
  if (current == null || tryParseMoney(value) == null) return next;

  if (edited == SalaryRaiseField.base) {
    final base = tryParseMoney(value)!;
    return SalaryRaiseValues(
      base: value,
      pct: _pctText(percentFromSalary(current, value)),
      delta: formatMoney((base - current).roundToDouble()),
    );
  }
  final base = edited == SalaryRaiseField.pct ? salaryFromPercent(current, value) : salaryFromDelta(current, value);
  // Giảm quá mức hiện tại (âm): giữ ô vừa gõ, không ghi mức mới.
  if (base == null) return next;
  return SalaryRaiseValues(
    base: formatMoney(base),
    pct: edited == SalaryRaiseField.pct ? value : _pctText(percentFromSalary(current, base.toString())),
    delta: edited == SalaryRaiseField.delta ? value : formatMoney(base - current),
  );
}
