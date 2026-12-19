import 'package:flutter/material.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'letter_file_actions.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Section 6: Tệp của hồ sơ (Attachments) matching Savina Web 1:1
/// Như web: chỉ hiện tệp của hồ sơ (kết quả từng phòng ban nằm ở mục Phòng ban xử lý)
/// và chỉ hiện nút tải những loại tệp máy chủ cho phép ở bước này (`actions.attachKinds`).
class LetterAttachmentsView extends StatelessWidget {
  final LetterDetail letter;
  final void Function(String kind)? onUpload;
  /// Gọi sau khi gỡ tệp hoặc tải phiên bản mới để nạp lại hồ sơ.
  final VoidCallback? onChanged;

  const LetterAttachmentsView({
    super.key,
    required this.letter,
    this.onUpload,
    this.onChanged,
  });

  static const Map<String, String> _uploadLabelKeys = {
    'incoming': 'correspondence.attachments.upload_incoming',
    'draft': 'correspondence.attachments.upload_draft',
    'outgoing': 'correspondence.attachments.upload_outgoing',
    'reference': 'correspondence.attachments.upload_reference',
  };

  static const Map<String, IconData> _uploadIcons = {
    'incoming': LucideIcons.fileUp,
    'draft': LucideIcons.filePen,
    'outgoing': LucideIcons.badgeCheck,
    'reference': LucideIcons.filePlus,
  };

  @override
  Widget build(BuildContext context) {
    final attachments = letter.attachments.where((item) => item.assignmentId == null || item.assignmentId!.isEmpty).toList();
    // Kết quả của phòng ban tải ở mục phòng ban; công văn đi thì dự thảo tải ở đây.
    final kinds = letter.actions.attachKinds
        .where((kind) => _uploadLabelKeys.containsKey(kind))
        .where((kind) => kind != 'draft' || letter.direction == 'outgoing')
        .toList();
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
          // Header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'correspondence.detail_view.attachments_title'.tr(),
                style: const TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.neutral900,
                ),
              ),
              Text(
                'correspondence.detail_view.attachments_subtitle'.tr(),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // File Items List
          if (attachments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                letter.direction == 'incoming'
                    ? 'correspondence.attachments.empty_incoming'.tr()
                    : 'correspondence.attachments.empty'.tr(),
                style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: attachments.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final att = attachments[index];
                return _buildAttachmentCard(context, att);
              },
            ),

          if (kinds.isNotEmpty && onUpload != null) ...[
            const SizedBox(height: 14),
            LayoutBuilder(
              builder: (context, constraints) {
                // 2 nút một hàng; lẻ thì nút cuối chiếm cả hàng.
                final half = (constraints.maxWidth - 8) / 2;
                return Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var i = 0; i < kinds.length; i++)
                      SizedBox(
                        width: (kinds.length.isOdd && i == kinds.length - 1) ? constraints.maxWidth : half,
                        child: _buildUploadButton(kinds[i]),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildUploadButton(String kind) {
    return OutlinedButton.icon(
      onPressed: () => onUpload?.call(kind),
      icon: Icon(_uploadIcons[kind] ?? LucideIcons.fileUp, size: 16, color: WebPalette.neutral600),
      label: Text(
        (_uploadLabelKeys[kind] ?? 'correspondence.attachments.upload_generic').tr(),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
      ),
      style: OutlinedButton.styleFrom(
        side: const BorderSide(color: WebPalette.neutral300),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }

  Widget _buildAttachmentCard(BuildContext context, LetterAttachment att) {
    final meta = [
      _kindLabel(att.kind),
      if (att.versionNo > 1) 'correspondence.file.version_no'.tr(args: {'no': att.versionNo}),
      if (att.sizeBytes > 0) att.formattedSize,
      if (att.uploadedByName.isNotEmpty) att.uploadedByName,
      if (att.createdAt.isNotEmpty) CorrespondenceDateUtils.formatDateTime(att.createdAt),
    ].join(' · ');

    return LetterFileRow(letterId: letter.id, file: att, meta: meta, onChanged: onChanged);
  }

  String _kindLabel(String kind) {
    switch (kind) {
      case 'incoming':
        return 'correspondence.detail_view.attachment_kind_incoming'.tr();
      case 'draft':
        return 'correspondence.detail_view.attachment_kind_draft'.tr();
      case 'outgoing':
        return 'correspondence.detail_view.attachment_kind_outgoing'.tr();
      case 'reference':
        return 'correspondence.detail_view.attachment_kind_reference'.tr();
      default:
        return 'correspondence.detail_view.attachment_kind_other'.tr();
    }
  }
}
