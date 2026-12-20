import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/datasources/workspace_document_explorer_api.dart';
import '../../../data/datasources/workspace_documents_api.dart';
import '../../../domain/models/document_explorer_models.dart';
import '../sheets/workspace_folder_picker_sheet.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'linked_docs_shared.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khối thông tin một tài liệu (web `detailPanel` của `DocumentPanel`), mở dạng bottom sheet trên điện thoại.
/// Gọi [onChanged] sau mỗi thao tác làm đổi danh sách (gỡ liên kết, gắn việc, khoá, lưu trữ).
Future<void> showLinkedDocDetailSheet(
  BuildContext context, {
  required WorkspaceDocumentsApi api,
  required String documentId,
  required bool canWrite,
  required bool canDelete,
  required String currentUserId,
  required List<StandaloneTaskItem> workItems,
  required String Function(String folderId) pathOf,
  required VoidCallback onChanged,
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => _LinkedDocDetailSheet(
      api: api,
      documentId: documentId,
      canWrite: canWrite,
      canDelete: canDelete,
      currentUserId: currentUserId,
      workItems: workItems,
      pathOf: pathOf,
      onChanged: onChanged,
    ),
  );
}

class _LinkedDocDetailSheet extends StatefulWidget {
  final WorkspaceDocumentsApi api;
  final String documentId;
  final bool canWrite;
  final bool canDelete;
  final String currentUserId;
  final List<StandaloneTaskItem> workItems;
  final String Function(String folderId) pathOf;
  final VoidCallback onChanged;

  const _LinkedDocDetailSheet({
    required this.api,
    required this.documentId,
    required this.canWrite,
    required this.canDelete,
    required this.currentUserId,
    required this.workItems,
    required this.pathOf,
    required this.onChanged,
  });

  @override
  State<_LinkedDocDetailSheet> createState() => _LinkedDocDetailSheetState();
}

class _LinkedDocDetailSheetState extends State<_LinkedDocDetailSheet> {
  LinkedDoc? _doc;
  String? _error;
  bool _busy = false;
  bool _linkOpen = false;
  String? _linkTarget;

  static const _muted = WebPalette.neutral500;
  static const _danger = WebPalette.danger500;

  @override
  void initState() {
    super.initState();
    _open();
  }

  Future<void> _open() async {
    final res = await widget.api.getDocument(widget.documentId);
    if (!mounted) return;
    setState(() {
      if (res.ok) {
        _doc = res.data;
        _error = null;
      } else {
        _error = res.error ?? 'workspace.linked_docs.open_failed'.tr();
      }
    });
  }

  /// Web `act`: chạy thao tác, rồi nạp lại danh sách và khối chi tiết.
  Future<void> _act(Future<({bool ok, String? error})> Function() op, String fallbackKey, {bool close = false}) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    final res = await op();
    if (!mounted) return;
    if (!res.ok) {
      setState(() {
        _busy = false;
        _error = res.error ?? fallbackKey.tr();
      });
      return;
    }
    widget.onChanged();
    if (close) {
      Navigator.of(context).pop();
      return;
    }
    await _open();
    if (!mounted) return;
    setState(() => _busy = false);
  }

  String _linkLabel(LinkedDocLink link) {
    if (link.entityType == 'project') return 'workspace.linked_docs.link_project'.tr();
    final short = link.entityId.length > 8 ? link.entityId.substring(0, 8) : link.entityId;
    if (link.entityType == 'calendar_event') return 'workspace.linked_docs.link_event'.tr(args: {'id': short});
    final item = widget.workItems.where((i) => i.id == link.entityId).firstOrNull;
    return item != null
        ? 'workspace.linked_docs.link_work_item'.tr(args: {'code': item.code, 'title': item.title})
        : 'workspace.linked_docs.link_work_item_unknown'.tr(args: {'id': short});
  }

  Future<void> _unlink(LinkedDoc doc, LinkedDocLink link) async {
    final ok = await confirmLinkedDocAction(
      context,
      title: 'workspace.linked_docs.unlink_confirm_title'.tr(),
      description: 'workspace.linked_docs.unlink_confirm_desc'.tr(),
      okText: 'workspace.linked_docs.remove'.tr(),
    );
    if (!ok || !mounted) return;
    await _act(() async {
      final r = await widget.api.unlinkDocument(doc.id, link.id);
      return (ok: r.ok, error: r.error);
    }, 'workspace.linked_docs.unlink_failed');
  }

  Widget _placeRow(IconData icon, String name, String? note, {VoidCallback? onRemove}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(icon, size: 15, color: _muted),
          const SizedBox(width: 6),
          Expanded(
            child: Text(name.isEmpty ? '—' : name, style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
          ),
          if (note != null) Text(note, style: const TextStyle(fontSize: 12, color: _muted)),
          if (onRemove != null)
            TextButton(
              onPressed: _busy ? null : onRemove,
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: _danger),
              child: const Text('Gỡ'),
            ),
        ]),
      );

  Future<void> _removeFolderRef(LinkedDoc doc, LinkedDocFolderRef ref) async {
    final ok = await confirmLinkedDocAction(
      context,
      title: 'Bạn có chắc chắn muốn gỡ tài liệu khỏi thư mục này?',
      description: 'Tài liệu vẫn ở thư mục gốc; chỉ không hiện ở thư mục này nữa.',
      okText: 'Gỡ',
    );
    if (!ok || !mounted) return;
    await _act(() async {
      final r = await widget.api.removeFolderRef(doc.id, ref.id);
      return (ok: r.ok, error: r.error);
    }, 'Không gỡ được khỏi thư mục.');
  }

  /// Web `AddFolderRefDialog`: cho tài liệu hiện thêm ở một thư mục khác, vẫn là một tài liệu duy nhất.
  Future<void> _addFolderRef(LinkedDoc doc) async {
    // Hộp chọn tìm thư mục ở máy chủ (không nạp cả cây); máy chủ cũ chưa có thì dùng đường cũ.
    final explorer = WorkspaceDocumentExplorerApi();
    setState(() => _busy = true);
    var legacy = false;
    try {
      await explorer.searchFolders(limit: 1);
    } on DocExplorerException catch (e) {
      if (looksLikeOldServer(e.statusCode, e.code)) {
        legacy = true;
      } else {
        if (mounted) {
          setState(() {
            _busy = false;
            _error = e.kind == DocErrorKind.noProject
                ? 'workspace.docs.err_no_project'.tr()
                : 'workspace.docs.pick_folder_failed'.tr();
          });
        }
        return;
      }
    }
    if (!mounted) return;
    if (legacy) return _addFolderRefLegacy(doc);
    setState(() => _busy = false);
    final taken = {doc.folderId, for (final r in doc.folderRefs) r.folderId};
    final pick = await showWorkspaceFolderPickerSheet(
      context,
      title: 'workspace.docs.add_to_folder'.tr(),
      // Tài liệu của một dự án chỉ thêm vào thư mục của chính dự án đó hoặc kho đơn vị; bỏ nơi đã có mặt.
      search: (text) async => (await explorer.searchFolders(search: text, projectId: doc.projectId, limit: 30))
          .where((h) => !taken.contains(h.id))
          .toList(),
    );
    if (pick == null || pick.isRoot || !mounted) return;
    await _act(() async {
      final r = await widget.api.addFolderRef(doc.id, pick.id);
      return (ok: r.ok, error: r.error);
    }, 'Không thêm được vào thư mục.');
  }

  Future<void> _addFolderRefLegacy(LinkedDoc doc) async {
    setState(() => _busy = true);
    final res = await widget.api.listFolders(null);
    if (!mounted) return;
    setState(() => _busy = false);
    if (!res.ok) {
      setState(() => _error = res.error ?? 'Không tải được danh sách thư mục.');
      return;
    }
    final options = LinkedDocsUtils.folderRefOptions(doc, res.data ?? const []);
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 2),
              child: Text('Thêm vào thư mục', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text('"${doc.name}" · vẫn là một tài liệu, thay đổi áp cho mọi nơi',
                  style: const TextStyle(fontSize: 12.5, color: _muted)),
            ),
            Flexible(
              child: options.isEmpty
                  ? const Padding(padding: EdgeInsets.all(16), child: Text('Không còn thư mục nào để thêm.', style: TextStyle(color: _muted)))
                  : ListView(shrinkWrap: true, children: [
                      for (final o in options)
                        ListTile(
                          dense: true,
                          leading: const Icon(LucideIcons.folder, size: 18),
                          title: Text(o.label, style: const TextStyle(fontSize: 13.5)),
                          onTap: () => Navigator.of(ctx).pop(o.id),
                        ),
                    ]),
            ),
          ]),
        ),
      ),
    );
    if (picked == null || !mounted) return;
    await _act(() async {
      final r = await widget.api.addFolderRef(doc.id, picked);
      return (ok: r.ok, error: r.error);
    }, 'Không thêm được vào thư mục.');
  }

  Future<void> _archive(LinkedDoc doc) async {
    final ok = await confirmLinkedDocAction(
      context,
      title: 'workspace.linked_docs.archive_confirm_title'.tr(args: {'name': doc.name}),
      description: 'workspace.linked_docs.archive_confirm_desc'.tr(),
      okText: 'workspace.linked_docs.archive_ok'.tr(),
    );
    if (!ok || !mounted) return;
    await _act(() async {
      final r = await widget.api.archiveDocument(doc.id);
      return (ok: r.ok, error: r.error);
    }, 'workspace.linked_docs.archive_failed', close: true);
  }

  @override
  Widget build(BuildContext context) {
    final doc = _doc;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (context, scroll) => ListView(
        controller: scroll,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(color: WebPalette.neutral200, borderRadius: BorderRadius.circular(2)),
            ),
          ),
          const SizedBox(height: 12),
          if (_error != null) _alert(_error!),
          if (doc == null && _error == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(child: Text('workspace.linked_docs.loading'.tr(), style: const TextStyle(color: _muted))),
            ),
          if (doc != null) ..._content(doc),
        ],
      ),
    );
  }

  List<Widget> _content(LinkedDoc doc) {
    final current = doc.currentVersion;
    final folderName = (doc.folderPath ?? widget.pathOf(doc.folderId)).split(' / ').last;
    final subtitle = [
      if (current != null) 'workspace.linked_docs.version_label'.tr(args: {'n': current.versionNo}),
      current?.sizeBytes == null
          ? 'workspace.linked_docs.pending'.tr()
          : LinkedDocsUtils.formatBytes(current!.sizeBytes!),
      if (folderName.isNotEmpty) folderName,
    ].join(' · ');
    final linkedIds = doc.links.where((l) => l.entityType == 'work_item').map((l) => l.entityId).toSet();
    final candidates = widget.workItems.where((i) => !linkedIds.contains(i.id)).toList();

    return [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        LinkedDocFileTile(fileName: current?.fileName ?? doc.name, large: true),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(doc.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 12.5, color: _muted)),
          ]),
        ),
        IconButton(
          tooltip: 'common.close'.tr(),
          icon: const Icon(LucideIcons.x, size: 20),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ]),
      if ((doc.description ?? '').isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(doc.description!, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral700)),
        ),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        FilledButton.icon(
          onPressed: current?.sizeBytes == null || _busy
              ? null
              : () => LinkedDocsUtils.download(context, widget.api,
                  documentId: doc.id, name: doc.name, fileName: doc.fileName),
          icon: const Icon(LucideIcons.download, size: 16),
          label: Text('common.download'.tr()),
        ),
        if (current != null && current.sizeBytes != null && LinkedDocsUtils.isPreviewable(current.contentType, fileName: current.fileName))
          OutlinedButton.icon(
            onPressed: () => LinkedDocsUtils.preview(context, widget.api,
                documentId: doc.id, fileName: current.fileName, contentType: current.contentType),
            icon: const Icon(LucideIcons.eye, size: 16),
            label: Text('workspace.linked_docs.preview'.tr()),
          ),
        if (widget.canWrite)
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _act(() async {
                      final r = await widget.api.setLocked(doc.id, doc.lockedByUserId == null);
                      return (ok: r.ok, error: r.error);
                    }, doc.lockedByUserId == null ? 'workspace.linked_docs.lock_failed' : 'workspace.linked_docs.unlock_failed'),
            icon: Icon(doc.lockedByUserId == null ? LucideIcons.lock : LucideIcons.lockOpen, size: 16),
            label: Text((doc.lockedByUserId == null ? 'workspace.linked_docs.lock' : 'workspace.linked_docs.unlock').tr()),
          ),
        if (widget.canWrite && doc.status == 'active')
          OutlinedButton.icon(
            onPressed: _busy
                ? null
                : () => _act(() async {
                      final r = await widget.api.setAudience(doc.id, doc.audience == 'customer' ? 'internal' : 'customer');
                      return (ok: r.ok, error: r.error);
                    }, 'Không đổi được phân loại tài liệu.'),
            icon: const Icon(LucideIcons.arrowLeftRight, size: 16),
            label: Text(doc.audience == 'customer' ? 'Đổi về nội bộ' : 'Đổi sang tài liệu khách hàng'),
          ),
      ]),
      if (doc.audience == 'customer')
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Row(children: [
            Icon(LucideIcons.users, size: 14, color: WebPalette.info700X0891b2),
            SizedBox(width: 4),
            Expanded(child: Text('Tài liệu khách hàng', style: TextStyle(fontSize: 12.5, color: WebPalette.info700X0891b2))),
          ]),
        ),
      if (doc.lockedByUserId != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Row(children: [
            const Icon(LucideIcons.lock, size: 13, color: WebPalette.warning700Xb45309),
            const SizedBox(width: 4),
            Expanded(
              child: Text(
                'workspace.linked_docs.locked_by'.tr(args: {'name': UserResolver.resolveName(doc.lockedByUserId)}) +
                    (doc.lockedAt != null
                        ? 'workspace.linked_docs.locked_since'.tr(args: {'time': LinkedDocsUtils.dateTime(doc.lockedAt)})
                        : ''),
                style: const TextStyle(fontSize: 12.5, color: WebPalette.warning700Xb45309),
              ),
            ),
          ]),
        ),
      _heading('Nơi hiển thị'),
      _placeRow(LucideIcons.folder, doc.folderPath ?? widget.pathOf(doc.folderId), 'Thư mục gốc'),
      for (final ref in doc.folderRefs)
        _placeRow(
          LucideIcons.link2,
          ref.path ?? widget.pathOf(ref.folderId),
          null,
          onRemove: widget.canWrite ? () => _removeFolderRef(doc, ref) : null,
        ),
      if (widget.canWrite && doc.status == 'active')
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _busy ? null : () => _addFolderRef(doc),
            child: const Text('+ Thêm vào thư mục…'),
          ),
        ),
      _heading('workspace.linked_docs.linked_heading'.tr()),
      if (doc.links.isEmpty) Text('workspace.linked_docs.no_links'.tr(), style: const TextStyle(fontSize: 13, color: _muted)),
      Wrap(spacing: 6, runSpacing: 6, children: [
        for (final link in doc.links) _linkChip(doc, link),
        if (widget.canWrite && !_linkOpen)
          TextButton(
            onPressed: () => setState(() => _linkOpen = true),
            child: Text('workspace.linked_docs.link_add'.tr()),
          ),
      ]),
      if (widget.canWrite && _linkOpen) _linkForm(doc, candidates),
      _heading('workspace.linked_docs.versions_heading'.tr()),
      for (final v in doc.versions) _versionRow(doc, v),
      if (widget.canWrite && widget.canDelete) ...[
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            style: TextButton.styleFrom(foregroundColor: _danger),
            onPressed: _busy ? null : () => _archive(doc),
            child: Text('workspace.linked_docs.archive'.tr()),
          ),
        ),
      ],
    ];
  }

  Widget _alert(String text) => Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(color: WebPalette.danger50Xfef2f2, borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: const TextStyle(fontSize: 13, color: _danger)),
      );

  Widget _heading(String text) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Text(text, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
      );

  Widget _linkChip(LinkedDoc doc, LinkedDocLink link) => Tooltip(
        message: 'workspace.linked_docs.linked_at'.tr(args: {'time': LinkedDocsUtils.dateTime(link.createdAt)}),
        child: Container(
          padding: const EdgeInsets.only(left: 10, right: 4, top: 4, bottom: 4),
          decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(14)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Flexible(
              child: Text(_linkLabel(link),
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: WebPalette.info600X1d4ed8)),
            ),
            if (widget.canWrite)
              InkWell(
                onTap: _busy ? null : () => _unlink(doc, link),
                child: Tooltip(
                  message: 'workspace.linked_docs.unlink'.tr(),
                  child: const Padding(
                    padding: EdgeInsets.all(3),
                    child: Icon(LucideIcons.x, size: 13, color: WebPalette.info600X1d4ed8),
                  ),
                ),
              )
            else
              const SizedBox(width: 6),
          ]),
        ),
      );

  Widget _linkForm(LinkedDoc doc, List<StandaloneTaskItem> candidates) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          border: Border.all(color: WebPalette.neutral200),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (candidates.isNotEmpty || widget.workItems.isNotEmpty)
            DropdownButtonFormField<String>(
              initialValue: _linkTarget,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'workspace.linked_docs.link_target'.tr(),
                isDense: true,
                border: const OutlineInputBorder(),
              ),
              hint: Text('workspace.linked_docs.choose_work_item'.tr()),
              items: [
                for (final item in candidates)
                  DropdownMenuItem(
                    value: item.id,
                    child: Text('${item.code} · ${item.title}', overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _linkTarget = v),
            )
          else
            Text('workspace.linked_docs.no_work_items'.tr(), style: const TextStyle(fontSize: 13, color: _muted)),
          const SizedBox(height: 8),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            OutlinedButton(
              onPressed: () => setState(() => _linkOpen = false),
              child: Text('common.close'.tr()),
            ),
            const SizedBox(width: 8),
            FilledButton.icon(
              onPressed: _linkTarget == null || _busy
                  ? null
                  : () => _act(() async {
                        final r = await widget.api.linkDocument(doc.id, entityType: 'work_item', entityId: _linkTarget!);
                        if (r.ok && mounted) {
                          setState(() {
                            _linkTarget = null;
                            _linkOpen = false;
                          });
                        }
                        return (ok: r.ok, error: r.error);
                      }, 'workspace.linked_docs.link_failed'),
              icon: const Icon(LucideIcons.link2, size: 16),
              label: Text('workspace.linked_docs.link_submit'.tr()),
            ),
          ]),
        ]),
      );

  Widget _versionRow(LinkedDoc doc, LinkedDocVersion v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
            width: 34,
            child: Text('v${v.versionNo}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text((v.changeNote ?? '').isNotEmpty ? v.changeNote! : v.fileName,
                  style: const TextStyle(fontSize: 13), overflow: TextOverflow.ellipsis),
              Text('${UserResolver.resolveName(v.uploadedBy)} · ${LinkedDocsUtils.dateTime(v.createdAt)}',
                  style: const TextStyle(fontSize: 11.5, color: _muted)),
            ]),
          ),
          if (v.sizeBytes != null && LinkedDocsUtils.isPreviewable(v.contentType, fileName: v.fileName))
            IconButton(
              tooltip: 'workspace.linked_docs.preview'.tr(),
              icon: const Icon(LucideIcons.eye, size: 18),
              onPressed: () => LinkedDocsUtils.preview(context, widget.api,
                  documentId: doc.id, versionId: v.id, fileName: v.fileName, contentType: v.contentType),
            ),
          if (v.sizeBytes == null)
            LinkedDocBadge(text: 'workspace.linked_docs.pending'.tr(), color: WebPalette.warning700Xb45309)
          else
            IconButton(
              tooltip: 'workspace.linked_docs.download_file'.tr(args: {'name': v.fileName}),
              icon: const Icon(LucideIcons.download, size: 18),
              onPressed: () => LinkedDocsUtils.download(context, widget.api,
                  documentId: doc.id, name: doc.name, fileName: v.fileName, versionId: v.id),
            ),
        ]),
      );
}
