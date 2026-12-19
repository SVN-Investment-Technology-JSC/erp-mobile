import 'package:flutter/material.dart';
import '../../../data/models/hrm_attendance_monitor_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MonitorKpiCard extends StatelessWidget {
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String label;
  final String value;
  final String subText;
  final VoidCallback? onTap;

  const MonitorKpiCard({
    super.key,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subText,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: WebPalette.neutral200),
          boxShadow: const [
            BoxShadow(color: WebPalette.neutral900A04, blurRadius: 4, offset: Offset(0, 1)),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: iconColor, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    label,
                    maxLines: 2,
                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, height: 1.2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    value,
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                  ),
                  Text(
                    subText,
                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral400, fontWeight: FontWeight.w500),
                  ),
                ],
              ),
            ),
            if (onTap != null)
              const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.neutral300),
          ],
        ),
      ),
    );
  }
}

class MonitorAttentionQuickBanner extends StatelessWidget {
  final int count;
  final VoidCallback onTap;

  const MonitorAttentionQuickBanner({
    super.key,
    required this.count,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: WebPalette.danger50Xfef2f2,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: WebPalette.danger100Xfecdd3),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: const BoxDecoration(
                color: WebPalette.danger500,
                shape: BoxShape.circle,
              ),
              child: const Icon(LucideIcons.triangleAlert, color: Colors.white, size: 16),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'att_monitor.banner.title'.tr(args: {'count': count}),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.danger700X991b1b),
                  ),
                  Text(
                    'att_monitor.banner.subtitle'.tr(),
                    style: TextStyle(fontSize: 11, color: WebPalette.danger600Xb91c1c),
                  ),
                ],
              ),
            ),
            const Icon(LucideIcons.chevronRight, size: 14, color: WebPalette.danger700X991b1b),
          ],
        ),
      ),
    );
  }
}

class MonitorKpiSection extends StatelessWidget {
  final HrmMonitorSummary summary;
  final bool isToday;
  final void Function({required String tab, required String status}) onSelectKpiFilter;

  const MonitorKpiSection({
    super.key,
    required this.summary,
    required this.isToday,
    required this.onSelectKpiFilter,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: MonitorKpiCard(
                icon: LucideIcons.users,
                iconBg: WebPalette.neutral100Xeff6ff,
                iconColor: WebPalette.info500,
                label: (isToday ? 'att_monitor.kpi.total_today' : 'att_monitor.kpi.total_day').tr(),
                value: '${summary.scheduled}',
                subText: 'att_monitor.kpi.of_people'.tr(args: {'count': summary.totalPeople}),
                onTap: () => onSelectKpiFilter(tab: 'ALL', status: 'ALL'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MonitorKpiCard(
                icon: LucideIcons.circleCheck,
                iconBg: WebPalette.success50Xecfdf5,
                iconColor: WebPalette.success600X059669,
                label: 'att_monitor.kpi.checked_in'.tr(),
                value: '${summary.checkedIn}',
                subText: summary.percentText(summary.checkedIn),
                onTap: () => onSelectKpiFilter(tab: 'CHECKED_IN', status: 'ALL'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: MonitorKpiCard(
                icon: LucideIcons.clock,
                iconBg: WebPalette.danger50Xfef2f2,
                iconColor: WebPalette.danger500,
                label: 'att_monitor.kpi.not_checked_in'.tr(),
                value: '${summary.notCheckedIn}',
                subText: summary.percentText(summary.notCheckedIn),
                onTap: () => onSelectKpiFilter(tab: 'NOT_CHECKED_IN', status: 'ALL'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MonitorKpiCard(
                icon: LucideIcons.triangleAlert,
                iconBg: WebPalette.primary50,
                iconColor: WebPalette.warning600Xd97706,
                label: 'att_monitor.kpi.late'.tr(),
                value: '${summary.late}',
                subText: summary.percentText(summary.late),
                onTap: () => onSelectKpiFilter(tab: 'LATE', status: 'ALL'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: MonitorKpiCard(
                icon: LucideIcons.logOut,
                iconBg: WebPalette.warning50Xfff7ed,
                iconColor: WebPalette.warning500Xea580c,
                label: 'att_monitor.kpi.early_leave'.tr(),
                value: '${summary.earlyLeave}',
                subText: summary.percentText(summary.earlyLeave),
                onTap: () => onSelectKpiFilter(tab: 'EARLY_LEAVE', status: 'ALL'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: MonitorKpiCard(
                icon: LucideIcons.calendarDays,
                iconBg: WebPalette.neutral50Xfaf5ff,
                iconColor: const Color(0xFF7C3AED),
                label: 'att_monitor.kpi.on_leave'.tr(),
                value: '${summary.onLeave}',
                subText: summary.percentText(summary.onLeave),
                onTap: () => onSelectKpiFilter(tab: 'ALL', status: 'ON_LEAVE'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
