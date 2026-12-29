import 'dart:math' as math;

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
/// `ownPending` / `ownUsed`: số ngày của chính đơn đang sửa mà quỹ đang tính (đơn chờ duyệt / đơn đã duyệt đã trừ quỹ).
LeaveFundPreview annualFundPreview({
  required int year,
  required Map<String, dynamic> balanceRow,
  required double requested,
  double negativeLimit = 0,
  double ownPending = 0,
  double ownUsed = 0,
}) {
  final pendingAll = _num(balanceRow['pending'] ?? balanceRow['pending_reserved']);
  final base = balanceRow['available'] != null ? _num(balanceRow['available']) : _num(balanceRow['remaining']) - pendingAll;
  // Sửa đơn: máy chủ không tính phần chính đơn đó đang chiếm (chờ duyệt: loại khỏi `pending`; đã duyệt: trả lại phần đã trừ).
  final available = roundFundDays(base + ownPending + ownUsed);
  final pending = math.max(0.0, roundFundDays(pendingAll - ownPending));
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
/// `ownReserved` / `ownConsumed`: phần của chính đơn đang sửa (đang giữ chỗ / đã dùng khi duyệt).
LeaveFundPreview? compOffFundPreview({
  required Map<String, dynamic> availability,
  required List<double> rangeDays,
  double ownReserved = 0,
  double ownConsumed = 0,
}) {
  if (availability['enabled'] != true) return null;
  final available = roundFundDays(_num(availability['available']) + ownReserved + ownConsumed);
  final reserved = math.max(0.0, roundFundDays(_num(availability['reserved']) - ownReserved));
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

// ---------------------------------------------------------------------------------------------------------------
// Sửa đơn (gửi lại đơn chờ duyệt, sửa sau duyệt): cộng lại phần quỹ chính đơn cũ đang chiếm.

/// Phần quỹ mà chính đơn đang sửa đang chiếm, theo cách máy chủ làm khi sửa:
/// - Đơn chờ duyệt (`POST /revise`, `POST /edit`): `pendingReservedDays(..., excludeRequestId)` không tính đơn này,
///   người nộp sửa thì đơn cũ bị huỷ trước khi tạo đơn mới. Phép năm: cộng lại vào `available`, bớt khỏi "chờ duyệt";
///   nghỉ bù: nhả phần giữ chỗ.
/// - Đơn đã duyệt (sửa sau duyệt): máy chủ trả quỹ theo số ngày cũ rồi trừ theo số ngày mới. Phép năm chỉ cộng lại khi
///   đơn đã trừ quỹ (`balance_reserved`); nghỉ bù cộng lại phần đã dùng.
/// Chỉ cộng lại khi loại nghỉ đang chọn trùng loại nghỉ cũ (quỹ là của từng loại nghỉ).
class OwnLeaveFund {
  final String leaveTypeId;
  final bool approved;

  /// Đơn đã duyệt có trừ quỹ phép năm không (không áp dụng cho đơn chờ duyệt).
  final bool deducted;

  /// Số ngày của đơn cũ theo năm của ngày nghỉ.
  final Map<int, double> daysByYear;

  const OwnLeaveFund({
    required this.leaveTypeId,
    required this.approved,
    required this.daysByYear,
    this.deducted = true,
  });

  double get total => daysByYear.values.fold<double>(0, (a, b) => a + b);
}

/// Quỹ phép năm của đơn đang sửa, mỗi năm một dòng (chỉ năm đã tải được quỹ; năm thiếu dòng quỹ thì bỏ qua như form tạo đơn).
/// `ownKnown == false` (không biết số ngày của đơn cũ): vẫn hiện số nhưng không báo chặn để khỏi chặn nhầm.
List<LeaveFundPreview> annualEditFundPreviews({
  required LeaveType type,
  required List<int> years,
  required Map<int, double> requestedByYear,
  required Map<int, List<Map<String, dynamic>>> balancesByYear,
  OwnLeaveFund? own,
  bool ownKnown = true,
}) {
  final sameType = own != null && own.leaveTypeId == type.id;
  final out = <LeaveFundPreview>[];
  for (final year in years) {
    final rows = balancesByYear[year];
    if (rows == null) continue;
    final row = leaveBalanceRowOf(rows, type.id);
    if (row == null) continue;
    final ownDays = sameType ? (own.daysByYear[year] ?? 0.0) : 0.0;
    final p = annualFundPreview(
      year: year,
      balanceRow: row,
      requested: requestedByYear[year] ?? 0,
      negativeLimit: type.isAnnual ? 0 : (type.negativeLimit ?? 0),
      ownPending: sameType && !own.approved ? ownDays : 0,
      ownUsed: sameType && own.approved && own.deducted ? ownDays : 0,
    );
    out.add(ownKnown ? p : _withoutProblem(p));
  }
  return out;
}

/// Quỹ nghỉ bù của đơn đang sửa; null khi quỹ tắt hoặc loại nghỉ không phải nghỉ bù của doanh nghiệp.
LeaveFundPreview? compOffEditFundPreview({
  required Map<String, dynamic>? availability,
  required String leaveTypeId,
  required List<double> rangeDays,
  OwnLeaveFund? own,
  bool ownKnown = true,
}) {
  if (!isManagedCompOffType(availability, leaveTypeId)) return null;
  final sameType = own != null && own.leaveTypeId == leaveTypeId;
  final ownDays = sameType ? own.total : 0.0;
  final p = compOffFundPreview(
    availability: availability!,
    rangeDays: rangeDays,
    ownReserved: sameType && !own.approved ? ownDays : 0,
    ownConsumed: sameType && own.approved ? ownDays : 0,
  );
  if (p == null) return null;
  return ownKnown ? p : _withoutProblem(p);
}

LeaveFundPreview _withoutProblem(LeaveFundPreview p) => LeaveFundPreview(
      kind: p.kind,
      year: p.year,
      available: p.available,
      held: p.held,
      requested: p.requested,
    );

/// Số ngày theo năm từ kết quả GET /requests/time-preview (`days[].date`, `days[].quantity`); null khi không đọc được.
Map<int, double>? daysByYearFromTimePreview(Map<String, dynamic>? preview) {
  if (preview == null) return null;
  final days = preview['days'];
  final out = <int, double>{};
  if (days is List) {
    for (final d in days) {
      if (d is! Map) continue;
      final year = int.tryParse((d['date'] ?? '').toString().split('-').first);
      final q = _num(d['quantity']);
      if (year == null || q <= 0) continue;
      out[year] = roundFundDays((out[year] ?? 0) + q);
    }
  }
  if (out.isEmpty) {
    final total = _num(preview['totalDays']);
    final year = int.tryParse((preview['fromAt'] ?? '').toString().split('-').first);
    if (total > 0 && year != null) out[year] = roundFundDays(total);
  }
  return out;
}
