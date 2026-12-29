import 'package:flutter/material.dart';

import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../domain/leave_fund_preview.dart';
import 'leave_fund_summary.dart';

/// Nguồn số liệu quỹ cho ô quỹ của form sửa đơn (tách ra để kiểm thử).
abstract class LeaveFundSource {
  Future<String?> selfEmployeeId();
  Future<List<Map<String, dynamic>>> balances(String employeeId, int year);
  Future<Map<String, dynamic>?> compOff(String employeeId, String date);
  Future<Map<String, dynamic>?> timePreview({
    required String employeeId,
    required String leaveTypeId,
    required DateTime fromAt,
    required DateTime toAt,
  });
}

class HrmLeaveFundSource implements LeaveFundSource {
  final HrmAttendanceService _service;
  HrmLeaveFundSource([HrmAttendanceService? service]) : _service = service ?? HrmAttendanceService();

  @override
  Future<String?> selfEmployeeId() async => (await _service.getAttendanceContext())?.employeeId;

  @override
  Future<List<Map<String, dynamic>>> balances(String employeeId, int year) =>
      _service.getEmployeeLeaveBalances(employeeId, year: year);

  @override
  Future<Map<String, dynamic>?> compOff(String employeeId, String date) =>
      _service.getCompOffAvailability(employeeId, date: date);

  @override
  Future<Map<String, dynamic>?> timePreview({
    required String employeeId,
    required String leaveTypeId,
    required DateTime fromAt,
    required DateTime toAt,
  }) =>
      _service.getLeaveTimePreview(employeeId: employeeId, leaveTypeId: leaveTypeId, fromAt: fromAt, toAt: toAt);
}

/// Đơn cũ đang sửa: loại nghỉ, thời gian, số ngày đã lưu và trạng thái (để cộng lại phần quỹ đơn đó đang chiếm).
class LeaveEditOriginal {
  final String leaveTypeId;
  final DateTime? fromAt;
  final DateTime? toAt;

  /// Số ngày máy chủ đã lưu cho đơn (một khoản); null thì tính lại theo ca.
  final double? days;
  final bool approved;

  /// Đơn đã duyệt có trừ quỹ phép năm; null thì đoán theo loại nghỉ cũ.
  final bool? deducted;

  const LeaveEditOriginal({
    required this.leaveTypeId,
    required this.fromAt,
    required this.toAt,
    required this.approved,
    this.days,
    this.deducted,
  });
}

String _ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// Ô quỹ phép năm / nghỉ bù cho form sửa đơn nghỉ: tự nạp quỹ, số ngày theo ca của khoảng mới và của đơn cũ,
/// cộng lại phần quỹ chính đơn cũ đang chiếm rồi hiện như form tạo đơn. Báo lý do chặn qua [onProblemChanged].
class LeaveEditFundBox extends StatefulWidget {
  /// Nhân viên của đơn; rỗng thì lấy nhân viên đang đăng nhập (người nộp tự sửa).
  final String employeeId;
  final LeaveType? leaveType;

  /// Loại nghỉ cũ (để đoán đơn cũ có trừ quỹ phép năm).
  final LeaveType? originalLeaveType;
  final DateTime? fromAt;
  final DateTime? toAt;
  final LeaveEditOriginal? original;
  final LeaveFundSource? source;
  final ValueChanged<String?>? onProblemChanged;

  const LeaveEditFundBox({
    super.key,
    required this.employeeId,
    required this.leaveType,
    required this.fromAt,
    required this.toAt,
    this.original,
    this.originalLeaveType,
    this.source,
    this.onProblemChanged,
  });

  @override
  State<LeaveEditFundBox> createState() => _LeaveEditFundBoxState();
}

class _LeaveEditFundBoxState extends State<LeaveEditFundBox> {
  late final LeaveFundSource _source = widget.source ?? HrmLeaveFundSource();

  String _employeeId = '';
  bool _askedSelf = false;
  final _balances = <int, List<Map<String, dynamic>>>{};
  final _compOff = <String, Map<String, dynamic>?>{};
  final _previews = <String, Map<String, dynamic>?>{};
  final _requested = <String>{};
  String? _reported;

  @override
  void initState() {
    super.initState();
    _employeeId = widget.employeeId;
  }

  @override
  void didUpdateWidget(covariant LeaveEditFundBox oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.employeeId.isNotEmpty && widget.employeeId != _employeeId) {
      _employeeId = widget.employeeId;
      _balances.clear();
      _compOff.clear();
      _previews.clear();
      _requested.clear();
    }
  }

  /// Nạp một lần cho mỗi khoá; lỗi thì lưu null (coi như không có số, không chặn).
  void _fetch<T>(String key, Future<T> Function() load, void Function(T? value) store) {
    if (!_requested.add(key)) return;
    Future<T?>.sync(load).catchError((_) => null).then((v) {
      if (mounted) setState(() => store(v));
    });
  }

  /// Kết quả time-preview của một khoảng; `loaded == false` khi đang tải.
  ({bool loaded, Map<String, dynamic>? value}) _preview(String typeId, DateTime from, DateTime to) {
    final key = 'p|$typeId|${from.toIso8601String()}|${to.toIso8601String()}';
    _fetch<Map<String, dynamic>?>(
      key,
      () => _source.timePreview(employeeId: _employeeId, leaveTypeId: typeId, fromAt: from, toAt: to),
      (v) => _previews[key] = v,
    );
    return (loaded: _previews.containsKey(key), value: _previews[key]);
  }

  /// Phần quỹ của đơn cũ; `known == false` khi chưa / không tính được số ngày của đơn cũ.
  ({OwnLeaveFund? own, bool known, bool waiting}) _own() {
    final o = widget.original;
    if (o == null || o.leaveTypeId.isEmpty) return (own: null, known: true, waiting: false);
    final type = widget.leaveType;
    // Loại nghỉ khác loại cũ: quỹ đang xem không chứa đơn cũ, không cần số ngày cũ.
    if (type == null || type.id != o.leaveTypeId) return (own: null, known: true, waiting: false);
    final from = o.fromAt;
    final to = o.toAt;
    final deducted = o.deducted ?? (widget.originalLeaveType == null || deductsAnnualFund(widget.originalLeaveType!));
    OwnLeaveFund make(Map<int, double> byYear) =>
        OwnLeaveFund(leaveTypeId: o.leaveTypeId, approved: o.approved, deducted: deducted, daysByYear: byYear);
    if (from == null) return (own: null, known: false, waiting: false);
    if (o.days != null && (to == null || to.year == from.year)) {
      return (own: make({from.year: o.days!}), known: true, waiting: false);
    }
    if (to == null) return (own: null, known: false, waiting: false);
    // Đơn cũ vắt qua hai năm hoặc thiếu số ngày đã lưu: tính lại theo ca để chia theo năm.
    final p = _preview(o.leaveTypeId, from, to);
    if (!p.loaded) return (own: null, known: false, waiting: true);
    final byYear = daysByYearFromTimePreview(p.value);
    if (byYear == null) return (own: null, known: false, waiting: false);
    return (own: make(byYear), known: true, waiting: false);
  }

  void _report(String? problem) {
    if (problem == _reported) return;
    _reported = problem;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onProblemChanged?.call(problem);
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_employeeId.isEmpty && !_askedSelf) {
      _askedSelf = true;
      _source.selfEmployeeId().then((id) {
        if (mounted && id != null && id.isNotEmpty) setState(() => _employeeId = id);
      }).catchError((_) {});
    }
    final type = widget.leaveType;
    final from = widget.fromAt;
    final to = widget.toAt;
    if (_employeeId.isEmpty || type == null || from == null || to == null) {
      _report(null);
      return const SizedBox.shrink();
    }

    // Loại nghỉ không có quỹ (không trừ phép năm, không phải nghỉ bù của doanh nghiệp): không hiện gì.
    final annual = deductsAnnualFund(type);
    final date = _ymd(from);
    var compLoaded = true;
    if (!annual) {
      _fetch<Map<String, dynamic>?>('c|$date', () => _source.compOff(_employeeId, date), (v) => _compOff[date] = v);
      compLoaded = _compOff.containsKey(date);
      if (compLoaded ? !isManagedCompOffType(_compOff[date], type.id) : !type.isCompOff) {
        _report(null);
        return const SizedBox.shrink();
      }
    }
    final label = annual ? 'Quỹ phép năm' : 'Quỹ nghỉ bù';

    final preview = _preview(type.id, from, to);
    final own = _own();
    if (!preview.loaded || !compLoaded || own.waiting) {
      // Chưa có số ngày của khoảng mới: chờ, không báo chặn (máy chủ vẫn kiểm khi gửi).
      _report(null);
      return LeaveFundSummary(previews: const [], loading: true, loadingLabel: label);
    }
    final requestedByYear = daysByYearFromTimePreview(preview.value) ?? const <int, double>{};
    final previews = <LeaveFundPreview>[];
    var loading = false;
    if (annual) {
      final years = requestedByYear.isEmpty ? <int>[from.year] : (requestedByYear.keys.toList()..sort());
      for (final year in years) {
        _fetch<List<Map<String, dynamic>>>(
          'b|$year',
          () => _source.balances(_employeeId, year),
          (v) => _balances[year] = v ?? const [],
        );
        if (!_balances.containsKey(year)) loading = true;
      }
      previews.addAll(annualEditFundPreviews(
        type: type,
        years: years,
        requestedByYear: requestedByYear,
        balancesByYear: _balances,
        own: own.own,
        ownKnown: own.known,
      ));
    } else {
      final total = requestedByYear.values.fold<double>(0, (a, b) => a + b);
      final p = compOffEditFundPreview(
        availability: _compOff[date],
        leaveTypeId: type.id,
        rangeDays: [total],
        own: own.own,
        ownKnown: own.known,
      );
      if (p != null) previews.add(p);
    }
    _report(previews.where((p) => p.blocked).firstOrNull?.problem);
    return LeaveFundSummary(previews: previews, loading: loading && previews.isEmpty, loadingLabel: label);
  }
}
