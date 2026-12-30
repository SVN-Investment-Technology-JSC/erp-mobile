import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/hrm_attendance_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../hrm/absence/domain/absence_logic.dart';
import '../../../../hrm/absence/domain/absence_models.dart';
import '../../../../hrm/absence/presentation/absence_day_section.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

part 'attendance_day_request_modals.dart';

String _formatTime(String? isoString) {
  if (isoString == null || isoString.isEmpty) return '--:--';
  final dt = DateTime.tryParse(isoString);
  if (dt != null) {
    final vn = (dt.isUtc || isoString.endsWith('Z')) ? dt.toLocal() : dt;
    return '${vn.hour.toString().padLeft(2, '0')}:${vn.minute.toString().padLeft(2, '0')}';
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
  final vn = dt.toLocal();
  return '${vn.day.toString().padLeft(2, '0')}/${vn.month.toString().padLeft(2, '0')}/${vn.year}';
}

int _timeToMinutes(String timeStr) {
  final match = RegExp(r'(\d{1,2}):(\d{2})').firstMatch(timeStr);
  if (match == null) return 0;
  final h = int.tryParse(match.group(1)!) ?? 0;
  final m = int.tryParse(match.group(2)!) ?? 0;
  return h * 60 + m;
}

class _TimelineEvent {
  final String label;
  final String time;
  final String? note;
  final bool isAlert;
  final bool isSuccess;
  final int orderPriority;

  _TimelineEvent({
    required this.label,
    required this.time,
    this.note,
    this.isAlert = false,
    this.isSuccess = false,
    this.orderPriority = 0,
  });
}
void showAttendanceDayDetailModal(
  BuildContext context, {
  required int day,
  required String dateStr,
  required AttendanceRecord? record,

  required TimesheetCell? boardCell,
  required String weekdayStr,
  required List<AttendanceRecord> history,
  required HrmTimesheetBoard? timesheetBoard,
  required Function(AttendanceRecord? item) onOpenCorrectionDialog,

  /// Nút "Tạo đơn vắng mặt" ở ngày có gợi ý; null thì không hiện nút (không có quyền tạo đơn hoặc tháng đã chốt).
  void Function(AbsenceSuggestion suggestion)? onCreateAbsence,
}) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final rawDay = boardCell?.rawBoardDay;

        // Today comparison
        final now = DateTime.now();
        final todayStr = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
        final isToday = dateStr == todayStr;
        final isFuture = dateStr.compareTo(todayStr) > 0 || (rawDay?.status == 'FUTURE');

        // Status pill matching Web dayStatusPill
        String statusLabel = 'attendance.day.status.none'.tr();
        Color statusBg = WebPalette.neutral100;
        Color statusColor = WebPalette.neutral600;
        Color statusBorder = WebPalette.neutral200;

        final rawStatus = rawDay?.status ?? record?.status ?? '';
        final workdayUnits = rawDay?.workdayUnits ?? boardCell?.workUnits ?? (record?.status == 'VALID' ? 1.0 : 0.0);
        final lateMinutes = rawDay?.lateMinutes ?? boardCell?.lateMinutes ?? record?.lateMinutes ?? 0;
        final earlyMinutes = rawDay?.earlyLeaveMinutes ?? boardCell?.earlyMinutes ?? 0;

        if (isFuture) {
          statusLabel = 'attendance.day.status.future'.tr();
          statusBg = WebPalette.neutral100;
          statusColor = WebPalette.neutral600;
          statusBorder = WebPalette.neutral200;
        } else if (rawStatus == 'ABSENT') {
          statusLabel = 'attendance.day.status.absent'.tr();
          statusBg = WebPalette.danger50Xfef2f2;
          statusColor = WebPalette.danger500;
          statusBorder = WebPalette.danger100Xfecaca;
        } else if (rawStatus == 'ABNORMAL') {
          statusLabel = 'attendance.day.status.abnormal'.tr();
          statusBg = WebPalette.neutral50Xfdf4ff;
          statusColor = const Color(0xFFC026D3);
          statusBorder = const Color(0xFFF5D0FE);
        } else if (lateMinutes > 0 || earlyMinutes > 0 || rawStatus == 'LATE' || rawStatus == 'LATE_EARLY' || rawStatus == 'EARLY_LEAVE') {
          statusLabel = earlyMinutes > 0 && lateMinutes > 0
              ? 'attendance.day.status.late_early'.tr()
              : (earlyMinutes > 0 ? 'attendance.day.status.early'.tr() : 'attendance.day.status.late'.tr());
          statusBg = WebPalette.warning50Xfff7ed;
          statusColor = WebPalette.warning500Xea580c;
          statusBorder = WebPalette.warning200Xfed7aa;
        } else if (rawStatus.contains('LEAVE') || (boardCell?.isLeave ?? false)) {
          statusLabel = 'attendance.day.status.leave'.tr();
          statusBg = WebPalette.neutral100Xeff6ff;
          statusColor = WebPalette.info500;
          statusBorder = WebPalette.info200Xbfdbfe;
        } else if (rawStatus == 'TRIP') {
          // Đồng bộ Web dayStatusPill: công tác (kể cả ngày nghỉ / lễ có đơn công tác đã duyệt, ô CT).
          final dayKind = rawDay?.kind ?? 'WORK';
          statusLabel = dayKind == 'HOLIDAY'
              ? 'attendance.day.status.trip_holiday'.tr()
              : (dayKind == 'OFF' ? 'attendance.day.status.trip_off'.tr() : 'attendance.day.status.trip'.tr());
          statusBg = WebPalette.neutral100Xeef2ff;
          statusColor = WebPalette.info500X4338ca;
          statusBorder = WebPalette.info200Xc7d2fe;
        } else if (rawStatus == 'OFF') {
          statusLabel = 'attendance.day.status.off'.tr();
          statusBg = WebPalette.neutral100;
          statusColor = WebPalette.neutral500;
          statusBorder = WebPalette.neutral300;
        } else if (rawStatus == 'HOLIDAY') {
          statusLabel = 'attendance.day.status.holiday'.tr();
          statusBg = WebPalette.neutral100;
          statusColor = WebPalette.neutral500;
          statusBorder = WebPalette.neutral300;
        } else if (workdayUnits > 0 || (rawDay?.checkIn != null && rawDay!.checkIn!.isNotEmpty) || record?.status == 'VALID') {
          statusLabel = workdayUnits >= 1.0 ? 'attendance.day.status.full'.tr() : 'attendance.day.status.partial'.tr();
          statusBg = workdayUnits >= 1.0 ? WebPalette.success50Xecfdf5 : WebPalette.primary100Xfef3c7;
          statusColor = workdayUnits >= 1.0 ? WebPalette.success600X059669 : WebPalette.warning600Xd97706;
          statusBorder = workdayUnits >= 1.0 ? WebPalette.success200Xa7f3d0 : WebPalette.primary300Xfde68a;
        }

        // Subtitle text: "Hôm nay", "Chưa tới ngày", "Đã qua"
        String subtitleText = isToday ? 'attendance.day.subtitle.today'.tr() : (isFuture ? 'attendance.day.status.future'.tr() : 'attendance.day.subtitle.past'.tr());
        if (rawDay?.holidayName != null && rawDay!.holidayName!.isNotEmpty) {
          subtitleText += 'attendance.day.subtitle.holiday'.tr(args: {'name': rawDay.holidayName});
        }
        if (!isFuture && (rawDay?.isRestDayTrip ?? false)) {
          subtitleText += rawDay!.kind == 'HOLIDAY' && rawDay.workdayUnits > 0
              ? 'attendance.day.subtitle.rest_trip_holiday'.tr()
              : 'attendance.day.subtitle.rest_trip'.tr();
        }

        // 4 KPI tiles values (matching Web):
        final workedMinutes = rawDay?.workedMinutes ?? record?.workedMinutes ?? 0;
        final totalWorkedHours = (workedMinutes / 60.0).toStringAsFixed(1);
        final paidMinutes = rawDay?.paidMinutes ?? (workdayUnits * 480).toInt();
        final paidHours = (paidMinutes / 60.0).toStringAsFixed(1);
        final checkInTime = rawDay?.checkIn?.isNotEmpty == true
            ? rawDay!.checkIn!
            : (boardCell?.firstIn?.isNotEmpty == true
                ? boardCell!.firstIn!
                : (record?.firstCheckInAt != null ? _formatTime(record!.firstCheckInAt) : '--:--'));
        final checkOutTime = rawDay?.checkOut?.isNotEmpty == true
            ? rawDay!.checkOut!
            : (boardCell?.lastOut?.isNotEmpty == true
                ? boardCell!.lastOut!
                : (record?.lastCheckOutAt != null ? _formatTime(record!.lastCheckOutAt) : '--:--'));

        // Real Shift info from API
        final shiftName = rawDay?.shiftName ?? boardCell?.shiftName ?? 'attendance.day.default_shift'.tr();
        final shiftStart = rawDay?.shiftStart ?? '07:30';
        final shiftEnd = rawDay?.shiftEnd ?? '17:00';
        final shiftBreakStart = rawDay?.shiftBreakStart ?? '11:30';
        final shiftBreakEnd = rawDay?.shiftBreakEnd ?? '13:00';
        final shiftBreakMinutes = rawDay?.shiftBreakMinutes ?? 90;
        final scheduledMinutes = rawDay?.scheduledMinutes ?? 480;
        final scheduledHours = (scheduledMinutes / 60.0).round();

        // Requests for THIS SPECIFIC DAY (đơn từ của ngày nào thì chỉ hiển thị ngày đó)
        final dayRequests = <HrmDayRequest>[];
        if (rawDay != null && rawDay.requests.isNotEmpty) {
          dayRequests.addAll(rawDay.requests);
        } else if (timesheetBoard?.myEmployee != null) {
          final d = timesheetBoard!.myEmployee!.days[dateStr];
          if (d != null && d.requests.isNotEmpty) {
            dayRequests.addAll(d.requests);
          }
        }

        int modalTab = 0;
        bool isShiftInfoOpen = true;

        return StatefulBuilder(
          builder: (context, setModalState) {
            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.88,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Top Drag Handle
                  const SizedBox(height: 10),
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: WebPalette.neutral300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),

                  // Tab Switcher Header (Chi tiết ngày vs Đơn từ trong ngày)
                  Container(
                    decoration: const BoxDecoration(
                      border: Border(bottom: BorderSide(color: WebPalette.neutral200, width: 1)),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setModalState(() => modalTab = 0),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: modalTab == 0 ? WebPalette.warning600Xd97706 : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              child: Text(
                                'attendance.day.tab.detail'.tr(),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: modalTab == 0 ? FontWeight.bold : FontWeight.w500,
                                  color: modalTab == 0 ? WebPalette.neutral900 : WebPalette.neutral500,
                                ),
                              ),
                            ),
                          ),
                        ),
                        Expanded(
                          child: InkWell(
                            onTap: () => setModalState(() => modalTab = 1),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                border: Border(
                                  bottom: BorderSide(
                                    color: modalTab == 1 ? WebPalette.warning600Xd97706 : Colors.transparent,
                                    width: 2.5,
                                  ),
                                ),
                              ),
                              child: Text(
                                'attendance.day.tab.requests'.tr(args: {'count': dayRequests.length}),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: modalTab == 1 ? FontWeight.bold : FontWeight.w500,
                                  color: modalTab == 1 ? WebPalette.neutral900 : WebPalette.neutral500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Body Content
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(16),
                      child: modalTab == 0
                          ? _buildModalDayTab(
                              context: context,
                              weekdayStr: weekdayStr,
                              dateStr: dateStr,
                              subtitleText: subtitleText,
                              statusLabel: statusLabel,
                              statusBg: statusBg,
                              statusColor: statusColor,
                              statusBorder: statusBorder,
                              totalWorkedHours: totalWorkedHours,
                              paidHours: paidHours,
                              checkInTime: checkInTime,
                              checkOutTime: checkOutTime,
                              lateMinutes: lateMinutes,
                              earlyMinutes: earlyMinutes,
                              shiftName: shiftName,
                              shiftStart: shiftStart,
                              shiftEnd: shiftEnd,
                              shiftBreakStart: shiftBreakStart,
                              shiftBreakEnd: shiftBreakEnd,
                              shiftBreakMinutes: shiftBreakMinutes,
                              scheduledHours: scheduledHours,
                              isShiftInfoOpen: isShiftInfoOpen,
                              onToggleShiftInfo: () => setModalState(() => isShiftInfoOpen = !isShiftInfoOpen),
                              rawDay: rawDay,
                              record: record,
                              history: history,
                              boardCell: boardCell,
                              dayRequests: dayRequests,
                              onExplain: () {
                                Navigator.pop(ctx);
                                onOpenCorrectionDialog(record);
                              },
                              onCreateAbsence: onCreateAbsence == null
                                  ? null
                                  : (suggestion) {
                                      Navigator.pop(ctx);
                                      onCreateAbsence(suggestion);
                                    },
                            )
                          : _buildModalRequestsTab(dayRequests),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildModalDayTab({
    required BuildContext context,
    required String weekdayStr,
    required String dateStr,
    required String subtitleText,
    required String statusLabel,
    required Color statusBg,
    required Color statusColor,
    required Color statusBorder,
    required String totalWorkedHours,
    required String paidHours,
    required String checkInTime,
    required String checkOutTime,
    required int lateMinutes,
    required int earlyMinutes,
    required String shiftName,
    required String shiftStart,
    required String shiftEnd,
    required String shiftBreakStart,
    required String shiftBreakEnd,
    required int shiftBreakMinutes,
    required int scheduledHours,
    required bool isShiftInfoOpen,
    required VoidCallback onToggleShiftInfo,
    required HrmBoardDay? rawDay,
    required AttendanceRecord? record,
    required List<AttendanceRecord> history,
    required TimesheetCell? boardCell,
    List<HrmDayRequest> dayRequests = const [],
    required VoidCallback onExplain,
    ValueChanged<AbsenceSuggestion>? onCreateAbsence,
  }) {
    final canExplain = rawDay?.status == 'ABSENT' || rawDay?.status == 'ABNORMAL' || lateMinutes > 0 || earlyMinutes > 0;
    final effectiveRequests = dayRequests.isNotEmpty ? dayRequests : (rawDay?.requests ?? const <HrmDayRequest>[]);

    // Leave info for DayBands banner (P)
    final hasLeave = rawDay?.leave != null || effectiveRequests.any((r) => r.kind == 'LEAVE') || (rawDay?.status != null && rawDay!.status.contains('LEAVE')) || (boardCell?.isLeave ?? false);
    String leaveDesc = 'attendance.day.leave.default_desc'.tr();
    if (rawDay?.leave != null) {
      final lv = rawDay!.leave!;
      final name = lv.reasonName ?? 'attendance.day.leave.name_default'.tr();
      final pay = lv.paid ? 'attendance.day.leave.paid'.tr() : 'attendance.day.leave.unpaid'.tr();
      final annual = lv.annual ? 'attendance.day.leave.deduct_annual'.tr() : '';
      leaveDesc = '$name ($pay$annual)';
    } else {
      final req = effectiveRequests.where((r) => r.kind == 'LEAVE').firstOrNull;
      if (req != null) {
        final name = req.label ?? req.reasonName ?? 'attendance.day.leave.annual_name'.tr();
        final isAnnual = name.toLowerCase().contains('năm');
        leaveDesc = '$name (${'attendance.day.leave.paid'.tr()}${isAnnual ? 'attendance.day.leave.deduct_annual'.tr() : ""})';
      }
    }
    final leaveDaysNum = rawDay?.leave?.days ?? (rawDay?.workdayUnits ?? 1.0);
    final leaveDaysStr = leaveDaysNum == leaveDaysNum.roundToDouble()
        ? 'attendance.day.days'.tr(args: {'count': leaveDaysNum.toInt()})
        : 'attendance.day.days'.tr(args: {'count': leaveDaysNum});

    final hasOt = (rawDay?.otMinutes ?? 0) > 0;
    final hasTrip = rawDay?.tripId != null && rawDay!.tripId!.isNotEmpty;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Header (Icon, Date, Subtitle, Status Badge)
        Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: WebPalette.primary200Xfef9c3, // Soft yellow background as on Web
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(LucideIcons.calendarDays, size: 22, color: WebPalette.info500X4f46e5),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$weekdayStr, ${_formatDate(dateStr)}',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitleText,
                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: statusBg,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: statusBorder),
              ),
              child: Text(
                statusLabel,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: statusColor),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 2. 4 Metric Tiles (Grid 2x2: Tổng giờ làm, Giờ công, Giờ vào, Giờ ra)
        Row(
          children: [
            Expanded(child: _buildDayMetricTile(label: 'attendance.day.metric.total_hours'.tr(), value: totalWorkedHours)),
            const SizedBox(width: 8),
            Expanded(child: _buildDayMetricTile(label: 'attendance.day.metric.paid_hours'.tr(), value: paidHours)),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildDayMetricTile(
                label: 'attendance.day.metric.check_in'.tr(),
                value: checkInTime,
                icon: LucideIcons.logIn,
                iconBg: checkInTime != '--:--'
                    ? (lateMinutes > 0 ? WebPalette.warning50Xfff7ed : WebPalette.success50Xecfdf5)
                    : WebPalette.neutral100,
                iconColor: checkInTime != '--:--'
                    ? (lateMinutes > 0 ? WebPalette.warning500Xea580c : WebPalette.success600X059669)
                    : WebPalette.neutral400,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildDayMetricTile(
                label: 'attendance.day.metric.check_out'.tr(),
                value: checkOutTime,
                icon: LucideIcons.logOut,
                iconBg: checkOutTime != '--:--'
                    ? (earlyMinutes > 0 ? WebPalette.warning50Xfff7ed : WebPalette.success50Xecfdf5)
                    : WebPalette.neutral100,
                iconColor: checkOutTime != '--:--'
                    ? (earlyMinutes > 0 ? WebPalette.warning500Xea580c : WebPalette.success600X059669)
                    : WebPalette.neutral400,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 3. Shift Timeline (Dòng thời gian ca làm được sắp xếp theo trình tự thời gian)
        Builder(builder: (context) {
          final timelineEvents = <_TimelineEvent>[];
          if (shiftStart.isNotEmpty && shiftStart != '--:--') {
            timelineEvents.add(_TimelineEvent(
              label: 'attendance.day.timeline.shift_start'.tr(),
              time: shiftStart,
              orderPriority: 1,
            ));
          }
          if (checkInTime != '--:--' && checkInTime.isNotEmpty) {
            timelineEvents.add(_TimelineEvent(
              label: 'attendance.day.timeline.punch_in'.tr(),
              time: checkInTime,
              note: lateMinutes > 0 ? 'attendance.day.timeline.late_note'.tr(args: {'minutes': lateMinutes}) : null,
              isAlert: lateMinutes > 0,
              isSuccess: lateMinutes == 0,
              orderPriority: 0,
            ));
          }
          if (shiftBreakStart.isNotEmpty && shiftBreakStart != '--:--') {
            timelineEvents.add(_TimelineEvent(
              label: 'attendance.day.timeline.break_start'.tr(),
              time: shiftBreakStart,
              orderPriority: 1,
            ));
          }
          if (shiftBreakEnd.isNotEmpty && shiftBreakEnd != '--:--') {
            timelineEvents.add(_TimelineEvent(
              label: 'attendance.day.timeline.break_end'.tr(),
              time: shiftBreakEnd,
              orderPriority: 1,
            ));
          }
          if (shiftEnd.isNotEmpty && shiftEnd != '--:--') {
            timelineEvents.add(_TimelineEvent(
              label: 'attendance.day.timeline.shift_end'.tr(),
              time: shiftEnd,
              orderPriority: 1,
            ));
          }
          if (checkOutTime != '--:--' && checkOutTime.isNotEmpty) {
            timelineEvents.add(_TimelineEvent(
              label: 'attendance.day.timeline.punch_out'.tr(),
              time: checkOutTime,
              note: earlyMinutes > 0 ? 'attendance.day.timeline.early_note'.tr(args: {'minutes': earlyMinutes}) : null,
              isAlert: earlyMinutes > 0,
              isSuccess: earlyMinutes == 0,
              orderPriority: 0,
            ));
          }

          timelineEvents.sort((a, b) {
            final diff = _timeToMinutes(a.time).compareTo(_timeToMinutes(b.time));
            if (diff != 0) return diff;
            return a.orderPriority.compareTo(b.orderPriority);
          });

          return Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < timelineEvents.length; i++)
                  _buildTimelineStep(
                    label: timelineEvents[i].label,
                    time: timelineEvents[i].time,
                    note: timelineEvents[i].note,
                    isAlert: timelineEvents[i].isAlert,
                    isSuccess: timelineEvents[i].isSuccess,
                    isLast: i == timelineEvents.length - 1,
                  ),

                // Note when punch in / punch out are missing (Matching Web text-fuchsia-700)
                if (checkInTime == '--:--' && checkOutTime == '--:--') ...[
                  const SizedBox(height: 8),
                  Text(
                    'attendance.day.timeline.missing_both'.tr(),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFA21CAF), // Fuchsia / Purple matching web
                    ),
                  ),
                ] else if (checkInTime == '--:--') ...[
                  const SizedBox(height: 8),
                  Text(
                    'attendance.day.timeline.missing_in'.tr(),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFA21CAF),
                    ),
                  ),
                ] else if (checkOutTime == '--:--') ...[
                  const SizedBox(height: 8),
                  Text(
                    'attendance.day.timeline.missing_out'.tr(),
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFFA21CAF),
                    ),
                  ),
                ],
              ],
            ),
          );
        }),

        // DayBands (Dải trạng thái: Nghỉ phép / Tăng ca / Công tác)
        if (hasLeave)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: WebPalette.primary50,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.primary100Xfef3c7),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral800,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('attendance.day.letter.leave'.tr(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    leaveDesc,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.warning800X92400e),
                  ),
                ),
                Text(
                  leaveDaysStr,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.warning800X92400e, fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
        if (hasOt)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: WebPalette.neutral100Xf5f3ff,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.info100Xddd6fe),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFF6D28D9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('attendance.day.letter.ot'.tr(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'attendance.day.banner.ot_approved'.tr(),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF5B21B6)),
                  ),
                ),
                Text(
                  'attendance.day.hours_value'.tr(args: {'hours': _formatMinutesToHours(rawDay?.otMinutes)}),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF5B21B6), fontFamily: 'monospace'),
                ),
              ],
            ),
          ),
        if (hasTrip)
          Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: WebPalette.neutral100Xeef2ff,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: WebPalette.info200Xc7d2fe),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.info500X4338ca,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('attendance.day.letter.trip'.tr(), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'attendance.day.banner.trip_approved'.tr(),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.info700X3730a3),
                  ),
                ),
              ],
            ),
          ),

        // Vắng có phép / không phép của ngày và nút "Tạo đơn vắng mặt"
        AbsenceDaySection(day: rawDay, onCreate: onCreateAbsence),

        // Section "Đơn từ áp dụng cho ngày này" (Matching Web DayRequestList)
        if (effectiveRequests.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: WebPalette.neutral50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'attendance.day.applied_requests'.tr(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
                const SizedBox(height: 10),
                ...effectiveRequests.map((req) => _buildAppliedRequestCard(context, req)),
                const SizedBox(height: 4),
                Text(
                  'attendance.day.applied_note'.tr(),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                ),
              ],
            ),
          ),
        ],

        const SizedBox(height: 14),

        // 4. Collapsible "Thông tin ca làm"
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Column(
            children: [
              InkWell(
                onTap: onToggleShiftInfo,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'attendance.day.shift_info.title'.tr(),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                    ),
                    Icon(
                      isShiftInfoOpen ? LucideIcons.chevronUp : LucideIcons.chevronDown,
                      size: 20,
                      color: WebPalette.neutral500,
                    ),
                  ],
                ),
              ),
              if (isShiftInfoOpen) ...[
                const SizedBox(height: 12),
                _buildModalInfoRow(
                  icon: LucideIcons.calendarDays,
                  label: 'attendance.day.shift_info.shift'.tr(),
                  value: '$shiftName ($shiftStart - $shiftEnd)',
                ),
                const SizedBox(height: 10),
                _buildModalInfoRow(
                  icon: LucideIcons.clock,
                  label: 'attendance.day.shift_info.work_time'.tr(),
                  value: 'attendance.day.shift_info.hours'.tr(args: {'count': scheduledHours}),
                ),
                const SizedBox(height: 10),
                _buildModalInfoRow(
                  icon: LucideIcons.timer,
                  label: 'attendance.day.shift_info.break'.tr(),
                  value: '$shiftBreakStart - $shiftBreakEnd (${(shiftBreakMinutes ~/ 60) > 0 ? "${'attendance.day.shift_info.hours_part'.tr(args: {'count': shiftBreakMinutes ~/ 60})} " : ""}${shiftBreakMinutes % 60 > 0 ? 'attendance.day.shift_info.minutes_part'.tr(args: {'count': shiftBreakMinutes % 60}) : ""})',
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. "Xem chi tiết chấm công >" Button (Matching Web MyDayPanel)
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () {
              // Open raw punch log / records for this day
              _showDayPunchesDetailSheet(context, dateStr, rawDay, record, history);
            },
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              side: const BorderSide(color: WebPalette.neutral200),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              backgroundColor: Colors.white,
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'attendance.day.view_punch_detail'.tr(),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.warning700Xb45309,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.warning700Xb45309),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // 6. Action Button (Làm đơn giải trình nếu có sai lệch)
        if (canExplain) ...[
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: onExplain,
              icon: const Icon(LucideIcons.notebookPen, size: 18),
              label: Text('attendance.day.explain_for_day'.tr()),
              style: ElevatedButton.styleFrom(
                backgroundColor: WebPalette.neutral900,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: () => Navigator.pop(context),
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 12),
              side: const BorderSide(color: WebPalette.neutral300),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
            child: Text('common.close'.tr(), style: const TextStyle(color: WebPalette.neutral600)),
          ),
        ),
      ],
    );
  }
