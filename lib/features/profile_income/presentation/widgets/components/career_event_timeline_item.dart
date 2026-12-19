import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/formatters.dart';
import '../../../data/models/self_service_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Một mốc trong "Lịch sử bổ nhiệm và công tác" (web `career-timeline.tsx` `EventCard`): quyết định, hợp đồng hoặc mốc
/// thay đổi lương, kèm ngày ban hành, hiệu lực từ/đến và nhãn "Chờ hiệu lực" / "Đã hết hiệu lực" / "Đã áp dụng".
class CareerEventTimelineItem extends StatelessWidget {
  final CareerEventView event;
  final bool isFirst;
  final String Function(dynamic raw) formatDate;

  const CareerEventTimelineItem({
    super.key,
    required this.event,
    required this.isFirst,
    required this.formatDate,
  });

  String _heading() {
    final ev = event;
    if (ev.isSalary) {
      final title = ev.title ?? 'profile.work.salary_change_title'.tr();
      final amount = ev.baseSalary != null ? ': ${Formatters.formatCurrency(ev.baseSalary)}' : '';
      return '$title$amount';
    }
    final title = ev.title ?? 'profile.work.contract_labor'.tr();
    return ev.isDecision && ev.positionName != null ? '$title: ${ev.positionName}' : title;
  }

  String _dateRange() {
    final from = formatDate(event.effectiveDate);
    final to = event.rangeEnd;
    if (event.isDecision) {
      return to != null
          ? 'profile.work.effective_from_to'.tr(args: {'from': from, 'to': formatDate(to)})
          : 'profile.work.effective_from'.tr(args: {'from': from});
    }
    return '$from - ${to != null ? formatDate(to) : 'profile.work.present'.tr()}';
  }

  @override
  Widget build(BuildContext context) {
    final ev = event;
    final (tagText, tagFg, tagBg, tagBorder) = switch (ev.source) {
      CareerEventSource.decision => (
          'profile.work.tag_decision'.tr(),
          WebPalette.info700X1e40af,
          WebPalette.neutral100Xeff6ff,
          WebPalette.info300X93c5fd,
        ),
      CareerEventSource.salary => (
          'profile.work.tag_salary'.tr(),
          const Color(0xFF5B21B6),
          WebPalette.neutral100Xf5f3ff,
          WebPalette.info200Xc4b5fd,
        ),
      CareerEventSource.contract => (
          'profile.work.tag_contract'.tr(),
          WebPalette.neutral600,
          WebPalette.neutral100,
          WebPalette.neutral300,
        ),
    };
    final dotColor = isFirst ? WebPalette.info900X021e73 : WebPalette.neutral400;
    final note = ev.note;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          margin: const EdgeInsets.only(top: 4),
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: dotColor,
            border: Border.all(color: Colors.white, width: 2),
            boxShadow: [BoxShadow(color: dotColor.withValues(alpha: 0.35), spreadRadius: 2)],
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: ev.pending ? WebPalette.primary50 : WebPalette.neutral50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: ev.pending ? WebPalette.primary300Xfde68a : WebPalette.neutral200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        ev.isSalary ? LucideIcons.banknote : LucideIcons.briefcase,
                        size: 14,
                        color: ev.isSalary ? const Color(0xFF6D28D9) : WebPalette.info900X021e73,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            _heading(),
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          _Chip(text: tagText, fg: tagFg, bg: tagBg, border: tagBorder),
                          for (final badge in ev.badges) _badgeChip(badge),
                          if (ev.reference != null)
                            Text(
                              ev.reference!,
                              style: const TextStyle(fontSize: 10.5, fontFamily: 'monospace', color: WebPalette.neutral500),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(LucideIcons.calendar, size: 11, color: WebPalette.neutral400),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _dateRange(),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.info600X1d4ed8),
                      ),
                    ),
                  ],
                ),
                if (ev.isDecision && ev.issueDate != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'profile.work.issue_date'.tr(args: {'date': formatDate(ev.issueDate)}),
                    style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                  ),
                ],
                if (ev.unitName != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(LucideIcons.building2, size: 11, color: WebPalette.neutral400),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'profile.work.unit_label'.tr(args: {'unit': ev.unitName}),
                          style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral600, fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ],
                if (note != null && note.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Text(note, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _badgeChip(CareerEventBadge badge) => switch (badge) {
        CareerEventBadge.pending => _Chip(
            text: 'profile.work.badge_pending'.tr(),
            fg: WebPalette.warning800X92400e,
            bg: WebPalette.primary50,
            border: WebPalette.primary400Xfcd34d,
          ),
        CareerEventBadge.expired => _Chip(
            text: 'profile.work.badge_expired'.tr(),
            fg: WebPalette.neutral600,
            bg: WebPalette.neutral100,
            border: WebPalette.neutral300,
          ),
        CareerEventBadge.applied => _Chip(
            text: 'profile.work.badge_applied'.tr(),
            fg: WebPalette.success700X166534,
            bg: WebPalette.neutral100Xf0fdf4,
            border: WebPalette.success300X86efac,
          ),
      };
}

class _Chip extends StatelessWidget {
  final String text;
  final Color fg;
  final Color bg;
  final Color border;

  const _Chip({required this.text, required this.fg, required this.bg, required this.border});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(color: border),
        ),
        child: Text(text, style: TextStyle(fontSize: 9.5, color: fg, fontWeight: FontWeight.w600)),
      );
}
