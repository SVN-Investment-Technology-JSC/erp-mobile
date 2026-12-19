import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../domain/post_approval_edit_logic.dart';
import '../../domain/post_approval_edit_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Danh sách "trường: cũ -> mới" và hậu quả đã (hoặc sẽ) tính lại. Dùng chung cho xem trước, kết quả sau khi lưu
/// và lịch sử điều chỉnh.
class HrmPostApprovalChangesView extends StatelessWidget {
  final List<HrmPostApprovalChange> changes;
  final List<HrmPostApprovalConsequence> consequences;

  /// Tiêu đề phần hậu quả ("Hậu quả dự kiến" khi xem trước, "Hậu quả đã tính lại" khi đã lưu).
  final String consequencesTitle;
  final bool showEmptyConsequences;

  const HrmPostApprovalChangesView({
    super.key,
    required this.changes,
    required this.consequences,
    required this.consequencesTitle,
    this.showEmptyConsequences = false,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (changes.isNotEmpty) ...[
          Text(
            'hrm_post_edit.changes_title'.tr(),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral600),
          ),
          const SizedBox(height: 6),
          for (final c in changes)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Container(
                key: ValueKey('post-approval-change-${c.field}'),
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
                    const SizedBox(height: 3),
                    Text(
                      c.before.trim().isEmpty ? '(trống)' : c.before,
                      style: const TextStyle(fontSize: 12, color: WebPalette.danger500, decoration: TextDecoration.lineThrough),
                    ),
                    Text(
                      c.after.trim().isEmpty ? '(trống)' : c.after,
                      style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.success600X059669),
                    ),
                  ],
                ),
              ),
            ),
        ],
        if (consequences.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            consequencesTitle,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral600),
          ),
          const SizedBox(height: 6),
          for (final c in consequences)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 6, right: 8),
                    child: Icon(Icons.circle, size: 5, color: WebPalette.neutral500),
                  ),
                  Expanded(
                    child: Text(
                      formatConsequence(c),
                      style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700, height: 1.35),
                    ),
                  ),
                ],
              ),
            ),
        ] else if (showEmptyConsequences) ...[
          const SizedBox(height: 4),
          Text(
            'hrm_post_edit.no_consequences'.tr(),
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
          ),
        ],
      ],
    );
  }
}
