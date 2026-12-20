import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import '../../../core/theme/colors.dart';
import '../data/shared_repository.dart';
import '../domain/shared_models.dart';
import 'shared_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Thùng rác tài liệu công ty (web `TrashPanel`): khôi phục (về chỗ cũ hoặc chọn thư mục khác khi chỗ cũ không còn),
/// xoá vĩnh viễn và dọn sạch khi có quyền. Trả `true` khi có thay đổi.
class SharedTrashScreen extends StatefulWidget {
  final SharedCapabilities caps;
  final List<SharedFolder> folders;
  const SharedTrashScreen({super.key, required this.caps, required this.folders});

  @override
  State<SharedTrashScreen> createState() => _SharedTrashScreenState();
}

class _SharedTrashScreenState extends State<SharedTrashScreen> {
  final _repo = SharedRepository.instance;
  List<SharedTrashItem>? _items;
  String? _error;
  bool _busy = false;
  bool _changed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await _repo.trash();
      if (!mounted) return;
      setState(() {
        _items = items;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? WebPalette.danger500 : null, behavior: SnackBarBehavior.floating));
  }

  Future<void> _run(Future<void> Function() action, String done) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      _changed = true;
      _toast(done);
      await _load();
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<String?> _pickFolder() => showAppModalBottomSheet<String>(
        context: context,
        isScrollControlled: true,
        builder: (ctx) => SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.6,
          child: Column(children: [
            Padding(padding: const EdgeInsets.all(16), child: Text('shared.trash.pick_folder'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            Expanded(
              child: ListView(children: [
                for (final f in widget.folders) ListTile(dense: true, title: Text(folderLabel(widget.folders, f.id)), onTap: () => Navigator.pop(ctx, f.id)),
              ]),
            ),
          ]),
        ),
      );

  Future<void> _restore(SharedTrashItem item) async {
    String? target;
    if (!item.locationAvailable) {
      target = await _pickFolder();
      if (target == null) return;
    }
    await _run(() => _repo.restoreFromTrash(item, targetFolderId: target), 'shared.trash.restored'.tr(args: {'name': item.name}));
  }

  Future<void> _purge(SharedTrashItem item) async {
    final ok = await confirmDialog(context, title: 'shared.trash.purge_title'.tr(args: {'name': item.name}), body: 'shared.trash.purge_body'.tr(), okLabel: 'shared.trash.purge'.tr(), danger: true);
    if (ok == true) await _run(() => _repo.purgeFromTrash(item), 'shared.trash.purged'.tr());
  }

  Future<void> _empty() async {
    final ok = await confirmDialog(context, title: 'shared.trash.empty_title'.tr(), body: 'shared.trash.empty_body'.tr(), okLabel: 'shared.trash.empty'.tr(), danger: true);
    if (ok != true) return;
    await _run(() async {
      final r = await _repo.emptyTrash();
      if (r.failed > 0) _toast('shared.trash.empty_partial'.tr(args: {'purged': r.purged, 'failed': r.failed}), error: true);
    }, 'shared.trash.emptied'.tr());
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final canPurge = widget.caps.rightsOf(null).purge;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) Navigator.pop(context, _changed);
      },
      child: Scaffold(
        backgroundColor: AppColors.slate50,
        appBar: AppBar(
          backgroundColor: AppColors.slate900,
          foregroundColor: Colors.white,
          elevation: 0,
          title: Text('shared.trash.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          leading: BackButton(onPressed: () => Navigator.pop(context, _changed)),
          actions: [if (canPurge && (items?.isNotEmpty ?? false)) TextButton(onPressed: _busy ? null : _empty, child: Text('shared.trash.empty'.tr(), style: const TextStyle(color: Colors.white)))],
        ),
        body: items == null
            ? Center(child: _error != null ? Text(_error!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)) : const CircularProgressIndicator())
            : items.isEmpty
                ? Center(child: Text('shared.trash.none'.tr(), style: const TextStyle(color: AppColors.slate500)))
                : RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(padding: const EdgeInsets.all(14), children: [
                      for (final it in items)
                        Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          elevation: 0,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: AppColors.slate200)),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Row(children: [
                                Icon(it.isFolder ? LucideIcons.folder : LucideIcons.fileText, color: it.isFolder ? WebPalette.warning500 : AppColors.slate500),
                                const SizedBox(width: 8),
                                Expanded(child: Text(it.name, style: const TextStyle(fontWeight: FontWeight.w700))),
                              ]),
                              const SizedBox(height: 4),
                              Text([
                                if (it.location.isNotEmpty) it.location,
                                if (it.isFolder) 'shared.trash.folder_counts'.tr(args: {'folders': it.folderCount, 'docs': it.documentCount}),
                                formatBytes(it.totalBytes),
                              ].join(' · '), style: const TextStyle(fontSize: 12, color: AppColors.slate600)),
                              Text('shared.trash.deleted_by'.tr(args: {'who': it.deletedByName ?? '—', 'time': formatSharedDateTime(it.deletedAt)}), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
                              if (!it.locationAvailable) Padding(padding: const EdgeInsets.only(top: 2), child: Text('shared.trash.location_gone'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309))),
                              const SizedBox(height: 6),
                              Row(children: [
                                OutlinedButton(onPressed: _busy ? null : () => _restore(it), child: Text('shared.action.restore'.tr())),
                                const SizedBox(width: 8),
                                if (canPurge) OutlinedButton(style: OutlinedButton.styleFrom(foregroundColor: WebPalette.danger600Xb91c1c), onPressed: _busy ? null : () => _purge(it), child: Text('shared.trash.purge'.tr())),
                              ]),
                            ]),
                          ),
                        ),
                    ]),
                  ),
      ),
    );
  }
}
