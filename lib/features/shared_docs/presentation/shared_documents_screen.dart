import 'dart:async';
import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/colors.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'shared_document_detail_screen.dart';
import 'shared_folder_share_sheet.dart';
import 'shared_forms.dart';
import 'shared_nas_screen.dart';
import 'shared_trash_screen.dart';
import 'shared_widgets.dart';
import '../../../core/theme/text_scale.dart';
import '../google/google_drive_actions.dart';
import '../google/google_drive_models.dart';
import '../google/google_drive_repository.dart';
import '../google/google_drive_screen.dart';
import '../google/google_shortcut_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tài liệu công ty (phân hệ Hệ dùng chung, web `LibraryView`): cây thư mục nhiều cấp, tìm theo tên/số hiệu/đối tác,
/// lọc loại và hiệu lực, xem trước và tải tệp, tải lên, Thùng rác. Quyền theo máy chủ (`/status`) và theo từng thư mục.
class SharedDocumentsScreen extends StatefulWidget {
  /// Mở thẳng một thư mục (liên kết từ thông báo).
  final String? initialFolderId;
  /// Thay được khi test.
  final GoogleDriveRepository? googleRepo;
  final SharedRepository? sharedRepo;
  const SharedDocumentsScreen({super.key, this.initialFolderId, this.googleRepo, this.sharedRepo});

  @override
  State<SharedDocumentsScreen> createState() => _SharedDocumentsScreenState();
}

class _SharedDocumentsScreenState extends State<SharedDocumentsScreen> {
  late final SharedRepository _repo = widget.sharedRepo ?? SharedRepository.instance;
  late final GoogleDriveRepository _google = widget.googleRepo ?? GoogleDriveRepository.instance;
  GoogleDriveStatus _gStatus = GoogleDriveStatus.off;
  List<GoogleDriveShortcut> _shortcuts = const [];
  static const _expiringDays = 60;

  SharedCapabilities _caps = SharedCapabilities.none;
  List<SharedFolder> _folders = const [];
  List<SharedDocument> _docs = const [];
  SharedStorageUsage? _usage;
  bool _hasNas = false;
  String? _folderId;
  String _query = '';
  String _kind = '';
  String _status = 'active'; // active | expiring | archived
  bool _loadingFolders = true;
  bool _loadingDocs = false;
  String? _error;
  Timer? _debounce;
  int _docSeq = 0;
  final _search = TextEditingController();

  bool get _flat => _query.isNotEmpty || _status != 'active';

  @override
  void initState() {
    super.initState();
    _folderId = widget.initialFolderId;
    _boot();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _boot() async {
    setState(() {
      _loadingFolders = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([_repo.capabilities(), _repo.folders(), _repo.storage()]);
      if (!mounted) return;
      setState(() {
        _caps = results[0] as SharedCapabilities;
        _folders = results[1] as List<SharedFolder>;
        _usage = results[2] as SharedStorageUsage?;
        if (_folderId != null && !_folders.any((f) => f.id == _folderId)) _folderId = null;
      });
      _probeNas();
      _probeDrive();
      await _loadDocs();
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loadingFolders = false);
    }
  }

  /// Chỉ hiện lối vào Kho NAS khi người dùng có gì để xem; lỗi thì coi như không có, không ảnh hưởng màn hình này.
  Future<void> _probeNas() async {
    try {
      final o = await _repo.nasOverview();
      if (mounted && o.usable != _hasNas) setState(() => _hasNas = o.usable);
    } catch (_) {
      if (mounted && _hasNas) setState(() => _hasNas = false);
    }
  }

  /// "Google Drive của tôi" chỉ hiện khi tính năng + ứng dụng Google đã bật (theo `/status`); lỗi coi như tắt.
  Future<void> _probeDrive() async {
    final st = await _google.status();
    if (!mounted) return;
    setState(() => _gStatus = st);
    await _loadShortcuts();
  }

  Future<void> _loadShortcuts() async {
    if (!_gStatus.enabled || !_gStatus.connected || _flat || _folderId == null) {
      if (mounted && _shortcuts.isNotEmpty) setState(() => _shortcuts = const []);
      return;
    }
    try {
      final items = await _google.shortcuts(folderId: _folderId);
      if (mounted) setState(() => _shortcuts = items);
    } catch (_) {
      if (mounted && _shortcuts.isNotEmpty) setState(() => _shortcuts = const []);
    }
  }

  Future<void> _openDrive({bool add = false}) async {
    await Navigator.push(context, MaterialPageRoute(builder: (_) => GoogleDriveScreen(repo: _google, addToFolderId: add ? _folderId : null, startInAdd: add)));
    if (!mounted) return;
    await _probeDrive();
  }

  Future<void> _reloadFolders() async {
    try {
      final f = await _repo.folders();
      if (mounted) setState(() => _folders = f);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  Future<void> _loadDocs() async {
    if (!_flat && _folderId == null) {
      setState(() => _docs = const []);
      return;
    }
    unawaited(_loadShortcuts());
    final seq = ++_docSeq;
    setState(() => _loadingDocs = true);
    try {
      final items = await _repo.documents(
        folderId: _flat ? null : _folderId,
        search: _query,
        kind: _kind,
        status: _status == 'archived' ? 'archived' : 'active',
        expiringWithinDays: _status == 'expiring' ? _expiringDays : null,
      );
      if (!mounted || seq != _docSeq) return;
      final branch = _folderId == null ? null : branchIds(_folders, _folderId!);
      setState(() {
        _docs = branch == null ? items : items.where((d) => branch.contains(d.folderId)).toList();
        _error = null;
      });
    } catch (e) {
      if (mounted && seq == _docSeq) setState(() => _error = e.toString());
    } finally {
      if (mounted && seq == _docSeq) setState(() => _loadingDocs = false);
    }
  }

  Future<void> _refresh() async {
    await _reloadFolders();
    await _loadDocs();
  }

  void _openFolder(String? id) {
    setState(() => _folderId = id);
    _loadDocs();
  }

  SharedFolder? get _current => _folderId == null ? null : _folders.where((f) => f.id == _folderId).firstOrNull;

  FolderRights _rights(String? folderId) => _caps.rightsOf(folderId == null ? null : _folders.where((f) => f.id == folderId).firstOrNull?.access);

  List<SharedFolder> get _folderRows {
    final needle = _query.toLowerCase();
    bool kindOk(SharedFolder f) => _kind.isEmpty || f.docKind == _kind;
    final branch = _folderId == null ? null : branchIds(_folders, _folderId!);
    bool inBranch(SharedFolder f) => branch == null || branch.contains(f.id);
    final today = DateTime.now();
    if (_status == 'archived') return const [];
    if (_status == 'expiring') {
      return _folders.where((f) => f.id != _folderId && inBranch(f) && kindOk(f) && expiryTone(f.effectiveTo, today) != 'normal').toList();
    }
    if (_query.isNotEmpty) {
      return _folders
          .where((f) => f.id != _folderId && inBranch(f) && kindOk(f) && [f.name, f.docNumber, f.partner].whereType<String>().any((t) => t.toLowerCase().contains(needle)))
          .toList();
    }
    return childrenOf(_folders, _folderId).where(kindOk).toList();
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? WebPalette.danger500 : null, behavior: SnackBarBehavior.floating));
  }

  Future<void> _createFolder() async {
    final saved = await SharedFolderSheet.show(context, parentId: _folderId);
    if (saved == true) {
      _toast('shared.folder.created'.tr());
      await _refresh();
    }
  }

  Future<void> _upload() async {
    final cur = _current;
    if (cur == null) return;
    final ok = await SharedUploadSheet.show(context, folderId: cur.id, folderLabel: folderLabel(_folders, cur.id));
    if (ok == true) {
      _toast('shared.upload.done'.tr());
      await _refresh();
    }
  }

  Future<void> _folderAction(String action, SharedFolder f) async {
    switch (action) {
      case 'edit':
        final saved = await SharedFolderSheet.show(context, folder: f);
        if (saved == true) {
          _toast('shared.folder.saved'.tr());
          await _refresh();
        }
      case 'share':
        await SharedFolderShareSheet.show(context, folder: f);
      case 'delete':
        final ok = await confirmDialog(context, title: 'shared.folder.delete_title'.tr(args: {'name': f.name}), body: 'shared.folder.delete_body'.tr(), okLabel: 'shared.to_trash'.tr(), danger: true);
        if (ok != true) return;
        try {
          final r = await _repo.deleteFolder(f.id);
          _toast('shared.folder.deleted'.tr(args: {'folders': r.folders, 'documents': r.documents}));
          if (_folderId != null && branchIds(_folders, f.id).contains(_folderId)) _folderId = f.parentId;
          await _refresh();
        } catch (e) {
          _toast(e.toString(), error: true);
        }
    }
  }

  Future<void> _openDoc(SharedDocument d) async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => SharedDocumentDetailScreen(documentId: d.id, caps: _caps, rights: _rights(d.folderId))),
    );
    if (changed == true) await _refresh();
  }

  Future<void> _openTrash() async {
    final changed = await Navigator.push<bool>(context, MaterialPageRoute(builder: (_) => SharedTrashScreen(caps: _caps, folders: _folders)));
    if (changed == true) await _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final chain = ancestry(_folders, _folderId);
    final cur = _current;
    final rights = _rights(_folderId);
    final canCreateFolder = cur != null ? rights.write : _caps.canManage;
    final canUpload = cur != null && rights.write;
    final canAddShortcut = canUpload && _gStatus.enabled;
    final canOpenTrash = _caps.canDeleteDocuments || _caps.isTenantAdmin;
    final folderRows = _folderRows;

    return PopScope(
      canPop: _folderId == null || _flat,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _folderId != null) _openFolder(cur?.parentId != null && _folders.any((f) => f.id == cur!.parentId) ? cur!.parentId : null);
      },
      child: Scaffold(
        backgroundColor: AppColors.slate50,
        appBar: AppBar(
          backgroundColor: AppColors.slate900,
          foregroundColor: Colors.white,
          elevation: 0,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('shared.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            Text('shared.subtitle'.tr(), style: const TextStyle(fontSize: 11, color: AppColors.slate400)),
          ]),
          actions: [
            if (_hasNas) IconButton(icon: const Icon(LucideIcons.server), tooltip: 'Kho NAS', onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SharedNasScreen()))),
            if (_gStatus.enabled) IconButton(key: const Key('gdriveEntry'), icon: const Icon(kGoogleDriveIcon), tooltip: 'gdrive.title'.tr(), onPressed: _openDrive),
            if (canOpenTrash) IconButton(icon: const Icon(LucideIcons.trash2), tooltip: 'shared.trash.title'.tr(), onPressed: _openTrash),
            IconButton(icon: const Icon(LucideIcons.refreshCw), onPressed: _refresh),
          ],
        ),
        floatingActionButton: (canCreateFolder || canUpload || canAddShortcut)
            ? PopupMenuButton<String>(
                onSelected: (v) => v == 'folder' ? _createFolder() : (v == 'gdrive' ? _openDrive(add: true) : _upload()),
                itemBuilder: (_) => [
                  if (canUpload) PopupMenuItem(value: 'upload', child: ListTile(dense: true, leading: const Icon(LucideIcons.fileUp), title: Text('shared.upload.title'.tr()))),
                  if (canAddShortcut) PopupMenuItem(value: 'gdrive', key: const Key('gdriveAddMenu'), child: ListTile(dense: true, leading: const Icon(kGoogleDriveIcon), title: Text('gdrive.add_shortcut'.tr()))),
                  if (canCreateFolder) PopupMenuItem(value: 'folder', child: ListTile(dense: true, leading: const Icon(LucideIcons.folderPlus), title: Text('shared.folder.create'.tr()))),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
                  decoration: BoxDecoration(color: WebPalette.primary500Xfbbf24, borderRadius: BorderRadius.circular(28), boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 6, offset: Offset(0, 3))]),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [const Icon(LucideIcons.plus, color: WebPalette.neutral800), const SizedBox(width: 6), Text('shared.add'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, color: WebPalette.neutral800))]),
                ),
              )
            : null,
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 4),
            child: TextField(
              controller: _search,
              decoration: InputDecoration(
                hintText: 'shared.search_hint'.tr(),
                prefixIcon: const Icon(LucideIcons.search, size: 20),
                suffixIcon: _query.isEmpty ? null : IconButton(icon: const Icon(LucideIcons.x, size: 18), onPressed: () {
                  _search.clear();
                  setState(() => _query = '');
                  _loadDocs();
                }),
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onChanged: (v) {
                _debounce?.cancel();
                _debounce = Timer(const Duration(milliseconds: 300), () {
                  setState(() => _query = v.trim());
                  _loadDocs();
                });
              },
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(children: [
              for (final e in {'active': 'shared.status.active'.tr(), 'expiring': 'shared.status.expiring'.tr(), 'archived': 'shared.status.archived'.tr()}.entries)
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(e.value),
                    selected: _status == e.key,
                    onSelected: (_) {
                      setState(() => _status = e.key);
                      _loadDocs();
                    },
                  ),
                ),
              PopupMenuButton<String>(
                onSelected: (v) {
                  setState(() => _kind = v);
                  _loadDocs();
                },
                itemBuilder: (_) => [
                  PopupMenuItem(value: '', child: Text('shared.kind_all'.tr())),
                  for (final e in sharedDocumentKinds.entries) PopupMenuItem(value: e.key, child: Text(e.value)),
                ],
                child: Chip(
                  avatar: const Icon(LucideIcons.listFilter, size: 16),
                  label: Text(_kind.isEmpty ? 'shared.kind_all'.tr() : sharedDocumentKinds[_kind] ?? _kind),
                ),
              ),
            ]),
          ),
          if (!_flat)
            SizedBox(
              height: scaledExtent(context, 38),
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                children: [
                  _crumb('shared.root'.tr(), _folderId == null ? null : () => _openFolder(null)),
                  for (var i = 0; i < chain.length; i++) ...[
                    const Icon(LucideIcons.chevronRight, size: 18, color: AppColors.slate400),
                    _crumb(chain[i].name, i == chain.length - 1 ? null : () => _openFolder(chain[i].id)),
                  ],
                ],
              ),
            ),
          if (_usage != null && _usage!.quotaBytes > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 4),
              child: Row(children: [
                Expanded(child: LinearProgressIndicator(value: (_usage!.usedPercent / 100).clamp(0, 1).toDouble(), minHeight: 4, borderRadius: BorderRadius.circular(2), color: _usage!.usedPercent >= 90 ? WebPalette.danger500 : WebPalette.info500, backgroundColor: AppColors.slate200)),
                const SizedBox(width: 8),
                Text('${formatBytes(_usage!.usedBytes)} / ${formatBytes(_usage!.quotaBytes)}', style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
              ]),
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _refresh,
              child: _loadingFolders
                  ? ListView(children: const [SizedBox(height: 120), Center(child: CircularProgressIndicator())])
                  : _error != null && folderRows.isEmpty && _docs.isEmpty
                      ? ListView(padding: const EdgeInsets.all(20), children: [Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)), TextButton(onPressed: _boot, child: Text('common.retry'.tr()))])
                      : ListView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(14, 6, 14, 100),
                          children: [
                            if (cur != null && !_flat) _folderInfo(cur),
                            for (final f in folderRows) _folderTile(f),
                            if (_loadingDocs) const Padding(padding: EdgeInsets.all(16), child: Center(child: CircularProgressIndicator())),
                            for (final d in _docs) _docTile(d),
                            for (final g in _shortcuts)
                              GoogleShortcutTile(shortcut: g, onTap: () => openGoogleShortcut(context, _google, g)),
                            if (!_loadingDocs && folderRows.isEmpty && _docs.isEmpty && _shortcuts.isEmpty)
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 50),
                                child: Center(child: Text(_flat ? 'shared.empty_filtered'.tr() : (_folderId == null ? 'shared.empty_root'.tr() : 'shared.empty_folder'.tr()), textAlign: TextAlign.center, style: const TextStyle(color: AppColors.slate500))),
                              ),
                          ],
                        ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _crumb(String text, VoidCallback? onTap) => Center(
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Text(text, style: TextStyle(fontSize: 13, fontWeight: onTap == null ? FontWeight.w800 : FontWeight.w500, color: onTap == null ? AppColors.slate900 : WebPalette.info500)),
          ),
        ),
      );

  Widget _folderInfo(SharedFolder f) {
    final parts = <String>[
      if (f.docKind != null) sharedDocumentKinds[f.docKind] ?? f.docKind!,
      if (f.docNumber != null) f.docNumber!,
      if (f.partner != null) f.partner!,
      if (f.effectiveTo != null) 'shared.effective_to'.tr(args: {'date': formatSharedDate(f.effectiveTo)}),
    ];
    if (parts.isEmpty && (f.note ?? '').isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(10)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (parts.isNotEmpty) Text(parts.join(' · '), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        if ((f.note ?? '').isNotEmpty) Text(f.note!, style: const TextStyle(fontSize: 12.5, color: AppColors.slate600)),
      ]),
    );
  }

  Widget _folderTile(SharedFolder f) {
    final rights = _caps.rightsOf(f.access);
    final canDelete = rights.remove && (f.parentId != null || rights.manage) && f.systemModule == null;
    final tone = expiryTone(f.effectiveTo, DateTime.now());
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.slate200)),
      child: ListTile(
        leading: const Icon(LucideIcons.folder, color: WebPalette.warning500, size: 30),
        title: Text(f.name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('shared.folder.counts'.tr(args: {'docs': f.totalDocumentCount, 'size': formatBytes(f.totalBytes)}), style: const TextStyle(fontSize: 12)),
          if (_flat && (f.folderPath ?? '').isNotEmpty) Text(f.folderPath!, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
          if (tone == 'expired') SharedBadge(text: 'shared.expired'.tr(), color: WebPalette.danger600Xb91c1c),
          if (tone == 'soon') SharedBadge(text: 'shared.expiring_soon'.tr(), color: WebPalette.warning700Xb45309),
        ]),
        trailing: PopupMenuButton<String>(
          onSelected: (a) => _folderAction(a, f),
          itemBuilder: (_) => [
            if (rights.write) PopupMenuItem(value: 'edit', child: Text('shared.folder.edit'.tr())),
            if (rights.share) PopupMenuItem(value: 'share', child: Text('shared.share.title'.tr())),
            if (canDelete) PopupMenuItem(value: 'delete', child: Text('shared.to_trash'.tr())),
          ],
        ),
        onTap: () {
          if (_flat) {
            _search.clear();
            setState(() {
              _query = '';
              _status = 'active';
            });
          }
          _openFolder(f.id);
        },
      ),
    );
  }

  Widget _docTile(SharedDocument d) {
    final v = d.currentVersion;
    final tone = expiryTone(d.effectiveTo, DateTime.now());
    return Card(
      margin: const EdgeInsets.only(bottom: 6),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.slate200)),
      child: ListTile(
        leading: FileBadgeBox(label: fileBadge(v?.contentType, v?.fileName ?? '')),
        title: Text(d.name, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text([
            if (d.docKind != null) sharedDocumentKinds[d.docKind] ?? d.docKind!,
            if (d.docNumber != null) d.docNumber!,
            if (v?.sizeBytes != null) formatBytes(v!.sizeBytes!),
            if (d.versionCount > 1) 'v${v?.versionNo ?? d.versionCount}',
          ].join(' · '), style: const TextStyle(fontSize: 12)),
          if (_flat && d.folderPath.isNotEmpty) Text(d.folderPath, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
          Wrap(spacing: 6, children: [
            if (d.lockedByUserId != null) SharedBadge(text: 'shared.locked'.tr(), color: WebPalette.warning700Xb45309),
            if (d.confidentiality != 'internal') SharedBadge(text: sharedConfidentialityLabels[d.confidentiality] ?? d.confidentiality, color: const Color(0xFF7C3AED)),
            if (tone == 'expired') SharedBadge(text: 'shared.expired'.tr(), color: WebPalette.danger600Xb91c1c),
            if (tone == 'soon') SharedBadge(text: 'shared.expiring_soon'.tr(), color: WebPalette.warning700Xb45309),
          ]),
        ]),
        isThreeLine: true,
        onTap: () => _openDoc(d),
      ),
    );
  }
}
