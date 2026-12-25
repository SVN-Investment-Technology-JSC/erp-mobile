import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Reusable card displaying an Incoming or Outgoing Letter in list views
class CorrespondenceLetterCard extends StatelessWidget {
  final LetterSummary letter;
  final String today;
  final VoidCallback? onTap;

  const CorrespondenceLetterCard({
    super.key,
    required this.letter,
    required this.today,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isOutgoing = letter.direction == 'outgoing';
    final due = CorrespondenceDateUtils.dueText(letter.dueOn, letter.stage, today);
    final displayNo = isOutgoing
        ? (letter.displayNo.isNotEmpty
            ? letter.displayNo
            : (letter.outgoingNo != null && letter.outgoingNo!.isNotEmpty
                ? letter.outgoingNo!
                : 'correspondence.card.no_number'.tr()))
        : (letter.incomingNo.isNotEmpty
            ? letter.incomingNo
            : (letter.displayNo.isNotEmpty ? letter.displayNo : 'correspondence.card.no_number'.tr()));

    final letterDate = isOutgoing && letter.publishedOn != null && letter.publishedOn!.isNotEmpty
        ? CorrespondenceDateUtils.formatDay(letter.publishedOn!)
        : (letter.receivedOn.isNotEmpty
            ? CorrespondenceDateUtils.formatDay(letter.receivedOn)
            : null);

    final isArchived = letter.stage == 'archived';
    final isCancelled = letter.stage == 'cancelled';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200, width: 0.8),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Top row: Số đến + Ngày đến + Độ khẩn + Hạn xử lý
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Badge Số đến
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                            decoration: BoxDecoration(
                              color: WebPalette.neutral100Xf0f9ff, // Sky 50
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: WebPalette.info200Xbae6fd),
                            ),
                            child: Text(
                              displayNo,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: WebPalette.info800X0369a1, // Sky 700
                              ),
                            ),
                          ),
                          if (letterDate != null)
                            Text(
                              letterDate,
                              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      flex: 0,
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        alignment: WrapAlignment.end,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          // Độ khẩn Pill
                          _buildUrgencyPill(),

                          // Hạn xử lý Pill
                          if (due != null)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                              decoration: BoxDecoration(
                                color: due.bgColor,
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                due.text,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: due.color,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // 2. Trích yếu (Subject)
                Text(
                  letter.subject.isNotEmpty ? letter.subject : 'correspondence.card.no_subject'.tr(),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                    color: WebPalette.neutral900,
                  ),
                ),
                const SizedBox(height: 8),

                // 3. Người gửi / Đơn vị soạn & Nơi nhận (cho công văn đi) hoặc Cơ quan gửi (cho công văn đến)
                if (isOutgoing) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(LucideIcons.send, size: 14, color: WebPalette.success600X059669),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: RichText(
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(fontSize: 12, color: WebPalette.neutral600),
                            children: [
                              TextSpan(
                                text: letter.outgoingSenderText,
                                style: const TextStyle(fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                              ),
                              if (letter.recipient != null && letter.recipient!.isNotEmpty) ...[
                                const TextSpan(
                                  text: ' → ',
                                  style: TextStyle(fontWeight: FontWeight.w700, color: WebPalette.success600X059669),
                                ),
                                TextSpan(
                                  text: letter.recipient!,
                                  style: const TextStyle(fontWeight: FontWeight.w500, color: WebPalette.neutral700),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ] else if (letter.senderOrg.isNotEmpty || (letter.senderRef != null && letter.senderRef!.isNotEmpty)) ...[
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(LucideIcons.building2, size: 14, color: WebPalette.neutral500),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: RichText(
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(fontSize: 12, color: WebPalette.neutral600),
                            children: [
                              TextSpan(
                                text: letter.senderOrg.isNotEmpty ? letter.senderOrg : '',
                                style: const TextStyle(fontWeight: FontWeight.w500),
                              ),
                              if (letter.senderRef != null && letter.senderRef!.isNotEmpty) ...[
                                const TextSpan(
                                  text: ' · ',
                                  style: TextStyle(color: WebPalette.neutral400),
                                ),
                                TextSpan(
                                  text: letter.senderRef!,
                                  style: const TextStyle(color: WebPalette.neutral500),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                ],

                // 4. Bottom Row: Bước xử lý & Người đảm nhận + Arrow
                Row(
                  children: [
                    // Bước xử lý Badge
                    _buildStageBadge(isArchived, isCancelled),

                    // Người xử lý hiện tại (nếu có)
                    if (letter.currentAssigneeNames.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          letter.currentAssigneeNames.join(', '),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: WebPalette.neutral500,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      ),
                    ] else
                      const Spacer(),

                    const SizedBox(width: 6),
                    // Xem chi tiết >
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'correspondence.card.details'.tr(),
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                            color: WebPalette.info700X0284c7,
                          ),
                        ),
                        Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.info700X0284c7),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildUrgencyPill() {
    Color dotColor = WebPalette.info400X3b82f6; // Blue
    Color textColor = WebPalette.neutral700;

    if (letter.urgency == 'urgent') {
      dotColor = WebPalette.warning500; // Amber
      textColor = WebPalette.warning600Xd97706;
    } else if (letter.urgency == 'emergency') {
      dotColor = WebPalette.danger400Xef4444; // Red
      textColor = WebPalette.danger500;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5.5,
            height: 5.5,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4.5),
          Text(
            letter.urgencyName.isNotEmpty ? letter.urgencyName : 'correspondence.card.urgency_normal'.tr(),
            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w500, color: textColor),
          ),
        ],
      ),
    );
  }

  Widget _buildStageBadge(bool isArchived, bool isCancelled) {
    Color bgColor = WebPalette.primary100Xfef3c7; // Amber 100
    Color textColor = WebPalette.warning800X92400e; // Amber 800
    Color dotColor = WebPalette.warning600Xd97706;

    if (isArchived) {
      bgColor = WebPalette.success50Xecfdf5; // Emerald 50
      textColor = WebPalette.success800X065f46; // Emerald 800
      dotColor = WebPalette.success500X10b981;
    } else if (isCancelled || letter.stage == 'revoking') {
      bgColor = WebPalette.danger50Xfee2e2; // Red 100
      textColor = WebPalette.danger700X991b1b;
      dotColor = WebPalette.danger400Xef4444;
    } else if (letter.stage == 'received' || letter.stage == 'publishing') {
      bgColor = WebPalette.neutral100Xeff6ff; // Blue 50
      textColor = WebPalette.info700X1e40af;
      dotColor = WebPalette.info400X3b82f6;
    } else if (letter.stage == 'reviewing') {
      bgColor = WebPalette.neutral50Xfaf5ff; // Purple 50
      textColor = const Color(0xFF6B21A8);
      dotColor = const Color(0xFFA855F7);
    } else if (letter.stage == 'drafting' || letter.stage == 'checking') {
      bgColor = WebPalette.neutral100; // Slate 100
      textColor = WebPalette.neutral600;
      dotColor = WebPalette.neutral500;
    }

    final label = letter.stageLabel.isNotEmpty ? letter.stageLabel : letter.stage;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
