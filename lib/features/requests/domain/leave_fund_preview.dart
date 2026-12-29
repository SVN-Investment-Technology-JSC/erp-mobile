import '../../attendance/data/models/hrm_attendance_models.dart';

/// Quỹ nghỉ hiển thị trên form tạo đơn nghỉ, theo đúng chốt chặn máy chủ khi gửi đơn
/// (`assessLeave` + `reserveCompOff` ở hrm-leave-operations.ts / hrm-comp-off.ts):
///
/// - Phép năm (loại nghỉ trừ quỹ, có lương, không phải nghỉ bù): số dùng được = `available` của
///   GET /employees/:id/leave-balances (còn lại + phần ứng phép − đơn đang chờ duyệt). Quỹ ≤ 0 thì không lập được đơn;
///   nghỉ vượt quỹ quá hạn mức âm (phép năm luôn 0) cũng không. Mỗi năm kiểm tra riêng theo ngày nghỉ.
/// - Nghỉ bù (khi quỹ nghỉ bù đang bật): số dùng được = `available` của GET /comp-off/availability (đã trừ phần giữ chỗ);
///   tổng số ngày vượt số dư hoặc từng khoảng không là bội số của bước dùng thì không lập được đơn.
enum LeaveFundKind { annual, compOff }

class LeaveFundPreview {
  final LeaveFundKind kind;

  /// Năm của quỹ phép năm; nghỉ bù để null.
  final int? year;

  /// Số ngày còn dùng được (đã trừ đơn chờ duyệt / phần giữ chỗ).
  final double available;

  /// Phép năm: ngày của đơn đang chờ duyệt; nghỉ bù: ngày đang giữ chỗ.
  final double held;

  /// Số ngày của đơn đang soạn tính vào quỹ này.
  final double requested;

  /// Lý do máy chủ sẽ từ chối; null là hợp lệ.
  final String? problem;

  const LeaveFundPreview({
    required this.kind,
    required this.available,
    required this.requested,
    this.year,
    this.held = 0,
    this.problem,
  });

  double get after => roundFundDays(available - requested);
  bool get blocked => problem != null;
}

double roundFundDays(double n) => (n * 100).roundToDouble() / 100;

/// 2 → "2", 1.5 → "1,5", 0.25 → "0,25".
String formatFundDays(double n) {
  final r = roundFundDays(n);
  if (r == r.roundToDouble()) return r.toInt().toString();
  var s = r.toStringAsFixed(2);
  if (s.endsWith('0')) s = s.substring(0, s.length - 1);
  return s.replaceAll('.', ',');
}

/// Loại nghỉ có bị máy chủ kiểm tra/trừ quỹ phép khi gửi đơn: `!comp_off && deduct_balance && paid`.
/// Máy chủ cũ không trả `deductBalance` thì coi phép năm là loại trừ quỹ.
bool deductsAnnualFund(LeaveType type) {
  if (type.isCompOff) return false;
  if (!type.isPaid) return false;
  return type.deductBalance ?? type.isAnnual;
}

double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0.0);

/// Dòng quỹ của một loại nghỉ trong kết quả leave-balances; null khi không có (chưa biết quỹ, không chặn).
Map<String, dynamic>? leaveBalanceRowOf(List<Map<String, dynamic>> rows, String leaveTypeId) {
  for (final row in rows) {
    final id = (row['leaveTypeId'] ?? row['leave_type_id'] ?? '').toString();
    if (id == leaveTypeId) return row;
  }
  return null;
}

/// Kiểm tra quỹ phép năm của một năm (1:1 `assessLeave`). `negativeLimit` của phép năm luôn 0.
LeaveFundPreview annualFundPreview({
  required int year,
  required Map<String, dynamic> balanceRow,
  required double requested,
  double negativeLimit = 0,
}) {
  final pending = _num(balanceRow['pending'] ?? balanceRow['pending_reserved']);
  final available = roundFundDays(
    balanceRow['available'] != null ? _num(balanceRow['available']) : _num(balanceRow['remaining']) - pending,
  );
  String? problem;
  if (requested > 0.005) {
    if (available <= 0.005) {
      problem = 'Chưa có quỹ phép năm $year';
    } else if (available - requested < -negativeLimit - 0.005) {
      problem = 'Vượt quỹ phép năm $year: còn ${formatFundDays(available)}, đơn này ${formatFundDays(requested)} ngày';
    }
  }
  return LeaveFundPreview(
    kind: LeaveFundKind.annual,
    year: year,
    available: available,
    held: pending,
    requested: roundFundDays(requested),
    problem: problem,
  );
}

/// Kiểm tra quỹ nghỉ bù (1:1 `reserveCompOff`): từng khoảng là bội số của bước dùng, tổng không vượt số dư.
/// `availability` là kết quả GET /comp-off/availability; quỹ tắt (`enabled == false`) thì trả null (máy chủ không kiểm).
LeaveFundPreview? compOffFundPreview({
  required Map<String, dynamic> availability,
  required List<double> rangeDays,
}) {
  if (availability['enabled'] != true) return null;
  final available = roundFundDays(_num(availability['available']));
  final reserved = _num(availability['reserved']);
  final stepRaw = _num(availability['usageStepDays']);
  final step = stepRaw > 0 ? stepRaw : 0.5;
  final total = rangeDays.fold<double>(0, (a, b) => a + b);
  String? problem;
  if (total > 0.005) {
    final badStep = rangeDays.any((d) {
      if (d <= 0) return false;
      final steps = d / step;
      return (steps - steps.roundToDouble()).abs() > 1e-9;
    });
    if (badStep) {
      problem = 'Nghỉ bù theo bước ${formatFundDays(step)} ngày';
    } else if (total > available + 1e-9) {
      problem = 'Vượt quỹ nghỉ bù: còn ${formatFundDays(available)}, đơn này ${formatFundDays(total)} ngày';
    }
  }
  return LeaveFundPreview(
    kind: LeaveFundKind.compOff,
    available: available,
    held: reserved,
    requested: roundFundDays(total),
    problem: problem,
  );
}

/// Loại nghỉ đang chọn có phải nghỉ bù dùng quỹ hệ thống: quỹ bật và đúng loại nghỉ bù của doanh nghiệp (như web).
bool isManagedCompOffType(Map<String, dynamic>? availability, String leaveTypeId) {
  if (availability == null || availability['enabled'] != true) return false;
  final id = availability['leaveTypeId']?.toString() ?? '';
  return id.isNotEmpty && id == leaveTypeId;
}

/// Số ngày nghỉ của đơn đang soạn theo năm (năm của ngày bắt đầu từng khoảng).
Map<int, double> leaveDaysByYear(Iterable<({DateTime from, double days})> ranges) {
  final out = <int, double>{};
  for (final r in ranges) {
    if (r.days <= 0) continue;
    out[r.from.year] = (out[r.from.year] ?? 0) + r.days;
  }
  return out;
}
