import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import '../../../data/models/hrm_models.dart';
import '../../../data/services/hrm_service.dart';
import '../../../absence/domain/absence_logic.dart';
import '../../../absence/domain/absence_models.dart';
import '../../../absence/presentation/absence_day_section.dart';
import '../../../absence/presentation/absence_request_sheet.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../widgets/hrm_unit_filter.dart';
import 'hrm_attendance_data_tab.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
part 'hrm_timesheet_summary_view_board.dart';
part 'hrm_timesheet_summary_view_modals.dart';
part 'hrm_timesheet_summary_view_export.dart';

/// Bảng chấm công tổng hợp & Ma trận công (Timesheet Matrix - 1:1 Web Pixel-Perfect)
class HrmTimesheetSummaryView extends StatefulWidget {
  final HrmAttendanceService attendanceService;
  final List<HrmEmployeeItem> employees;
  final HrmTimesheetBoard? initialBoard;
  final VoidCallback? onRefreshData;

  const HrmTimesheetSummaryView({
    super.key,
    required this.attendanceService,
    required this.employees,
    this.initialBoard,
    this.onRefreshData,
  });

  @override
  State<HrmTimesheetSummaryView> createState() => _HrmTimesheetSummaryViewState();
}

class _HrmTimesheetSummaryViewState extends State<HrmTimesheetSummaryView> {
  HrmAttendanceService get _attendanceService => widget.attendanceService;

  String _timesheetMonthKey = '${DateTime.now().year}-${DateTime.now().month.toString().padLeft(2, '0')}';
  String _timesheetSearchQuery = '';
  String _timesheetFilterTab = 'ALL';

  /// Đơn vị đang lọc (null: tất cả), theo `departmentName` của bảng công.
  String? _timesheetUnitFilter;

  /// Quyền xem rộng của bảng công: có một trong các quyền này (hoặc phạm vi xem theo nhánh) thì hiện ô lọc Đơn vị.
  static const List<String> _timesheetWideViewActions = ['hrm.timesheet.read', 'hrm.attendance.read'];
  int _timesheetCurrentPage = 1;
  final int _timesheetPageSize = 10;
  int _timesheetSubTab = 0; // 0: Bảng công, 1: Dữ liệu chấm công
  final Set<String> _selectedTimesheetEmpIds = {};
  HrmTimesheetBoard? _enterpriseTimesheetBoard;
  bool _isLoadingTimesheetBoard = false;
  bool _isCalculatingTimesheet = false;
  String _timesheetPeriodState = 'OPEN'; // 'OPEN' | 'REQUESTS_CLOSED' | 'LOCKED'

  /// Người xem được tạo đơn vắng mặt hộ cho nhân viên (`/request-proxy/capabilities` có `absence`).
  bool _canCreateAbsenceForOthers = false;

  @override
  void initState() {
    super.initState();
    _enterpriseTimesheetBoard = widget.initialBoard;
    if (_enterpriseTimesheetBoard != null && _enterpriseTimesheetBoard!.month.state.isNotEmpty) {
      _timesheetPeriodState = _enterpriseTimesheetBoard!.month.state;
    }
    if (_enterpriseTimesheetBoard == null) {
      _refreshTimesheetBoard();
    }
    _loadAbsenceProxyCapability();
  }

  Future<void> _loadAbsenceProxyCapability() async {
    try {
      final kinds = await HrmService().getRequestProxyCapabilities();
      if (mounted && kinds.contains('absence')) setState(() => _canCreateAbsenceForOthers = true);
    } catch (_) {
      // Không biết quyền: không hiện nút tạo hộ.
    }
  }

  /// Nút "Tạo đơn vắng mặt" ở ngày của nhân viên khác: đơn tạo hộ (cần lý do tạo hộ), gửi xong nạp lại bảng công.
  Future<void> _createAbsenceFor(HrmBoardEmployee emp, String dateStr, AbsenceSuggestion suggestion) async {
    final created = await showAbsenceRequestSheet(
      context,
      preset: AbsencePreset.fromSuggestion(dateStr, suggestion),
      proxy: AbsenceProxyTarget(
        employeeId: emp.employeeId,
        employeeName: emp.employeeName,
        employeeCode: emp.employeeCode,
      ),
    );
    if (created == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('hrm_absence.created'.tr())));
    _shiftTimesheetMonth(0);
  }

  @override
  Widget build(BuildContext context) {
    return _buildTimesheetSummaryView();
  }

  String _getEmployeeInitials(String name) {
    if (name.trim().isEmpty) return 'NV';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length.clamp(1, 2)).toUpperCase();
    }
    return '${parts[0][0]}${parts[parts.length - 1][0]}'.toUpperCase();
  }

  // 5. BẢNG CÔNG TỔNG HỢP (TIMESHEET MATRIX - PIXEL-PERFECT SYNC WITH WEB)
  // ==========================================

  Future<void> _shiftTimesheetMonth(int delta) async {
    final parts = _timesheetMonthKey.split('-');
    int y = int.tryParse(parts[0]) ?? 2026;
    int m = int.tryParse(parts[1]) ?? 10;
    m += delta;
    if (m < 1) {
      m = 12;
      y -= 1;
    } else if (m > 12) {
      m = 1;
      y += 1;
    }
    final nextKey = '$y-${m.toString().padLeft(2, '0')}';
    setState(() {
      _timesheetMonthKey = nextKey;
      _timesheetCurrentPage = 1;
      _isLoadingTimesheetBoard = true;
    });
    try {
      final board = await _attendanceService.getTimesheetBoard(month: nextKey, self: false, page: 1, pageSize: 100);
      if (mounted) {
        setState(() {
          _enterpriseTimesheetBoard = board;
          if (board != null && board.month.state.isNotEmpty) {
            _timesheetPeriodState = board.month.state;
          }
          _isLoadingTimesheetBoard = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingTimesheetBoard = false);
    }
  }

  Future<void> _refreshTimesheetBoard() async {
    setState(() => _isLoadingTimesheetBoard = true);
    try {
      final board = await _attendanceService.getTimesheetBoard(
        month: _timesheetMonthKey,
        self: false,
        page: 1,
        pageSize: 100,
      );
      if (mounted) {
        setState(() {
          _enterpriseTimesheetBoard = board;
          if (board != null && board.month.state.isNotEmpty) {
            _timesheetPeriodState = board.month.state;
          }
          _isLoadingTimesheetBoard = false;
        });
      }
    } catch (e) {
      debugPrint('[HrmHubScreen] _refreshTimesheetBoard error: $e');
      if (mounted) setState(() => _isLoadingTimesheetBoard = false);
    }
  }

  String get _timesheetMonthLabel {
    final parts = _timesheetMonthKey.split('-');
    if (parts.length == 2) {
      return 'hrm_ops.timesheet.month_label'.tr(args: {'month': parts[1], 'year': parts[0]});
    }
    return _timesheetMonthKey;
  }

  int get _daysInSelectedMonth {
    final parts = _timesheetMonthKey.split('-');
    final y = int.tryParse(parts[0]) ?? 2026;
    final m = int.tryParse(parts[1]) ?? 10;
    return DateTime(y, m + 1, 0).day;
  }

  String _getDayWeekdayLabel(int day) {
    final parts = _timesheetMonthKey.split('-');
    final y = int.tryParse(parts[0]) ?? 2026;
    final m = int.tryParse(parts[1]) ?? 10;
    final dt = DateTime(y, m, day);
    switch (dt.weekday) {
      case DateTime.monday:
        return 'hrm_ops.timesheet.wd.mon'.tr();
      case DateTime.tuesday:
        return 'hrm_ops.timesheet.wd.tue'.tr();
      case DateTime.wednesday:
        return 'hrm_ops.timesheet.wd.wed'.tr();
      case DateTime.thursday:
        return 'hrm_ops.timesheet.wd.thu'.tr();
      case DateTime.friday:
        return 'hrm_ops.timesheet.wd.fri'.tr();
      case DateTime.saturday:
        return 'hrm_ops.timesheet.wd.sat'.tr();
      case DateTime.sunday:
        return 'hrm_ops.timesheet.wd.sun'.tr();
      default:
        return '';
    }
  }

  Color _getTimesheetAvatarBgColor(String code) {
    switch (code) {
      case 'NV001':
        return WebPalette.info100Xe0f2fe; // sky 100
      case 'NV002':
        return WebPalette.success50Xdcfce7; // emerald 100
      case 'NV003':
        return const Color(0xFFF3E8FF); // purple 100
      case 'NV004':
        return const Color(0xFFFCE7F3); // pink 100
      case 'NV005':
        return WebPalette.neutral100Xeff6ff; // blue 100
      case 'NV006':
        return WebPalette.primary100Xfef3c7; // amber 100
      case 'NV007':
        return WebPalette.info50Xede9fe; // violet 100
      case 'NV008':
        return WebPalette.success100Xccfbf1; // teal 100
      case 'NV009':
        return const Color(0xFFFAE8FF); // fuchsia 100
      case 'NV010':
        return WebPalette.danger50Xffe4e6; // rose 100
      default:
        const bgs = [
          WebPalette.info100Xe0f2fe,
          WebPalette.success50Xdcfce7,
          Color(0xFFF3E8FF),
          Color(0xFFFCE7F3),
          WebPalette.neutral100Xeff6ff,
          WebPalette.primary100Xfef3c7,
        ];
        int hash = code.hashCode.abs();
        return bgs[hash % bgs.length];
    }
  }

  Color _getTimesheetAvatarTextColor(String code) {
    switch (code) {
      case 'NV001':
        return WebPalette.info700X0284c7; // sky 600
      case 'NV002':
        return WebPalette.success600X059669; // emerald 600
      case 'NV003':
        return const Color(0xFF7C3AED); // purple 600
      case 'NV004':
        return const Color(0xFFDB2777); // pink 600
      case 'NV005':
        return WebPalette.info500; // blue 600
      case 'NV006':
        return WebPalette.warning600Xd97706; // amber 600
      case 'NV007':
        return const Color(0xFF6D28D9); // violet 600
      case 'NV008':
        return WebPalette.info800X0d9488; // teal 600
      case 'NV009':
        return const Color(0xFFC026D3); // fuchsia 600
      case 'NV010':
        return WebPalette.danger500Xe11d48; // rose 600
      default:
        const fgs = [
          WebPalette.info700X0284c7,
          WebPalette.success600X059669,
          Color(0xFF7C3AED),
          Color(0xFFDB2777),
          WebPalette.info500,
          WebPalette.warning600Xd97706,
        ];
        int hash = code.hashCode.abs();
        return fgs[hash % fgs.length];
    }
  }

  List<HrmBoardEmployee> get _allTimesheetEmployees {
    return _enterpriseTimesheetBoard?.employees ?? const [];
  }

  List<String> get _timesheetUnitOptions => hrmUnitOptions(_allTimesheetEmployees.map((e) => e.departmentName));

  /// Nhân viên trong đơn vị đang lọc (các thẻ đếm và danh sách cùng tính trên tập này).
  List<HrmBoardEmployee> get _effectiveTimesheetEmployees {
    final all = _allTimesheetEmployees;
    if (_timesheetUnitFilter == null) return all;
    return all.where((e) => hrmMatchesUnit(e.departmentName, _timesheetUnitFilter)).toList();
  }

  List<HrmBoardEmployee> get _filteredTimesheetEmployees {
    var list = _effectiveTimesheetEmployees;
    if (_timesheetSearchQuery.trim().isNotEmpty) {
      final q = _timesheetSearchQuery.toLowerCase();
      list = list
          .where(
            (e) =>
                e.employeeName.toLowerCase().contains(q) ||
                e.employeeCode.toLowerCase().contains(q) ||
                (e.departmentName?.toLowerCase().contains(q) ?? false),
          )
          .toList();
    }
    switch (_timesheetFilterTab) {
      case 'LATE_EARLY':
        return list.where((e) => (e.totals.lateDays + e.totals.earlyLeaveDays) > 0).toList();
      case 'ABNORMAL':
        return list.where((e) => e.totals.abnormalDays > 0).toList();
      case 'ABSENT':
        return list.where((e) => e.totals.absentDays > 0).toList();
      case 'PENDING':
        return list.where((e) => e.days.values.any((d) => d.requests.any((r) => r.status == 'PENDING'))).toList();
      default:
        return list;
    }
  }

  int _countTimesheetFilter(String key) {
    final list = _effectiveTimesheetEmployees;
    switch (key) {
      case 'LATE_EARLY':
        return list.where((e) => (e.totals.lateDays + e.totals.earlyLeaveDays) > 0).length;
      case 'ABNORMAL':
        return list.where((e) => e.totals.abnormalDays > 0).length;
      case 'ABSENT':
        return list.where((e) => e.totals.absentDays > 0).length;
      case 'PENDING':
        return list.where((e) => e.days.values.any((d) => d.requests.any((r) => r.status == 'PENDING'))).length;
      default:
        return list.length;
    }
  }

  List<HrmBoardEmployee> get _pagedTimesheetEmployees {
    final all = _filteredTimesheetEmployees;
    final start = (_timesheetCurrentPage - 1) * _timesheetPageSize;
    if (start >= all.length) return [];
    final end = (start + _timesheetPageSize).clamp(0, all.length);
    return all.sublist(start, end);
  }

  int get _timesheetTotalPages {
    final total = _filteredTimesheetEmployees.length;
    if (total == 0) return 1;
    return (total / _timesheetPageSize).ceil();
  }

  void _rebuild(VoidCallback fn) => setState(fn);
}
