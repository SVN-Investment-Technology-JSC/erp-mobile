import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/file_download_helper.dart';
import '../../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../utils/correspondence_error.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thao tác trên một tệp của hồ sơ công văn như `FileRows` của web: xem trước ngay trong app
/// (trình xem chung), tải về, tải phiên bản mới (`canVersion`) và gỡ tệp (`canDelete`).
class LetterFileActions {
  LetterFileActions._();

  static void _snack(BuildContext context, String message, {bool error = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? WebPalette.danger500 : null,
      ),
    );
  }

  /// Xem trước: lấy URL ký ở chế độ xem (nhật ký kho ghi "xem") rồi mở trình xem chung.
  static Future<void> preview(
    BuildContext context,
    String letterId,
    LetterAttachment file, {
    ICorrespondenceRepository? repository,
  }) async {
    final repo = repository ?? CorrespondenceRepositoryImpl();
    try {
      final ticket = await repo.getAttachmentTicket(letterId, file.id, mode: 'preview');
      if (!context.mounted) return;
      if (ticket.downloadUrl.trim().isEmpty) {
        _snack(context, 'correspondence.archive.preview_link_failed'.tr(), error: true);
        return;
      }
      await InAppFileViewerScreen.open(
        context,
        fileName: file.fileName,
        url: ticket.downloadUrl,
        contentType: ticket.contentTypeOr(file.contentType),
      );
    } catch (e) {
      if (!context.mounted) return;
      _snack(context, correspondenceErrorMessage(e, 'correspondence.file.preview_failed'.tr()), error: true);
    }
  }

  /// Tải tệp về máy theo URL ký ở chế độ tải.
  static Future<void> download(
    BuildContext context,
    String letterId,
    LetterAttachment file, {
    ICorrespondenceRepository? repository,
  }) async {
    final repo = repository ?? CorrespondenceRepositoryImpl();
    await FileDownloadHelper.downloadDocument(
      context: context,
      docName: file.fileName,
      fileName: file.fileName,
      fetchDownloadUrl: () async {
        final ticket = await repo.getAttachmentTicket(letterId, file.id, mode: 'download');
        return ticket.downloadUrl;
      },
    );
  }

  /// Chọn tệp và tải lên làm phiên bản mới. Trả true khi đã tải xong.
  static Future<bool> uploadVersion(
    BuildContext context,
    String letterId,
    LetterAttachment file, {
    ICorrespondenceRepository? repository,
  }) async {
    final repo = repository ?? CorrespondenceRepositoryImpl();
    final picked = await FilePicker.pickFiles(type: FileType.any);
    if (picked.isEmpty || !context.mounted) return false;
    try {
      await repo.uploadAttachmentVersion(letterId, file.id, picked.first);
      if (!context.mounted) return true;
      _snack(context, 'correspondence.file.version_uploaded'.tr(args: {'name': file.fileName}));
      return true;
    } catch (e) {
      if (!context.mounted) return false;
      _snack(context, correspondenceErrorMessage(e, 'correspondence.file.version_failed'.tr()), error: true);
      return false;
    }
  }

  /// Hỏi lại rồi gỡ tệp (tệp vào Thùng rác của Hệ dùng chung). Trả true khi đã gỡ.
  static Future<bool> remove(
    BuildContext context,
    String letterId,
    LetterAttachment file, {
    ICorrespondenceRepository? repository,
  }) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('correspondence.file.remove_title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text('correspondence.file.remove_message'.tr(args: {'name': file.fileName})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            child: Text('correspondence.file.remove_submit'.tr()),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return false;
    final repo = repository ?? CorrespondenceRepositoryImpl();
    try {
      await repo.deleteAttachment(letterId, file.id);
      if (!context.mounted) return true;
      _snack(context, 'correspondence.file.removed'.tr(args: {'name': file.fileName}));
      return true;
    } catch (e) {
      if (!context.mounted) return false;
      _snack(context, correspondenceErrorMessage(e, 'correspondence.file.remove_failed'.tr()), error: true);
      return false;
    }
  }
}

/// Một dòng tệp của hồ sơ: tên (bấm để xem), thông tin, nút Xem, Tải về, Phiên bản mới, Gỡ.
class LetterFileRow extends StatefulWidget {
  final String letterId;
  final LetterAttachment file;
  /// Dòng phụ dưới tên tệp (loại tệp, dung lượng, người tải, thời điểm).
  final String meta;
  final VoidCallback? onChanged;
  final bool compact;

  const LetterFileRow({
    super.key,
    required this.letterId,
    required this.file,
    required this.meta,
    this.onChanged,
    this.compact = false,
  });

  @override
  State<LetterFileRow> createState() => _LetterFileRowState();
}

class _LetterFileRowState extends State<LetterFileRow> {
  bool _busy = false;

  Future<void> _run(Future<bool> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final changed = await action();
      if (changed) widget.onChanged?.call();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _smallButton({required IconData icon, String? label, required VoidCallback? onTap, Color color = WebPalette.neutral600, String? tooltip}) {
    final child = Container(
      padding: EdgeInsets.symmetric(horizontal: label == null ? 6 : 10, vertical: label == null ? 6 : 5),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: WebPalette.neutral300),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: label == null ? 15 : 14, color: color),
          if (label != null) ...[
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: color)),
          ],
        ],
      ),
    );
    final button = InkWell(onTap: _busy ? null : onTap, borderRadius: BorderRadius.circular(6), child: child);
    return tooltip == null ? button : Tooltip(message: tooltip, child: button);
  }

  @override
  Widget build(BuildContext context) {
    final file = widget.file;
    final lower = file.fileName.toLowerCase();
    final isPdf = lower.endsWith('.pdf');
    final isWord = lower.endsWith('.doc') || lower.endsWith('.docx');

    final actions = Wrap(
      spacing: 6,
      runSpacing: 6,
      alignment: WrapAlignment.end,
      children: [
        _smallButton(
          icon: LucideIcons.eye,
          label: 'correspondence.detail_view.attachment_view'.tr(),
          onTap: () => LetterFileActions.preview(context, widget.letterId, file),
        ),
        _smallButton(
          icon: LucideIcons.download,
          tooltip: 'correspondence.file.download'.tr(),
          onTap: () => LetterFileActions.download(context, widget.letterId, file),
        ),
        if (file.canVersion)
          _smallButton(
            icon: LucideIcons.history,
            label: _busy ? 'correspondence.file.uploading'.tr() : 'correspondence.file.new_version'.tr(),
            onTap: () => _run(() => LetterFileActions.uploadVersion(context, widget.letterId, file)),
          ),
        if (file.canDelete)
          _smallButton(
            icon: LucideIcons.trash2,
            color: WebPalette.danger500,
            tooltip: 'correspondence.file.remove_submit'.tr(),
            onTap: () => _run(() => LetterFileActions.remove(context, widget.letterId, file)),
          ),
      ],
    );

    return Container(
      padding: EdgeInsets.all(widget.compact ? 8 : 12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                isPdf ? LucideIcons.fileText : (isWord ? LucideIcons.fileText : LucideIcons.file),
                size: widget.compact ? 18 : 22,
                color: isPdf ? WebPalette.danger400Xef4444 : WebPalette.info700X0284c7,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    InkWell(
                      onTap: () => LetterFileActions.preview(context, widget.letterId, file),
                      child: Text(
                        file.fileName,
                        style: TextStyle(
                          fontSize: widget.compact ? 12 : 13,
                          fontWeight: FontWeight.w700,
                          color: WebPalette.info800X0369a1,
                        ),
                      ),
                    ),
                    if (widget.meta.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(widget.meta, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                    ],
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Align(alignment: Alignment.centerRight, child: actions),
        ],
      ),
    );
  }
}
