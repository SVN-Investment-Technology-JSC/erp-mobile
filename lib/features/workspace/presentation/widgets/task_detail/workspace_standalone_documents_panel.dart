import 'package:flutter/material.dart';

import '../../../../../core/utils/user_resolver.dart';
import '../../../data/datasources/workspace_documents_api.dart';
import 'linked_docs_shared.dart';
import 'task_detail_format.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tài liệu đã gắn vào một Công việc khác (web `StandaloneTaskDocuments`): tên, dung lượng, người tải, thời điểm;
/// xem trước và tải xuống như tài liệu của công việc trong dự án. Chỉ đọc: việc ngoài dự án chưa có chỗ tải tệp lên.
/// Việc chưa có tài liệu nào (hoặc không có quyền xem tài liệu, hoặc không tải được) thì không vẽ gì.
class WorkspaceStandaloneDocumentsPanel extends StatefulWidget {
  final String taskId;

  const WorkspaceStandaloneDocumentsPanel({super.key, required this.taskId});

  @override
  State<WorkspaceStandaloneDocumentsPanel> createState() => _WorkspaceStandaloneDocumentsPanelState();
}

class _WorkspaceStandaloneDocumentsPanelState extends State<WorkspaceStandaloneDocumentsPanel> {
  final WorkspaceDocumentsApi _api = WorkspaceDocumentsApi();
  List<LinkedDoc>? _docs;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant WorkspaceStandaloneDocumentsPanel old) {
    super.didUpdateWidget(old);
    if (old.taskId != widget.taskId) {
      _docs = null;
      _load();
    }
  }

  Future<void> _load() async {
    final id = widget.taskId;
    final res = await _api.listStandaloneTaskDocuments(id);
    if (!mounted || id != widget.taskId) return;
    setState(() {
      // Không có quyền xem tài liệu hoặc không tải được thì không vẽ khối này (tài liệu chỉ là phần phụ của việc).
      _docs = res.ok ? res.data : const [];
    });
  }

  @override
  Widget build(BuildContext context) {
    final docs = _docs;
    if (docs == null || docs.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: TaskPanel(
        title: Text('Tài liệu (${docs.length})'),
        child: Column(children: [for (final d in docs) _row(d)]),
      ),
    );
  }

  Widget _row(LinkedDoc doc) {
    final version = doc.currentVersion;
    final pending = doc.pending;
    final size = version?.sizeBytes;
    final by = UserResolver.resolveName(version?.uploadedBy ?? doc.createdBy);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        LinkedDocFileTile(fileName: doc.fileName),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doc.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: kTaskInk)),
            const SizedBox(height: 2),
            Text(
              pending
                  ? 'Chưa tải lên xong'
                  : [if (size != null) LinkedDocsUtils.formatBytes(size), '$by · ${LinkedDocsUtils.dateTime(version?.createdAt ?? doc.updatedAt)}']
                      .join(' · '),
              style: const TextStyle(fontSize: 12, color: kTaskMuted),
            ),
          ]),
        ),
        if (!pending && LinkedDocsUtils.isPreviewable(version?.contentType, fileName: version?.fileName))
          IconButton(
            tooltip: 'Xem trước',
            icon: const Icon(LucideIcons.eye, size: 18),
            onPressed: () => LinkedDocsUtils.preview(context, _api,
                documentId: doc.id, fileName: version?.fileName, contentType: version?.contentType),
          ),
        IconButton(
          tooltip: pending ? 'Chưa tải lên xong' : 'Tải xuống',
          icon: const Icon(LucideIcons.download, size: 18),
          onPressed: pending
              ? null
              : () => LinkedDocsUtils.download(context, _api, documentId: doc.id, name: doc.name, fileName: doc.fileName),
        ),
      ]),
    );
  }
}
