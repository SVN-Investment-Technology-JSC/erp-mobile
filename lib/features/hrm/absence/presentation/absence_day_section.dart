import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../attendance/data/models/hrm_attendance_models.dart';
import '../domain/absence_logic.dart';
import '../domain/absence_models.dart';

/// Nút ngắn "Tạo đơn vắng mặt" ngay trên ngày có đi trễ, về sớm, khoảng trống giữa ca hoặc vắng cả ca mà chưa có
/// đơn phủ. Bấm là mở biểu mẫu điền sẵn ngày và khoảng giờ; người dùng chỉ chọn lý do rồi gửi. Không tự tạo hay tự
/// duyệt đơn nào. Không có gợi ý thì không hiện gì.
class AbsenceSuggestionsBar extends StatelessWidget {
  final List<AbsenceSuggestion> suggestions;
  final ValueChanged<AbsenceSuggestion> onCreate;

  const AbsenceSuggestionsBar({
    super.key,
    required this.suggestions,
    required this.onCreate,
  });

  @override
  Widget build(BuildContext context) {
    if (suggestions.isEmpty) return const SizedBox.shrink();
    return Container(
      key: const ValueKey('absence-suggestions'),
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1F2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFFFECDD3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < suggestions.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                key: ValueKey('absence-suggestion-$i'),
                onPressed: () => onCreate(suggestions[i]),
                icon: const Icon(Icons.add_circle_outline_rounded, size: 17),
                label: Text(
                  '${'hrm_absence.suggestion.create'.tr()} · ${absenceSuggestionLabel(suggestions[i])}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.start,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: const Color(0xFFBE123C),
                  backgroundColor: Colors.white,
                  alignment: Alignment.centerLeft,
                  side: const BorderSide(color: Color(0xFFFDA4AF)),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Phần vắng mặt của một ngày công: vắng có phép (tính công / có lương / không lương), vắng không phép, các đơn vắng
/// mặt của ngày và nút "Tạo đơn vắng mặt". Không có gì để hiện thì thu về rỗng.
class AbsenceDaySection extends StatelessWidget {
  final HrmBoardDay? day;

  /// Null: không cho tạo đơn từ đây (ví dụ người xem không có quyền); các số vẫn hiện.
  final ValueChanged<AbsenceSuggestion>? onCreate;

  const AbsenceDaySection({super.key, required this.day, this.onCreate});

  @override
  Widget build(BuildContext context) {
    final d = day;
    if (d == null) return const SizedBox.shrink();
    final authorized = d.absence?.authorizedMinutes ?? 0;
    final unauthorized = d.unauthorizedMinutes;
    final requests = d.requests.where((r) => r.kind == 'ABSENCE').toList();
    final suggestions = onCreate == null
        ? const <AbsenceSuggestion>[]
        : d.absenceSuggestions;
    if (authorized <= 0 &&
        unauthorized <= 0 &&
        requests.isEmpty &&
        suggestions.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      key: const ValueKey('absence-day-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 10),
        if (authorized > 0 || unauthorized > 0)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if ((d.absence?.withPayMinutes ?? 0) > 0)
                  _AbsenceRow(
                    label: 'hrm_absence.day.paid'.tr(),
                    value: absenceRangeLength(d.absence!.withPayMinutes),
                  ),
                if ((d.absence?.unpaidMinutes ?? 0) > 0)
                  _AbsenceRow(
                    label: 'hrm_absence.day.unpaid'.tr(),
                    value: absenceRangeLength(d.absence!.unpaidMinutes),
                  ),
                if (unauthorized > 0)
                  _AbsenceRow(
                    label: 'hrm_absence.day.unauthorized'.tr(),
                    value: absenceRangeLength(unauthorized),
                    alert: true,
                  ),
              ],
            ),
          ),
        for (final r in requests) ...[
          const SizedBox(height: 8),
          _AbsenceRequestLine(request: r),
        ],
        if (suggestions.isNotEmpty) ...[
          const SizedBox(height: 8),
          AbsenceSuggestionsBar(suggestions: suggestions, onCreate: onCreate!),
        ],
      ],
    );
  }
}

class _AbsenceRow extends StatelessWidget {
  final String label;
  final String value;
  final bool alert;

  const _AbsenceRow({
    required this.label,
    required this.value,
    this.alert = false,
  });

  @override
  Widget build(BuildContext context) {
    final color = alert ? const Color(0xFFDC2626) : const Color(0xFF0F172A);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
            ),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// "Vắng 07:30–08:30 · Bận việc gia đình · có phép, không lương" (kèm "chờ duyệt" khi chưa duyệt).
class _AbsenceRequestLine extends StatelessWidget {
  final HrmDayRequest request;

  const _AbsenceRequestLine({required this.request});

  @override
  Widget build(BuildContext context) {
    final approved = request.status == 'APPROVED';
    final text = approved
        ? absenceDayLabel(
            fromAt: request.fromAt,
            toAt: request.toAt,
            reasonName: request.reasonName,
            label: request.label,
            treatment: request.absenceTreatment,
          )
        : [
            absenceDayLabel(
              fromAt: request.fromAt,
              toAt: request.toAt,
              reasonName: request.reasonName,
              label: request.label,
              treatment: request.absenceTreatment,
            ).split(' · ').take(2).join(' · '),
            request.status == 'REJECTED'
                ? 'hrm_absence.status.rejected'.tr()
                : 'hrm_absence.status.pending'.tr(),
          ].join(' · ');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: approved ? const Color(0xFFFFF1F2) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: approved ? const Color(0xFFFECDD3) : const Color(0xFFE2E8F0),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFFE11D48),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              'hrm_absence.day.letter'.tr(),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF0F172A),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
