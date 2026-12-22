import 'package:flutter/material.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Section 4: Ý kiến các bước duyệt matching Savina Web 1:1
class LetterStepsReviewView extends StatelessWidget {
  final List<LetterStep> steps;

  const LetterStepsReviewView({
    super.key,
    required this.steps,
  });

  @override
  Widget build(BuildContext context) {
    if (steps.isEmpty) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'correspondence.detail_view.steps_title'.tr(),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              color: WebPalette.neutral900,
            ),
          ),
          const SizedBox(height: 12),
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: steps.length,
            separatorBuilder: (context, index) => const Divider(height: 16, color: WebPalette.neutral100),
            itemBuilder: (context, index) {
              final step = steps[index];
              return _buildStepItem(step);
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStepItem(LetterStep step) {
    final returned = step.decision == 'returned' && step.status != 'done';
    String statusLabel = 'correspondence.detail_view.step_status_pending'.tr();
    Color bgColor = WebPalette.neutral100;
    Color textColor = WebPalette.neutral500;
    Color dotColor = WebPalette.neutral400;

    if (returned) {
      statusLabel = 'correspondence.detail_view.step_status_failed'.tr();
      bgColor = WebPalette.danger50Xfee2e2;
      textColor = WebPalette.danger500;
      dotColor = WebPalette.danger400Xef4444;
    } else if (step.status == 'done') {
      statusLabel = 'correspondence.detail_view.step_status_passed'.tr();
      bgColor = WebPalette.success50Xecfdf5;
      textColor = WebPalette.success600X059669;
      dotColor = WebPalette.success500X10b981;
    } else if (step.status == 'active') {
      // Bước phòng ban xử lý đang chạy là "Đang xử lý" (chờ phòng ban gửi kết quả), văn thư kiểm tra là "Đang kiểm tra";
      // chỉ bước duyệt mới là "Đang chờ duyệt" (như web).
      statusLabel = step.type == 'process'
          ? 'correspondence.detail_view.step_status_processing'.tr()
          : step.type == 'check'
          ? 'correspondence.detail_view.step_status_checking'.tr()
          : 'correspondence.detail_view.step_status_active'.tr();
      bgColor = WebPalette.primary100Xfef3c7;
      textColor = WebPalette.warning600Xd97706;
      dotColor = WebPalette.warning500;
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${step.seq}. ${step.name}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.neutral800,
                ),
              ),
              if (step.assignees.isNotEmpty) ...[
                const SizedBox(height: 3),
                Text(
                  'correspondence.detail_view.step_approvers'.tr(args: {'names': step.assignees.join(", ")}),
                  style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
              ],
              if (step.actedAt != null && step.actedAt!.isNotEmpty) ...[
                const SizedBox(height: 2),
                Text(
                  'correspondence.detail_view.step_acted'.tr(args: {'decision': returned ? 'correspondence.detail_view.step_decision_returned'.tr() : 'correspondence.detail_view.step_status_passed'.tr(), 'actor': step.actedByName ?? 'correspondence.detail_view.user_fallback'.tr(), 'time': CorrespondenceDateUtils.formatDateTime(step.actedAt)}),
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                ),
              ],
              if (step.note != null && step.note!.isNotEmpty) ...[
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Text(
                    step.note!,
                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral700),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(width: 5, height: 5, decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle)),
              const SizedBox(width: 5),
              Text(
                statusLabel,
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: textColor),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
