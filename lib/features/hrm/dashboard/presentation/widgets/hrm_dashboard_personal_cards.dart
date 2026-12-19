import 'package:flutter/material.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class HrmAnnualLeaveSummary {
  final double total;
  final double used;
  final double pending;
  final double remaining;

  const HrmAnnualLeaveSummary({
    required this.total,
    required this.used,
    required this.pending,
    required this.remaining,
  });
}

/// Số công/ngày như web `formatUnits`: làm tròn 2 số lẻ, bỏ số 0 thừa (1, 0.5, 0.49).
String formatHrmUnits(double v) {
  if (!v.isFinite) return '0';
  final r = (v * 100).round() / 100.0;
  if (r == r.truncateToDouble()) return r.toInt().toString();
  return r.toStringAsFixed(2).replaceAll(RegExp(r'0+$'), '');
}

DateTime nowVietnamTime() {
  return DateTime.now().toUtc().add(const Duration(hours: 7));
}

String vnGreeting(int hour) {
  if (hour < 12) return 'Chào buổi sáng';
  if (hour < 18) return 'Chào buổi chiều';
  return 'Chào buổi tối';
}

String vnWeekdayName(int weekday) {
  switch (weekday) {
    case DateTime.monday:
      return 'Thứ Hai';
    case DateTime.tuesday:
      return 'Thứ Ba';
    case DateTime.wednesday:
      return 'Thứ Tư';
    case DateTime.thursday:
      return 'Thứ Năm';
    case DateTime.friday:
      return 'Thứ Sáu';
    case DateTime.saturday:
      return 'Thứ Bảy';
    default:
      return 'Chủ Nhật';
  }
}

String resolveTodayStateLabel(HrmBoardDay? todayDay, bool hasShift) {
  if (todayDay == null) {
    return hasShift ? 'Chưa vào ca' : 'Chưa có ca';
  }
  switch (todayDay.status.toUpperCase()) {
    case 'PRESENT':
      return todayDay.checkOut != null && todayDay.checkOut!.isNotEmpty
          ? 'Đã hoàn thành ca'
          : 'Đang làm việc';
    case 'LATE':
      return 'Đi trễ';
    case 'EARLY_LEAVE':
      return 'Về sớm';
    case 'LATE_EARLY':
      return 'Đi trễ / Về sớm';
    case 'ANNUAL_LEAVE':
    case 'PAID_LEAVE':
    case 'UNPAID_LEAVE':
      return 'Đang nghỉ phép';
    case 'TRIP':
      return 'Đang công tác';
    case 'OFF':
      return 'Ngày nghỉ';
    case 'HOLIDAY':
      return todayDay.holidayName ?? 'Ngày lễ';
    case 'ABSENT':
      return 'Vắng mặt';
    case 'ABNORMAL':
      return 'Thiếu lượt chấm';
    case 'NO_SCHEDULE':
      return 'Chưa có ca';
    default:
      return hasShift ? 'Chưa vào ca' : 'Chưa có ca';
  }
}

/// Hero Greeting Banner + 4 KPI cards overlapping bottom edge (1:1 với Web `HeroBanner` + `KpiStrip`)
class HrmDashboardHeroSection extends StatelessWidget {
  final String displayName;
  final DateTime vnNow;
  final bool loading;
  final String todayStateLabel;
  final HrmAnnualLeaveSummary? annual;
  final int pendingRequestCount;
  final double workedDays;
  final double standardDays;
  final int monthNumber;
  final VoidCallback onTapRequests;
  final VoidCallback onTapTimesheet;
  final VoidCallback onTapLeave;

  const HrmDashboardHeroSection({
    super.key,
    required this.displayName,
    required this.vnNow,
    required this.loading,
    required this.todayStateLabel,
    required this.annual,
    required this.pendingRequestCount,
    required this.workedDays,
    required this.standardDays,
    required this.monthNumber,
    required this.onTapRequests,
    required this.onTapTimesheet,
    required this.onTapLeave,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = displayName.trim();
    final firstName = trimmed.isEmpty ? '' : trimmed.split(RegExp(r'\s+')).last;
    final dateStr =
        '${vnNow.day.toString().padLeft(2, '0')}/${vnNow.month.toString().padLeft(2, '0')}/${vnNow.year}';
    final clockStr =
        '${vnNow.hour.toString().padLeft(2, '0')}:${vnNow.minute.toString().padLeft(2, '0')}';

    return Column(
      children: [
        // Gradient Hero Banner
        Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 42),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: WebPalette.neutral200),
            gradient: const LinearGradient(
              colors: [WebPalette.info50Xeaf2ff, WebPalette.neutral50Xf3f8ff, WebPalette.info50Xe6f0ff],
              begin: Alignment.centerLeft,
              end: Alignment.centerRight,
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${vnGreeting(vnNow.hour)}${firstName.isNotEmpty ? ', $firstName!' : '!'}',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                        color: WebPalette.info950X0f1f3d,
                        letterSpacing: -0.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${vnWeekdayName(vnNow.weekday)}, $dateStr',
                      style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    clockStr,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: WebPalette.info950X0f1f3d,
                      height: 1.0,
                    ),
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'Giờ Việt Nam (UTC+7)',
                    style: TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ],
          ),
        ),

        // 4 KPI Cards overlapping bottom edge of hero banner
        Transform.translate(
          offset: const Offset(0, -28),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _kpiTile(
                        icon: LucideIcons.calendarCheck,
                        iconBg: WebPalette.success50Xecfdf5,
                        iconColor: WebPalette.success600X059669,
                        valueColor: WebPalette.success700X047857,
                        label: 'Trạng thái hôm nay',
                        value: loading ? '...' : todayStateLabel,
                        onTap: onTapTimesheet,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _kpiTile(
                        icon: LucideIcons.calendarDays,
                        iconBg: WebPalette.neutral100Xeff6ff,
                        iconColor: WebPalette.info500,
                        valueColor: WebPalette.info500,
                        label: 'Phép năm: dùng được / cả năm',
                        value: annual != null
                            ? '${formatHrmUnits(annual!.remaining)} / ${formatHrmUnits(annual!.total)} ngày'
                            : (loading ? '...' : '—'),
                        onTap: onTapLeave,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _kpiTile(
                        icon: LucideIcons.clipboardList,
                        iconBg: WebPalette.warning50Xfff7ed,
                        iconColor: WebPalette.warning500Xea580c,
                        valueColor: WebPalette.warning500Xea580c,
                        label: 'Đơn của tôi',
                        value: loading
                            ? '...'
                            : (pendingRequestCount > 0
                                ? '$pendingRequestCount đang xử lý'
                                : 'Không có đơn chờ'),
                        onTap: onTapRequests,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _kpiTile(
                        icon: LucideIcons.clipboardCheck,
                        iconBg: WebPalette.neutral100Xf5f3ff,
                        iconColor: const Color(0xFF7C3AED),
                        valueColor: const Color(0xFF7C3AED),
                        label: 'Bảng công tháng $monthNumber',
                        value: loading
                            ? '...'
                            : '${formatHrmUnits(workedDays)} / ${formatHrmUnits(standardDays)} ngày',
                        onTap: onTapTimesheet,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _kpiTile({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required Color valueColor,
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: WebPalette.neutral200),
          boxShadow: const [
            BoxShadow(color: WebPalette.neutral900A0a, blurRadius: 6, offset: Offset(0, 2)),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              alignment: Alignment.center,
              child: Icon(icon, size: 18, color: iconColor),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800,
                      color: valueColor,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Card: Phép năm của tôi (Donut progress + 3 dòng + nút Đăng ký nghỉ phép)
class HrmDashboardLeaveCard extends StatelessWidget {
  final HrmAnnualLeaveSummary? annual;
  final VoidCallback onViewDetail;
  final VoidCallback onCreateLeaveRequest;

  const HrmDashboardLeaveCard({
    super.key,
    required this.annual,
    required this.onViewDetail,
    required this.onCreateLeaveRequest,
  });

  @override
  Widget build(BuildContext context) {
    final ratio = (annual != null && annual!.total > 0)
        ? (annual!.remaining / annual!.total).clamp(0.0, 1.0)
        : 0.0;

    return _dashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(title: 'Phép năm của tôi', actionLabel: 'Xem chi tiết', onAction: onViewDetail),
          const SizedBox(height: 12),
          Row(
            children: [
              SizedBox(
                width: 78,
                height: 78,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    SizedBox(
                      width: 74,
                      height: 74,
                      child: CircularProgressIndicator(
                        value: annual != null ? ratio : 0,
                        strokeWidth: 7,
                        backgroundColor: WebPalette.neutral200,
                        valueColor: const AlwaysStoppedAnimation<Color>(WebPalette.success500X10b981),
                      ),
                    ),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          annual != null ? formatHrmUnits(annual!.remaining) : '—',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: WebPalette.neutral900,
                          ),
                        ),
                        if (annual != null)
                          Text(
                            '/ ${formatHrmUnits(annual!.total)}',
                            style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  children: [
                    _leaveRow(
                      WebPalette.info500,
                      'Đã sử dụng',
                      annual != null ? '${formatHrmUnits(annual!.used)} ngày' : '—',
                    ),
                    const SizedBox(height: 8),
                    _leaveRow(
                      WebPalette.success500X10b981,
                      'Dùng được',
                      annual != null ? '${formatHrmUnits(annual!.remaining)} ngày' : '—',
                    ),
                    const SizedBox(height: 8),
                    _leaveRow(
                      WebPalette.neutral400,
                      'Đã đăng ký',
                      annual != null ? '${formatHrmUnits(annual!.pending)} ngày' : '—',
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton(
              onPressed: onCreateLeaveRequest,
              style: OutlinedButton.styleFrom(
                foregroundColor: WebPalette.info500,
                side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              child: const Text(
                'Đăng ký nghỉ phép',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _leaveRow(Color dotColor, String label, String value) {
    return Row(
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(label, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
        const Spacer(),
        Text(
          value,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
        ),
      ],
    );
  }
}

/// Card: Bảng công tháng (Month stepper + legend + lịch T2..CN)
class HrmDashboardMonthCalendarCard extends StatelessWidget {
  final String monthKey; // YYYY-MM
  final bool loading;
  final HrmBoardEmployee? employee;
  final String todayIso;
  final ValueChanged<int> onStepMonth;
  final VoidCallback onViewDetail;

  const HrmDashboardMonthCalendarCard({
    super.key,
    required this.monthKey,
    required this.loading,
    required this.employee,
    required this.todayIso,
    required this.onStepMonth,
    required this.onViewDetail,
  });

  @override
  Widget build(BuildContext context) {
    final parts = monthKey.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = int.tryParse(parts[1]) ?? DateTime.now().month;
    final firstDay = DateTime(year, month, 1);
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final leadingBlanks = (firstDay.weekday - DateTime.monday) % 7;

    return _dashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(
            icon: const Icon(LucideIcons.fileText, size: 17, color: WebPalette.info500),
            title: 'Bảng công tháng',
            actionLabel: 'Xem chi tiết',
            onAction: onViewDetail,
          ),
          const SizedBox(height: 10),
          // Month stepper
          Row(
            children: [
              _stepBtn(LucideIcons.chevronLeft, () => onStepMonth(-1)),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.calendar, size: 13, color: WebPalette.neutral600),
                    const SizedBox(width: 6),
                    Text(
                      'Tháng ${month.toString().padLeft(2, '0')}/$year',
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              _stepBtn(LucideIcons.chevronRight, () => onStepMonth(1)),
              if (loading) ...[
                const SizedBox(width: 10),
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ],
          ),
          const SizedBox(height: 10),
          // Legend
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: const [
              _LegendDot(color: WebPalette.success500X10b981, label: 'Đã chấm công'),
              _LegendDot(color: WebPalette.warning500, label: 'Đi trễ'),
              _LegendDot(color: WebPalette.danger400Xef4444, label: 'Vắng mặt'),
              _LegendDot(color: WebPalette.info500, label: 'Nghỉ phép'),
              _LegendDot(color: WebPalette.neutral300, label: 'Chưa tới'),
            ],
          ),
          const SizedBox(height: 10),
          // Weekday header
          Row(
            children: const [
              _WeekdayCell('T2'),
              _WeekdayCell('T3'),
              _WeekdayCell('T4'),
              _WeekdayCell('T5'),
              _WeekdayCell('T6'),
              _WeekdayCell('T7'),
              _WeekdayCell('CN', isSunday: true),
            ],
          ),
          const SizedBox(height: 6),
          // Calendar grid
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: leadingBlanks + daysInMonth,
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 4,
              crossAxisSpacing: 4,
              childAspectRatio: scaledAspectRatio(context, 1.15),
            ),
            itemBuilder: (context, idx) {
              if (idx < leadingBlanks) return const SizedBox.shrink();
              final dayNum = idx - leadingBlanks + 1;
              final iso = '$year-${month.toString().padLeft(2, '0')}-${dayNum.toString().padLeft(2, '0')}';
              final dayData = employee?.days[iso];
              final isToday = iso == todayIso;
              final dotColor = _dotColorForDay(dayData, iso, todayIso);

              return Container(
                decoration: BoxDecoration(
                  color: isToday ? WebPalette.neutral100Xeff6ff : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: isToday ? Border.all(color: WebPalette.info300X93c5fd) : null,
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      '$dayNum',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: isToday ? FontWeight.w800 : FontWeight.w500,
                        color: isToday ? WebPalette.info600X1d4ed8 : WebPalette.neutral700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Container(
                      width: 5,
                      height: 5,
                      decoration: BoxDecoration(
                        color: dotColor ?? Colors.transparent,
                        shape: BoxShape.circle,
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _stepBtn(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral200),
        ),
        alignment: Alignment.center,
        child: Icon(icon, size: 17, color: WebPalette.neutral600),
      ),
    );
  }

  Color? _dotColorForDay(HrmBoardDay? day, String iso, String todayIso) {
    if (day == null) {
      return iso.compareTo(todayIso) > 0 ? WebPalette.neutral200 : null;
    }
    switch (day.status.toUpperCase()) {
      case 'PRESENT':
      case 'TRIP':
        return WebPalette.success500X10b981;
      case 'LATE':
      case 'EARLY_LEAVE':
      case 'LATE_EARLY':
      case 'ABNORMAL':
        return WebPalette.warning500;
      case 'ABSENT':
        return WebPalette.danger400Xef4444;
      case 'ANNUAL_LEAVE':
      case 'PAID_LEAVE':
      case 'UNPAID_LEAVE':
        return WebPalette.info500;
      case 'FUTURE':
        return WebPalette.neutral300;
      default:
        return null;
    }
  }
}

/// Card: Tổng công tháng N (4 ô: Ngày công, Đi trễ, Thiếu công, Nghỉ phép)
class HrmDashboardMonthTotalsCard extends StatelessWidget {
  final int monthNumber;
  final HrmBoardEmployee? employee;
  final VoidCallback onViewDetail;

  const HrmDashboardMonthTotalsCard({
    super.key,
    required this.monthNumber,
    required this.employee,
    required this.onViewDetail,
  });

  @override
  Widget build(BuildContext context) {
    final totals = employee?.totals;
    final workdays = totals?.workdayUnits ?? 0.0;
    final lateDays = totals?.lateDays ?? 0;
    final missingDays = (totals?.absentDays ?? 0) + (totals?.abnormalDays ?? 0);
    final leaveDays = (totals?.annualLeaveDays ?? 0) + (totals?.paidLeaveDays ?? 0) + (totals?.unpaidLeaveDays ?? 0);

    return _dashboardCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cardHeader(title: 'Tổng công tháng $monthNumber', actionLabel: 'Xem chi tiết', onAction: onViewDetail),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _statBox(
                  bg: WebPalette.success50Xecfdf5,
                  color: WebPalette.success600X059669,
                  icon: LucideIcons.calendarCheck,
                  value: formatHrmUnits(workdays),
                  label: 'Ngày công',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statBox(
                  bg: WebPalette.warning50Xfff7ed,
                  color: WebPalette.warning500Xea580c,
                  icon: LucideIcons.clock,
                  value: '$lateDays',
                  label: 'Đi trễ',
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: _statBox(
                  bg: WebPalette.danger50Xfef2f2,
                  color: WebPalette.danger500,
                  icon: LucideIcons.triangleAlert,
                  value: '$missingDays',
                  label: 'Thiếu công',
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _statBox(
                  bg: WebPalette.neutral100Xf5f3ff,
                  color: const Color(0xFF7C3AED),
                  icon: LucideIcons.calendar,
                  value: '$leaveDays',
                  label: 'Nghỉ phép',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statBox({
    required Color bg,
    required Color color,
    required IconData icon,
    required String value,
    required String label,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Icon(icon, size: 18, color: color),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: color),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
          ),
        ],
      ),
    );
  }
}

class _LegendDot extends StatelessWidget {
  final Color color;
  final String label;

  const _LegendDot({required this.color, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 4),
        Text(label, style: const TextStyle(fontSize: 11, color: WebPalette.neutral600)),
      ],
    );
  }
}

class _WeekdayCell extends StatelessWidget {
  final String text;
  final bool isSunday;

  const _WeekdayCell(this.text, {this.isSunday = false});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Center(
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w700,
            color: isSunday ? WebPalette.danger500 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }
}

Widget _dashboardCard({required Widget child}) {
  return Container(
    width: double.infinity,
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: WebPalette.neutral200),
      boxShadow: const [
        BoxShadow(color: WebPalette.neutral900A06, blurRadius: 6, offset: Offset(0, 2)),
      ],
    ),
    child: child,
  );
}

Widget _cardHeader({
  Widget? icon,
  required String title,
  required String actionLabel,
  required VoidCallback onAction,
}) {
  return Row(
    children: [
      if (icon != null) ...[
        icon,
        const SizedBox(width: 6),
      ],
      Expanded(
        child: Text(
          title,
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
        ),
      ),
      InkWell(
        onTap: onAction,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
              ),
              const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.info500),
            ],
          ),
        ),
      ),
    ],
  );
}
