import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../hrm/absence/domain/absence_logic.dart';
import '../../../data/models/hrm_attendance_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

class MonthlyBoardRequestEntry {
  final HrmDayRequest request;
  final String firstDate;

  const MonthlyBoardRequestEntry({
    required this.request,
    required this.firstDate,
  });
}

List<MonthlyBoardRequestEntry> extractMonthRequests(HrmBoardEmployee? employee) {
  if (employee == null) return const [];
  final seen = <String>{};
  final out = <MonthlyBoardRequestEntry>[];
  final sortedDates = employee.days.keys.toList()..sort();
  for (final date in sortedDates) {
    final day = employee.days[date];
    if (day == null) continue;
    for (final req in day.requests) {
      final key = '${req.kind}:${req.id}';
      if (seen.add(key)) {
        out.add(MonthlyBoardRequestEntry(request: req, firstDate: date));
      }
    }
  }
  return out;
}

/// Tab "Đơn từ trong tháng ({count})" đồng bộ 1:1 với Web `MonthRequestsPanel`
class AttendanceMonthlyRequestsTab extends StatelessWidget {
  final List<MonthlyBoardRequestEntry> requests;
  final ValueChanged<String> onSelectDate;

  const AttendanceMonthlyRequestsTab({
    super.key,
    required this.requests,
    required this.onSelectDate,
  });

  @override
  Widget build(BuildContext context) {
    if (requests.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: WebPalette.neutral200),
        ),
        alignment: Alignment.center,
        child: const Text(
          'Không có đơn từ nào trong tháng này.',
          style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: requests.length,
        separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
        itemBuilder: (context, idx) {
          final entry = requests[idx];
          final req = entry.request;
          final badgeLetter = _letterForKind(req.kind);
          final title = _titleForRequest(req);
          final st = _statusStyle(req.status);
          final subtitle = _timeRangeText(req, entry.firstDate);

          return InkWell(
            onTap: () => onSelectDate(entry.firstDate),
            borderRadius: idx == 0
                ? const BorderRadius.vertical(top: Radius.circular(14))
                : (idx == requests.length - 1
                    ? const BorderRadius.vertical(bottom: Radius.circular(14))
                    : BorderRadius.zero),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    margin: const EdgeInsets.only(top: 1),
                    constraints: const BoxConstraints(minWidth: 26, minHeight: 22),
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral900,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      badgeLetter,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                              decoration: BoxDecoration(
                                color: st.bg,
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: st.border),
                              ),
                              child: Text(
                                st.label,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: st.text,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          subtitle,
                          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                        ),
                        if (req.reasonName != null && req.reasonName!.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            req.reasonName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  String _letterForKind(String kind) {
    switch (kind.toUpperCase()) {
      case 'LEAVE':
        return 'P';
      case 'OT':
        return 'TC';
      case 'TRIP':
        return 'CT';
      case 'CORRECTION':
        return 'GT';
      case 'SHIFT_CHANGE':
        return 'ĐC';
      case 'ABSENCE':
        return 'hrm_absence.day.letter'.tr();
      default:
        return 'KH';
    }
  }

  String _titleForRequest(HrmDayRequest req) {
    if (req.kind.toUpperCase() == 'ABSENCE') {
      return absenceDayLabel(
        fromAt: req.fromAt,
        toAt: req.toAt,
        reasonName: req.reasonName,
        label: req.label,
        treatment: req.absenceTreatment,
      );
    }
    final String base;
    switch (req.kind.toUpperCase()) {
      case 'LEAVE':
        base = 'Nghỉ phép';
      case 'OT':
        base = 'Tăng ca';
      case 'TRIP':
        base = 'Công tác';
      case 'CORRECTION':
        base = 'Giải trình công';
      case 'SHIFT_CHANGE':
        base = 'Đổi ca';
      default:
        base = 'Đơn khác';
    }
    if (req.kind.toUpperCase() != 'CUSTOM' && req.label != null && req.label!.isNotEmpty) {
      return '$base: ${req.label}';
    }
    return req.label?.isNotEmpty == true ? req.label! : base;
  }

  ({String label, Color bg, Color border, Color text}) _statusStyle(String status) {
    switch (status.toUpperCase()) {
      case 'APPROVED':
        return (
          label: 'Đã duyệt',
          bg: WebPalette.success50Xecfdf5,
          border: WebPalette.success200Xa7f3d0,
          text: WebPalette.success700X047857,
        );
      case 'REJECTED':
        return (
          label: 'Từ chối',
          bg: WebPalette.danger50Xfef2f2,
          border: WebPalette.danger100Xfecaca,
          text: WebPalette.danger500,
        );
      default:
        return (
          label: 'Chờ duyệt',
          bg: WebPalette.primary50,
          border: WebPalette.primary300Xfde68a,
          text: WebPalette.warning700Xb45309,
        );
    }
  }

  String _timeRangeText(HrmDayRequest req, String fallbackDate) {
    final from = _formatVnDateTime(req.fromAt);
    final to = _formatVnDateTime(req.toAt);
    if (from != null && to != null) return '$from → $to';
    if (from != null) return from;
    final parts = fallbackDate.split('-');
    if (parts.length == 3) return '${parts[2]}/${parts[1]}/${parts[0]}';
    return fallbackDate;
  }

  String? _formatVnDateTime(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final parsed = DateTime.tryParse(iso);
    if (parsed == null) return null;
    final dt = (parsed.isUtc || iso.endsWith('Z')) ? parsed.toLocal() : parsed;
    final d = dt.day.toString().padLeft(2, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final h = dt.hour.toString().padLeft(2, '0');
    final min = dt.minute.toString().padLeft(2, '0');
    return '$h:$min $d/$m/${dt.year}';
  }
}
