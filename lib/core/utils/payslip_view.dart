// Đọc phiếu lương của nhân viên (`GET /hrm/v1/my-payslips`) cho màn chi tiết và PDF.
//
// Máy chủ giữ mọi trường cũ và thêm:
// - `lines: [{name, type, amount (>= 0), explanation}]`, không có dòng NET_PAY; khoản trừ có `type` chứa DEDUCT;
// - `kind: 'REGULAR' | 'ADJUSTMENT'`, `adjustsPayslipId`;
// - phiếu điều chỉnh: mỗi dòng thêm `change: 'INCREASE' | 'DECREASE'` và `delta` có dấu; `snapshotJson.total.net_salary`,
//   `gross_salary` là số chênh lệch, số sau điều chỉnh ở `full_net_salary`, `full_gross_salary`; `snapshotJson.items[].amount`
//   có dấu.
// Parse chịu lỗi: phiếu của máy chủ cũ không có `lines` thì danh sách rỗng và màn hình giữ cách hiển thị cũ.

Map<String, dynamic>? _map(dynamic v) {
  if (v is Map<String, dynamic>) return v;
  if (v is Map) return v.map((k, value) => MapEntry(k.toString(), value));
  return null;
}

String? _str(dynamic v) {
  if (v == null) return null;
  final s = v.toString().trim();
  return s.isEmpty || s == 'null' ? null : s;
}

num? _num(dynamic v) {
  if (v == null) return null;
  if (v is num) return v;
  return num.tryParse(v.toString().trim());
}

/// Tăng / giảm so với phiếu trước (chỉ có ở phiếu điều chỉnh).
enum PayslipLineChange { increase, decrease }

/// Một lần bị trừ của khoản phạt theo bậc (`lines[].penaltyEvents[]`): ngày, số phút muộn (chỉ đi muộn), lần thứ mấy
/// trong kỳ, số tiền của lần đó.
class PayslipPenaltyEvent {
  /// `YYYY-MM-DD`.
  final String date;
  final num? minutes;
  final int occurrence;
  final num amount;

  const PayslipPenaltyEvent({required this.date, this.minutes, required this.occurrence, required this.amount});

  static PayslipPenaltyEvent? tryParse(dynamic raw) {
    final json = _map(raw);
    final date = _str(json?['date']);
    if (json == null || date == null) return null;
    return PayslipPenaltyEvent(
      date: date,
      minutes: _num(json['minutes']),
      occurrence: (_num(json['occurrence']) ?? 0).toInt(),
      amount: (_num(json['amount']) ?? 0).abs(),
    );
  }

  /// "2026-11-03" → "03/11/2026".
  String get dateLabel {
    final m = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(date);
    return m == null ? date : '${m[3]}/${m[2]}/${m[1]}';
  }
}

/// Một khoản trên phiếu lương (`HrmPayslipLine`).
class PayslipLine {
  final String name;
  final String type;

  /// Luôn không âm.
  final num amount;
  final String? explanation;
  final PayslipLineChange? change;

  /// Số chênh lệch có dấu (phiếu điều chỉnh).
  final num? delta;

  /// Từng lần bị trừ của khoản phạt theo bậc (chỉ phiếu thường, chỉ khoản có ít nhất một lần); máy chủ cũ: rỗng.
  final List<PayslipPenaltyEvent> penaltyEvents;

  const PayslipLine({
    required this.name,
    this.type = '',
    required this.amount,
    this.explanation,
    this.change,
    this.delta,
    this.penaltyEvents = const [],
  });

  bool get isDeduction => type.toUpperCase().contains('DEDUCT');

  /// Số có dấu của dòng điều chỉnh: `delta`, thiếu thì suy từ `change` và `amount`.
  num get signedDelta => delta ?? (change == PayslipLineChange.decrease ? -amount : amount);

  static PayslipLine? tryParse(dynamic raw) {
    final json = _map(raw);
    if (json == null) return null;
    final name = _str(json['name']);
    if (name == null) return null;
    final changeRaw = _str(json['change'])?.toUpperCase();
    final delta = _num(json['delta']);
    final change = switch (changeRaw) {
      'INCREASE' => PayslipLineChange.increase,
      'DECREASE' => PayslipLineChange.decrease,
      _ => delta == null || delta == 0 ? null : (delta > 0 ? PayslipLineChange.increase : PayslipLineChange.decrease),
    };
    return PayslipLine(
      name: name,
      type: _str(json['type']) ?? '',
      amount: (_num(json['amount']) ?? 0).abs(),
      explanation: _str(json['explanation']),
      change: change,
      delta: delta,
      penaltyEvents: json['penaltyEvents'] is List
          ? [for (final e in json['penaltyEvents'] as List) ?PayslipPenaltyEvent.tryParse(e)]
          : const [],
    );
  }
}

/// Các khoản của phiếu lương; rỗng khi máy chủ chưa gửi `lines`.
List<PayslipLine> parsePayslipLines(Map<String, dynamic> payslip) {
  final raw = payslip['lines'];
  if (raw is! List) return const [];
  return [for (final e in raw) ?PayslipLine.tryParse(e)];
}

/// Phiếu điều chỉnh: `kind` ở phiếu, hoặc `snapshotJson.kind` (phòng khi thiếu trường ở ngoài).
bool isAdjustmentPayslip(Map<String, dynamic> payslip) {
  final kind = _str(payslip['kind']) ?? _str(_map(payslip['snapshotJson'])?['kind']);
  return kind?.toUpperCase() == 'ADJUSTMENT';
}

/// Mã phiếu gốc mà phiếu điều chỉnh này điều chỉnh.
String? adjustsPayslipIdOf(Map<String, dynamic> payslip) =>
    _str(payslip['adjustsPayslipId']) ?? _str(_map(payslip['snapshotJson'])?['adjustsPayslipId']);

/// Tổng của phiếu từ `snapshotJson.total`. Phiếu điều chỉnh: [net], [gross] là chênh lệch; [fullNet], [fullGross] là số
/// sau điều chỉnh (null với phiếu thường).
class PayslipTotals {
  final num? net;
  final num? gross;
  final num? fullNet;
  final num? fullGross;

  const PayslipTotals({this.net, this.gross, this.fullNet, this.fullGross});

  factory PayslipTotals.of(Map<String, dynamic> payslip) {
    final total = _map(_map(payslip['snapshotJson'])?['total']) ?? const <String, dynamic>{};
    return PayslipTotals(
      net: _num(total['net_salary']) ?? _num(payslip['netSalary']) ?? _num(payslip['net_salary']),
      gross: _num(total['gross_salary']) ?? _num(payslip['baseSalary']) ?? _num(payslip['base_salary']),
      fullNet: _num(total['full_net_salary']),
      fullGross: _num(total['full_gross_salary']),
    );
  }
}

/// Số chênh lệch kèm dấu: "+1.000.000" / "-500.000" / "0" (không có ký hiệu tiền; [format] định dạng giá trị tuyệt đối).
String signedMoney(num value, String Function(num abs) format) {
  if (value == 0) return format(0);
  return '${value > 0 ? '+' : '-'}${format(value.abs())}';
}

/// Cách hiện một dòng trong bảng kê (màn chi tiết, PDF): khoá i18n của cột loại, số tiền đã định dạng, có tô đỏ không.
/// Dòng điều chỉnh: "Tăng"/"Giảm" và số chênh lệch có dấu; dòng thường: "Thu nhập"/"Khấu trừ" và số không âm.
({String typeKey, String amountText, bool negative}) payslipLineDisplay(PayslipLine line, String Function(num abs) format) {
  if (line.change != null) {
    final up = line.change == PayslipLineChange.increase;
    return (
      typeKey: up ? 'pdf.increase' : 'pdf.decrease',
      amountText: signedMoney(line.signedDelta, format),
      negative: !up,
    );
  }
  return (
    typeKey: line.isDeduction ? 'pdf.deduction' : 'pdf.income',
    amountText: format(line.amount),
    negative: line.isDeduction,
  );
}
