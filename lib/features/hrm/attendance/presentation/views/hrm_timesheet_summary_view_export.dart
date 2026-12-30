part of 'hrm_timesheet_summary_view.dart';

extension _HrmTimesheetExport on _HrmTimesheetSummaryViewState {
  Future<void> _exportTimesheetCsv() async {
    final chosen = _selectedTimesheetEmpIds.isNotEmpty
        ? _allTimesheetEmployees.where((e) => _selectedTimesheetEmpIds.contains(e.employeeId)).toList()
        : _filteredTimesheetEmployees;

    if (chosen.isEmpty) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('hrm_ops.timesheet.csv.no_data'.tr()), backgroundColor: WebPalette.danger400Xef4444));
      return;
    }

    final daysInMonth = _daysInSelectedMonth;
    final parts = _timesheetMonthKey.split('-');
    final y = int.tryParse(parts[0]) ?? 2026;
    final m = int.tryParse(parts[1]) ?? 10;
    final now = DateTime.now();

    // Helper to safely format CSV cells with formula injection protection
    String csvCell(dynamic value) {
      if (value == null) return '""';
      String text = value.toString();
      if (text.startsWith('=') ||
          text.startsWith('+') ||
          text.startsWith('-') ||
          text.startsWith('@') ||
          text.startsWith('\t') ||
          text.startsWith('\r')) {
        text = "'$text";
      }
      return '"${text.replaceAll('"', '""')}"';
    }

    // 1. Header row matching web: Mã NV, Họ tên, Đơn vị, [01/10/2026 ... 31/10/2026], [BOARD_TOTAL_COLUMNS]
    final headers = <String>[
      'hrm_ops.timesheet.csv.h.code'.tr(),
      'hrm_ops.timesheet.csv.h.name'.tr(),
      'hrm_ops.timesheet.csv.h.unit'.tr(),
    ];

    for (int d = 1; d <= daysInMonth; d++) {
      final dayStr = d.toString().padLeft(2, '0');
      final monthStr = m.toString().padLeft(2, '0');
      headers.add('$dayStr/$monthStr/$y');
    }

    headers.addAll([
      'hrm_ops.timesheet.csv.h.work'.tr(),
      'hrm_ops.timesheet.csv.h.late'.tr(),
      'hrm_ops.timesheet.csv.h.early'.tr(),
      'hrm_ops.timesheet.csv.h.abnormal'.tr(),
      'hrm_ops.timesheet.csv.h.absent'.tr(),
      'hrm_ops.timesheet.csv.h.annual'.tr(),
      'hrm_ops.timesheet.csv.h.paid'.tr(),
      'hrm_ops.timesheet.csv.h.unpaid'.tr(),
      'hrm_ops.timesheet.csv.h.trip'.tr(),
      'OT',
    ]);

    final rows = <List<String>>[headers];

    // 2. Data rows
    for (final emp in chosen) {
      final row = <String>[emp.employeeCode, emp.employeeName, emp.departmentName ?? ''];

      // Day columns 1..daysInMonth
      for (int d = 1; d <= daysInMonth; d++) {
        final dayStr = '$d';
        final dateKey = '$y-${m.toString().padLeft(2, '0')}-${d.toString().padLeft(2, '0')}';
        final dayObj = emp.days[dayStr] ?? emp.days[dateKey];
        final isSunday = DateTime(y, m, d).weekday == DateTime.sunday;
        final isFuture =
            (y > now.year) || (y == now.year && m > now.month) || (y == now.year && m == now.month && d > now.day);

        String cellVal = '';
        if (dayObj != null) {
          final st = dayObj.status;
          if (isFuture) {
            cellVal = (isSunday || st == 'OFF') ? 'OFF' : (st.isNotEmpty ? st : 'HC');
          } else if (st == 'TRIP') {
            // Công tác, kể cả Chủ nhật / ngày nghỉ / lễ có đơn công tác đã duyệt (đồng bộ Web: ô CT).
            cellVal = 'CT';
          } else if (isSunday || st == 'OFF') {
            cellVal = 'OFF';
          } else if (st == 'PRESENT') {
            cellVal = dayObj.workdayUnits > 0
                ? (dayObj.workdayUnits % 1 == 0
                      ? dayObj.workdayUnits.toInt().toString()
                      : dayObj.workdayUnits.toString())
                : '8';
          } else if (st == 'ABSENT') {
            cellVal = '0';
          } else if (st == 'ABNORMAL') {
            cellVal = '!';
          } else if (st == 'ANNUAL_LEAVE') {
            cellVal = 'PN';
          } else if (st == 'PAID_LEAVE') {
            cellVal = 'CP';
          } else if (st == 'UNPAID_LEAVE') {
            cellVal = 'KL';
          } else if (st == 'HC') {
            cellVal = 'HC';
          } else {
            cellVal = dayObj.workdayUnits > 0
                ? (dayObj.workdayUnits % 1 == 0
                      ? dayObj.workdayUnits.toInt().toString()
                      : dayObj.workdayUnits.toString())
                : (st.isNotEmpty ? st : '0');
          }
        } else {
          cellVal = isSunday ? 'OFF' : (isFuture ? 'HC' : '0');
        }
        row.add(cellVal);
      }

      // Totals columns matching web BOARD_TOTAL_COLUMNS
      final t = emp.totals;
      row.add(t.workdayUnits % 1 == 0 ? t.workdayUnits.toInt().toString() : t.workdayUnits.toString());
      row.add(
        t.lateDays > 0 ? 'hrm_ops.timesheet.csv.late'.tr(args: {'days': t.lateDays, 'minutes': t.lateMinutes}) : '0',
      );
      row.add(
        t.earlyLeaveDays > 0
            ? 'hrm_ops.timesheet.csv.early'.tr(args: {'days': t.earlyLeaveDays, 'minutes': t.earlyLeaveMinutes})
            : '0',
      );
      row.add(t.abnormalDays % 1 == 0 ? t.abnormalDays.toInt().toString() : t.abnormalDays.toString());
      row.add(t.absentDays % 1 == 0 ? t.absentDays.toInt().toString() : t.absentDays.toString());
      row.add(t.annualLeaveDays % 1 == 0 ? t.annualLeaveDays.toInt().toString() : t.annualLeaveDays.toString());
      row.add(t.paidLeaveDays % 1 == 0 ? t.paidLeaveDays.toInt().toString() : t.paidLeaveDays.toString());
      row.add(t.unpaidLeaveDays % 1 == 0 ? t.unpaidLeaveDays.toInt().toString() : t.unpaidLeaveDays.toString());
      row.add(t.tripDays % 1 == 0 ? t.tripDays.toInt().toString() : t.tripDays.toString());
      row.add(t.otMinutes > 0 ? '${(t.otMinutes / 60).toStringAsFixed(1)}h (${t.otMinutes}p)' : '0');

      rows.add(row);
    }

    // 3. Assemble CSV string with UTF-8 BOM
    final csvContent = '\uFEFF${rows.map((r) => r.map(csvCell).join(',')).join('\r\n')}';
    final bytes = Uint8List.fromList(utf8.encode(csvContent));
    final fileName = 'bang-cong-$_timesheetMonthKey.csv';

    String? savedFilePath;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$fileName');
      await file.writeAsBytes(bytes, flush: true);
      savedFilePath = file.path;
    } catch (e) {
      debugPrint('[HrmHubScreen] File write error: $e');
    }

    // 4. Trigger system native share/download sheet
    try {
      await Printing.sharePdf(bytes: bytes, filename: fileName);
    } catch (e) {
      debugPrint('[HrmHubScreen] Printing.sharePdf error: $e');
    }

    // 5. Show Export Information & Action Bottom Sheet
    if (!mounted) return;
    _showCsvExportedBottomSheet(
      fileName: fileName,
      fileSizeKb: (bytes.length / 1024).toStringAsFixed(1),
      employeeCount: chosen.length,
      savedPath: savedFilePath,
      csvContent: csvContent,
      bytes: bytes,
    );
  }

  void _showCsvExportedBottomSheet({
    required String fileName,
    required String fileSizeKb,
    required int employeeCount,
    required String? savedPath,
    required String csvContent,
    required Uint8List bytes,
  }) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: WebPalette.success50Xdcfce7, borderRadius: BorderRadius.circular(10)),
                  child: const Icon(LucideIcons.circleCheck, color: WebPalette.success500, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'hrm_ops.timesheet.csv.done_title'.tr(),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'hrm_ops.timesheet.csv.done_subtitle'.tr(
                          args: {'period': _timesheetMonthLabel, 'count': employeeCount},
                        ),
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: WebPalette.neutral50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                children: [
                  _buildCsvDetailRow('hrm_ops.timesheet.csv.file_name'.tr(), fileName, isBold: true),
                  const SizedBox(height: 8),
                  _buildCsvDetailRow('hrm_ops.timesheet.csv.size'.tr(), '$fileSizeKb KB'),
                  const SizedBox(height: 8),
                  _buildCsvDetailRow(
                    'hrm_ops.timesheet.csv.employees'.tr(),
                    'hrm_ops.timesheet.csv.employee_count'.tr(args: {'count': employeeCount}),
                  ),
                  const SizedBox(height: 8),
                  _buildCsvDetailRow('hrm_ops.timesheet.csv.encoding'.tr(), 'hrm_ops.timesheet.csv.encoding_val'.tr()),
                  if (savedPath != null) ...[
                    const SizedBox(height: 8),
                    _buildCsvDetailRow('hrm_ops.timesheet.csv.saved_at'.tr(), savedPath, isSmall: true),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: csvContent));
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('hrm_ops.timesheet.csv.copied'.tr()),
                          backgroundColor: WebPalette.success500,
                          duration: Duration(seconds: 2),
                        ),
                      );
                    },
                    icon: const Icon(LucideIcons.copy, size: 16),
                    label: Text(
                      'hrm_ops.timesheet.csv.copy'.tr(),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: WebPalette.neutral700,
                      backgroundColor: Colors.white,
                      side: const BorderSide(color: WebPalette.neutral300),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () async {
                      await Printing.sharePdf(bytes: bytes, filename: fileName);
                    },
                    icon: const Icon(LucideIcons.share2, size: 16),
                    label: Text(
                      'hrm_ops.timesheet.csv.save_share'.tr(),
                      style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.warning500,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('common.close'.tr(), style: TextStyle(fontSize: 13, color: WebPalette.neutral500)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCsvDetailRow(String label, String value, {bool isBold = false, bool isSmall = false}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 90,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: TextStyle(
              fontSize: isSmall ? 11 : 12,
              color: WebPalette.neutral900,
              fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            ),
          ),
        ),
      ],
    );
  }

  void _showDayDetailModal(HrmBoardEmployee emp, int dayNumber, HrmBoardDay? dayObj, {bool isFuture = false}) {
    final parts = _timesheetMonthKey.split('-');
    final weekday = _getDayWeekdayLabel(dayNumber);
    final dateStr = 'hrm_ops.timesheet.day.date_line'.tr(
      args: {'weekday': weekday, 'date': '${dayNumber.toString().padLeft(2, '0')}/${parts[1]}/${parts[0]}'},
    );

    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Container(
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
                decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        emp.employeeName,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${emp.employeeCode} · $dateStr',
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ],
            ),
            const Divider(height: 20, color: WebPalette.neutral200),

            // Status Row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'hrm_ops.timesheet.day.status_label'.tr(),
                  style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: isFuture
                        ? WebPalette.neutral100
                        : ((dayObj?.status == 'PRESENT' || dayObj?.status == 'HC')
                              ? WebPalette.success50Xdcfce7
                              : WebPalette.danger50Xfee2e2),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isFuture
                          ? WebPalette.neutral300
                          : ((dayObj?.status == 'PRESENT' || dayObj?.status == 'HC')
                                ? WebPalette.success300X86efac
                                : WebPalette.danger100Xfecaca),
                    ),
                  ),
                  child: Text(
                    isFuture
                        ? (dayObj?.status == 'OFF'
                              ? 'hrm_ops.timesheet.day.future_off'.tr()
                              : 'hrm_ops.timesheet.day.future_hc'.tr())
                        : (dayObj?.status == 'HC'
                              ? 'hrm_ops.timesheet.day.hc_full'.tr()
                              : (dayObj?.status == 'PRESENT'
                                    ? 'hrm_ops.timesheet.day.full_work'.tr()
                                    : (dayObj?.status == 'OFF'
                                          ? 'hrm_ops.timesheet.day.off'.tr()
                                          : 'hrm_ops.timesheet.day.absent_nopunch'.tr()))),
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isFuture
                          ? WebPalette.neutral500
                          : ((dayObj?.status == 'PRESENT' || dayObj?.status == 'HC')
                                ? WebPalette.success600X15803d
                                : WebPalette.danger500),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Shift
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'hrm_ops.timesheet.day.shift_label'.tr(),
                  style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                ),
                Text(
                  dayObj?.shiftName ?? 'hrm_ops.timesheet.day.default_shift'.tr(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Punch In/Out
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'hrm_ops.timesheet.day.punch_label'.tr(),
                  style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                ),
                Text(
                  dayObj?.checkIn != null
                      ? 'hrm_ops.timesheet.day.punch'.tr(
                          args: {'in': dayObj!.checkIn, 'out': dayObj.checkOut ?? '--:--'},
                        )
                      : 'hrm_ops.timesheet.day.no_punch'.tr(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                ),
              ],
            ),
            if (dayObj != null && dayObj.lateMinutes > 0) ...[
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'hrm_ops.timesheet.day.late_label'.tr(),
                    style: TextStyle(fontSize: 13, color: WebPalette.danger500),
                  ),
                  Text(
                    'hrm_ops.timesheet.day.late_minutes'.tr(args: {'minutes': dayObj.lateMinutes}),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.danger500),
                  ),
                ],
              ),
            ],
            AbsenceDaySection(
              day: dayObj,
              onCreate: _canCreateAbsenceForOthers && _timesheetPeriodState == 'OPEN'
                  ? (suggestion) {
                      Navigator.pop(ctx);
                      _createAbsenceFor(
                        emp,
                        '$_timesheetMonthKey-${dayNumber.toString().padLeft(2, '0')}',
                        suggestion,
                      );
                    }
                  : null,
            ),
            if (HrmCapabilities.instance.can('hrm.timesheet.adjust') &&
                _timesheetPeriodState != 'LOCKED' &&
                !isFuture) ...[
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openManualDayAdjustDialog(emp, dayNumber, dayObj);
                  },
                  icon: const Icon(LucideIcons.calendarCog, size: 16),
                  label: const Text('Điều chỉnh công thủ công', style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 20),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _openManualDayAdjustDialog(HrmBoardEmployee emp, int dayNum, HrmBoardDay? dayObj) async {
    final workDate = '$_timesheetMonthKey-${dayNum.toString().padLeft(2, '0')}';
    final initialHours = dayObj != null && dayObj.workedMinutes > 0
        ? (dayObj.workedMinutes / 60).toStringAsFixed(1)
        : '8';
    final hoursCtrl = TextEditingController(text: initialHours);
    final reasonCtrl = TextEditingController();
    bool submitting = false;

    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: Text(
            'Điều chỉnh công ngày $dayNum',
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${emp.employeeName} (${emp.employeeCode})',
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: hoursCtrl,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: InputDecoration(
                  labelText: 'Số giờ công tính lương (ví dụ: 8 hoặc 4)',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: reasonCtrl,
                maxLines: 2,
                decoration: InputDecoration(
                  labelText: 'Lý do điều chỉnh',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: submitting ? null : () => Navigator.pop(dialogCtx), child: const Text('Hủy')),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      final hrs = double.tryParse(hoursCtrl.text.trim().replaceAll(',', '.'));
                      final reason = reasonCtrl.text.trim();
                      if (hrs == null || hrs < 0 || reason.isEmpty) {
                        ScaffoldMessenger.of(dialogCtx).showSnackBar(
                          const SnackBar(content: Text('Vui lòng nhập số giờ hợp lệ và lý do điều chỉnh')),
                        );
                        return;
                      }
                      setDialogState(() => submitting = true);
                      final success = await _attendanceService.adjustTimesheetDay(
                        monthKey: _timesheetMonthKey,
                        employeeId: emp.employeeId,
                        workDate: workDate,
                        paidMinutes: (hrs * 60).round(),
                        reason: reason,
                      );
                      if (dialogCtx.mounted) Navigator.pop(dialogCtx, success);
                    },
              style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
              child: submitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Text('Lưu điều chỉnh'),
            ),
          ],
        ),
      ),
    );
    hoursCtrl.dispose();
    reasonCtrl.dispose();

    if (ok == true && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Đã điều chỉnh công thành công'),
          backgroundColor: WebPalette.success600X059669,
          behavior: SnackBarBehavior.floating,
        ),
      );
      _shiftTimesheetMonth(0);
    } else if (ok == false && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không thể điều chỉnh công. Vui lòng thử lại.'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }
}
