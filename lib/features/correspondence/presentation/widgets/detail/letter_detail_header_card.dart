import 'package:flutter/material.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Top Header Card for Letter Detail: Badges, Subject, Sender, Quick Action Buttons
class LetterDetailHeaderCard extends StatelessWidget {
  final LetterDetail letter;
  final VoidCallback? onReply;
  final VoidCallback? onRemind;
  final VoidCallback? onEdit;

  const LetterDetailHeaderCard({
    super.key,
    required this.letter,
    this.onReply,
    this.onRemind,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    final isIncoming = letter.direction == 'incoming';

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
          // Badges Row
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              // Direction & Number Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: isIncoming ? WebPalette.neutral100Xeff6ff : WebPalette.success50Xecfdf5,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '● ${isIncoming ? 'correspondence.detail_view.incoming_letter'.tr() : 'correspondence.detail_view.outgoing_letter'.tr()} ${letter.displayNo}',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: isIncoming ? WebPalette.info700X1e40af : WebPalette.success800X065f46,
                  ),
                ),
              ),

              // Stage Badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                decoration: BoxDecoration(
                  color: WebPalette.primary100Xfef3c7,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  '● ${letter.stageLabel.isNotEmpty ? letter.stageLabel : letter.stage}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.warning800X92400e,
                  ),
                ),
              ),

              // Urgency Badge
              if (letter.urgencyHighlight)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                  decoration: BoxDecoration(
                    color: WebPalette.danger50Xfee2e2,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '● ${letter.urgencyName}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: WebPalette.danger500,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),

          // Subject Title
          Text(
            letter.subject,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              height: 1.35,
              color: WebPalette.neutral900,
            ),
          ),
          const SizedBox(height: 8),

          // Subtitle: Sender Org & Ref
          Text(
            isIncoming
                ? '${letter.senderOrg}${letter.senderRef != null && letter.senderRef!.isNotEmpty ? " · ${letter.senderRef}" : ""}'
                : '${letter.authorUnitName ?? letter.senderOrg} → ${letter.recipient ?? ""}',
            style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
          ),
          const SizedBox(height: 14),

          const Divider(height: 1, color: WebPalette.neutral100),
          const SizedBox(height: 10),

          // Action Buttons: Soạn trả lời, Đôn đốc, Sửa thông tin
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                if (letter.actions.reply && onReply != null) ...[
                  OutlinedButton.icon(
                    onPressed: onReply,
                    icon: const Icon(LucideIcons.reply, size: 15, color: WebPalette.neutral700),
                    label: Text(
                      'correspondence.detail_view.reply'.tr(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: WebPalette.neutral300),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (letter.actions.remind && onRemind != null) ...[
                  OutlinedButton.icon(
                    onPressed: onRemind,
                    icon: const Icon(LucideIcons.bellRing, size: 15, color: WebPalette.neutral700),
                    label: Text(
                      'correspondence.detail_view.remind'.tr(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: WebPalette.neutral300),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                if (letter.actions.edit && onEdit != null) ...[
                  OutlinedButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(LucideIcons.pencil, size: 15, color: WebPalette.neutral700),
                    label: Text(
                      'correspondence.detail_view.edit_info'.tr(),
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                    ),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: WebPalette.neutral300),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
