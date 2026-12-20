import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../services/procedure_runtime_api.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab 3: Tệp & tài liệu của hồ sơ Quy trình (tải lên, xem trước và xoá tài liệu có lý do 1:1 Web).
class ProcedureInstanceAttachmentsTab extends StatefulWidget {
  final Dio dio;
  final String instanceId;
  final List<ProcedureAttachment> attachments;
  final bool canUpload;
  final bool isUploading;
  final VoidCallback onUploadTap;
  final VoidCallback onAttachmentDeleted;

  const ProcedureInstanceAttachmentsTab({
    super.key,
    required this.dio,
    required this.instanceId,
    required this.attachments,
    required this.canUpload,
    required this.isUploading,
    required this.onUploadTap,
    required this.onAttachmentDeleted,
  });

  @override
  State<ProcedureInstanceAttachmentsTab> createState() => _ProcedureInstanceAttachmentsTabState();
}

class _ProcedureInstanceAttachmentsTabState extends State<ProcedureInstanceAttachmentsTab> {
  String? _deletingId;
  String? _downloadingId;

  Future<bool> _promptDeleteAttachment(ProcedureAttachment att) async {
    final result = await showDialog<({bool confirmed, String reason})>(
      context: context,
      builder: (_) => _DeleteAttachmentDialog(fileName: att.fileName),
    );
    if (result == null || !result.confirmed || !mounted) return false;
    final reason = result.reason;

    setState(() => _deletingId = att.id);
    final res = await ProcedureRuntimeApi.deleteAttachment(
      widget.dio,
      instanceId: widget.instanceId,
      attachmentId: att.id,
      reason: reason.isEmpty ? null : reason,
    );
    if (!mounted) return res.ok;
    setState(() => _deletingId = null);

    if (res.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.alreadyDeleted ? 'Tài liệu đã được xoá trước đó.' : 'Đã xoá tài liệu.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      widget.onAttachmentDeleted();
      return true;
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.error ?? 'Không xoá được tài liệu.'),
          backgroundColor: WebPalette.danger500,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return false;
    }
  }

  Future<void> _downloadAttachment(ProcedureAttachment att) async {
    if (_downloadingId != null) return;
    setState(() => _downloadingId = att.id);
    await ProcedureRuntimeApi.downloadAttachment(
      context,
      widget.dio,
      instanceId: widget.instanceId,
      attachment: att,
    );
    if (mounted) setState(() => _downloadingId = null);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        if (widget.canUpload)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: widget.isUploading ? null : widget.onUploadTap,
                icon: widget.isUploading
                    ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(LucideIcons.fileUp, size: 16),
                label: Text(
                  'procedure.detail.upload_file'.tr(),
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: WebPalette.info500,
                  side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                  backgroundColor: WebPalette.neutral100Xeff6ff,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
              ),
            ),
          ),
        Expanded(
          child: widget.attachments.isEmpty
              ? Center(
                  child: Text(
                    'procedure.detail.no_files'.tr(),
                    style: const TextStyle(color: AppColors.slate400, fontSize: 13),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(16),
                  itemCount: widget.attachments.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final att = widget.attachments[index];
                    final sizeKb = att.sizeBytes != null ? (att.sizeBytes! / 1024).round() : 0;
                    final isDeleting = _deletingId == att.id;
                    final isDownloading = _downloadingId == att.id;
                    return InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () => ProcedureRuntimeApi.openAttachmentPreview(
                        context,
                        widget.dio,
                        instanceId: widget.instanceId,
                        attachment: att,
                        onDelete: att.canDelete ? () => _promptDeleteAttachment(att) : null,
                      ),
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Row(
                          children: [
                            const Icon(LucideIcons.paperclip, color: WebPalette.info500, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    att.fileName,
                                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                                  ),
                                  Text(
                                    'procedure.detail.file_meta'.tr(args: {
                                      'size': sizeKb,
                                      'user': UserResolver.resolveName(att.uploadedBy),
                                    }),
                                    style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(LucideIcons.eye, size: 18, color: WebPalette.neutral600),
                              tooltip: 'Xem trực tiếp',
                              visualDensity: VisualDensity.compact,
                              onPressed: () => ProcedureRuntimeApi.openAttachmentPreview(
                                context,
                                widget.dio,
                                instanceId: widget.instanceId,
                                attachment: att,
                                onDelete: att.canDelete ? () => _promptDeleteAttachment(att) : null,
                              ),
                            ),
                            if (isDownloading)
                              const Padding(
                                padding: EdgeInsets.symmetric(horizontal: 8),
                                child: SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                              )
                            else
                              IconButton(
                                icon: const Icon(LucideIcons.download, size: 18, color: WebPalette.info500),
                                tooltip: 'Tải về',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _downloadAttachment(att),
                              ),
                            if (isDeleting) ...[
                              const SizedBox(width: 4),
                              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                            ] else if (att.canDelete) ...[
                              IconButton(
                                icon: const Icon(LucideIcons.trash2, size: 18, color: WebPalette.danger500),
                                tooltip: 'Xoá tài liệu',
                                visualDensity: VisualDensity.compact,
                                onPressed: () => _promptDeleteAttachment(att),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

class _DeleteAttachmentDialog extends StatefulWidget {
  final String fileName;
  const _DeleteAttachmentDialog({required this.fileName});

  @override
  State<_DeleteAttachmentDialog> createState() => _DeleteAttachmentDialogState();
}

class _DeleteAttachmentDialogState extends State<_DeleteAttachmentDialog> {
  final TextEditingController _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Xoá tài liệu này?', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.fileName,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 8),
          const Text(
            'Tài liệu sẽ bị gỡ khỏi danh sách tệp của hồ sơ và ghi nhận vào nhật ký.',
            style: TextStyle(fontSize: 12.5, color: WebPalette.neutral600),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reasonCtrl,
            maxLength: 500,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Lý do xoá (tuỳ chọn)',
              hintText: 'Ví dụ: tải nhầm tệp, tải trùng',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Huỷ')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
          onPressed: () => Navigator.pop(context, (confirmed: true, reason: _reasonCtrl.text.trim())),
          child: const Text('Xoá tài liệu'),
        ),
      ],
    );
  }
}
