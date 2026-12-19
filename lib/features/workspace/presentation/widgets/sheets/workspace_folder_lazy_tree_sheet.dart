import '../../../../../core/i18n/app_i18n.dart';
import 'package:flutter/material.dart';
import '../../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../data/datasources/workspace_document_explorer_api.dart';
import '../../../domain/models/document_explorer_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Cây thư mục nạp lười: mỗi lần chỉ nạp một cấp (`folders/tree`, 100 nút/lần kèm "Xem thêm"), mở nhánh mới nạp con.
/// Trả vị trí được chọn ([DocLocation.root] cho gốc) hoặc null.
Future<DocLocation?> showWorkspaceFolderLazyTreeSheet(
  BuildContext context, {
  required WorkspaceDocumentExplorerApi api,
  String? scopeProjectId,
  DocLocation current = DocLocation.root,
}) {
  return showAppModalBottomSheet<DocLocation>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _LazyTree(api: api, scopeProjectId: scopeProjectId, current: current),
  );
}

class _Branch {
  List<DocFolderNode> items = [];
  int total = 0;
  bool loading = false;
  bool failed = false;
  bool get hasMore => items.length < total;
}

class _LazyTree extends StatefulWidget {
  final WorkspaceDocumentExplorerApi api;
  final String? scopeProjectId;
  final DocLocation current;
  const _LazyTree({required this.api, this.scopeProjectId, required this.current});

  @override
  State<_LazyTree> createState() => _LazyTreeState();
}

class _LazyTreeState extends State<_LazyTree> {
  static const _rootKey = '';
  final Map<String, _Branch> _branches = {};
  final Set<String> _open = {_rootKey};

  @override
  void initState() {
    super.initState();
    _load(_rootKey, null);
  }

  static String _key(DocFolderNode n) => '${n.kind.name}:${n.id}';

  Future<void> _load(String key, DocFolderNode? node) async {
    final branch = _branches.putIfAbsent(key, _Branch.new);
    if (branch.loading) return;
    setState(() {
      branch.loading = true;
      branch.failed = false;
    });
    try {
      final page = await widget.api.folderTree(
        parentId: node != null && !node.isProject ? node.id : null,
        projectId: node == null ? widget.scopeProjectId : (node.isProject ? (node.projectId ?? node.id) : null),
        offset: branch.items.length,
      );
      if (!mounted) return;
      setState(() {
        final seen = {for (final i in branch.items) i.id};
        branch.items = [...branch.items, ...page.items.where((i) => seen.add(i.id))];
        branch.total = page.total;
        branch.loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        branch.loading = false;
        branch.failed = true;
      });
    }
  }

  void _toggle(DocFolderNode n) {
    final key = _key(n);
    setState(() => _open.contains(key) ? _open.remove(key) : _open.add(key));
    if (_open.contains(key) && !_branches.containsKey(key)) _load(key, n);
  }

  List<Widget> _rows(String key, DocFolderNode? parent, int depth) {
    final branch = _branches[key];
    if (branch == null) return const [];
    final rows = <Widget>[];
    for (final n in branch.items) {
      final nk = _key(n);
      final open = _open.contains(nk);
      final selected = n.target == widget.current;
      rows.add(ListTile(
        key: ValueKey('tree-$nk'),
        dense: true,
        contentPadding: EdgeInsets.only(left: 12.0 + depth * 16, right: 8),
        selected: selected,
        leading: n.childCount > 0
            ? IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                icon: Icon(open ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 20),
                onPressed: () => _toggle(n),
              )
            : const SizedBox(width: 28, child: Icon(LucideIcons.folder, size: 18)),
        title: Text(n.name, style: const TextStyle(fontSize: 13.5)),
        trailing: n.documentCount > 0 ? Text('${n.documentCount}', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)) : null,
        onTap: () => Navigator.of(context).pop(n.target),
      ));
      if (open) rows.addAll(_rows(nk, n, depth + 1));
    }
    if (branch.loading) {
      rows.add(const Padding(padding: EdgeInsets.all(10), child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)))));
    } else if (branch.failed) {
      rows.add(TextButton(onPressed: () => _load(key, parent), child: Text('workspace.docs.retry'.tr())));
    } else if (branch.hasMore) {
      rows.add(Padding(
        padding: EdgeInsets.only(left: 12.0 + depth * 16),
        child: Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            key: ValueKey('tree-more-$key'),
            onPressed: () => _load(key, parent),
            child: Text('workspace.docs.tree_more'.tr(args: {'count': '${branch.total - branch.items.length}'})),
          ),
        ),
      ));
    }
    return rows;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
              child: Text('workspace.docs.tree_title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
            ),
            ListTile(
              dense: true,
              leading: const Icon(LucideIcons.house, size: 18),
              title: Text('workspace.docs.root'.tr(), style: const TextStyle(fontSize: 13.5)),
              selected: widget.current.isRoot,
              onTap: () => Navigator.of(context).pop(DocLocation.root),
            ),
            Flexible(child: ListView(shrinkWrap: true, children: _rows(_rootKey, null, 0))),
          ],
        ),
      ),
    );
  }
}
