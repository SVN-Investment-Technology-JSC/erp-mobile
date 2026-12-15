part of 'hrm_timesheet_summary_view.dart';

/// Số công như web `formatUnits` (timesheet-board-format.ts): làm tròn 2 số lẻ, bỏ số 0 thừa.
String _fmtBoardUnits(double v) {
  if (!v.isFinite) return '0';
  final r = (v * 100).round() / 100.0;
  if (r == r.truncateToDouble()) return r.toInt().toString();
  return r.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
}

extension _HrmTimesheetBoardUi on _HrmTimesheetSummaryViewState {
  Widget _buildTimesheetSummaryView() {
    final pagedList = _pagedTimesheetEmployees;
    final totalCount = _filteredTimesheetEmployees.length;
    final startIdx = totalCount == 0 ? 0 : (_timesheetCurrentPage - 1) * _timesheetPageSize + 1;
    final endIdx = (startIdx + pagedList.length - 1).clamp(0, totalCount);
    final daysInMonth = _daysInSelectedMonth;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Breadcrumb & Status badge (Responsive)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  children: [
                    Icon(Icons.home_outlined, size: 14, color: Color(0xFFD97706)),
                    SizedBox(width: 4),
                    Text('›', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    SizedBox(width: 4),
                    Text('hrm_ops.timesheet.crumb.hr'.tr(), style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                    SizedBox(width: 4),
                    Text('›', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
                    SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        'hrm_ops.timesheet.title'.tr(),
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3.5),
                decoration: BoxDecoration(
                  color: _timesheetPeriodState == 'REQUESTS_CLOSED'
                      ? const Color(0xFFEFF6FF)
                      : (_timesheetPeriodState == 'LOCKED' ? const Color(0xFFF1F5F9) : const Color(0xFFFEF3C7)),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: _timesheetPeriodState == 'REQUESTS_CLOSED'
                        ? const Color(0xFFBFDBFE)
                        : (_timesheetPeriodState == 'LOCKED' ? const Color(0xFFCBD5E1) : const Color(0xFFFDE68A)),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.fiber_manual_record,
                      size: 8,
                      color: _timesheetPeriodState == 'REQUESTS_CLOSED'
                          ? const Color(0xFF2563EB)
                          : (_timesheetPeriodState == 'LOCKED' ? const Color(0xFF64748B) : const Color(0xFFD97706)),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      _timesheetPeriodState == 'REQUESTS_CLOSED'
                          ? 'hrm_ops.timesheet.period.closed'.tr()
                          : (_timesheetPeriodState == 'LOCKED'
                                ? 'hrm_ops.timesheet.period.locked'.tr()
                                : 'hrm_ops.timesheet.period.open'.tr()),
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: _timesheetPeriodState == 'REQUESTS_CLOSED'
                            ? const Color(0xFF1D4ED8)
                            : (_timesheetPeriodState == 'LOCKED' ? const Color(0xFF475569) : const Color(0xFFB45309)),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (_isLoadingTimesheetBoard)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: LinearProgressIndicator(backgroundColor: Color(0xFFE2E8F0), color: Color(0xFFF59E0B)),
            ),
          const SizedBox(height: 8),

          // Title & Description
          Text(
            'hrm_ops.timesheet.title'.tr(),
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: Color(0xFF0F172A), letterSpacing: -0.5),
          ),
          const SizedBox(height: 2),
          Text('hrm_ops.timesheet.subtitle'.tr(), style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
          const SizedBox(height: 14),

          // 2. Subtabs: Bảng công | Dữ liệu chấm công
          Row(
            children: [
              GestureDetector(
                onTap: () => _rebuild(() => _timesheetSubTab = 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'hrm_ops.timesheet.title'.tr(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _timesheetSubTab == 0 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 2.5,
                      width: 70,
                      decoration: BoxDecoration(
                        color: _timesheetSubTab == 0 ? const Color(0xFFF59E0B) : Colors.transparent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 24),
              GestureDetector(
                onTap: () => _rebuild(() => _timesheetSubTab = 1),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'hrm_ops.timesheet.tab.data'.tr(),
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: _timesheetSubTab == 1 ? const Color(0xFF0F172A) : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      height: 2.5,
                      width: 120,
                      decoration: BoxDecoration(
                        color: _timesheetSubTab == 1 ? const Color(0xFFF59E0B) : Colors.transparent,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const Divider(height: 1, color: Color(0xFFE2E8F0)),
          const SizedBox(height: 12),

          if (_timesheetSubTab == 1)
            HrmAttendanceDataTab(attendanceService: _attendanceService, monthKey: _timesheetMonthKey)
          else ...[
            // 3. Month Picker & Search Box
            Row(
              children: [
                // Month Selector: < 📅 Tháng 10/2026 >
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBD5E1)),
                  ),
                  child: Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left_rounded, size: 18, color: Color(0xFF64748B)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        onPressed: () => _shiftTimesheetMonth(-1),
                      ),
                      const Icon(Icons.calendar_month_outlined, size: 14, color: Color(0xFFD97706)),
                      const SizedBox(width: 4),
                      Text(
                        _timesheetMonthLabel,
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                      ),
                      IconButton(
                        icon: const Icon(Icons.chevron_right_rounded, size: 18, color: Color(0xFF64748B)),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        onPressed: () => _shiftTimesheetMonth(1),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),

                // Search field
                Expanded(
                  child: SizedBox(
                    height: scaledExtent(context, 38),
                    child: TextField(
                      onChanged: (v) => _rebuild(() {
                        _timesheetSearchQuery = v;
                        _timesheetCurrentPage = 1;
                      }),
                      style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A)),
                      decoration: InputDecoration(
                        hintText: 'hrm_ops.timesheet.search.hint'.tr(),
                        hintStyle: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
                        prefixIcon: const Icon(Icons.search, size: 16, color: Color(0xFF64748B)),
                        filled: true,
                        fillColor: Colors.white,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFFCBD5E1)),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(8),
                          borderSide: const BorderSide(color: Color(0xFFF59E0B)),
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            // Ô lọc "Đơn vị" (người xem rộng hoặc có phạm vi xem theo nhánh): lọc phía máy theo phòng ban trong bảng công.
            Builder(
              builder: (_) {
                final units = _timesheetUnitOptions;
                if (!hrmShowsUnitFilter(units, _HrmTimesheetSummaryViewState._timesheetWideViewActions)) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: HrmUnitFilterButton(
                      units: units,
                      selected: _timesheetUnitFilter,
                      onChanged: (v) => _rebuild(() {
                        _timesheetUnitFilter = v;
                        _timesheetCurrentPage = 1;
                      }),
                    ),
                  ),
                );
              },
            ),
            const SizedBox(height: 10),

            // 4. Action Buttons (phân quyền & trạng thái kỳ công 1:1 với Web)
            Builder(
              builder: (_) {
                final caps = HrmCapabilities.instance;
                final canCalc = caps.can('hrm.timesheet.calculate');
                final canReopen = caps.can('hrm.timesheet.reopen');
                final canExport = caps.can('hrm.timesheet.export');
                final isOpen = _timesheetPeriodState == 'OPEN';
                final isLocked = _timesheetPeriodState == 'LOCKED';
                if (!canCalc && !canReopen && !canExport) return const SizedBox.shrink();
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      if (canCalc && isOpen) ...[
                        _buildLightActionButton(
                          icon: Icons.lock_outline_rounded,
                          label: 'hrm_ops.timesheet.action.close_requests'.tr(),
                          onTap: _showCloseRequestsModal,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (canCalc && !isLocked) ...[
                        _buildLightActionButton(
                          icon: _isCalculatingTimesheet ? Icons.hourglass_top_rounded : Icons.calculate_outlined,
                          label: _isCalculatingTimesheet
                              ? 'hrm_ops.timesheet.action.calculating'.tr()
                              : 'hrm_ops.timesheet.action.calculate'.tr(),
                          onTap: _handleCalculateTimesheet,
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: _showCloseTimesheetModal,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF59E0B),
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFF59E0B).withValues(alpha: 0.25),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.lock_rounded, size: 14, color: Colors.white),
                                const SizedBox(width: 4),
                                Text(
                                  'hrm_ops.timesheet.action.close_timesheet'.tr(),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (canReopen && !isOpen) ...[
                        _buildLightActionButton(
                          icon: Icons.lock_open_rounded,
                          label: 'hrm_ops.timesheet.action.reopen'.tr(),
                          onTap: _showReopenTimesheetModal,
                        ),
                        const SizedBox(width: 6),
                      ],
                      if (canExport)
                        _buildLightActionButton(
                          icon: Icons.file_download_outlined,
                          label: _selectedTimesheetEmpIds.isNotEmpty
                              ? 'hrm_ops.timesheet.export_csv_count'.tr(
                                  args: {'count': _selectedTimesheetEmpIds.length},
                                )
                              : 'hrm_ops.timesheet.action.export_csv'.tr(),
                          onTap: _exportTimesheetCsv,
                        ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),

            // 5. Quick Filter Tabs
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildLightFilterTab(
                    'hrm_ops.timesheet.filter.all'.tr(args: {'count': _countTimesheetFilter('ALL')}),
                    'ALL',
                    null,
                  ),
                  const SizedBox(width: 6),
                  _buildLightFilterTab(
                    'hrm_ops.timesheet.filter.late_early'.tr(args: {'count': _countTimesheetFilter('LATE_EARLY')}),
                    'LATE_EARLY',
                    const Color(0xFFF59E0B),
                  ),
                  const SizedBox(width: 6),
                  _buildLightFilterTab(
                    'hrm_ops.timesheet.filter.abnormal'.tr(args: {'count': _countTimesheetFilter('ABNORMAL')}),
                    'ABNORMAL',
                    const Color(0xFFEAB308),
                  ),
                  const SizedBox(width: 6),
                  _buildLightFilterTab(
                    'hrm_ops.timesheet.filter.absent'.tr(args: {'count': _countTimesheetFilter('ABSENT')}),
                    'ABSENT',
                    const Color(0xFFEF4444),
                  ),
                  const SizedBox(width: 6),
                  _buildLightFilterTab(
                    'hrm_ops.timesheet.filter.pending'.tr(args: {'count': _countTimesheetFilter('PENDING')}),
                    'PENDING',
                    const Color(0xFF3B82F6),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // 6. Hint Bar: 👉 Vuốt ngang để xem 31 ngày & cột tổng kết | (?) Chú thích
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(Icons.swipe_left_rounded, size: 15, color: Color(0xFFD97706)),
                    SizedBox(width: 5),
                    Text(
                      'hrm_ops.timesheet.swipe_hint'.tr(),
                      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFD97706)),
                    ),
                  ],
                ),
                InkWell(
                  onTap: () => _showTimesheetLegendBottomSheet(),
                  child: Text(
                    'hrm_ops.timesheet.legend_link'.tr(),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 7. Matrix Data Table with Fixed Left Column and Scrollable Days
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.03), blurRadius: 4, offset: const Offset(0, 1)),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Frozen Left Column (Checkbox + Avatar + Name + Code)
                      SizedBox(
                        width: 145,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Left Header
                            Container(
                              height: scaledExtent(context, 48),
                              padding: const EdgeInsets.symmetric(horizontal: 8),
                              decoration: const BoxDecoration(
                                color: Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.only(topLeft: Radius.circular(12)),
                                border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                              ),
                              child: Row(
                                children: [
                                  InkWell(
                                    onTap: () {
                                      _rebuild(() {
                                        if (_selectedTimesheetEmpIds.length == pagedList.length) {
                                          _selectedTimesheetEmpIds.clear();
                                        } else {
                                          _selectedTimesheetEmpIds.addAll(pagedList.map((e) => e.employeeId));
                                        }
                                      });
                                    },
                                    child: Icon(
                                      _selectedTimesheetEmpIds.length == pagedList.length && pagedList.isNotEmpty
                                          ? Icons.check_box_rounded
                                          : Icons.check_box_outline_blank_rounded,
                                      size: 16,
                                      color: _selectedTimesheetEmpIds.isNotEmpty
                                          ? const Color(0xFFF59E0B)
                                          : const Color(0xFF94A3B8),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Text(
                                          'hrm_ops.timesheet.col.employee'.tr(),
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: Color(0xFF0F172A),
                                          ),
                                        ),
                                        Text(
                                          'hrm_ops.timesheet.page_headcount'.tr(args: {'count': pagedList.length}),
                                          style: const TextStyle(fontSize: 9, color: Color(0xFF64748B)),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Left Employee Rows
                            ...pagedList.asMap().entries.map((entry) {
                              final idx = entry.key;
                              final emp = entry.value;
                              final isSelected = _selectedTimesheetEmpIds.contains(emp.employeeId);
                              final avatarBg = _getTimesheetAvatarBgColor(emp.employeeCode);
                              final avatarText = _getTimesheetAvatarTextColor(emp.employeeCode);
                              final initials = _getEmployeeInitials(emp.employeeName);
                              final isEven = idx % 2 == 0;

                              return Container(
                                height: scaledExtent(context, 52),
                                padding: const EdgeInsets.symmetric(horizontal: 8),
                                decoration: BoxDecoration(
                                  color: isEven ? Colors.white : const Color(0xFFF8FAFC),
                                  border: const Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 0.8)),
                                ),
                                child: Row(
                                  children: [
                                    InkWell(
                                      onTap: () {
                                        _rebuild(() {
                                          if (isSelected) {
                                            _selectedTimesheetEmpIds.remove(emp.employeeId);
                                          } else {
                                            _selectedTimesheetEmpIds.add(emp.employeeId);
                                          }
                                        });
                                      },
                                      child: Icon(
                                        isSelected ? Icons.check_box_rounded : Icons.check_box_outline_blank_rounded,
                                        size: 15,
                                        color: isSelected ? const Color(0xFFF59E0B) : const Color(0xFFCBD5E1),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    CircleAvatar(
                                      radius: 12,
                                      backgroundColor: avatarBg,
                                      child: Text(
                                        initials,
                                        style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: avatarText),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        mainAxisAlignment: MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            emp.employeeName,
                                            style: const TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF0F172A),
                                            ),
                                          ),
                                          Text(
                                            '${emp.employeeCode} · ${emp.departmentName ?? ""}',
                                            style: const TextStyle(fontSize: 8.5, color: Color(0xFF64748B)),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],
                        ),
                      ),

                      // Divider
                      Container(width: 1, color: const Color(0xFFE2E8F0)),

                      // Scrollable Right Area (Days 1..31 + Summary Columns)
                      Expanded(
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // Days Header Row
                              Container(
                                height: scaledExtent(context, 48),
                                decoration: const BoxDecoration(
                                  color: Color(0xFFF8FAFC),
                                  border: Border(bottom: BorderSide(color: Color(0xFFE2E8F0))),
                                ),
                                child: Row(
                                  children: [
                                    // Days 1..31
                                    ...List.generate(daysInMonth, (dIdx) {
                                      final d = dIdx + 1;
                                      final weekday = _getDayWeekdayLabel(d);
                                      final isSunday = weekday == 'hrm_ops.timesheet.wd.sun'.tr();
                                      final parts = _timesheetMonthKey.split('-');
                                      final y = int.tryParse(parts[0]) ?? 2026;
                                      final m = int.tryParse(parts[1]) ?? 10;
                                      final now = DateTime.now();
                                      final isToday = (y == now.year && m == now.month && d == now.day);
                                      final isFuture =
                                          (y > now.year) ||
                                          (y == now.year && m > now.month) ||
                                          (y == now.year && m == now.month && d > now.day);

                                      return Container(
                                        width: 36,
                                        height: scaledExtent(context, 48),
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: isToday
                                              ? const Color(0xFFFEF3C7).withValues(alpha: 0.5)
                                              : Colors.transparent,
                                          border: isToday
                                              ? const Border(bottom: BorderSide(color: Color(0xFFF59E0B), width: 2))
                                              : null,
                                        ),
                                        child: Column(
                                          mainAxisAlignment: MainAxisAlignment.center,
                                          children: [
                                            Text(
                                              weekday,
                                              style: TextStyle(
                                                fontSize: 9,
                                                fontWeight: isSunday ? FontWeight.bold : FontWeight.w500,
                                                color: isSunday
                                                    ? (isFuture ? const Color(0xFFFDA4AF) : const Color(0xFFE11D48))
                                                    : (isToday
                                                          ? const Color(0xFFD97706)
                                                          : (isFuture
                                                                ? const Color(0xFF94A3B8)
                                                                : const Color(0xFF64748B))),
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              '$d',
                                              style: TextStyle(
                                                fontSize: 10.5,
                                                fontWeight: FontWeight.bold,
                                                color: isSunday
                                                    ? (isFuture ? const Color(0xFFFDA4AF) : const Color(0xFFE11D48))
                                                    : (isToday
                                                          ? const Color(0xFFD97706)
                                                          : (isFuture
                                                                ? const Color(0xFF94A3B8)
                                                                : const Color(0xFF1E293B))),
                                              ),
                                            ),
                                          ],
                                        ),
                                      );
                                    }),

                                    // Summary Columns Header (Công, T/S, P, KP, !, TC)
                                    _buildSummaryHeaderCell(
                                      'hrm_ops.timesheet.col.work_short'.tr(),
                                      38,
                                      const Color(0xFF0284C7),
                                    ),
                                    _buildSummaryHeaderCell(
                                      'hrm_ops.timesheet.col.late_early_short'.tr(),
                                      34,
                                      const Color(0xFFD97706),
                                    ),
                                    _buildSummaryHeaderCell('P', 34, const Color(0xFF64748B)),
                                    _buildSummaryHeaderCell(
                                      'hrm_ops.timesheet.col.absent_short'.tr(),
                                      34,
                                      const Color(0xFFE11D48),
                                    ),
                                    _buildSummaryHeaderCell('!', 32, const Color(0xFFE11D48)),
                                    _buildSummaryHeaderCell(
                                      'hrm_ops.timesheet.col.ot_short'.tr(),
                                      36,
                                      const Color(0xFF059669),
                                    ),
                                  ],
                                ),
                              ),

                              // Days Data Rows
                              ...pagedList.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final emp = entry.value;
                                final isEven = idx % 2 == 0;

                                return Container(
                                  height: scaledExtent(context, 52),
                                  decoration: BoxDecoration(
                                    color: isEven ? Colors.white : const Color(0xFFF8FAFC),
                                    border: const Border(bottom: BorderSide(color: Color(0xFFE2E8F0), width: 0.8)),
                                  ),
                                  child: Row(
                                    children: [
                                      // 31 Days cells
                                      ...List.generate(daysInMonth, (dIdx) {
                                        final d = dIdx + 1;
                                        final isoKey = '$_timesheetMonthKey-${d.toString().padLeft(2, '0')}';
                                        final dayObj = emp.days[isoKey] ?? emp.days['$d'];
                                        final weekday = _getDayWeekdayLabel(d);
                                        final isSunday = weekday == 'hrm_ops.timesheet.wd.sun'.tr();

                                        final parts = _timesheetMonthKey.split('-');
                                        final y = int.tryParse(parts[0]) ?? 2026;
                                        final m = int.tryParse(parts[1]) ?? 10;
                                        final now = DateTime.now();
                                        final isToday = (y == now.year && m == now.month && d == now.day);
                                        final isFuture =
                                            (y > now.year) ||
                                            (y == now.year && m > now.month) ||
                                            (y == now.year && m == now.month && d > now.day);

                                        final hasPending = dayObj?.requests.any((r) => r.status == 'PENDING') ?? false;
                                        return InkWell(
                                          onTap: () => _showDayDetailModal(emp, d, dayObj, isFuture: isFuture),
                                          child: Container(
                                            width: 36,
                                            height: scaledExtent(context, 52),
                                            decoration: BoxDecoration(
                                              color: isToday
                                                  ? const Color(0xFFFEF9C3).withValues(alpha: 0.6)
                                                  : (isFuture
                                                        ? const Color(0xFFF8FAFC).withValues(alpha: 0.5)
                                                        : Colors.transparent),
                                            ),
                                            child: Stack(
                                              alignment: Alignment.center,
                                              children: [
                                                _buildMatrixCellText(dayObj, isSunday, isFuture),
                                                if (hasPending)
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

                                      // Summary data cells (matching web totals)
                                      _buildSummaryDataCell(
                                        // Web `formatUnits`: 2 số lẻ (0.49), không làm tròn về 1 số lẻ.
                                        _fmtBoardUnits(emp.totals.workdayUnits),
                                        38,
                                        const Color(0xFF0284C7),
                                        isBold: true,
                                      ),
                                      _buildSummaryDataCell(
                                        '${emp.totals.lateDays + emp.totals.earlyLeaveDays}',
                                        34,
                                        (emp.totals.lateDays + emp.totals.earlyLeaveDays) > 0
                                            ? const Color(0xFFD97706)
                                            : const Color(0xFF94A3B8),
                                      ),
                                      _buildSummaryDataCell(
                                        '${emp.totals.annualLeaveDays + emp.totals.paidLeaveDays}',
                                        34,
                                        const Color(0xFF94A3B8),
                                      ),
                                      _buildSummaryDataCell(
                                        '${emp.totals.absentDays}',
                                        34,
                                        emp.totals.absentDays > 0 ? const Color(0xFFE11D48) : const Color(0xFF94A3B8),
                                      ),
                                      _buildSummaryDataCell(
                                        '${emp.totals.abnormalDays}',
                                        32,
                                        emp.totals.abnormalDays > 0 ? const Color(0xFFE11D48) : const Color(0xFF94A3B8),
                                      ),
                                      _buildSummaryDataCell(
                                        (emp.totals.otMinutes / 60).toStringAsFixed(0),
                                        36,
                                        (emp.totals.otMinutes > 0) ? const Color(0xFF059669) : const Color(0xFF94A3B8),
                                      ),
                                    ],
                                  ),
                                );
                              }),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  // Pagination Row at Bottom of Table (Responsive, completely prevents RenderFlex overflow)
                  Container(
                    height: scaledExtent(context, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.only(
                        bottomLeft: Radius.circular(12),
                        bottomRight: Radius.circular(12),
                      ),
                      border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Flexible(
                          child: Text(
                            'hrm_ops.timesheet.page_showing'.tr(
                              args: {'start': startIdx, 'end': endIdx, 'total': totalCount},
                            ),
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF64748B),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 6),
                        // Page numbers: < [ 1 ] 2 3 4 >
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            InkWell(
                              onTap: _timesheetCurrentPage > 1 ? () => _rebuild(() => _timesheetCurrentPage--) : null,
                              child: Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: const Icon(Icons.chevron_left_rounded, size: 15, color: Color(0xFF475569)),
                              ),
                            ),
                            const SizedBox(width: 3),
                            ...List.generate(_timesheetTotalPages, (pIdx) {
                              final pageNum = pIdx + 1;
                              final isActive = pageNum == _timesheetCurrentPage;
                              return InkWell(
                                onTap: () => _rebuild(() => _timesheetCurrentPage = pageNum),
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 1.5),
                                  width: 24,
                                  height: 24,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isActive ? const Color(0xFFF59E0B) : Colors.white,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(
                                      color: isActive ? const Color(0xFFF59E0B) : const Color(0xFFCBD5E1),
                                    ),
                                  ),
                                  child: Text(
                                    '$pageNum',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: isActive ? FontWeight.bold : FontWeight.w600,
                                      color: isActive ? Colors.white : const Color(0xFF334155),
                                    ),
                                  ),
                                ),
                              );
                            }),
                            const SizedBox(width: 3),
                            InkWell(
                              onTap: _timesheetCurrentPage < _timesheetTotalPages
                                  ? () => _rebuild(() => _timesheetCurrentPage++)
                                  : null,
                              child: Container(
                                width: 24,
                                height: 24,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(4),
                                  border: Border.all(color: const Color(0xFFCBD5E1)),
                                ),
                                child: const Icon(Icons.chevron_right_rounded, size: 15, color: Color(0xFF475569)),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 8. Legend Box (Hiển thị đầy đủ bằng Wrap 1:1 Web — không phải scroll ngang)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: [
                  BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 3, offset: const Offset(0, 1)),
                ],
              ),
              child: Wrap(spacing: 6, runSpacing: 6, children: _buildWebLegendPills()),
            ),
            const SizedBox(height: 24),
          ],
        ],
      ),
    );
  }

  Widget _buildLightActionButton({required IconData icon, required String label, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7.5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 13, color: const Color(0xFF475569)),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF334155)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLightFilterTab(String label, String key, Color? dotColor) {
    final isActive = _timesheetFilterTab == key;
    return InkWell(
      onTap: () => _rebuild(() {
        _timesheetFilterTab = key;
        _timesheetCurrentPage = 1;
      }),
      borderRadius: BorderRadius.circular(20),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFF59E0B) : Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: isActive ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dotColor != null) ...[
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(color: isActive ? Colors.white : dotColor, shape: BoxShape.circle),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                color: isActive ? Colors.white : const Color(0xFF334155),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryHeaderCell(String title, double width, Color color) {
    return Container(
      width: width,
      alignment: Alignment.center,
      child: Text(
        title,
        style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: color),
      ),
    );
  }

  Widget _buildSummaryDataCell(String value, double width, Color color, {bool isBold = false}) {
    return Container(
      width: width,
      height: scaledExtent(context, 52),
      alignment: Alignment.center,
      child: Text(
        value,
        style: TextStyle(fontSize: 11, fontWeight: isBold ? FontWeight.bold : FontWeight.w500, color: color),
      ),
    );
  }

  Widget _buildMatrixCellText(HrmBoardDay? dayObj, bool isSunday, bool isFuture) {
    String fmtUnits(double v) {
      final r = (v * 100).round() / 100.0;
      if (r == r.truncateToDouble()) return '${r.toInt()}';
      return r.toString().replaceAll(RegExp(r'0+$'), '').replaceAll(RegExp(r'\.$'), '');
    }

    const okColor = Color(0xFF047857); // emerald-700 giống Web
    const badColor = Color(0xFFDC2626); // red-600 giống Web
    const mutedColor = Color(0xFF64748B); // slate-500 giống Web
    const remoteColor = Color(0xFF0284C7); // sky-600 (ON / ON/2)

    Widget cellText(String text, Color color, {double fontSize = 10.5, FontWeight weight = FontWeight.bold}) => Text(
      text,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.clip,
      style: TextStyle(fontSize: fontSize, fontWeight: weight, color: color),
    );

    final st = (dayObj?.status ?? '').toUpperCase();
    final kind = (dayObj?.kind ?? '').toUpperCase();
    final remoteLabel = dayObj?.remoteBadgeLabel;
    final isFutureOrNoSched = isFuture || st == 'FUTURE' || st == 'NO_SCHEDULE';

    // 1. Ngày chưa tới / chưa có lịch -> đồng bộ 1:1 với Web myCellText():
    //    ưu tiên ON/ON2, sau đó ngày lễ L (trước shiftCode), rồi shiftCode (HC / T7), OFF hoặc -.
    if (isFutureOrNoSched) {
      if (remoteLabel != null) return cellText(remoteLabel, remoteColor, fontSize: 9.5);
      if (kind == 'HOLIDAY' || st == 'HOLIDAY') return cellText('L', mutedColor, fontSize: 10, weight: FontWeight.w600);
      final sc = dayObj?.shiftCode?.trim() ?? '';
      if (sc.isNotEmpty) return cellText(sc, mutedColor, fontSize: 9.5, weight: FontWeight.w600);
      if (kind == 'OFF' || st == 'OFF' || isSunday) {
        return cellText('OFF', mutedColor, fontSize: 9.5, weight: FontWeight.w600);
      }
      return cellText('-', const Color(0xFFCBD5E1), fontSize: 11, weight: FontWeight.w500);
    }

    // 2. Ngày đã qua / hôm nay -> đồng bộ 1:1 với Web monthCellNumber()
    if (st == 'ABSENT') return cellText('0', badColor, fontSize: 11);
    if (st == 'OFF') return cellText('OFF', mutedColor, fontSize: 9.5, weight: FontWeight.w600);
    if (st == 'HOLIDAY') {
      final u = dayObj?.workdayUnits ?? 0;
      return cellText('${fmtUnits(u > 0 ? u : 1)}L', okColor, fontSize: 10);
    }
    if (st.contains('TRIP')) {
      final u = dayObj?.workdayUnits ?? 0;
      return cellText('${fmtUnits(u > 0 ? u : 1)}CT', okColor, fontSize: 9.5);
    }
    final leave = dayObj?.leave;
    if (leave != null && leave.days > 0) {
      if (leave.paid) {
        final u = dayObj?.workdayUnits ?? 0;
        return cellText('${fmtUnits(u > 0 ? u : leave.days)}P', okColor, fontSize: 10);
      }
      final u = dayObj?.workdayUnits ?? 0;
      return cellText(u > 0 ? fmtUnits(u) : '0', okColor, fontSize: 10.5);
    }
    if (st.contains('LEAVE')) {
      return cellText(st.contains('UNPAID') ? '0' : '1P', okColor, fontSize: 10);
    }
    if (remoteLabel != null) {
      return cellText(remoteLabel, remoteColor, fontSize: 9.5);
    }

    final anomalies = dayObj?.anomalies ?? const <String>[];
    final missingPunch =
        anomalies.contains('MISSING_CHECK_IN') ||
        anomalies.contains('MISSING_CHECK_OUT') ||
        st == 'ABNORMAL' ||
        st == 'MISSING_PUNCH';
    if (missingPunch) return cellText('0', badColor, fontSize: 11);

    final units = dayObj?.workdayUnits ?? 0;
    final isLateOrEarly =
        (dayObj?.lateMinutes ?? 0) > 0 ||
        (dayObj?.earlyLeaveMinutes ?? 0) > 0 ||
        st == 'LATE' ||
        st == 'EARLY_LEAVE' ||
        st == 'LATE_EARLY';
    if (units > 0) {
      final cap = (dayObj?.scheduledMinutes ?? 0) > 0 && (dayObj?.scheduledMinutes ?? 0) <= 270 ? 0.5 : 1.0;
      if (isLateOrEarly || units < cap - 0.005) {
        return cellText(fmtUnits(units), badColor, fontSize: 10.5);
      }
      return cellText(fmtUnits(units), okColor, fontSize: 11);
    }

    if (kind == 'HOLIDAY') return cellText('L', mutedColor, fontSize: 10, weight: FontWeight.w600);
    if (kind == 'OFF') return cellText('OFF', mutedColor, fontSize: 9.5, weight: FontWeight.w600);
    return cellText('0', badColor, fontSize: 11);
  }

  List<Widget> _buildWebLegendPills() {
    const okColor = Color(0xFF047857);
    const badColor = Color(0xFFDC2626);
    const remoteColor = Color(0xFF0284C7);
    const mutedColor = Color(0xFF64748B);

    Widget pill({required Widget leading, required String label}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: const Color(0xFFFAFAFA),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            leading,
            const SizedBox(width: 6),
            Flexible(
              child: Text(label, style: const TextStyle(fontSize: 11, color: Color(0xFF334155), height: 1.25)),
            ),
          ],
        ),
      );
    }

    Widget codeTag(String code, Color color) => Text(
      code,
      style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color),
    );

    return [
      pill(leading: codeTag('1', okColor), label: 'Công chuẩn'),
      pill(leading: codeTag('1P', okColor), label: 'Nghỉ có lương'),
      pill(leading: codeTag('1L', okColor), label: 'Ngày lễ'),
      pill(leading: codeTag('1CT', okColor), label: 'Công tác'),
      pill(leading: codeTag('0', okColor), label: 'Nghỉ không lương'),
      pill(leading: codeTag('0', badColor), label: 'Thiếu dữ liệu chấm công'),
      pill(leading: codeTag('0.49', badColor), label: 'Đi trễ, về sớm hoặc thiếu công (số công thực tế theo giờ chấm)'),
      pill(leading: codeTag('ON', remoteColor), label: 'Làm việc từ xa cả ngày (đơn đã duyệt, không tính cơm ca)'),
      pill(leading: codeTag('ON/2', remoteColor), label: 'Nửa ngày làm việc từ xa (nửa còn lại làm tại văn phòng)'),
      pill(
        leading: Container(
          width: 7,
          height: 7,
          decoration: const BoxDecoration(color: Color(0xFFEF4444), shape: BoxShape.circle),
        ),
        label: 'Có đơn chờ duyệt (số công tính lại khi đơn được duyệt)',
      ),
      pill(leading: codeTag('OFF', mutedColor), label: 'Ngày nghỉ'),
    ];
  }

  void _showTimesheetLegendBottomSheet() {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.78),
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'hrm_ops.timesheet.legend.title'.tr(),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
              ),
              const SizedBox(height: 14),
              Wrap(spacing: 8, runSpacing: 8, children: _buildWebLegendPills()),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // TÍNH CÔNG (CALCULATE TIMESHEET - API THẬT)
  // ==========================================
}
