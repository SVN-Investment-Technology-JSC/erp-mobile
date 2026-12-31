import 'dart:async';
import 'package:power_quality_analysis/shared/widgets/ep_surface.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/app_toast.dart';
import '../../../data/datasources/workspace_document_explorer_api.dart';
import '../../../data/datasources/workspace_documents_api.dart';
import '../../../data/datasources/workspace_remote_datasource.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/models/document_explorer_models.dart';
import '../../utils/project_access_extension.dart';
import '../dialogs/workspace_create_folder_dialog.dart';
import '../dialogs/workspace_upload_document_dialog.dart';
import '../sheets/workspace_folder_lazy_tree_sheet.dart';
import '../task_detail/linked_docs_shared.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn Tài liệu của Workspace: duyệt theo cấp (kho đơn vị + nhóm "MÃ · Tên dự án" → thư mục → tài liệu), phân quyền xem
/// và cắt trang ở máy chủ (`documents/browse`), cuộn vô hạn, tìm kiếm debounce 300ms, lọc loại/của tôi, sắp Tên/Cập nhật.
/// Máy chủ chưa có API mới (404) thì tự rơi về đường cũ: nạp một lần rồi duyệt cục bộ (xem [LegacyDocumentBrowser]).
class WorkspaceDocumentsView extends StatefulWidget {
  final List<ProjectItem> projects;
  final String? initialProjectId;
  final VoidCallback onRefresh;

  /// Tab Tài liệu trong trang Dự án: phạm vi cố định theo dự án này (web DocumentPanel `projectId`).
  final String? scopeProjectId;

  /// Quyền trong dự án; null (trang Tài liệu chung) giữ hành vi cũ.
  final ProjectAccess? access;

  /// Báo số tài liệu của phạm vi mỗi lần nạp xong (web `onCount`).
  final ValueChanged<int>? onCount;

  /// Cho test: API giả.
  final WorkspaceDocumentExplorerApi? explorerApi;

  const WorkspaceDocumentsView({
    super.key,
    required this.projects,
    this.initialProjectId,
    required this.onRefresh,
    this.scopeProjectId,
    this.access,
    this.onCount,
    this.explorerApi,
  });

  @override
  State<WorkspaceDocumentsView> createState() => _WorkspaceDocumentsViewState();
}

class _WorkspaceDocumentsViewState extends State<WorkspaceDocumentsView> {
  late final WorkspaceDocumentExplorerApi _api = widget.explorerApi ?? WorkspaceDocumentExplorerApi();
  late final WorkspaceRemoteDataSource _remote = WorkspaceRemoteDataSource();
  late final WorkspaceDocumentsApi _docsApi = WorkspaceDocumentsApi();
  final DocApiModeTracker _mode = DocApiModeTracker();
  final ScrollController _scroll = ScrollController();
  final TextEditingController _searchCtrl = TextEditingController();
  Timer? _debounce;

  DocLocation _location = DocLocation.root;
  String _search = '';
  String _kind = '';
  bool _mine = false;
  String _sort = 'updated';
  String? _dir;

  DocBrowsePage _page = const DocBrowsePage();
  List<DocLocationStep> _browsePath = const [];
  LegacyDocumentBrowser? _legacy;
  bool _loading = true;
  bool _loadingMore = false;
  bool _moreFailed = false;
  DocErrorKind? _error;
  int _seq = 0;

  bool get _isScoped => (widget.scopeProjectId ?? '').isNotEmpty;
  bool get _canWrite => widget.access?.canWrite ?? true;
  bool get _legacyMode => _mode.useLegacy;

  DocBrowseQuery _query(int offset) => DocBrowseQuery(
        location: _location,
        scopeProjectId: widget.scopeProjectId,
        search: _search,
        kind: _kind,
        mine: _mine,
        sort: _sort,
        dir: _dir,
        offset: offset,
      );

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _reload();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    if (pos.pixels >= pos.maxScrollExtent - 320) _loadMore();
  }

  Future<DocBrowsePage> _fetch(DocBrowseQuery q) async {
    if (!_mode.useLegacy) {
      try {
        final page = await _api.browse(q, knownPath: _browsePath);
        _mode.markSuccess();
        return page;
      } on DocExplorerException catch (e) {
        if (!_mode.shouldFallBack(e)) rethrow;
      }
    }
    // Đường dự phòng: máy chủ cũ chưa có API duyệt theo cấp.
    var legacy = _legacy;
    if (legacy == null) {
      final snap = await _api.loadLegacy(projectId: widget.scopeProjectId);
      legacy = LegacyDocumentBrowser(folders: snap.folders, documents: snap.documents, projects: widget.projects);
      _legacy = legacy;
    }
    return legacy.browse(q);
  }

  /// Nạp lại từ đầu trang (đổi vị trí, tìm, lọc, sắp xếp, tải lại).
  Future<void> _reload({bool silent = false}) async {
    final seq = ++_seq;
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
        _moreFailed = false;
      });
    }
    try {
      final q = _query(0);
      final page = await _fetch(q);
      if (!mounted || seq != _seq) return;
      setState(() {
        _page = page;
        if (!q.isFlat) _browsePath = page.path;
        _loading = false;
        _error = null;
        _moreFailed = false;
      });
      if (_scroll.hasClients) _scroll.jumpTo(0);
      _reportCount(page);
    } on DocExplorerException catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = e.kind;
        _page = const DocBrowsePage();
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _loading = false;
        _error = DocErrorKind.network;
        _page = const DocBrowsePage();
      });
    }
  }

  Future<void> _reportCount(DocBrowsePage page) async {
    final cb = widget.onCount;
    final scope = widget.scopeProjectId;
    if (cb == null || scope == null || scope.isEmpty) return;
    if (_legacyMode) {
      final n = _legacy?.documents.where((d) => d.projectId == scope && d.status == 'active').length;
      if (n != null) cb(n);
      return;
    }
    final total = await _api.countProjectDocuments(scope);
    if (total != null && mounted) cb(total);
  }

  Future<void> _loadMore() async {
    if (_loading || _loadingMore || _moreFailed || _error != null || !_page.hasMore) return;
    final seq = _seq;
    setState(() => _loadingMore = true);
    try {
      final next = await _fetch(_query(_page.loaded));
      if (!mounted || seq != _seq) return;
      setState(() {
        _page = _page.merge(next);
        _loadingMore = false;
      });
    } catch (_) {
      if (!mounted || seq != _seq) return;
      // Không tự thử lại để khỏi lặp vô hạn; người dùng bấm "Thử lại".
      setState(() {
        _loadingMore = false;
        _moreFailed = true;
      });
    }
  }

  Future<void> _pullRefresh() async {
    // Đường cũ: thử lại API mới, có thể máy chủ đã nâng cấp.
    if (_legacyMode) _mode.reset();
    _legacy = null;
    await _reload(silent: true);
    widget.onRefresh();
  }

  void _go(DocLocation location) {
    if (location == _location && _search.isEmpty && _kind.isEmpty && !_mine) return;
    _location = location;
    _clearFilters();
    _reload();
  }

  void _clearFilters() {
    _debounce?.cancel();
    _search = '';
    _kind = '';
    _mine = false;
    _searchCtrl.clear();
  }

  /// Lên một cấp (nút Back): theo `path` của máy chủ.
  void _goUp() {
    if (_search.isNotEmpty || _kind.isNotEmpty || _mine) {
      setState(_clearFilters);
      _reload();
      return;
    }
    final steps = _visibleSteps();
    if (steps.length >= 2) {
      _go(steps[steps.length - 2].target);
    } else {
      _go(DocLocation.root);
    }
  }

  void _onSearchChanged(String text) {
    setState(() {});
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      final next = text.trim();
      if (next == _search) return;
      _search = next;
      _reload();
    });
  }

  void _setKind(String kind) {
    if (kind == _kind) return;
    _kind = kind;
    _reload();
  }

  void _setSort(String sort) {
    setState(() {
      if (sort == _sort) {
        final current = _dir ?? (sort == 'name' ? 'asc' : 'desc');
        _dir = current == 'asc' ? 'desc' : 'asc';
      } else {
        _sort = sort;
        _dir = null;
      }
    });
    _reload();
  }

  /// Các cấp đường dẫn hiển thị; tab dự án đã cố định nên bỏ cấp nhóm dự án của chính nó.
  List<DocLocationStep> _visibleSteps() {
    final scope = widget.scopeProjectId;
    return [
      for (final s in _browsePath)
        if (!(scope != null && s.kind == DocNodeKind.project && (s.projectId ?? s.id) == scope)) s,
    ];
  }

  String? get _currentProjectId => DocBrowseQuery(location: _location, scopeProjectId: widget.scopeProjectId).flatProjectId(_browsePath);

  String get _currentPathLabel => _visibleSteps().map((s) => s.name).join(' / ');

  String _errorText(DocErrorKind kind) => switch (kind) {
        DocErrorKind.noFolder => 'workspace.docs.err_no_folder'.tr(),
        DocErrorKind.noProject => 'workspace.docs.err_no_project'.tr(),
        DocErrorKind.noDocument => 'workspace.docs.err_no_document'.tr(),
        DocErrorKind.forbidden => 'workspace.docs.err_forbidden'.tr(),
        DocErrorKind.network => 'workspace.docs.err_network'.tr(),
        DocErrorKind.generic => 'workspace.docs.err_generic'.tr(),
      };

  Future<List<DocFolderHit>> _searchFolders(String text, {String? projectId}) async {
    if (_legacyMode && _legacy != null) return _legacy!.searchFolders(text, projectId: projectId);
    try {
      return await _api.searchFolders(search: text, projectId: projectId, limit: 30);
    } on DocExplorerException catch (e) {
      if (_mode.shouldFallBack(e)) {
        await _fetch(_query(0)); // dựng bản chụp cũ
        if (_legacy != null) return _legacy!.searchFolders(text, projectId: projectId);
      }
      rethrow;
    }
  }

  // ===== Thao tác =====

  Future<void> _openTree() async {
    final target = await showWorkspaceFolderLazyTreeSheet(
      context,
      api: _api,
      scopeProjectId: widget.scopeProjectId,
      current: _location,
    );
    if (target != null && mounted) _go(target);
  }

  Future<void> _createFolder() async {
    final folderId = _location.parentId;
    final ok = await showCreateWorkspaceFolderDialog(
      context,
      remote: _remote,
      projects: widget.projects,
      defaultParentId: folderId,
      defaultParentLabel: folderId == null ? null : _currentPathLabel,
      defaultProjectId: _currentProjectId,
      folderSearch: (text) => _searchFolders(text, projectId: _currentProjectId),
    );
    if (ok && mounted) {
      _legacy = null;
      _reload(silent: true);
    }
  }

  Future<List<WorkspaceFolderItem>> _rootFoldersForUpload() async {
    try {
      if (!_legacyMode) {
        final page = await _api.folderTree(limit: kDocumentPageSizeMax);
        return [for (final n in page.items) if (!n.isProject) WorkspaceFolderItem(id: n.id, name: n.name)];
      }
    } catch (_) {}
    final snap = _legacy;
    return snap == null ? const [] : snap.folders;
  }

  Future<void> _upload() async {
    final scope = widget.scopeProjectId;
    final folders = _isScoped ? await _rootFoldersForUpload() : const <WorkspaceFolderItem>[];
    if (!mounted) return;
    final folderId = _location.parentId;
    final ok = await showUploadWorkspaceDocumentDialog(
      context,
      remote: _remote,
      folders: folders,
      defaultFolderId: folderId,
      defaultFolderLabel: folderId == null ? null : _currentPathLabel,
      folderSearch: _isScoped ? null : (text) => _searchFolders(text),
      // Web DocumentPanel: tab Tài liệu của dự án thì tự xếp `<gốc>/<dự án>`; trang chung thì chọn thư mục.
      autoPath: _isScoped ? (projectId: scope!, workItemId: null) : null,
    );
    if (ok && mounted) {
      _legacy = null;
      _reload(silent: true);
    }
  }

  Future<void> _deleteFolder(DocFolderNode folder) async {
    if (folder.childCount > 0) {
      AppToast.show(context, 'workspace.docs.delete_has_children'.tr(args: {'count': folder.childCount}), isError: true);
      return;
    }
    if (folder.documentCount > 0) {
      AppToast.show(context, 'workspace.docs.delete_has_docs'.tr(args: {'count': folder.documentCount}), isError: true);
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        title: Text('workspace.docs.delete_title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text('workspace.docs.delete_body'.tr(args: {'name': folder.name}), style: const TextStyle(fontSize: 13, height: 1.4)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('workspace.docs.delete_ok'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final res = await _remote.deleteFolderRaw(folder.id);
    if (!mounted) return;
    if (res.success) {
      AppToast.show(context, 'workspace.docs.delete_done'.tr(args: {'name': folder.name}));
      _legacy = null;
      _reload(silent: true);
    } else {
      AppToast.show(context, res.message ?? 'workspace.docs.delete_failed'.tr(), isError: true);
    }
  }

  Future<void> _preview(WorkspaceDocumentItem doc) => LinkedDocsUtils.preview(
        context,
        _docsApi,
        documentId: doc.id,
        fileName: doc.fileName.isNotEmpty ? doc.fileName : doc.name,
        contentType: doc.contentType,
      );

  Future<void> _download(WorkspaceDocumentItem doc) => LinkedDocsUtils.download(
        context,
        _docsApi,
        documentId: doc.id,
        name: doc.name,
        fileName: doc.fileName.isNotEmpty ? doc.fileName : doc.name,
      );

  // ===== Giao diện =====

  @override
  Widget build(BuildContext context) {
    final atRoot = _location.isRoot && _search.isEmpty && _kind.isEmpty && !_mine;
    final rows = <Widget>[
      for (final f in _page.folders) _folderTile(f),
      if (_page.folders.isNotEmpty && _page.documents.isNotEmpty) _sectionLabel('workspace.docs.files_label'.tr()),
      for (final d in _page.documents) _documentTile(d),
    ];
    final showFolderLabel = _page.folders.isNotEmpty;

    return PopScope(
      canPop: atRoot,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goUp();
      },
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
            child: Column(
              children: [
                _breadcrumbBar(),
                const SizedBox(height: 8),
                _actionBar(),
                const SizedBox(height: 10),
                _searchBox(),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _pullRefresh,
              child: ListView(
                controller: _scroll,
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(14, 2, 14, 10),
                children: [
                  _filterChips(),
                  const SizedBox(height: 8),
                  _sortRow(),
                  const SizedBox(height: 10),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 40),
                      child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else if (_error != null)
                    _errorBox(_error!)
                  else ...[
                    if (showFolderLabel) _sectionLabel('workspace.docs.folders_label'.tr()),
                    ...rows,
                    if (_page.isEmpty) _emptyBox(),
                    _footer(),
                  ],
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) => Padding(
        padding: const EdgeInsets.only(bottom: 6, left: 2, top: 4),
        child: Text(text, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500, letterSpacing: 0.5)),
      );

  Widget _crumb(String label, {required bool active, required VoidCallback onTap, IconData? icon}) {
    final color = active ? WebPalette.info500 : WebPalette.neutral600;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        decoration: BoxDecoration(color: active ? WebPalette.neutral100Xeff6ff : Colors.transparent, borderRadius: BorderRadius.circular(6)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (icon != null) ...[Icon(icon, size: 16, color: color), const SizedBox(width: 4)],
          Text(label, style: TextStyle(fontSize: 12.5, fontWeight: active ? FontWeight.bold : FontWeight.w500, color: color)),
        ]),
      ),
    );
  }

  Widget _breadcrumbBar() {
    final steps = _visibleSteps();
    final atRoot = _location.isRoot || (_isScoped && steps.isEmpty);
    return Row(children: [
      Expanded(
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            _crumb(
              (_isScoped ? 'workspace.docs.root_project' : 'workspace.docs.root').tr(),
              icon: LucideIcons.house,
              active: atRoot,
              onTap: () => _go(DocLocation.root),
            ),
            for (var i = 0; i < steps.length; i++) ...[
              const Padding(padding: EdgeInsets.symmetric(horizontal: 2), child: Icon(LucideIcons.chevronRight, size: 14, color: WebPalette.neutral400)),
              _crumb(steps[i].name, active: i == steps.length - 1, onTap: () => _go(steps[i].target)),
            ],
          ]),
        ),
      ),
      const SizedBox(width: 6),
      if (!_legacyMode)
        IconButton(
          icon: const Icon(LucideIcons.network, size: 18, color: WebPalette.neutral600),
          tooltip: 'workspace.docs.tree_title'.tr(),
          constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
          padding: EdgeInsets.zero,
          onPressed: _openTree,
        ),
    ]);
  }

  Widget _actionBar() {
    final folders = _page.foldersTotal;
    final docs = _page.documentsTotal;
    final summary = folders > 0
        ? 'workspace.docs.count_both'.tr(args: {'folders': folders, 'docs': docs})
        : 'workspace.docs.count_docs'.tr(args: {'count': docs});
    return Row(children: [
      // Hai nút xuống dòng khi chữ to, không tràn ngang.
      Expanded(
        child: Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      if (_canWrite) ...[
        OutlinedButton.icon(
          key: const ValueKey('docs-new-folder'),
          icon: const Icon(LucideIcons.folderPlus, size: 15),
          label: Text('workspace.docs.new_folder'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
          style: OutlinedButton.styleFrom(
            foregroundColor: WebPalette.neutral700,
            side: const BorderSide(color: WebPalette.neutral300),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            backgroundColor: Colors.white,
          ),
          onPressed: _createFolder,
        ),
        ElevatedButton.icon(
          key: const ValueKey('docs-upload'),
          icon: const Icon(LucideIcons.fileUp, size: 15),
          label: Text('workspace.docs.upload'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
          style: ElevatedButton.styleFrom(
            backgroundColor: WebPalette.warning500,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          onPressed: _upload,
        ),
      ],
        ]),
      ),
      if (!_loading && _error == null)
        Flexible(child: Text(summary, key: const ValueKey('docs-summary'), overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500))),
      IconButton(
        icon: const Icon(LucideIcons.refreshCw, size: 18, color: WebPalette.neutral500),
        tooltip: 'workspace.docs.reload'.tr(),
        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
        padding: EdgeInsets.zero,
        onPressed: _pullRefresh,
      ),
    ]);
  }

  Widget _searchBox() => Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(8), border: Border.all(color: WebPalette.neutral200)),
        child: TextField(
          key: const ValueKey('docs-search'),
          controller: _searchCtrl,
          onChanged: _onSearchChanged,
          style: const TextStyle(fontSize: 13),
          decoration: InputDecoration(
            hintText: 'workspace.docs.search_hint'.tr(),
            hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
            prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
            suffixIcon: _searchCtrl.text.isNotEmpty
                ? IconButton(
                    icon: const Icon(LucideIcons.x, size: 16),
                    onPressed: () {
                      _debounce?.cancel();
                      _searchCtrl.clear();
                      setState(() {});
                      if (_search.isNotEmpty) {
                        _search = '';
                        _reload();
                      }
                    },
                  )
                : null,
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          ),
        ),
      );

  Widget _filterChips() {
    const kinds = ['', 'pdf', 'office', 'image', 'archive', 'other'];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        for (final k in kinds) ...[
          _chip(k.isEmpty ? 'workspace.docs.kind_all'.tr() : 'workspace.docs.kind_$k'.tr(), _kind == k, () => _setKind(k), key: ValueKey('kind-$k')),
          const SizedBox(width: 6),
        ],
        // "Của tôi" cần id người dùng ở máy chủ; đường cũ không lọc được.
        if (!_legacyMode) _chip('workspace.docs.mine'.tr(), _mine, () {
          setState(() => _mine = !_mine);
          _reload();
        }, key: const ValueKey('mine')),
      ]),
    );
  }

  Widget _sortRow() {
    Widget sortChip(String sort, String label) {
      final active = _sort == sort;
      final dir = _dir ?? (sort == 'name' ? 'asc' : 'desc');
      return _chip(active ? '$label ${dir == 'asc' ? '↑' : '↓'}' : label, active, () => _setSort(sort), key: ValueKey('sort-$sort'));
    }

    return Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
      Text('workspace.docs.sort_by'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
      sortChip('updated', 'workspace.docs.sort_updated'.tr()),
      sortChip('name', 'workspace.docs.sort_name'.tr()),
    ]);
  }

  Widget _chip(String label, bool selected, VoidCallback onTap, {Key? key}) => InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: selected ? WebPalette.neutral900 : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: selected ? WebPalette.neutral900 : WebPalette.neutral300),
          ),
          child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: selected ? FontWeight.bold : FontWeight.w500, color: selected ? Colors.white : WebPalette.neutral600)),
        ),
      );

  Widget _messageBox(IconData icon, String text, {List<Widget> actions = const []}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 32),
        alignment: Alignment.center,
        child: Column(children: [
          Icon(icon, size: 40, color: WebPalette.neutral400),
          const SizedBox(height: 8),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
          if (actions.isNotEmpty) ...[const SizedBox(height: 8), Wrap(spacing: 8, children: actions)],
        ]),
      );

  Widget _errorBox(DocErrorKind kind) {
    final blocked = kind == DocErrorKind.noFolder || kind == DocErrorKind.noProject || kind == DocErrorKind.forbidden || kind == DocErrorKind.noDocument;
    return KeyedSubtree(
      key: const ValueKey('docs-error'),
      child: _messageBox(
        blocked ? LucideIcons.lock : LucideIcons.cloudOff,
        _errorText(kind),
        actions: [
          // Không tự thử lại: lỗi quyền chỉ thoát bằng việc về gốc; lỗi mạng thì thử lại thủ công.
          if (blocked && !_location.isRoot) TextButton(onPressed: () => _go(DocLocation.root), child: Text('workspace.docs.back_to_root'.tr())),
          if (!blocked) TextButton(onPressed: _reload, child: Text('workspace.docs.retry'.tr())),
        ],
      ),
    );
  }

  Widget _emptyBox() {
    final filtering = _search.isNotEmpty || _kind.isNotEmpty || _mine;
    return _messageBox(
      filtering ? LucideIcons.searchX : LucideIcons.folderOpen,
      (filtering ? 'workspace.docs.empty_search' : (_location.isRoot ? 'workspace.docs.empty_root' : 'workspace.docs.empty_folder')).tr(),
    );
  }

  Widget _footer() {
    if (_loadingMore) {
      return const Padding(padding: EdgeInsets.all(12), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))));
    }
    if (_moreFailed) {
      return Center(
        child: TextButton(
          key: const ValueKey('docs-more-retry'),
          onPressed: () {
            setState(() => _moreFailed = false);
            _loadMore();
          },
          child: Text('workspace.docs.more_failed'.tr()),
        ),
      );
    }
    if (_page.hasMore) {
      return Center(
        child: TextButton(
          key: const ValueKey('docs-load-more'),
          onPressed: _loadMore,
          child: Text('workspace.docs.load_more'.tr(args: {'loaded': _page.loaded, 'total': _page.total})),
        ),
      );
    }
    return const SizedBox.shrink();
  }

  Widget _folderTile(DocFolderNode f) {
    final sub = f.isProject
        ? 'workspace.docs.node_project_sub'.tr(args: {'folders': f.childCount, 'docs': f.documentCount})
        : 'workspace.docs.node_folder_sub'.tr(args: {'folders': f.childCount, 'docs': f.documentCount});
    return EpSurface(
      key: ValueKey('node-${f.kind.name}-${f.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      borderRadius: BorderRadius.circular(10),
      side: const BorderSide(color: WebPalette.neutral200),
      child: ListTile(
        onTap: () => _go(f.target),
        dense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(color: f.isProject ? WebPalette.neutral100Xeff6ff : WebPalette.primary100Xfef3c7, borderRadius: BorderRadius.circular(8)),
          child: Icon(f.isProject ? LucideIcons.briefcase : LucideIcons.folder, color: f.isProject ? WebPalette.info500 : WebPalette.warning500, size: 22),
        ),
        title: Text(f.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (_canWrite && !f.isProject)
            IconButton(
              icon: const Icon(LucideIcons.trash2, size: 16, color: WebPalette.neutral400),
              tooltip: 'workspace.docs.delete_title'.tr(),
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
              onPressed: () => _deleteFolder(f),
            ),
          const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
        ]),
      ),
    );
  }

  String _formatDate(DateTime? d) => d == null ? '' : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _placeOf(WorkspaceDocumentItem doc) {
    final pid = doc.projectId;
    if (pid == null || pid.isEmpty) return 'workspace.docs.unit_store'.tr();
    for (final p in widget.projects) {
      if (p.id == pid) return projectGroupLabel(p.code, p.name);
    }
    return (doc.projectName ?? '').isNotEmpty ? doc.projectName! : 'workspace.docs.project_fallback'.tr();
  }

  Widget _documentTile(WorkspaceDocumentItem doc) {
    Color typeBg = WebPalette.neutral100;
    Color typeColor = WebPalette.neutral600;
    IconData typeIcon = LucideIcons.file;
    switch (doc.kind) {
      case 'PDF':
        typeBg = WebPalette.danger50Xfef2f2;
        typeColor = WebPalette.danger500;
        typeIcon = LucideIcons.fileText;
      case 'WORD':
        typeBg = WebPalette.neutral100Xeff6ff;
        typeColor = WebPalette.info600X1d4ed8;
        typeIcon = LucideIcons.fileText;
      case 'EXCEL':
        typeBg = WebPalette.success50Xecfdf5;
        typeColor = WebPalette.success600X059669;
        typeIcon = LucideIcons.table2;
      case 'IMAGE':
        typeBg = WebPalette.neutral50Xfaf5ff;
        typeColor = const Color(0xFF7C3AED);
        typeIcon = LucideIcons.image;
      case 'ARCHIVE':
        typeBg = WebPalette.primary50;
        typeColor = WebPalette.warning600Xd97706;
        typeIcon = LucideIcons.folderArchive;
    }
    final meta = [doc.versionName, if (doc.sizeLabel.isNotEmpty) doc.sizeLabel, if (doc.updatedAt != null) _formatDate(doc.updatedAt)].join(' · ');
    final flat = _search.isNotEmpty || _kind.isNotEmpty || _mine;
    final place = flat && (doc.folderName ?? '').isNotEmpty ? '${_placeOf(doc)} / ${doc.folderName}' : _placeOf(doc);
    final fileName = doc.fileName.isNotEmpty ? doc.fileName : doc.name;
    final canPreview = LinkedDocsUtils.isPreviewable(doc.contentType, fileName: fileName);

    return Container(
      key: ValueKey('doc-${doc.id}'),
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: Border.all(color: WebPalette.neutral200)),
      child: InkWell(
        onTap: canPreview ? () => _preview(doc) : () => _download(doc),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: typeBg, borderRadius: BorderRadius.circular(8)),
            child: Icon(typeIcon, color: typeColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(doc.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
              const SizedBox(height: 3),
              Text(place, style: const TextStyle(fontSize: 11, color: WebPalette.info500)),
              const SizedBox(height: 4),
              Row(children: [
                Expanded(child: Text(meta, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400))),
                if (canPreview)
                  IconButton(
                    icon: const Icon(LucideIcons.eye, size: 16, color: WebPalette.neutral500),
                    tooltip: 'workspace.docs.preview'.tr(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: () => _preview(doc),
                  ),
                IconButton(
                  icon: const Icon(LucideIcons.download, size: 16, color: WebPalette.info500),
                  tooltip: 'workspace.docs.download'.tr(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                  onPressed: () => _download(doc),
                ),
              ]),
            ]),
          ),
        ]),
      ),
    );
  }
}
