import 'package:flutter/material.dart';
import '../../../data/models/hrm_attendance_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../hrm/absence/domain/absence_logic.dart';
import '../tabs/attendance_monthly_requests_tab.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

part 'attendance_history_matrix.dart';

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
  final Function(int day, String dateStr, AttendanceRecord? record, TimesheetCell? boardCell, String weekdayStr)
  onDaySelected;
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
    if (oldWidget.selectedMonth != widget.selectedMonth || oldWidget.timesheetBoard != widget.timesheetBoard) {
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
              border: Border.all(color: WebPalette.neutral200),
              boxShadow: [
                BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 10, offset: const Offset(0, 3)),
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
                        color: WebPalette.neutral100Xeef2ff,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(LucideIcons.layoutGrid, size: 20, color: WebPalette.info500X4f46e5),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'attendance.history.title'.tr(),
                            style: TextStyle(fontSize: 14.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'attendance.history.subtitle'.tr(),
                            style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.3),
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
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: widget.isLoadingTimesheet
                            ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(LucideIcons.refreshCw, size: 16, color: WebPalette.info500X4f46e5),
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
                        height: scaledExtent(context, 38),
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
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
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.06),
                                              blurRadius: 4,
                                              offset: const Offset(0, 1),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        LucideIcons.layoutGrid,
                                        size: 13,
                                        color: _historyViewMode == 0
                                            ? WebPalette.info500X4f46e5
                                            : WebPalette.neutral500,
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
                                            color: _historyViewMode == 0
                                                ? WebPalette.info500X4f46e5
                                                : WebPalette.neutral500,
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
                                        ? [
                                            BoxShadow(
                                              color: Colors.black.withValues(alpha: 0.06),
                                              blurRadius: 4,
                                              offset: const Offset(0, 1),
                                            ),
                                          ]
                                        : null,
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        LucideIcons.history,
                                        size: 13.5,
                                        color: _historyViewMode == 1
                                            ? WebPalette.neutral900
                                            : WebPalette.neutral500,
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
                                            color: _historyViewMode == 1
                                                ? WebPalette.neutral900
                                                : WebPalette.neutral500,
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
                        height: scaledExtent(context, 38),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral300),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            value: widget.selectedMonth,
                            isExpanded: true,
                            isDense: true,
                            menuMaxHeight: 280,
                            borderRadius: BorderRadius.circular(10),
                            icon: const Icon(LucideIcons.chevronDown, size: 17, color: WebPalette.neutral500),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                            items: widget.availableMonths.map((m) {
                              return DropdownMenuItem(
                                value: m,
                                child: Row(
                                  children: [
                                    const Icon(LucideIcons.calendar, size: 12, color: WebPalette.neutral500),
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
          if (_historyViewMode == 0) _buildMatrixViewMode() else _buildLogsViewMode(),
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
        ? MonthlyTimesheetRow.fromBoardEmployee(
            widget.timesheetBoard!.myEmployee!,
            widget.timesheetBoard!.myEmployee?.standard,
          )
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
              backgroundColor: WebPalette.neutral100Xeef2ff,
              valueColor: AlwaysStoppedAnimation<Color>(WebPalette.info500X4f46e5),
            ),
          ),

        // Sub-tabs: [Bảng chấm công] vs [Chi tiết bảng chấm công]
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(width: 1.5, color: WebPalette.neutral200)),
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
                          color: _matrixSubTab == 0 ? WebPalette.danger500 : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.calendarDays,
                          size: 15,
                          color: _matrixSubTab == 0 ? WebPalette.danger500 : WebPalette.neutral500,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'attendance.history.subtab_table'.tr(),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _matrixSubTab == 0 ? FontWeight.bold : FontWeight.w500,
                            color: _matrixSubTab == 0 ? WebPalette.danger500 : WebPalette.neutral500,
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
                          color: _matrixSubTab == 1 ? WebPalette.danger500 : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.fileText,
                          size: 15,
                          color: _matrixSubTab == 1 ? WebPalette.danger500 : WebPalette.neutral500,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'attendance.history.subtab_detail'.tr(),
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _matrixSubTab == 1 ? FontWeight.bold : FontWeight.w500,
                            color: _matrixSubTab == 1 ? WebPalette.danger500 : WebPalette.neutral500,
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
                          color: _matrixSubTab == 2 ? WebPalette.danger500 : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.clipboardList,
                          size: 15,
                          color: _matrixSubTab == 2 ? WebPalette.danger500 : WebPalette.neutral500,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Đơn từ trong tháng (${monthRequests.length})',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: _matrixSubTab == 2 ? FontWeight.bold : FontWeight.w500,
                            color: _matrixSubTab == 2 ? WebPalette.danger500 : WebPalette.neutral500,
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
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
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
          color: isSelected ? Colors.white : WebPalette.neutral700,
        ),
        selected: isSelected,
        selectedColor: WebPalette.neutral900,
        backgroundColor: WebPalette.neutral100,
        showCheckmark: false,
        onSelected: (_) => setState(() => _historyFilter = value),
      ),
    );
  }

  Widget _buildHistoryItemCard(AttendanceRecord item) {
    Color statusBg = WebPalette.success50Xecfdf5;
    Color statusColor = WebPalette.success600X059669;
    String statusText = 'attendance.log.valid'.tr();

    if (item.status == 'LATE') {
      statusBg = WebPalette.primary100Xfef3c7;
      statusColor = WebPalette.warning600Xd97706;
      statusText = 'attendance.log.late_minutes'.tr(args: {'minutes': item.lateMinutes});
    } else if (item.status == 'ABNORMAL') {
      statusBg = WebPalette.danger50Xfee2e2;
      statusColor = WebPalette.danger500;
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
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(LucideIcons.calendar, size: 14, color: WebPalette.neutral500),
                  const SizedBox(width: 6),
                  Text(
                    _formatDate(item.workDate),
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: statusBg, borderRadius: BorderRadius.circular(6)),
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
                    Text(
                      'attendance.log.check_in'.tr(),
                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatTime(item.firstCheckInAt),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'attendance.log.check_out'.tr(),
                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatTime(item.lastCheckOutAt),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('attendance.log.total'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral400)),
                    const SizedBox(height: 2),
                    Text(
                      item.workedMinutes > 0
                          ? 'attendance.log.hours'.tr(args: {'hours': (item.workedMinutes / 60).toStringAsFixed(1)})
                          : '--',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.info500),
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
              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, fontStyle: FontStyle.italic),
            ),
          ],
          if (canExplain) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: WebPalette.neutral100),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => widget.onExplainItem(item),
                icon: const Icon(LucideIcons.notebookPen, size: 16, color: WebPalette.info500),
                label: Text(
                  'attendance.log.explain'.tr(),
                  style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info500),
                ),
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
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 6, offset: const Offset(0, 2))],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(10)),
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
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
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
                        color: isAlert ? WebPalette.danger600Xb91c1c : WebPalette.neutral900,
                      ),
                    ),
                    if (unit.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          unit,
                          style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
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
                    style: const TextStyle(fontSize: 9.5, color: WebPalette.neutral400),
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
                      backgroundColor: WebPalette.neutral100,
                      valueColor: const AlwaysStoppedAnimation<Color>(WebPalette.success500X10b981),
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
