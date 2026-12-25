import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/correspondence_models.dart';
import 'correspondence_letter_detail_bottom_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CorrespondenceUrgentLettersView extends StatelessWidget {
  final List<LetterSummary> letters;
  final String today;

  const CorrespondenceUrgentLettersView({
    super.key,
    required this.letters,
    required this.today,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 5,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Text(
              'correspondence.list.urgent_title'.tr(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: WebPalette.neutral900,
              ),
            ),
          ),

          const Divider(height: 1, color: WebPalette.neutral100),

          // Letter Items or Empty State
          if (letters.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
              child: Center(
                child: Text(
                  'correspondence.list.urgent_empty'.tr(),
                  style: const TextStyle(
                    fontSize: 13.5,
                    color: WebPalette.neutral400,
                  ),
                ),
              ),
            )
          else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: letters.length,
              separatorBuilder: (_, index) => const Divider(
                height: 1,
                color: WebPalette.neutral100,
              ),
              itemBuilder: (context, index) {
                final letter = letters[index];
                return _buildLetterItem(context, letter);
              },
            ),

            // Footer
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  Text(
                    'correspondence.list.showing_count'.tr(args: {'count': letters.length}),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: WebPalette.neutral500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLetterItem(BuildContext context, LetterSummary letter) {
    final isIncoming = letter.direction == 'incoming';
    final dateStr = CorrespondenceDateUtils.formatDay(
      !isIncoming && letter.publishedOn != null && letter.publishedOn!.isNotEmpty
          ? letter.publishedOn
          : letter.receivedOn,
    );
    final due = CorrespondenceDateUtils.dueText(letter.dueOn, letter.stage, today);
    final partyText = isIncoming
        ? (letter.senderRef != null && letter.senderRef!.isNotEmpty
            ? '${letter.senderOrg} · ${letter.senderRef}'
            : letter.senderOrg)
        : '${letter.authorUnitName ?? letter.authorName ?? ""} → ${letter.recipient ?? ""}';

    return InkWell(
      onTap: () {
        CorrespondenceLetterDetailBottomSheet.show(context, letter, today);
      },
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Số hiệu, Chiều văn bản (Đến/Đi), Ngày vào sổ & Độ khẩn chip
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        letter.displayNo,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: WebPalette.neutral900,
                        ),
                      ),
                      Text(
                        '${isIncoming ? 'correspondence.list.direction_in'.tr() : 'correspondence.list.direction_out'.tr()} · $dateStr',
                        style: const TextStyle(
                          fontSize: 12,
                          color: WebPalette.neutral500,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _buildUrgencyChip(letter),
              ],
            ),
            const SizedBox(height: 6),

            // Row 2: Trích yếu (Tiêu đề công văn)
            Text(
              letter.subject,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral800,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 4),

            // Row 3: Cơ quan ban hành / Gửi đến
            if (partyText.isNotEmpty)
              Text(
                partyText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: WebPalette.neutral500,
                ),
              ),
            const SizedBox(height: 10),

            // Row 4: Bước xử lý & Hạn xử lý
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Bước xử lý
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _buildStageChip(letter),
                      if (letter.currentAssigneeNames.isNotEmpty)
                        Text(
                          letter.currentAssigneeNames.first,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: WebPalette.neutral500,
                          ),
                        ),
                    ],
                  ),
                ),
                if (due != null) const SizedBox(width: 8),

                // Hạn xử lý
                if (due != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: due.bgColor,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.clock,
                          size: 13,
                          color: due.color,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          due.text,
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: due.color,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (letter.dueOn != null && letter.dueOn!.isNotEmpty)
                  Text(
                    CorrespondenceDateUtils.formatDay(letter.dueOn),
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: WebPalette.neutral500,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUrgencyChip(LetterSummary letter) {
    final isHighlight = letter.urgencyHighlight;
    final color = isHighlight ? WebPalette.danger500 : WebPalette.info500;
    final bgColor = isHighlight ? WebPalette.danger50Xfee2e2 : WebPalette.neutral100Xeff6ff;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            letter.urgencyName,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStageChip(LetterSummary letter) {
    Color textColor = WebPalette.info500;
    Color bgColor = WebPalette.neutral100Xeff6ff;

    if (letter.stage == 'reviewing') {
      textColor = WebPalette.warning600Xd97706;
      bgColor = WebPalette.primary100Xfef3c7;
    } else if (letter.stage == 'archived') {
      textColor = WebPalette.success500;
      bgColor = WebPalette.neutral100Xf0fdf4;
    }

    final label = letter.stageLabel.isNotEmpty
        ? letter.stageLabel
        : CorrespondenceConstants.stageLabelOf(letter.stage);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
        ),
      ),
    );
  }
}
