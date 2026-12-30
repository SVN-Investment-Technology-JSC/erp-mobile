part of 'attendance_history_views.dart';

extension _AttendanceHistoryMatrixExt on _AttendanceHistoryViewState {
  // Matrix Table Component
  Widget _buildMatrixTable(
    int year,
    int month,
    int daysInMonth,
    Map<int, AttendanceRecord> dayRecordMap,
    MonthlyTimesheetRow? myRow,
    Map<int, TimesheetCell> boardCellMap,
  ) {
    final weekdaysShort = [
      'attendance.weekday_short.mon'.tr(),
      'attendance.weekday_short.tue'.tr(),
      'attendance.weekday_short.wed'.tr(),
      'attendance.weekday_short.thu'.tr(),
      'attendance.weekday_short.fri'.tr(),
      'attendance.weekday_short.sat'.tr(),
      'attendance.weekday_short.sun'.tr(),
    ];

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: 0.02), blurRadius: 8, offset: const Offset(0, 2))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Employee Info Header Row (Mobile Compact Card)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: const BoxDecoration(
              color: WebPalette.neutral50,
              borderRadius: BorderRadius.vertical(top: Radius.circular(14)),
              border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(color: WebPalette.neutral900, borderRadius: BorderRadius.circular(6)),
                  child: Text(
                    'attendance.history.row_number'.tr(args: {'n': 1}),
                    style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
                if (myRow?.employeeCode.isNotEmpty == true) ...[
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(color: WebPalette.neutral100Xeef2ff, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      myRow!.employeeCode,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info500X4f46e5),
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        myRow?.employeeName.isNotEmpty == true
                            ? myRow!.employeeName
                            : 'attendance.history.my_history'.tr(),
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      Text(
                        myRow != null && (myRow.departmentName.isNotEmpty || myRow.positionName.isNotEmpty)
                            ? '${myRow.departmentName.isNotEmpty ? myRow.departmentName : 'attendance.history.default_department'.tr()} • ${myRow.positionName.isNotEmpty ? myRow.positionName : 'attendance.history.default_position'.tr()}'
                            : '${'attendance.history.default_department'.tr()} • ${'attendance.history.default_position'.tr()}',
                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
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
                        color: isSunday
                            ? WebPalette.danger50Xfef2f2
                            : (isSaturday ? WebPalette.neutral100 : WebPalette.neutral50),
                        border: Border(
                          right: const BorderSide(color: WebPalette.neutral200),
                          bottom: const BorderSide(color: WebPalette.neutral200),
                        ),
                      ),
                      child: Text(
                        weekdaysShort[weekday - 1],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: isSunday ? WebPalette.danger500 : WebPalette.neutral600,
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
                    final isToday =
                        day == DateTime.now().day && month == DateTime.now().month && year == DateTime.now().year;

                    return Container(
                      width: 44,
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: isToday
                            ? WebPalette.neutral100Xeff6ff
                            : (isSunday ? WebPalette.danger50Xfef2f2 : const Color(0xFFFFFFFF)),
                        border: Border(
                          right: const BorderSide(color: WebPalette.neutral200),
                          bottom: const BorderSide(color: WebPalette.neutral200),
                        ),
                      ),
                      child: Text(
                        day.toString().padLeft(2, '0'),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: isToday ? FontWeight.bold : FontWeight.w600,
                          color: isToday
                              ? WebPalette.info500
                              : (isSunday ? WebPalette.danger500 : WebPalette.neutral700),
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
                          color: isSunday ? WebPalette.warning50Xfff7ed.withValues(alpha: 0.3) : Colors.white,
                          border: const Border(right: BorderSide(color: WebPalette.neutral200)),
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
                                  decoration: const BoxDecoration(color: WebPalette.danger400Xef4444, shape: BoxShape.circle),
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
              color: WebPalette.info100Xe0f2fe,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: WebPalette.info200Xbae6fd),
            ),
            child: Text(
              remoteLabel,
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.info700X0284c7),
            ),
          );
        }
        if (kind == 'HOLIDAY' || status == 'HOLIDAY') {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
            child: const Text(
              'L',
              style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
            ),
          );
        }
        if (cell.shiftCode.trim().isNotEmpty) {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
            decoration: BoxDecoration(color: WebPalette.neutral50, borderRadius: BorderRadius.circular(6)),
            child: Text(
              cell.shiftCode.trim(),
              style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
            ),
          );
        }
        if (kind == 'OFF') {
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
            decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
            child: Text(
              'attendance.matrix.code_off'.tr(),
              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral400),
            ),
          );
        }
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
          child: Text(
            'attendance.matrix.code_none'.tr(),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral400),
          ),
        );
      }

      // Công tác vào ngày nghỉ / lễ (đơn đã duyệt): ô CT thay cho OFF / L (đồng bộ Web myCellText).
      if (rawDay?.isRestDayTrip ?? false) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: WebPalette.info100Xe0e7ff,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: WebPalette.info200Xc7d2fe),
          ),
          child: Text(
            'attendance.matrix.code_trip'.tr(),
            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.info500X4338ca),
          ),
        );
      }

      if (status == 'HOLIDAY' || (kind == 'HOLIDAY' && cell.workUnits <= 0)) {
        final label = status == 'HOLIDAY' && cell.workUnits > 0 ? '${_fmtWorkUnits(cell.workUnits)}L' : 'L';
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          decoration: BoxDecoration(
            color: WebPalette.success50Xecfdf5,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: WebPalette.success200Xa7f3d0),
          ),
          child: Text(
            label,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
          ),
        );
      }

      if (cell.isLeave) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: const Color(0xFFF3E8FF),
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: WebPalette.info100Xddd6fe),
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
            color: WebPalette.info100Xe0f2fe,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: WebPalette.info200Xbae6fd),
          ),
          child: Text(
            remoteLabel,
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.info700X0284c7),
          ),
        );
      }
      if (cell.isAbnormal || status == 'ABSENT' || status == 'ABNORMAL') {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(
            color: WebPalette.danger50Xfee2e2,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: WebPalette.danger100Xfecaca),
          ),
          child: Text(
            'attendance.matrix.code_abnormal'.tr(),
            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.danger500),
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
            color: isDeficitOrLate ? WebPalette.danger50Xfee2e2 : WebPalette.success50Xecfdf5,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: isDeficitOrLate ? WebPalette.danger100Xfecaca : WebPalette.success200Xa7f3d0),
          ),
          child: Text(
            unitsText,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.bold,
              color: isDeficitOrLate ? WebPalette.danger500 : WebPalette.success600X059669,
            ),
          ),
        );
      }
      if (cell.isLate) {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
          decoration: BoxDecoration(
            color: WebPalette.primary100Xfef3c7,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: WebPalette.primary300Xfde68a),
          ),
          child: Text(
            'attendance.matrix.code_late'.tr(),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.warning600Xd97706),
          ),
        );
      }
      if (status == 'OFF' || kind == 'OFF') {
        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
          decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
          child: Text(
            'attendance.matrix.code_off'.tr(),
            style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral400),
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
        decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
        child: Text(
          'attendance.matrix.code_none'.tr(),
          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral400),
        ),
      );
    }

    if (record.status == 'VALID') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: WebPalette.success50Xecfdf5,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: WebPalette.success200Xa7f3d0),
        ),
        child: Text(
          'attendance.matrix.code_present'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
        ),
      );
    } else if (record.status == 'LATE') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
        decoration: BoxDecoration(
          color: WebPalette.primary100Xfef3c7,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: WebPalette.primary300Xfde68a),
        ),
        child: Text(
          'attendance.matrix.code_late'.tr(),
          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.warning600Xd97706),
        ),
      );
    } else if (record.status == 'ABNORMAL' || record.status == 'ABSENT') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: WebPalette.danger50Xfee2e2,
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: WebPalette.danger100Xfecaca),
        ),
        child: Text(
          'attendance.matrix.code_abnormal'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.danger500),
        ),
      );
    } else if (record.status == 'APPROVED_CORRECTION') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
        decoration: BoxDecoration(
          color: const Color(0xFFF3E8FF),
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: WebPalette.info100Xddd6fe),
        ),
        child: Text(
          'attendance.matrix.code_present'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
        ),
      );
    } else if (record.status == 'LEAVE') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(color: const Color(0xFFF3E8FF), borderRadius: BorderRadius.circular(6)),
        child: Text(
          'attendance.matrix.code_leave'.tr(),
          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF7C3AED)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(6)),
      child: Text(
        'attendance.matrix.code_none'.tr(),
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral400),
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
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'attendance.history.legend_title'.tr(),
                style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
              ),
              Text(
                'attendance.history.legend_period'.tr(args: {'month': widget.selectedMonth}),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _buildLegendChip(
                '1',
                'Công chuẩn',
                WebPalette.success50Xecfdf5,
                WebPalette.success600X059669,
                WebPalette.success200Xa7f3d0,
              ),
              _buildLegendChip(
                '1P',
                'Nghỉ có lương',
                WebPalette.success50Xecfdf5,
                WebPalette.success600X059669,
                WebPalette.success200Xa7f3d0,
              ),
              _buildLegendChip(
                '1L',
                'Ngày lễ',
                WebPalette.success50Xecfdf5,
                WebPalette.success600X059669,
                WebPalette.success200Xa7f3d0,
              ),
              _buildLegendChip(
                '1CT',
                'Công tác',
                WebPalette.success50Xecfdf5,
                WebPalette.success600X059669,
                WebPalette.success200Xa7f3d0,
              ),
              _buildLegendChip(
                '0.49',
                'Đi trễ / về sớm / thiếu công',
                WebPalette.danger50Xfee2e2,
                WebPalette.danger500,
                WebPalette.danger100Xfecaca,
              ),
              _buildLegendChip(
                '0',
                'Thiếu dữ liệu chấm công',
                WebPalette.danger50Xfee2e2,
                WebPalette.danger500,
                WebPalette.danger100Xfecaca,
              ),
              _buildLegendChip(
                'ON',
                'Làm việc từ xa cả ngày',
                WebPalette.info100Xe0f2fe,
                WebPalette.info700X0284c7,
                WebPalette.info200Xbae6fd,
              ),
              _buildLegendChip(
                'ON/2',
                'Nửa ngày làm việc từ xa',
                WebPalette.info100Xe0f2fe,
                WebPalette.info700X0284c7,
                WebPalette.info200Xbae6fd,
              ),
              _buildLegendChip(
                '•',
                'Có đơn chờ duyệt',
                WebPalette.danger50Xfef2f2,
                WebPalette.danger400Xef4444,
                WebPalette.danger100Xfecaca,
              ),
              _buildLegendChip(
                'OFF',
                'Ngày nghỉ',
                WebPalette.neutral100,
                WebPalette.neutral600,
                WebPalette.neutral300,
              ),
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
        Text(label, style: const TextStyle(fontSize: 11, color: WebPalette.neutral600)),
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

    int workedDays = 0;
    int lateDays = 0;
    int earlyDays = 0;
    int abnormalDays = 0;
    int totalLateMinutes = 0;
    int totalEarlyMinutes = 0;

    // Đi trễ và về sớm đếm riêng: một ngày vừa trễ vừa sớm là hai lượt (một trễ, một sớm).
    for (var r in dayRecordMap.values) {
      if (const {'VALID', 'APPROVED_CORRECTION', 'LATE', 'EARLY_LEAVE', 'LATE_EARLY'}.contains(r.status)) workedDays++;
      if (r.lateMinutes > 0) {
        lateDays++;
        totalLateMinutes += r.lateMinutes;
      }
      if (r.earlyLeaveMinutes > 0) {
        earlyDays++;
        totalEarlyMinutes += r.earlyLeaveMinutes;
      }
      if (r.status == 'ABNORMAL') abnormalDays++;
    }

    final standardDays = summary?.standardWorkDays ?? 0.0;
    final actualWorkDays = summary?.actualWorkDays ?? workedDays.toDouble();
    final lateCount = summary?.lateDays ?? lateDays;
    final lateMins = summary?.lateMinutes ?? totalLateMinutes;
    final earlyCount = summary?.earlyDays ?? earlyDays;
    final earlyMins = summary?.earlyMinutes ?? totalEarlyMinutes;
    final leaveDays = summary?.leaveDays ?? 0.0;
    final absentCount = summary?.absentDays ?? 0;
    final otHours = summary?.otHours ?? 0.0;
    final abnormalCount = summary?.abnormalDays ?? abnormalDays;
    final tripCount = summary?.tripDays ?? 0;
    final unscheduledCount = summary?.unscheduledDays ?? 0;
    final absenceChips = <(String, int, Color, Color, Color)>[
      ('hrm_absence.day.paid'.tr(), summary?.absenceWithPayMinutes ?? 0, WebPalette.success50Xecfdf5, WebPalette.success200Xa7f3d0, WebPalette.success700X047857),
      ('hrm_absence.day.unpaid'.tr(), summary?.absenceUnpaidMinutes ?? 0, WebPalette.warning50Xfff7ed, WebPalette.warning200Xfed7aa, WebPalette.warning600Xc2410c),
      ('hrm_absence.day.unauthorized'.tr(), summary?.absenceUnauthorizedMinutes ?? 0, WebPalette.danger50Xfef2f2, WebPalette.danger100Xfecaca, WebPalette.danger600Xb91c1c),
    ].where((c) => c.$2 > 0).toList();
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
                value: _fmtWorkUnits(actualWorkDays),
                unit: '/ ${standardDays % 1 == 0 ? standardDays.toInt() : standardDays.toStringAsFixed(1)}',
                hint: summary?.standardHint ?? 'attendance.detail.standard_hint'.tr(),
                icon: LucideIcons.calendar,
                iconColor: WebPalette.success600X059669,
                iconBg: WebPalette.success50Xecfdf5,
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
                icon: LucideIcons.clock,
                iconColor: WebPalette.warning500Xea580c,
                iconBg: WebPalette.warning50Xfff7ed,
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
                icon: LucideIcons.history,
                iconColor: const Color(0xFF7C3AED),
                iconBg: WebPalette.neutral100Xf5f3ff,
                isAlert: earlyCount > 0,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildWebKpiCard(
                label: 'attendance.detail.leave'.tr(),
                value: leaveDays % 1 == 0 ? '${leaveDays.toInt()}' : leaveDays.toStringAsFixed(1),
                unit: 'attendance.detail.unit_days'.tr(),
                icon: LucideIcons.calendarRange,
                iconColor: WebPalette.info500,
                iconBg: WebPalette.neutral100Xeff6ff,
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
                icon: LucideIcons.alarmClockOff,
                iconColor: WebPalette.danger500,
                iconBg: WebPalette.danger50Xfef2f2,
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
                icon: LucideIcons.timer,
                iconColor: WebPalette.info700X0284c7,
                iconBg: WebPalette.neutral100Xf0f9ff,
              ),
            ),
          ],
        ),

        // Extras Chips (Matching Web extras: Bất thường, Công tác, Chưa có ca)
        if (abnormalCount > 0 || tripCount > 0 || unscheduledCount > 0 || absenceChips.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final c in absenceChips)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: c.$3,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: c.$4),
                  ),
                  child: Text(
                    '${c.$1} ${absenceRangeLength(c.$2)}',
                    style: TextStyle(fontSize: 11, color: c.$5, fontWeight: FontWeight.bold),
                  ),
                ),
              if (abnormalCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: WebPalette.danger50Xfef2f2,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: WebPalette.danger100Xfecaca),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'attendance.detail.abnormal_label'.tr(),
                        style: const TextStyle(fontSize: 11, color: WebPalette.danger600Xb91c1c, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': abnormalCount}),
                        style: const TextStyle(fontSize: 11, color: WebPalette.danger600Xb91c1c, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              if (tripCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100Xeef2ff,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: WebPalette.info200Xc7d2fe),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'attendance.detail.trip_label'.tr(),
                        style: const TextStyle(fontSize: 11, color: WebPalette.info500X4338ca, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': tripCount}),
                        style: const TextStyle(fontSize: 11, color: WebPalette.info500X4338ca, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              if (unscheduledCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: WebPalette.primary50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: WebPalette.primary300Xfde68a),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'attendance.detail.unscheduled_label'.tr(),
                        style: const TextStyle(fontSize: 11, color: WebPalette.warning700Xb45309, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': unscheduledCount}),
                        style: const TextStyle(fontSize: 11, color: WebPalette.warning700Xb45309, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
        const SizedBox(height: 14),

        // List of days with records (chỉ gồm ngày đã chấm công / có công thực tế / nghỉ phép đã duyệt, không đưa ngày tương lai hoặc đơn chưa duyệt)
        Builder(
          builder: (context) {
            final activeDays = <int>[];
            for (var index = 0; index < daysInMonth; index++) {
              final day = daysInMonth - index;
              final r = dayRecordMap[day];
              final cell = boardCellMap[day];
              final rawStatus = (cell?.status ?? '').toUpperCase();
              final isFuture = rawStatus == 'FUTURE' || rawStatus == 'NO_SCHEDULE';
              final hasPunch =
                  (cell?.firstIn != null && cell!.firstIn!.isNotEmpty) ||
                  (r?.firstCheckInAt != null && r!.firstCheckInAt!.isNotEmpty);
              final hasApprovedLeave =
                  cell != null &&
                  cell.isLeave &&
                  !isFuture &&
                  (rawStatus == 'ANNUAL_LEAVE' ||
                      rawStatus == 'PAID_LEAVE' ||
                      rawStatus == 'UNPAID_LEAVE' ||
                      rawStatus == 'TRIP' ||
                      rawStatus == 'LEAVE');
              final hasActivity =
                  hasPunch ||
                  hasApprovedLeave ||
                  (cell?.rawBoardDay?.isRestDayTrip ?? false) ||
                  (cell != null && !isFuture && (cell.workUnits > 0 || cell.isLate || cell.isAbnormal));
              if (hasActivity) activeDays.add(day);
            }

            return Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'attendance.detail.recorded_days_title'.tr(),
                        style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      Text(
                        'attendance.detail.days_count'.tr(args: {'count': activeDays.length}),
                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (activeDays.isEmpty)
                    Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          'attendance.detail.no_data_month'.tr(),
                          style: const TextStyle(color: WebPalette.neutral400),
                        ),
                      ),
                    )
                  else
                    ...activeDays.map((day) {
                      final r = dayRecordMap[day];
                      final cell = boardCellMap[day];
                      final dateStr = '$year-${month.toString().padLeft(2, '0')}-${day.toString().padLeft(2, '0')}';
                      final weekday = DateTime(year, month, day).weekday;
                      final weekdayShort = [
                        'attendance.weekday_short.mon'.tr(),
                        'attendance.weekday_short.tue'.tr(),
                        'attendance.weekday_short.wed'.tr(),
                        'attendance.weekday_short.thu'.tr(),
                        'attendance.weekday_short.fri'.tr(),
                        'attendance.weekday_short.sat'.tr(),
                        'attendance.weekday_short.sun'.tr(),
                      ][weekday - 1];

                      final inTime = cell?.firstIn?.isNotEmpty == true
                          ? cell!.firstIn!
                          : _formatTime(r?.firstCheckInAt);
                      final outTime = cell?.lastOut?.isNotEmpty == true
                          ? cell!.lastOut!
                          : _formatTime(r?.lastCheckOutAt);
                      final hasTime =
                          (inTime != '--:--' && inTime.isNotEmpty) || (outTime != '--:--' && outTime.isNotEmpty);
                      final isLeaveOnly = !hasTime && (cell?.isLeave == true);

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: InkWell(
                          onTap: () => widget.onDaySelected(day, dateStr, r, cell, weekdayShort),
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                            decoration: BoxDecoration(
                              color: WebPalette.neutral50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: WebPalette.neutral200),
                            ),
                            child: Row(
                              children: [
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '$weekdayShort, ${_formatDate(dateStr)}',
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.bold,
                                        color: WebPalette.neutral900,
                                      ),
                                    ),
                                    if (cell?.shiftName.isNotEmpty == true)
                                      Text(
                                        cell!.shiftName,
                                        style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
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
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          fontWeight: FontWeight.w600,
                                          color: Color(0xFF7C3AED),
                                        ),
                                      )
                                    else
                                      Text(
                                        'attendance.detail.in_out'.tr(args: {'in': inTime, 'out': outTime}),
                                        style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                                      ),
                                    if (cell != null && cell.workUnits > 0 && !isLeaveOnly)
                                      Text(
                                        'attendance.detail.work_units'.tr(args: {'count': cell.workUnits}),
                                        style: const TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.bold,
                                          color: WebPalette.info500,
                                        ),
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
          },
        ),
      ],
    );
  }
}
