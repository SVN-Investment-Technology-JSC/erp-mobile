import 'package:flutter/material.dart';

import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/colors.dart';
import 'google_drive_models.dart';
import 'google_drive_repository.dart';
import 'google_shortcut_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chế độ B (duyệt đầy đủ): Của tôi · Được chia sẻ với tôi · Gần đây, vào trong thư mục, tìm theo tên, chọn nhiều rồi thêm lối tắt.
/// Trả (pop) số lối tắt đã thêm.
class GoogleDriveBrowseScreen extends StatefulWidget {
  const GoogleDriveBrowseScreen({super.key, required this.repo, this.folderId});
  final GoogleDriveRepository repo;

  /// Thư mục Tài liệu để đặt lối tắt (không có thì "chỉ của tôi").
  final String? folderId;

  @override
  State<GoogleDriveBrowseScreen> createState() => _GoogleDriveBrowseScreenState();
}

class _GoogleDriveBrowseScreenState extends State<GoogleDriveBrowseScreen> {
  String _view = 'mine';
  final List<GoogleDriveFile> _stack = [];
  List<GoogleDriveFile> _items = const [];
  String? _next;
  bool _loading = true;
  String? _error;
  final Map<String, GoogleDriveFile> _picked = {};
  final _search = TextEditingController();

  String? get _parentId => _stack.isEmpty ? null : _stack.last.id;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (!more) setState(() { _loading = true; _error = null; });
    try {
      final l = await widget.repo.files(view: _view, parentId: _parentId, q: _search.text, pageToken: more ? _next : null);
      if (mounted) setState(() { _items = more ? [..._items, ...l.items] : l.items; _next = l.nextPageToken; });
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _addPicked() async {
    try {
      final r = await widget.repo.addShortcuts(_picked.keys.toList(), folderId: widget.folderId);
      if (!mounted) return;
      if (r.failed.isNotEmpty) {
        setState(() => _error = r.failed.first.message);
        _picked.removeWhere((id, _) => r.added.any((a) => a.driveFileId == id));
        return;
      }
      Navigator.pop(context, r.added.length);
    } on GoogleDriveException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(backgroundColor: AppColors.slate900, foregroundColor: Colors.white, elevation: 0, title: Text('gdrive.browse'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold))),
      bottomNavigationBar: _picked.isEmpty
          ? null
          : SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: FilledButton(key: const Key('gdriveAddPicked'), style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: _addPicked, child: Text('gdrive.add_n'.tr(args: {'n': _picked.length})))))
      ,
      body: Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
          child: SegmentedButton<String>(
            key: const Key('gdriveViews'),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(minimumSize: const Size(48, 44), padding: const EdgeInsets.symmetric(horizontal: 6)),
            segments: [
              ButtonSegment(value: 'mine', label: Text('gdrive.view_mine'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ButtonSegment(value: 'shared', label: Text('gdrive.view_shared'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis)),
              ButtonSegment(value: 'recent', label: Text('gdrive.view_recent'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis)),
            ],
            selected: {_view},
            onSelectionChanged: (s) {
              _view = s.first;
              _stack.clear();
              _load();
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
          child: TextField(
            key: const Key('gdriveBrowseSearch'),
            controller: _search,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(hintText: 'gdrive.search'.tr(), prefixIcon: const Icon(LucideIcons.search, size: 20), isDense: true, filled: true, fillColor: Colors.white, border: OutlineInputBorder(borderRadius: BorderRadius.circular(10))),
            onSubmitted: (_) => _load(),
          ),
        ),
        if (_stack.isNotEmpty)
          SizedBox(
            height: 44,
            child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 8), children: [
              TextButton(key: const Key('gdriveUp'), onPressed: () { _stack.removeLast(); _load(); }, child: Text('‹ ${_stack.length == 1 ? 'gdrive.root'.tr() : _stack[_stack.length - 2].name}', maxLines: 1)),
              Center(child: Text(_stack.last.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800))),
            ]),
          ),
        if (_error != null) Padding(padding: const EdgeInsets.all(10), child: Text(_error!, key: const Key('gdriveBrowseError'), style: const TextStyle(color: WebPalette.danger600Xb91c1c, fontSize: 13))),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _items.isEmpty
              ? Center(child: Text('gdrive.empty_browse'.tr(), style: const TextStyle(color: AppColors.slate500)))
              : ListView(padding: const EdgeInsets.only(bottom: 90), children: [
                  for (final f in _items)
                    ListTile(
                      key: Key('gfile_${f.id}'),
                      minTileHeight: 56,
                      leading: Checkbox(key: Key('gpick_${f.id}'), value: _picked.containsKey(f.id), onChanged: (v) => setState(() => v == true ? _picked[f.id] = f : _picked.remove(f.id))),
                      title: Row(children: [Icon(googleFileIcon(f.mimeType, folder: f.isFolder), size: 20, color: WebPalette.info600X1a56c4), const SizedBox(width: 8), Expanded(child: Text(f.name, maxLines: 2, overflow: TextOverflow.ellipsis))]),
                      subtitle: f.owner == null ? null : Text(f.owner!, style: const TextStyle(fontSize: 12)),
                      trailing: f.isFolder ? IconButton(key: Key('gopen_${f.id}'), tooltip: 'gdrive.open_folder'.tr(), constraints: const BoxConstraints(minWidth: 48, minHeight: 48), icon: const Icon(LucideIcons.chevronRight), onPressed: () { _stack.add(f); _load(); }) : null,
                      onTap: f.isFolder ? () { _stack.add(f); _load(); } : () => setState(() => _picked.containsKey(f.id) ? _picked.remove(f.id) : _picked[f.id] = f),
                    ),
                  if (_next != null) TextButton(key: const Key('gdriveMore'), style: TextButton.styleFrom(minimumSize: const Size.fromHeight(48)), onPressed: () => _load(more: true), child: Text('gdrive.more'.tr())),
                ]),
        ),
      ]),
    );
  }
}
