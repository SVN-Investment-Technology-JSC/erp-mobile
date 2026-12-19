import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/file_download_helper.dart';
import '../../../data/datasources/workspace_documents_api.dart';
import '../../../../chat/data/services/work_attachment_api.dart';
import '../../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../../../../core/utils/app_toast.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Tiện ích dùng chung của tab "Tài liệu" công việc (web `document-panel.tsx` + `document-preview.tsx`).
class LinkedDocsUtils {
  LinkedDocsUtils._();

  /// Web `PREVIEWABLE_DOCUMENT_CONTENT_TYPES` (máy chủ chỉ ký URL xem trước cho các loại này).
  static const previewableTypes = <String>{
    'application/pdf',
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'application/vnd.ms-excel',
    'image/jpeg',
    'image/png',
    'image/webp',
    'text/csv',
    'text/plain',
    'text/markdown',
    'application/json',
    'application/xml',
    'text/xml',
    'video/mp4',
    'video/webm',
    'video/ogg',
    'audio/mpeg',
    'audio/mp4',
    'audio/aac',
    'audio/wav',
    'audio/ogg',
    'audio/webm',
  };

  /// Web `ALLOWED_DOCUMENT_CONTENT_TYPES`, theo đuôi tệp.
  static const contentTypeByExt = <String, String>{
    'pdf': 'application/pdf',
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'ppt': 'application/vnd.ms-powerpoint',
    'pptx': 'application/vnd.openxmlformats-officedocument.presentationml.presentation',
    'zip': 'application/zip',
    'jpg': 'image/jpeg',
    'jpeg': 'image/jpeg',
    'png': 'image/png',
    'webp': 'image/webp',
    'csv': 'text/csv',
    'txt': 'text/plain',
  };

  /// Web `DOCUMENT_MAX_BYTES` (50 MB) và `UPLOAD_BATCH_MAX`.
  static const maxBytes = 50 * 1024 * 1024;
  static const batchMax = 10;

  /// Word/Excel/PowerPoint đời cũ và OpenDocument (`.doc .xls .ppt .pptx .odt .ods .odp .rtf`): máy chủ chuyển sang PDF
  /// khi xin xem trước (`mode=pdf`), nên xem được dù loại nội dung không nằm trong [previewableTypes].
  static bool isOfficeConvertible(String? fileName) =>
      fileName != null && InAppFileViewerScreen.isLegacyOfficeFile(fileName);

  /// Web `isPreviewable(contentType, fileName)`: truyền tên tệp để phân biệt `.csv`/`.xlsx`/`.xls` cùng loại `ms-excel`
  /// và để nhận ra Office đời cũ xem qua PDF.
  static bool isPreviewable(String? contentType, {String? fileName}) {
    if (isOfficeConvertible(fileName)) return true;
    if (contentType == null || !previewableTypes.contains(contentType)) return false;
    if (contentType == 'application/vnd.ms-excel') {
      final ext = extOf(fileName ?? '');
      return ext == 'csv' || ext == 'xlsx';
    }
    return true;
  }

  static String extOf(String fileName) {
    final dot = fileName.lastIndexOf('.');
    return dot > 0 ? fileName.substring(dot + 1).toLowerCase() : '';
  }

  /// Web `kindOf`: nhóm loại tệp cho bộ lọc.
  static String kindOf(LinkedDoc doc) {
    final type = doc.currentVersion?.contentType ?? '';
    final name = doc.currentVersion?.fileName ?? '';
    if (type.contains('pdf') || name.endsWith('.pdf')) return 'pdf';
    if (type.startsWith('image/')) return 'image';
    if (RegExp('word|excel|powerpoint|officedocument|opendocument|msword').hasMatch(type)) return 'office';
    if (RegExp(r'zip|compressed|csv|json|xml|text/plain').hasMatch(type)) return 'archive';
    return 'other';
  }

  /// Web `KIND_CHIPS` (bỏ "Tất cả").
  static List<(String, String)> kindOptions() => [
        ('pdf', 'PDF'),
        ('office', 'Office'),
        ('image', 'workspace.linked_docs.kind_image'.tr()),
        ('archive', 'workspace.linked_docs.kind_archive'.tr()),
        ('other', 'workspace.linked_docs.kind_other'.tr()),
      ];

  /// Web `pathOf`: tên các cấp thư mục nối bằng " / " (thư mục không có trong danh sách thì bỏ qua).
  static String folderPath(List<LinkedDocFolder> folders, String folderId) {
    final byId = {for (final f in folders) f.id: f};
    final names = <String>[];
    final seen = <String>{};
    for (var cursor = byId[folderId]; cursor != null && seen.add(cursor.id); cursor = cursor.parentId == null ? null : byId[cursor.parentId]) {
      names.insert(0, cursor.name);
    }
    return names.join(' / ');
  }

  /// Thư mục có thể thêm làm chỗ hiện thứ hai của tài liệu (web `AddFolderRefDialog`): bỏ thư mục gốc, thư mục đã thêm và các
  /// thư mục cha của thư mục gốc (thêm vào đó chỉ làm tài liệu hiện hai lần trong một nhánh); tài liệu của một dự án chỉ vào
  /// thư mục của chính dự án đó hoặc kho đơn vị. Xếp theo tên đường dẫn.
  static List<({String id, String label})> folderRefOptions(LinkedDoc doc, List<LinkedDocFolder> folders) {
    final byId = {for (final f in folders) f.id: f};
    final taken = <String>{doc.folderId, for (final r in doc.folderRefs) r.folderId};
    final seen = <String>{};
    for (var cursor = byId[doc.folderId]?.parentId; cursor != null && seen.add(cursor); cursor = byId[cursor]?.parentId) {
      taken.add(cursor);
    }
    final options = [
      for (final f in folders)
        if (!taken.contains(f.id) &&
            f.isActive &&
            (doc.projectId == null || f.projectId == null || f.projectId == doc.projectId))
          (id: f.id, label: folderPath(folders, f.id)),
    ]..sort((a, b) => a.label.toLowerCase().compareTo(b.label.toLowerCase()));
    return options;
  }

  static String formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  }

  static String date(DateTime? d) => d == null ? '' : DateFormat('dd/MM').format(d);
  static String dateTime(DateTime? d) => d == null ? '' : DateFormat('dd/MM/yyyy HH:mm').format(d);

  /// Web `download`: lấy URL ký trước rồi tải về máy.
  static Future<void> download(
    BuildContext context,
    WorkspaceDocumentsApi api, {
    required String documentId,
    required String name,
    required String fileName,
    String? versionId,
  }) async {
    String? error;
    await FileDownloadHelper.downloadDocument(
      context: context,
      docName: name,
      fileName: fileName,
      dioClient: api.dio,
      fetchDownloadUrl: () async {
        final res = await api.downloadUrl(documentId, versionId: versionId);
        if (res.ok && (res.data ?? '').isNotEmpty) return res.data;
        error = res.error;
        return null;
      },
    );
    if (error != null && context.mounted) AppToast.show(context, error!, isError: true);
  }

  /// Web `DocumentPreview`: xem trực tiếp ngay trong app bằng `InAppFileViewerScreen`.
  /// Office đời cũ xin thẳng bản PDF máy chủ chuyển (`download?mode=pdf`), không qua URL xem trước.
  static Future<void> preview(
    BuildContext context,
    WorkspaceDocumentsApi api, {
    required String documentId,
    String? versionId,
    String? fileName,
    String? contentType,
  }) async {
    if (isOfficeConvertible(fileName)) {
      await InAppFileViewerScreen.open(
        context,
        fileName: fileName!.trim(),
        contentType: contentType,
        officePdfLoader: () => WorkAttachmentApi().ticket(documentId, mode: 'pdf', versionId: versionId),
      );
      return;
    }
    final res = await api.downloadUrl(documentId, versionId: versionId, preview: true);
    if (!context.mounted) return;
    final url = res.ok ? (res.data ?? '').trim() : '';
    if (url.isEmpty) {
      AppToast.show(context, res.error ?? 'workspace.linked_docs.preview_failed'.tr(), isError: true);
      return;
    }
    final inferredName = (fileName != null && fileName.trim().isNotEmpty)
        ? fileName.trim()
        : (Uri.tryParse(url)?.pathSegments.lastOrNull ?? 'document');
    // `.docx`/`.xlsx`: xin thêm bản PDF của máy chủ để xem đúng bố cục; không được thì viewer tự dựng trong app như cũ.
    final modern = const {'docx', 'xlsx'}.contains(InAppFileViewerScreen.extensionOf(inferredName));
    await InAppFileViewerScreen.open(
      context,
      fileName: inferredName,
      url: url,
      contentType: contentType,
      officePdfLoader: modern ? () => WorkAttachmentApi().ticket(documentId, mode: 'pdf', versionId: versionId) : null,
    );
  }
}

/// Ô vuông ghi đuôi tệp (web `FileTile`), màu theo loại.
class LinkedDocFileTile extends StatelessWidget {
  final String fileName;
  final bool large;
  const LinkedDocFileTile({super.key, required this.fileName, this.large = false});

  static const _tone = <String, Color>{
    'xls': WebPalette.success500, 'xlsx': WebPalette.success500, 'csv': WebPalette.success500, 'ods': WebPalette.success500,
    'doc': WebPalette.info500, 'docx': WebPalette.info500, 'odt': WebPalette.info500, 'txt': WebPalette.info500,
    'pdf': WebPalette.danger500,
    'ppt': WebPalette.warning500Xea580c, 'pptx': WebPalette.warning500Xea580c, 'odp': WebPalette.warning500Xea580c,
    'dwg': Color(0xFF7C3AED), 'dxf': Color(0xFF7C3AED),
    'png': Color(0xFFDB2777), 'jpg': Color(0xFFDB2777), 'jpeg': Color(0xFFDB2777),
    'gif': Color(0xFFDB2777), 'webp': Color(0xFFDB2777), 'svg': Color(0xFFDB2777),
  };

  @override
  Widget build(BuildContext context) {
    final ext = LinkedDocsUtils.extOf(fileName);
    final color = _tone[ext] ?? WebPalette.neutral500;
    final label = (ext.isEmpty ? 'workspace.linked_docs.file'.tr() : ext);
    final size = large ? 44.0 : 34.0;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Text(
        label.substring(0, label.length > 4 ? 4 : label.length).toUpperCase(),
        style: TextStyle(fontSize: large ? 11 : 9.5, fontWeight: FontWeight.w800, color: color),
      ),
    );
  }
}

/// Nhãn nhỏ (Chưa tải lên xong / Khách hàng / khoá).
class LinkedDocBadge extends StatelessWidget {
  final String text;
  final Color color;
  final IconData? icon;
  const LinkedDocBadge({super.key, required this.text, required this.color, this.icon});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 10, color: color), const SizedBox(width: 3)],
          Text(text, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: color)),
        ]),
      );
}

/// Hộp xác nhận kiểu web `Confirm` (nút nguy hiểm).
Future<bool> confirmLinkedDocAction(
  BuildContext context, {
  required String title,
  required String description,
  required String okText,
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: Text(description, style: const TextStyle(fontSize: 13.5)),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: Text('common.cancel'.tr())),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(okText),
        ),
      ],
    ),
  );
  return ok ?? false;
}
