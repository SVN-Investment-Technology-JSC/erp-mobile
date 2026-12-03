import 'package:flutter/material.dart';
import '../../../models/hrm_attendance_models.dart';
import '../../../core/i18n/app_i18n.dart';
import 'attendance_monthly_requests_tab.dart';

String _formatTime(String? isoString) {
  if (isoString == null || isoString.isEmpty) return '--:--';
  final dt = DateTime.tryParse(isoString);
  if (dt != null) {
    final local = (dt.isUtc || isoString.endsWith('Z')) ? dt.toLocal() : dt;
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(isoString);
  if (match != null) {
    final h = match.group(1)!.padLeft(2, '0');
    final m = match.group(2)!;
    return '$h:$m';
  }
  return '--:--';
}

String _formatDate(String isoString) {
  final dt = DateTime.tryParse(isoString);
  if (dt == null) return isoString;
  final local = dt.toLocal();
  return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
}

class AttendanceHistoryView extends StatefulWidget {
  final List<AttendanceRecord> history;
  final HrmTimesheetBoard? timesheetBoard;
  final bool isLoadingTimesheet;
  final String selectedMonth;
  final List<String> availableMonths;
  final Function(String month) onMonthChanged;
  final VoidCallback onRefreshTimesheet;
  final Function(int day, String dateStr, AttendanceRecord? record, TimesheetCell? boardCell, String weekdayStr) onDaySelected;
  final Function(AttendanceRecord item) onExplainItem;

  const AttendanceHistoryView({
    super.key,
    required this.history,
    required this.timesheetBoard,
    required this.isLoadingTimesheet,
    required this.selectedMonth,
    required this.availableMonths,
    required this.onMonthChanged,
    required this.onRefreshTimesheet,
    required this.onDaySelected,
    required this.onExplainItem,
  });

  @override
  State<AttendanceHistoryView> createState() => _AttendanceHistoryViewState();
}

class _AttendanceHistoryViewState extends State<AttendanceHistoryView> {
  int _historyViewMode = 0;
  int _matrixSubTab = 0;
  String _historyFilter = 'ALL';
  final ScrollController _matrixScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToToday();
  }

  @override
  void didUpdateWidget(covariant AttendanceHistoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedMonth != widget.selectedMonth ||
        oldWidget.timesheetBoard != widget.timesheetBoard) {
      _scrollToToday();
    }
  }

  @override
  void dispose() {
    _matrixScrollController.dispose();
    super.dispose();
  }

  void _scrollToToday({bool animated = true, int retryCount = 0}) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (!_matrixScrollController.hasClients) {
        if (retryCount < 6) {
          Future.delayed(const Duration(milliseconds: 60), () {
            if (mounted) _scrollToToday(animated: animated, retryCount: retryCount + 1);
          });
        }
        return;
      }

      final parts = widget.selectedMonth.split('/');
      final year = int.tryParse(parts.length > 1 ? parts[1].trim() : '${DateTime.now().year}') ?? DateTime.now().year;
      final monthStr = parts[0].replaceAll(RegExp(r'[^0-9]'), '');
      final month = int.tryParse(monthStr) ?? DateTime.now().month;

      final now = DateTime.now();
      // Only auto-scroll to today if selected month is current month
      if (year == now.year && month == now.month) {
        final today = now.day;
        const columnWidth = 44.0;
        final screenWidth = MediaQuery.of(context).size.width;
        final viewportWidth = screenWidth - 30.0; // padding 14*2 + border 2

        // Center today in the viewport
        double targetOffset = ((today - 1) * columnWidth + (columnWidth / 2)) - (viewportWidth / 2);
        final maxScroll = _matrixScrollController.position.maxScrollExtent;
        targetOffset = targetOffset.clamp(0.0, maxScroll);

        if (animated && (_matrixScrollController.offset - targetOffset).abs() > 4) {
          _matrixScrollController.animateTo(
            targetOffset,
            duration: const Duration(milliseconds: 350),
            curve: Curves.easeOutCubic,
          );
        } else if (!animated) {
          _matrixScrollController.jumpTo(targetOffset);
        }
      }
    });
  }

  String get _selectedMonthPrefix {
    final nums = RegExp(r'\d+').allMatches(widget.selectedMonth).map((m) => m.group(0)!).toList();
    if (nums.length >= 2) {
      final month = nums[0].padLeft(2, '0');
      final year = nums[1].length == 2 ? '20${nums[1]}' : nums[1];
      return '$year-$month';
    }
    final now = DateTime.now();
    return '${now.year}-${now.month.toString().padLeft(2, '0')}';
  }

  bool _matchesSelectedMonth(AttendanceRecord r) {
    final prefix = _selectedMonthPrefix;
    final wd = r.workDate.trim();
    if (wd.length >= 7) {
      return wd.startsWith(prefix);
    }
    final checkIn = r.firstCheckInAt;
    if (checkIn != null && checkIn.isNotEmpty) {
      final dt = DateTime.tryParse(checkIn);
      if (dt != null) {
        final vn = (dt.isUtc || checkIn.endsWith('Z')) ? dt.toLocal() : dt;
        final ym = '${vn.year}-${vn.month.toString().padLeft(2, '0')}';
        return ym == prefix;
      }
    }
    return false;
  }

  List<AttendanceRecord> get _filteredHistory {
    final monthRecords = widget.history.where(_matchesSelectedMonth);
    if (_historyFilter == 'ALL') return monthRecords.toList();
    return monthRecords.where((r) => r.status == _historyFilter).toList();
  }

  @override
  Widget build(BuildContext context) {
    return _buildHistoryTab();
  }
  Widget _buildHistoryTab() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header Card: Bảng chấm công ma trận cá nhân theo tháng
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Header Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.grid_view_rounded, size: 20, color: Color(0xFF4F46E5)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'attendance.history.title'.tr(),
                            style: TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'attendance.history.subtitle'.tr(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: Color(0xFF64748B),
                              height: 1.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Refresh Button
                    InkWell(
                      onTap: widget.isLoadingTimesheet ? null : widget.onRefreshTimesheet,
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: widget.isLoadingTimesheet
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF4F46E5)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // Controls: Mode Switcher (Công | Nhật ký) & Month Picker (cùng chiều cao 38px, không cắt chữ)
                Row(
                  children: [
                    // Mode Switcher (Công vs Nhật ký)
                    Expanded(
                      flex: 11,
                      child: Container(
                        height: 38,
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFE2E8F0)),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () {
                                  setState(() => _historyViewMode = 0);
                                  _scrollToToday();
                                },
                                borderRadius: BorderRadius.circular(7),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _historyViewMode == 0 ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: _historyViewMode == 0
                                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.grid_view_rounded,
                                        size: 13,
                                        color: _historyViewMode == 0 ? const Color(0xFF4F46E5) : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          'attendance.history.mode_matrix'.tr(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: _historyViewMode == 0 ? FontWeight.w700 : FontWeight.w500,
                                            color: _historyViewMode == 0 ? const Color(0xFF4F46E5) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setState(() => _historyViewMode = 1),
                                borderRadius: BorderRadius.circular(7),
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 150),
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: _historyViewMode == 1 ? Colors.white : Colors.transparent,
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: _historyViewMode == 1
                                        ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 4, offset: const Offset(0, 1))]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.history_rounded,
                                        size: 13.5,
                                        color: _historyViewMode == 1 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: Text(
                                          'attendance.history.mode_logs'.tr(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: _historyViewMode == 1 ? FontWeight.w700 : FontWeight.w500,
                                            color: _historyViewMode == 1 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),

                    // Month Picker Dropdown (rộng đủ hiển thị trọn vẹn "Tháng 12/2026")
                    Expanded(
                      flex: 10,
                      child: Container(
                        height: 38,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFCBD5E1)),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: widget.selectedMonth,
                            isExpanded: true,
                            isDense: true,
                            menuMaxHeight: 280,
                            borderRadius: BorderRadius.circular(10),
                            icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 17, color: Color(0xFF64748B)),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                            items: widget.availableMonths.map((m) {
                              return DropdownMenuItem(
                                value: m,
                                child: Row(
                                  children: [
                                    const Icon(Icons.calendar_today_outlined, size: 12, color: Color(0xFF64748B)),
                                    const SizedBox(width: 5),
                                    Expanded(
                                      child: Text(
                                        'attendance.history.month_label'.tr(args: {'value': m}),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                            onChanged: (val) {
                              if (val != null) {
                                widget.onMonthChanged(val);
                              }
                            },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 2. Body based on View Mode
          if (_historyViewMode == 0)
            _buildMatrixViewMode()
          else
            _buildLogsViewMode(),
        ],
      ),
    );
  }

  // ==========================================
  // MODE 0: BẢNG CÔNG MA TRẬN VIEW
  // ==========================================
  Widget _buildMatrixViewMode() {
    // Parse Year and Month from widget.selectedMonth (e.g. "Tháng 10/2026")
    final parts = widget.selectedMonth.split('/');
    final year = int.tryParse(parts.length > 1 ? parts[1].trim() : '2026') ?? 2026;
    final monthStr = parts[0].replaceAll(RegExp(r'[^0-9]'), '');
    final month = int.tryParse(monthStr) ?? 10;
    final daysInMonth = DateUtils.getDaysInMonth(year, month);

    // Map existing history records by date "YYYY-MM-DD"
    final monthPrefix = '$year-${month.toString().padLeft(2, '0')}';
    final Map<int, AttendanceRecord> dayRecordMap = {};
    for (var r in widget.history) {
      if (r.workDate.startsWith(monthPrefix)) {
        final d = int.tryParse(r.workDate.substring(8, 10));
        if (d != null) {
          dayRecordMap[d] = r;
        }
      }
    }

    final MonthlyTimesheetRow? myRow = widget.timesheetBoard?.myEmployee != null
        ? MonthlyTimesheetRow.fromBoardEmployee(widget.timesheetBoard!.myEmployee!, widget.timesheetBoard!.myEmployee?.standard)
        : null;
    final Map<int, TimesheetCell> boardCellMap = myRow?.cells ?? {};
    final monthRequests = extractMonthRequests(widget.timesheetBoard?.myEmployee);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (widget.isLoadingTimesheet)
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: LinearProgressIndicator(
              minHeight: 3,
              backgroundColor: Color(0xFFEEF2FF),
              valueColor: AlwaysStoppedAnimation<Color>(Color(0xFF4F46E5)),
            ),
          ),

        // Sub-tabs: [Bảng chấm công] vs [Chi tiết bảng chấm công]
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(width: 1.5, color: Color(0xFFE2E8F0))),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    setState(() => _matrixSubTab = 0);
                    _scrollToToday();
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _matrixSubTab == 0 ? const Color(0xFFDC2626) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.calendar_month_outlined,
                          size: 15,
                          color: _matrixSubTab == 0 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'attendance.history.subtab_table'.tr(),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _matrixSubTab == 0 ? FontWeight.bold : FontWeight.w500,
                            color: _matrixSubTab == 0 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => setState(() => _matrixSubTab = 1),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _matrixSubTab == 1 ? const Color(0xFFDC2626) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.description_outlined,
                          size: 15,
                          color: _matrixSubTab == 1 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'attendance.history.subtab_detail'.tr(),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _matrixSubTab == 1 ? FontWeight.bold : FontWeight.w500,
                            color: _matrixSubTab == 1 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                InkWell(
                  onTap: () => setState(() => _matrixSubTab = 2),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: _matrixSubTab == 2 ? const Color(0xFFDC2626) : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.assignment_outlined,
                          size: 15,
                          color: _matrixSubTab == 2 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Đơn từ trong tháng (${monthRequests.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _matrixSubTab == 2 ? FontWeight.bold : FontWeight.w500,
                            color: _matrixSubTab == 2 ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Text(
                  widget.timesheetBoard?.month != null
                      ? 'attendance.history.period'.tr(args: {'month': widget.timesheetBoard!.month.month})
                      : 'attendance.history.showing_one'.tr(),
                  style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (_matrixSubTab == 0) ...[
          // Sub-Tab 0: Interactive Scrollable Matrix Table
          _buildMatrixTable(year, month, daysInMonth, dayRecordMap, myRow, boardCellMap),
          const SizedBox(height: 14),

          // Legend Box
          _buildMatrixLegend(),
        ] else if (_matrixSubTab == 1) ...[
          // Sub-Tab 1: Monthly Detailed KPI Breakdown
          _buildMatrixDetailBreakdown(year, month, daysInMonth, dayRecordMap, myRow, boardCellMap),
        ] else ...[
          // Sub-Tab 2: Đơn từ trong tháng (1:1 Web MonthRequestsPanel)
          AttendanceMonthlyRequestsTab(
            requests: monthRequests,
            onSelectDate: (isoDate) {
              final parts = isoDate.split('-');
              final day = parts.length == 3 ? (int.tryParse(parts[2]) ?? 1) : 1;
              final dt = DateTime(year, month, day);
              const weekdays = ['CN', 'T2', 'T3', 'T4', 'T5', 'T6', 'T7'];
              final wd = weekdays[dt.weekday % 7];
              final formatted = '${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')}/$year';
              widget.onDaySelected(day, formatted, dayRecordMap[day], boardCellMap[day], wd);
            },
          ),
        ],
      ],
    );
  }

  // Matrix Table Component
  Widget _buildMatrixTable(
    int year,
    int month,
    int daysInMonth,
    Map<int, AttendanceRecord> dayRecordMap,
    MonthlyTimesheetRow? myRow,
    Map<int, TimesheetCell> boardCellMap,
  ) {
    final weekdaysShort = ['attendance.weekday_short.mon'.tr(), 'attendance.weekday_short.tue'.tr(), 'attendance.weekday_short.wed'.tr(), 'attendance.weekday_short.thu'.tr(), 'attendance.weekday_short.fri'.tr(), 'attendance.weekday_short.sat'.tr(), 'attendance.weekday_short.sun'.tr()];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Employee Info Header Row (Mobile Compact Card)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF8FAFC),
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
              border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF0F172A),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    'attendance.history.row_number'.tr(args: {'n': 1}),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
                if (myRow?.employeeCode.isNotEmpty == true) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEEF2FF),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      myRow!.employeeCode,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF4F46E5)),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        myRow?.employeeName.isNotEmpty == true ? myRow!.employeeName : 'attendance.history.my_history'.tr(),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        myRow != null && (myRow.departmentName.isNotEmpty || myRow.positionName.isNotEmpty)
                            ? '${myRow.departmentName.isNotEmpty ? myRow.departmentName : 'attendance.history.default_department'.tr()} • ${myRow.positionName.isNotEmpty ? myRow.positionName : 'attendance.history.default_position'.tr()}'
                            : '${'attendance.history.default_department'.tr()} • ${'attendance.history.default_position'.tr()}',
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Horizontal Scrollable Calendar Matrix
          SingleChildScrollView(
            controller: _matrixScrollController,
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Day of Week Header Row (T2, T3, T4, T5, T6, T7, CN)
                Row(
                  children: List.generate(daysInMonth, (index) {
                    final day = index + 1;
                    final dt = DateTime(year, month, day);
                    final weekday = dt.weekday; // 1=Mon, 7=Sun
                    final isSunday = weekday == 7;
                    final isSaturday = weekday == 6;

                    return Container(
                      width: 44,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isSunday ? const Color(0xFFFEF2F2) : (isSaturday ? const Color(0xFFF1F5F9) : const Color(0xFFF8FAFC)),
                        border: Border(
                          right: const BorderSide(color: Color(0xFFE2E8F0)),
                          bottom: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: Text(
                        weekdaysShort[weekday - 1],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isSunday ? const Color(0xFFDC2626) : const Color(0xFF475569),
                        ),
                      ),
                    );
                  }),
                ),

                // Day Number Header Row (01, 02, 03... 31)
                Row(
                  children: List.generate(daysInMonth, (index) {
                    final day = index + 1;
                    final dt = DateTime(year, month, day);
                    final isSunday = dt.weekday == 7;
                    final isToday = day == DateTime.now().day && month == DateTime.now().month && year == DateTime.now().year;

                    return Container(
                      width: 44,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isToday
                            ? const Color(0xFFEFF6FF)
                            : (isSunday ? const Color(0xFFFEF2F2) : const Color(0xFFFFFFFF)),
                        border: Border(
                          right: const BorderSide(color: Color(0xFFE2E8F0)),
                          bottom: const BorderSide(color: Color(0xFFE2E8F0)),
                        ),
                      ),
                      child: Text(
                        day.toString().padLeft(2, '0'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
                          color: isToday ? const Color(0xFF2563EB) : (isSunday ? const Color(0xFFDC2626) : const Color(0xFF334155)),
                        ),
                      ),
                    );
                  }),
                ),

                // Data Cells Row (CC, Trễ, BT, P, KL, -)
                Row(
                  children: List.generate(daysInMonth, (index) {
                    final day = index + 1;
                    final dt = DateTime(year, month, day);
                    final isSunday = dt.weekday == 7;
                    final record = dayRecordMap[day];
                    final boardCell = boardCellMap[day];
                    final dateStr = '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                    final weekdayStr = weekdaysShort[dt.weekday - 1];

                    return InkWell(
                      onTap: () => widget.onDaySelected(day, dateStr, record, boardCell, weekdayStr),
                      child: Container(
                        width: 44,
                        height: 52,
                        decoration: BoxDecoration(
                          color: isSunday ? const Color(0xFFFFF7ED).withValues(alpha: 0.3) : Colors.white,
                          border: const Border(
                            right: BorderSide(color: Color(0xFFE2E8F0)),
                          ),
                        ),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            _buildMatrixCellBadgeForBoard(boardCell, record),
                            if (boardCell?.rawBoardDay?.requests.any((r) => r.status == 'PENDING') ?? false)
                              Positioned(
                                top: 6,
                                right: 5,
                                child: Container(
                                  width: 6,
                                  height: 6,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFEF4444),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _fmtWorkUnits(double v) {
    final r = (v * 100).round() / 100.0;
    if (r == r.truncateToDouble()) return '${r.toInt()}';
    return r.toString().replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
  }

  // Matrix Cell Badge Helper for TimesheetCell or fallback to AttendanceRecord
  Widget _buildMatrixCellBadgeForBoard(TimesheetCell? cell, AttendanceRecord? record) {
    if (cell != null) {
      final rawDay = cell.rawBoardDay;
      final kind = (rawDay?.kind ?? '').toUpperCase();
      final status = cell.status.toUpperCase();
      final isFutureOrNoSched = status == 'FUTURE' || status == 'NO_SCHEDULE';

      if (isFutureOrNoSched) {
        final remoteLabel = rawDay?.remoteBadgeLabel;
        if (remoteLabel != null) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFE0F2FE),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: const Color(0xFFBAE6FD)),
            ),
            child: Text(
              remoteLabel,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
            ),
          );
        }
        if (kind == 'HOLIDAY' || status == 'HOLIDAY') {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Text(
              'L',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
            ),
          );
        }
        if (cell.shiftCode.trim().isNotEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              cell.shiftCode.trim(),
              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
            ),
          );
        }
        if (kind == 'OFF') {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(
              color: const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              'attendance.matrix.code_off'.tr(),
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
            ),
          );
        }
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'attendance.matrix.code_none'.tr(),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
          ),
        );
      }

      if (status == 'HOLIDAY' || (kind == 'HOLIDAY' && cell.workUnits <= 0)) {
        final label = status == 'HOLIDAY' && cell.workUnits > 0 ? '${_fmtWorkUnits(cell.workUnits)}L' : 'L';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFA7F3D0)),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
          ),
        );
      }

      if (cell.isLeave) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF3E8FF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFDDD6FE)),
          ),
          child: Text(
            cell.shiftCode.isNotEmpty ? cell.shiftCode : 'attendance.matrix.code_leave'.tr(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
          ),
        );
      }
      final remoteLabel = rawDay?.remoteBadgeLabel;
      if (remoteLabel != null && !status.contains('TRIP') && status != 'HOLIDAY') {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFE0F2FE),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFBAE6FD)),
          ),
          child: Text(
            remoteLabel,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF0284C7)),
          ),
        );
      }
      if (cell.isAbnormal || status == 'ABSENT' || status == 'ABNORMAL') {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFEE2E2),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFFECACA)),
          ),
          child: Text(
            'attendance.matrix.code_abnormal'.tr(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
          ),
        );
      }
      if (cell.workUnits > 0 || (cell.firstIn != null && cell.firstIn!.isNotEmpty)) {
        final cap = (rawDay?.scheduledMinutes ?? 0) > 0 && (rawDay?.scheduledMinutes ?? 0) <= 270 ? 0.5 : 1.0;
        final isDeficitOrLate = cell.isLate || (cell.workUnits > 0 && cell.workUnits < cap - 0.005);
        final unitsText = cell.workUnits > 0 ? _fmtWorkUnits(cell.workUnits) : 'attendance.matrix.code_present'.tr();
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: isDeficitOrLate ? const Color(0xFFFEE2E2) : const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: isDeficitOrLate ? const Color(0xFFFECACA) : const Color(0xFFA7F3D0)),
          ),
          child: Text(
            unitsText,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: isDeficitOrLate ? const Color(0xFFDC2626) : const Color(0xFF059669),
            ),
          ),
        );
      }
      if (cell.isLate) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFFEF3C7),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFFDE68A)),
          ),
          child: Text(
            'attendance.matrix.code_late'.tr(),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
          ),
        );
      }
      if (status == 'OFF' || kind == 'OFF') {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            'attendance.matrix.code_off'.tr(),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
          ),
        );
      }
    }

    return _buildMatrixCellBadge(record);
  }

  // Matrix Cell Badge Helper
  Widget _buildMatrixCellBadge(AttendanceRecord? record) {
    if (record == null) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFF1F5F9),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'attendance.matrix.code_none'.tr(),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
        ),
      );
    }

    if (record.status == 'VALID') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFECFDF5),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFA7F3D0)),
        ),
        child: Text(
          'attendance.matrix.code_present'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF059669)),
        ),
      );
    } else if (record.status == 'LATE') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF3C7),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Text(
          'attendance.matrix.code_late'.tr(),
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
        ),
      );
    } else if (record.status == 'ABNORMAL' || record.status == 'ABSENT') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFFEE2E2),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Text(
          'attendance.matrix.code_abnormal'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFDC2626)),
        ),
      );
    } else if (record.status == 'APPROVED_CORRECTION') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFF3E8FF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: const Color(0xFFDDD6FE)),
        ),
        child: Text(
          'attendance.matrix.code_present'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
        ),
      );
    } else if (record.status == 'LEAVE') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFF3E8FF),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          'attendance.matrix.code_leave'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: const Color(0xFFF1F5F9),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'attendance.matrix.code_none'.tr(),
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF94A3B8)),
      ),
    );
  }

  // Legend Component (Matching Web Footer)
  Widget _buildMatrixLegend() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'attendance.history.legend_title'.tr(),
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF334155)),
              ),
              Text(
                'attendance.history.legend_period'.tr(args: {'month': widget.selectedMonth}),
                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildLegendChip('1', 'Công chuẩn', const Color(0xFFECFDF5), const Color(0xFF059669), const Color(0xFFA7F3D0)),
              _buildLegendChip('1P', 'Nghỉ có lương', const Color(0xFFECFDF5), const Color(0xFF059669), const Color(0xFFA7F3D0)),
              _buildLegendChip('1L', 'Ngày lễ', const Color(0xFFECFDF5), const Color(0xFF059669), const Color(0xFFA7F3D0)),
              _buildLegendChip('1CT', 'Công tác', const Color(0xFFECFDF5), const Color(0xFF059669), const Color(0xFFA7F3D0)),
              _buildLegendChip('0.49', 'Đi trễ / về sớm / thiếu công', const Color(0xFFFEE2E2), const Color(0xFFDC2626), const Color(0xFFFECACA)),
              _buildLegendChip('0', 'Thiếu dữ liệu chấm công', const Color(0xFFFEE2E2), const Color(0xFFDC2626), const Color(0xFFFECACA)),
              _buildLegendChip('ON', 'Làm việc từ xa cả ngày', const Color(0xFFE0F2FE), const Color(0xFF0284C7), const Color(0xFFBAE6FD)),
              _buildLegendChip('ON/2', 'Nửa ngày làm việc từ xa', const Color(0xFFE0F2FE), const Color(0xFF0284C7), const Color(0xFFBAE6FD)),
              _buildLegendChip('•', 'Có đơn chờ duyệt', const Color(0xFFFEF2F2), const Color(0xFFEF4444), const Color(0xFFFECACA)),
              _buildLegendChip('OFF', 'Ngày nghỉ', const Color(0xFFF1F5F9), const Color(0xFF475569), const Color(0xFFCBD5E1)),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLegendChip(String code, String label, Color bg, Color text, Color border) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(4),
            border: Border.all(color: border),
          ),
          child: Text(
            code,
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: text),
          ),
        ),
        const SizedBox(width: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
        ),
      ],
    );
  }

  // Sub-Tab 1: Monthly Detailed Breakdown Component
  Widget _buildMatrixDetailBreakdown(
    int year,
    int month,
    int daysInMonth,
    Map<int, AttendanceRecord> dayRecordMap,
    MonthlyTimesheetRow? myRow,
    Map<int, TimesheetCell> boardCellMap,
  ) {
    final summary = myRow?.summary;

    int validDays = 0;
    int lateDays = 0;
    int abnormalDays = 0;
    int totalLateMinutes = 0;

    for (var r in dayRecordMap.values) {
      if (r.status == 'VALID' || r.status == 'APPROVED_CORRECTION') validDays++;
      if (r.status == 'LATE') {
        lateDays++;
        totalLateMinutes += r.lateMinutes;
      }
      if (r.status == 'ABNORMAL') abnormalDays++;
    }

    final standardDays = summary?.standardWorkDays ?? 0.0;
    final actualWorkDays = summary?.actualWorkDays ?? (validDays + lateDays).toDouble();
    final lateCount = summary?.lateDays ?? lateDays;
    final lateMins = summary?.lateMinutes ?? totalLateMinutes;
    final earlyCount = summary?.earlyDays ?? 0;
    final earlyMins = summary?.earlyMinutes ?? 0;
    final leaveDays = summary?.leaveDays ?? 0.0;
    final absentCount = summary?.absentDays ?? 0;
    final otHours = summary?.otHours ?? 0.0;
    final abnormalCount = summary?.abnormalDays ?? abnormalDays;
    final tripCount = summary?.tripDays ?? 0;
    final unscheduledCount = summary?.unscheduledDays ?? 0;
    final rate = summary != null
        ? summary.completionRate.toStringAsFixed(1)
        : ((actualWorkDays / (standardDays > 0 ? standardDays : 1)) * 100).clamp(0, 100).toStringAsFixed(1);
    final rateDouble = double.tryParse(rate) ?? 0.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // KPI Summary Cards (100% Synced with Web MyKpiStrip)
        // Row 1: Tổng công thực tế & Đi trễ
        Row(
          children: [
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.total_actual'.tr(),
                value: actualWorkDays.toStringAsFixed(1),
                unit: '/ ${standardDays % 1 == 0 ? standardDays.toInt() : standardDays.toStringAsFixed(1)}',
                hint: summary?.standardHint ?? 'attendance.detail.standard_hint'.tr(),
                icon: Icons.calendar_today_rounded,
                iconColor: const Color(0xFF059669),
                iconBg: const Color(0xFFECFDF5),
                progress: rateDouble,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.late'.tr(),
                value: '$lateCount',
                unit: 'attendance.detail.unit_times'.tr(),
                hint: lateMins > 0 ? 'attendance.detail.minutes'.tr(args: {'count': lateMins}) : null,
                icon: Icons.access_time_rounded,
                iconColor: const Color(0xFFEA580C),
                iconBg: const Color(0xFFFFF7ED),
                isAlert: lateCount > 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Row 2: Về sớm & Nghỉ phép (P)
        Row(
          children: [
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.early'.tr(),
                value: '$earlyCount',
                unit: 'attendance.detail.unit_times'.tr(),
                hint: earlyMins > 0 ? 'attendance.detail.minutes'.tr(args: {'count': earlyMins}) : null,
                icon: Icons.history_rounded,
                iconColor: const Color(0xFF7C3AED),
                iconBg: const Color(0xFFF5F3FF),
                isAlert: earlyCount > 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.leave'.tr(),
                value: leaveDays % 1 == 0 ? '${leaveDays.toInt()}' : leaveDays.toStringAsFixed(1),
                unit: 'attendance.detail.unit_days'.tr(),
                icon: Icons.date_range_rounded,
                iconColor: const Color(0xFF2563EB),
                iconBg: const Color(0xFFEFF6FF),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),

        // Row 3: Nghỉ không phép (KP) & Tăng ca (TC)
        Row(
          children: [
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.absent'.tr(),
                value: '$absentCount',
                unit: 'attendance.detail.unit_days'.tr(),
                icon: Icons.alarm_off_rounded,
                iconColor: const Color(0xFFDC2626),
                iconBg: const Color(0xFFFEF2F2),
                isAlert: absentCount > 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.overtime'.tr(),
                value: otHours.toStringAsFixed(1),
                unit: 'attendance.detail.unit_hours'.tr(),
                hint: 'attendance.detail.approved'.tr(),
                icon: Icons.timer_outlined,
                iconColor: const Color(0xFF0284C7),
                iconBg: const Color(0xFFF0F9FF),
              ),
            ),
          ],
        ),

        // Extras Chips (Matching Web extras: Bất thường, Công tác, Chưa có ca)
        if (abnormalCount > 0 || tripCount > 0 || unscheduledCount > 0) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              if (abnormalCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFEF2F2),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFECACA)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'attendance.detail.abnormal_label'.tr(),
                        style: const TextStyle(fontSize: 11, color: Color(0xFFB91C1C), fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': abnormalCount}),
                        style: const TextStyle(fontSize: 11, color: Color(0xFFB91C1C), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              if (tripCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEEF2FF),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFC7D2FE)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'attendance.detail.trip_label'.tr(),
                        style: const TextStyle(fontSize: 11, color: Color(0xFF4338CA), fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': tripCount}),
                        style: const TextStyle(fontSize: 11, color: Color(0xFF4338CA), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              if (unscheduledCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFFBEB),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: const Color(0xFFFDE68A)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'attendance.detail.unscheduled_label'.tr(),
                        style: const TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': unscheduledCount}),
                        style: const TextStyle(fontSize: 11, color: Color(0xFFB45309), fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),

        // List of days with records (chỉ gồm ngày đã chấm công / có công thực tế / nghỉ phép đã duyệt, không đưa ngày tương lai hoặc đơn chưa duyệt)
        Builder(builder: (context) {
          final activeDays = <int>[];
          for (var index = 0; index < daysInMonth; index++) {
            final day = daysInMonth - index;
            final r = dayRecordMap[day];
            final cell = boardCellMap[day];
            final rawStatus = (cell?.status ?? '').toUpperCase();
            final isFuture = rawStatus == 'FUTURE' || rawStatus == 'NO_SCHEDULE';
            final hasPunch = (cell?.firstIn != null && cell!.firstIn!.isNotEmpty) ||
                (r?.firstCheckInAt != null && r!.firstCheckInAt!.isNotEmpty);
            final hasApprovedLeave = cell != null &&
                cell.isLeave &&
                !isFuture &&
                (rawStatus == 'ANNUAL_LEAVE' ||
                    rawStatus == 'PAID_LEAVE' ||
                    rawStatus == 'UNPAID_LEAVE' ||
                    rawStatus == 'TRIP' ||
                    rawStatus == 'LEAVE');
            final hasActivity = hasPunch ||
                hasApprovedLeave ||
                (cell != null && !isFuture && (cell.workUnits > 0 || cell.isLate || cell.isAbnormal));
            if (hasActivity) activeDays.add(day);
          }

          return Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'attendance.detail.recorded_days_title'.tr(),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                    ),
                    Text(
                      'attendance.detail.days_count'.tr(args: {'count': activeDays.length}),
                      style: const TextStyle(fontSize: 11, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (activeDays.isEmpty)
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text('attendance.detail.no_data_month'.tr(), style: const TextStyle(color: Color(0xFF94A3B8))),
                    ),
                  )
                else
                  ...activeDays.map((day) {
                    final r = dayRecordMap[day];
                    final cell = boardCellMap[day];
                    final dateStr = '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                    final weekday = DateTime(year, month, day).weekday;
                    final weekdayShort = ['attendance.weekday_short.mon'.tr(), 'attendance.weekday_short.tue'.tr(), 'attendance.weekday_short.wed'.tr(), 'attendance.weekday_short.thu'.tr(), 'attendance.weekday_short.fri'.tr(), 'attendance.weekday_short.sat'.tr(), 'attendance.weekday_short.sun'.tr()][weekday - 1];

                    final inTime = cell?.firstIn?.isNotEmpty == true ? cell!.firstIn! : _formatTime(r?.firstCheckInAt);
                    final outTime = cell?.lastOut?.isNotEmpty == true ? cell!.lastOut! : _formatTime(r?.lastCheckOutAt);
                    final hasTime = (inTime != '--:--' && inTime.isNotEmpty) || (outTime != '--:--' && outTime.isNotEmpty);
                    final isLeaveOnly = !hasTime && (cell?.isLeave == true);

                    return Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: InkWell(
                        onTap: () => widget.onDaySelected(day, dateStr, r, cell, weekdayShort),
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Row(
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '$weekdayShort, ${_formatDate(dateStr)}',
                                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                  ),
                                  if (cell?.shiftName.isNotEmpty == true)
                                    Text(
                                      cell!.shiftName,
                                      style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                                    ),
                                ],
                              ),
                              const Spacer(),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (isLeaveOnly)
                                    const Text(
                                      'Nghỉ phép (đã duyệt)',
                                      style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF7C3AED)),
                                    )
                                  else
                                    Text(
                                      'attendance.detail.in_out'.tr(args: {'in': inTime, 'out': outTime}),
                                      style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
                                    ),
                                  if (cell != null && cell.workUnits > 0 && !isLeaveOnly)
                                    Text(
                                      'attendance.detail.work_units'.tr(args: {'count': cell.workUnits}),
                                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                                    ),
                                ],
                              ),
                              const SizedBox(width: 8),
                              _buildMatrixCellBadgeForBoard(cell, r),
                            ],
                          ),
                        ),
                      ),
                    );
                  }),
              ],
            ),
          );
        }),
      ],
    );
  }

  // ==========================================
  // MODE 1: NHẬT KÝ QUẸT THẺ VIEW
  // ==========================================
  Widget _buildLogsViewMode() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildHistoryFilterChip('common.all'.tr(), 'ALL'),
              _buildHistoryFilterChip('attendance.log.valid'.tr(), 'VALID'),
              _buildHistoryFilterChip('attendance.log.late'.tr(), 'LATE'),
              _buildHistoryFilterChip('attendance.log.abnormal'.tr(), 'ABNORMAL'),
              _buildHistoryFilterChip('attendance.log.approved_correction'.tr(), 'APPROVED_CORRECTION'),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // History List
        ListView.separated(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: _filteredHistory.length,
          separatorBuilder: (context, index) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final item = _filteredHistory[index];
            return _buildHistoryItemCard(item);
          },
        ),
      ],
    );
  }

  Widget _buildHistoryFilterChip(String label, String value) {
    final isSelected = _historyFilter == value;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        labelStyle: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          color: isSelected ? Colors.white : const Color(0xFF334155),
        ),
        selected: isSelected,
        selectedColor: const Color(0xFF0F172A),
        backgroundColor: const Color(0xFFF1F5F9),
        showCheckmark: false,
        onSelected: (_) => setState(() => _historyFilter = value),
      ),
    );
  }

  Widget _buildHistoryItemCard(AttendanceRecord item) {
    Color statusBg = const Color(0xFFECFDF5);
    Color statusColor = const Color(0xFF059669);
    String statusText = 'attendance.log.valid'.tr();

    if (item.status == 'LATE') {
      statusBg = const Color(0xFFFEF3C7);
      statusColor = const Color(0xFFD97706);
      statusText = 'attendance.log.late_minutes'.tr(args: {'minutes': item.lateMinutes});
    } else if (item.status == 'ABNORMAL') {
      statusBg = const Color(0xFFFEE2E2);
      statusColor = const Color(0xFFDC2626);
      statusText = 'attendance.log.abnormal_missing'.tr();
    } else if (item.status == 'APPROVED_CORRECTION') {
      statusBg = const Color(0xFFF3E8FF);
      statusColor = const Color(0xFF7C3AED);
      statusText = 'attendance.log.approved_correction_full'.tr();
    }

    final canExplain = item.status == 'ABNORMAL' || item.status == 'LATE';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(Icons.calendar_today_outlined, size: 14, color: Color(0xFF64748B)),
                  const SizedBox(width: 6),
                  Text(
                    _formatDate(item.workDate),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: statusBg,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  statusText,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('attendance.log.check_in'.tr(), style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                    const SizedBox(height: 2),
                    Text(
                      _formatTime(item.firstCheckInAt),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('attendance.log.check_out'.tr(), style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                    const SizedBox(height: 2),
                    Text(
                      _formatTime(item.lastCheckOutAt),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: Color(0xFF0F172A)),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('attendance.log.total'.tr(), style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8))),
                    const SizedBox(height: 2),
                    Text(
                      item.workedMinutes > 0 ? 'attendance.log.hours'.tr(args: {'hours': (item.workedMinutes / 60).toStringAsFixed(1)}) : '--',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (item.note != null) ...[
            const SizedBox(height: 8),
            Text(
              'attendance.log.note'.tr(args: {'note': item.note}),
              style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B), fontStyle: FontStyle.italic),
            ),
          ],
          if (canExplain) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => widget.onExplainItem(item),
                icon: const Icon(Icons.edit_note_rounded, size: 16, color: Color(0xFF2563EB)),
                label: Text('attendance.log.explain'.tr(), style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
              ),
            ),
          ],
        ],
      ),
    );
  }


  // Web Style KPI Card
  Widget _buildWebKpiCard({
    required String label,
    required String value,
    required String unit,
    String? hint,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    bool isAlert = false,
    double? progress,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  label,
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF64748B)),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Text(
                      value,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: isAlert ? const Color(0xFFB91C1C) : const Color(0xFF0F172A),
                      ),
                    ),
                    if (unit.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          unit,
                          style: const TextStyle(fontSize: 10.5, color: Color(0xFF64748B)),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
                if (hint != null && hint.isNotEmpty)
                  Text(
                    hint,
                    style: const TextStyle(fontSize: 9.5, color: Color(0xFF94A3B8)),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                if (progress != null) ...[
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: (progress / 100).clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: const Color(0xFFF1F5F9),
                      valueColor: const AlwaysStoppedAnimation<Color>(Color(0xFF10B981)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
