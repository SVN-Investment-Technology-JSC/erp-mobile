import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../core/utils/app_toast.dart';
import '../../../../notifications/data/services/notification_router.dart';
import '../../../data/datasources/workspace_related_objects_api.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/models/related_object_models.dart';
import 'related_object_create_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const Color _ink = WebPalette.neutral900;
const Color _muted = WebPalette.neutral500;
const Color _border = WebPalette.neutral200;
const Color _blue = WebPalette.info500;

/// Danh sách "Liên quan" dùng chung cho dự án (kể cả liên kết gắn ở từng công việc) và cho một công việc
/// (web `RelatedObjectsPanel`): nhóm theo loại, lọc theo loại / nơi gắn, mở hồ sơ gốc, gỡ (khi `canRemove`)
/// và thêm liên kết (khi `canAdd` và có loại gắn được).
class WorkspaceRelatedObjectsPanel extends StatefulWidget {
  /// Dự án (khi [workItemId] rỗng) — liệt kê cả liên kết của công việc trong dự án.
  final String? projectId;
  final String? workItemId;

  /// Công việc của dự án, để ghi tên việc khi máy chủ chưa kèm `entityLabel`.
  final List<StandaloneTaskItem> projectItems;
  final ValueChanged<int>? onCount;

  /// true: tự cuộn (tab dự án); false: nằm trong vùng cuộn của chi tiết công việc.
  final bool scrollable;

  final WorkspaceRelatedObjectsApi? api;

  const WorkspaceRelatedObjectsPanel({
    super.key,
    this.projectId,
    this.workItemId,
    this.projectItems = const [],
    this.onCount,
    this.scrollable = false,
    this.api,
  });

  @override
  State<WorkspaceRelatedObjectsPanel> createState() => _WorkspaceRelatedObjectsPanelState();
}

class _WorkspaceRelatedObjectsPanelState extends State<WorkspaceRelatedObjectsPanel> {
  late final WorkspaceRelatedObjectsApi _api = widget.api ?? WorkspaceRelatedObjectsApi();
  RelatedObjectList? _data;
  List<RelatedObjectKind> _kinds = const [];
  String? _error;
  String _kindFilter = '';
  String _attachedFilter = '';

  bool get _forWorkItem => (widget.workItemId ?? '').isNotEmpty;

  @override
  void initState() {
    super.initState();
    _load();
    _api.kinds().then((k) {
      if (mounted) setState(() => _kinds = k);
    });
  }

  Future<void> _load() async {
    final res = _forWorkItem
        ? await _api.listForWorkItem(widget.workItemId!)
        : await _api.listForProject(widget.projectId!);
    if (!mounted) return;
    setState(() {
      if (res.ok && res.data != null) {
        _data = res.data;
        _error = null;
        widget.onCount?.call(res.data!.items.length);
      } else {
        _error = res.error ?? 'Không tải được đối tượng liên quan.';
      }
    });
  }

  String? _workItemLabel(String id) {
    for (final t in widget.projectItems) {
      if (t.id == id) return t.code.isNotEmpty ? '${t.code} · ${t.title}' : t.title;
    }
    return null;
  }

  Future<void> _open(RelatedObject item) async {
    final href = RelatedObjectLogic.launchHref(item);
    if (href == null) return;
    NotificationRouter.handleAppNotificationTap(<String, dynamic>{'deepLink': href, 'webLink': href});
  }

  Future<void> _remove(RelatedObject item) async {
    final title = RelatedObjectLogic.displayLabel(item.code, item.label);
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Gỡ liên kết?'),
        content: Text('Gỡ liên kết $title. Hồ sơ gốc không bị ảnh hưởng.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Gỡ'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    final res = await _api.remove(item.id);
    if (!mounted) return;
    if (res.ok) {
      AppToast.success(context, 'Đã gỡ liên kết $title.');
      _load();
    } else {
      AppToast.error(context, res.error ?? 'Không gỡ được liên kết.');
    }
  }

  Future<void> _add() async {
    final existing = (_data?.items ?? const <RelatedObject>[])
        .where((i) => _forWorkItem ? i.entityId == widget.workItemId : i.entityType == 'project')
        .map((i) => '${i.kind}|${i.objectId}')
        .toSet();
    final saved = await showAppModalBottomSheet<int>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (_) => _AddRelatedSheet(
        api: _api,
        kinds: _kinds,
        existing: existing,
        projectId: widget.projectId,
        workItemId: widget.workItemId,
      ),
    );
    if (saved != null && saved > 0 && mounted) {
      AppToast.success(context, 'Đã gắn $saved đối tượng liên quan vào ${_forWorkItem ? 'công việc' : 'dự án'}.');
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    final all = data?.items ?? const <RelatedObject>[];
    final canAdd = (data?.canAdd ?? false) && _kinds.isNotEmpty;

    final kindOptions = <String, String>{};
    for (final i in all) {
      kindOptions.putIfAbsent(i.kind, () => RelatedObjectLogic.groupLabel(i));
    }
    final attachedOptions = <String, String>{};
    if (!_forWorkItem) {
      for (final i in all) {
        final key = i.entityType == 'project' ? 'project' : i.entityId;
        attachedOptions.putIfAbsent(key, () => RelatedObjectLogic.attachedToLabel(i, _workItemLabel));
      }
    }
    final filtered = all.where((i) {
      if (_kindFilter.isNotEmpty && i.kind != _kindFilter) return false;
      if (_attachedFilter.isNotEmpty) {
        final key = i.entityType == 'project' ? 'project' : i.entityId;
        if (key != _attachedFilter) return false;
      }
      return true;
    }).toList();
    final groups = RelatedObjectLogic.group(filtered);

    final children = <Widget>[
      if (all.isNotEmpty && (kindOptions.length > 1 || attachedOptions.length > 1 || canAdd))
        Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (kindOptions.length > 1)
              _FilterMenu(
                label: _kindFilter.isEmpty ? 'Tất cả loại' : (kindOptions[_kindFilter] ?? 'Tất cả loại'),
                options: {'': 'Tất cả loại', ...kindOptions},
                onSelected: (v) => setState(() => _kindFilter = v),
              ),
            if (attachedOptions.length > 1)
              _FilterMenu(
                label: _attachedFilter.isEmpty ? 'Tất cả nơi gắn' : (attachedOptions[_attachedFilter] ?? 'Tất cả nơi gắn'),
                options: {'': 'Tất cả nơi gắn', ...attachedOptions},
                onSelected: (v) => setState(() => _attachedFilter = v),
              ),
            if (_kindFilter.isNotEmpty || _attachedFilter.isNotEmpty)
              TextButton(
                onPressed: () => setState(() {
                  _kindFilter = '';
                  _attachedFilter = '';
                }),
                child: const Text('Xoá bộ lọc'),
              ),
            if (canAdd)
              FilledButton.icon(
                onPressed: _add,
                icon: const Icon(LucideIcons.link2, size: 16),
                label: const Text('Thêm liên kết', style: TextStyle(fontSize: 12.5)),
              ),
          ],
        ),
      if (data?.degraded ?? false)
        const Padding(
          padding: EdgeInsets.only(top: 8),
          child: Text('Một số thông tin tạm thời chưa tải được, đang hiện thông tin đã lưu.',
              style: TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309)),
        ),
      if (_error != null)
        Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
        ),
      if (data == null && _error == null)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 20),
          child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
        ),
      if (data != null && all.isEmpty)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 16),
          child: Column(
            children: [
              const Text('Chưa có đối tượng liên quan.', style: TextStyle(color: _muted, fontSize: 13)),
              if (canAdd) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _add,
                  icon: const Icon(LucideIcons.link2, size: 16),
                  label: const Text('Thêm liên kết'),
                ),
              ],
            ],
          ),
        ),
      if (data != null && all.isNotEmpty && groups.isEmpty)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 12),
          child: Text('Không có đối tượng nào khớp bộ lọc.', style: TextStyle(color: _muted, fontSize: 13)),
        ),
      for (final g in groups) ...[
        Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text('${g.label} (${g.items.length})',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _ink)),
        ),
        for (final item in g.items)
          _RelatedCard(
            item: item,
            attachedTo: _forWorkItem ? null : RelatedObjectLogic.attachedToLabel(item, _workItemLabel),
            onOpen: () => _open(item),
            onRemove: item.canRemove ? () => _remove(item) : null,
          ),
      ],
    ];

    if (!widget.scrollable) {
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: children),
    );
  }
}

class _FilterMenu extends StatelessWidget {
  final String label;
  final Map<String, String> options;
  final ValueChanged<String> onSelected;
  const _FilterMenu({required this.label, required this.options, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      onSelected: onSelected,
      itemBuilder: (_) => [for (final e in options.entries) PopupMenuItem(value: e.key, child: Text(e.value))],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(border: Border.all(color: WebPalette.neutral300), borderRadius: BorderRadius.circular(8)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5)),
          ),
          const Icon(LucideIcons.chevronDown, size: 18),
        ]),
      ),
    );
  }
}

class _RelatedCard extends StatelessWidget {
  final RelatedObject item;
  final String? attachedTo;
  final VoidCallback onOpen;
  final VoidCallback? onRemove;

  const _RelatedCard({required this.item, required this.attachedTo, required this.onOpen, this.onRemove});

  @override
  Widget build(BuildContext context) {
    final href = RelatedObjectLogic.launchHref(item);
    final title = RelatedObjectLogic.displayLabel(item.code, item.label);
    final muted = item.unavailableReason != null;
    final created = DateTime.tryParse(item.createdAt)?.toLocal();
    final meta = [
      if (attachedTo != null) 'Gắn vào $attachedTo',
      [
        if ((item.createdByName ?? '').isNotEmpty) item.createdByName!,
        if (created != null) DateFormat('dd/MM/yyyy HH:mm').format(created),
      ].join(' · '),
    ].where((s) => s.isNotEmpty).join(' · ');
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: muted ? WebPalette.neutral50 : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: _border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: InkWell(
                  onTap: href == null ? null : onOpen,
                  child: Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      Text(title,
                          style: TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: href == null ? _ink : _blue)),
                      if (href != null) const Icon(LucideIcons.externalLink, size: 14, color: _blue),
                      if (item.status != null)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
                          child: Text(item.status!, style: const TextStyle(fontSize: 11, color: WebPalette.neutral700)),
                        ),
                    ],
                  ),
                ),
              ),
              if (onRemove != null)
                TextButton.icon(
                  onPressed: onRemove,
                  style: TextButton.styleFrom(visualDensity: VisualDensity.compact, foregroundColor: _muted),
                  icon: const Icon(LucideIcons.unlink, size: 15),
                  label: const Text('Gỡ', style: TextStyle(fontSize: 12)),
                ),
            ],
          ),
          if (item.unavailableReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(RelatedObjectLogic.unavailableNotes[item.unavailableReason] ?? '',
                  style: const TextStyle(fontSize: 12, color: WebPalette.warning700Xb45309)),
            ),
          if (item.fields.isNotEmpty) ...[
            const SizedBox(height: 6),
            for (final f in item.fields)
              Padding(
                padding: const EdgeInsets.only(bottom: 3),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 120, child: Text(f.label, style: const TextStyle(fontSize: 12, color: _muted))),
                    Expanded(
                      child: Text(RelatedObjectLogic.formatFieldValue(f), style: const TextStyle(fontSize: 12.5, color: _ink)),
                    ),
                  ],
                ),
              ),
          ],
          if (meta.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(meta, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400)),
            ),
        ],
      ),
    );
  }
}

/// Hộp "Thêm liên kết": chọn loại, tìm hồ sơ, tick nhiều hồ sơ rồi gắn một lượt; hồ sơ nào lỗi thì báo lại.
class _AddRelatedSheet extends StatefulWidget {
  final WorkspaceRelatedObjectsApi api;
  final List<RelatedObjectKind> kinds;

  /// `kind|objectId` đã gắn vào chính đối tượng này: không chọn lại được.
  final Set<String> existing;
  final String? projectId;
  final String? workItemId;

  const _AddRelatedSheet({
    required this.api,
    required this.kinds,
    required this.existing,
    this.projectId,
    this.workItemId,
  });

  @override
  State<_AddRelatedSheet> createState() => _AddRelatedSheetState();
}

class _AddRelatedSheetState extends State<_AddRelatedSheet> {
  late String _kind = widget.kinds.isNotEmpty ? widget.kinds.first.key : '';
  final TextEditingController _q = TextEditingController();
  Timer? _debounce;
  List<RelatedObjectCandidate> _results = const [];
  bool _searching = false;
  String? _searchError;
  final Map<String, RelatedObjectCandidate> _picked = {};

  /// Hồ sơ vừa tạo nhanh ở module gốc trong hộp này: hiện đầu danh sách, đã tick sẵn để gắn cùng lượt.
  final List<RelatedObjectCandidate> _created = [];
  bool _saving = false;
  String? _error;
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    if (_kind.isEmpty) return;
    final seq = ++_searchSeq;
    setState(() {
      _searching = true;
      _searchError = null;
    });
    final res = await widget.api.search(_kind, _q.text);
    if (!mounted || seq != _searchSeq) return;
    setState(() {
      _searching = false;
      _results = res.data ?? const [];
      _searchError = res.ok ? null : (res.error ?? 'Không tìm được hồ sơ.');
    });
  }

  RelatedObjectKind? get _currentKind => widget.kinds.where((k) => k.key == _kind).firstOrNull;

  /// Web `RelatedObjectCreateDialog`: tạo hồ sơ ở module gốc, rồi coi như đã chọn để gắn (hồ sơ chưa gắn vào đâu).
  Future<void> _createNew() async {
    final kind = _currentKind;
    if (kind == null) return;
    final created = await showRelatedObjectCreateSheet(context, api: widget.api, kind: kind);
    if (created == null || !mounted) return;
    final candidate = RelatedObjectCandidate(
      kind: created.kind.isNotEmpty ? created.kind : kind.key,
      id: created.id,
      code: created.code,
      label: created.label,
      status: created.status,
    );
    setState(() {
      _created.removeWhere((c) => c.id == candidate.id && c.kind == candidate.kind);
      _created.insert(0, candidate);
      _picked['${candidate.kind}|${candidate.id}'] = candidate;
      _error = null;
    });
    AppToast.show(context, 'Đã tạo ${RelatedObjectLogic.displayLabel(created.code, created.label)}.');
  }

  Future<void> _save() async {
    if (_picked.isEmpty) {
      setState(() => _error = 'Chọn ít nhất một hồ sơ để gắn.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    var saved = 0;
    final failures = <String>[];
    for (final c in _picked.values.toList()) {
      final res = await widget.api.add(
        projectId: widget.projectId,
        workItemId: widget.workItemId,
        kind: c.kind.isNotEmpty ? c.kind : _kind,
        objectId: c.id,
      );
      if (res.ok) {
        saved++;
        _picked.remove('${c.kind}|${c.id}');
      } else {
        failures.add('${RelatedObjectLogic.displayLabel(c.code, c.label)}: ${res.error ?? 'không gắn được'}');
      }
    }
    if (!mounted) return;
    if (failures.isEmpty) {
      Navigator.pop(context, saved);
      return;
    }
    setState(() {
      _saving = false;
      _error = '${saved > 0 ? 'Đã gắn $saved. ' : ''}${failures.join('\n')}';
    });
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 8, 6),
                child: Row(children: [
                  const Expanded(
                    child: Text('Thêm liên kết', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: _ink)),
                  ),
                  IconButton(onPressed: _saving ? null : () => Navigator.pop(context), icon: const Icon(LucideIcons.x)),
                ]),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: DropdownButtonFormField<String>(
                  initialValue: _kind.isEmpty ? null : _kind,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Loại hồ sơ', isDense: true, border: OutlineInputBorder()),
                  items: [
                    for (final k in widget.kinds)
                      DropdownMenuItem(
                        value: k.key,
                        child: Text(k.moduleLabel.isNotEmpty ? '${k.label} · ${k.moduleLabel}' : k.label,
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (v) {
                          if (v == null) return;
                          setState(() => _kind = v);
                          _search();
                        },
                ),
              ),
              if (_currentKind?.create == true)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: _saving ? null : _createNew,
                      icon: const Icon(LucideIcons.plus, size: 18),
                      label: Text('Tạo mới ${_currentKind!.label.toLowerCase()}'),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: TextField(
                  controller: _q,
                  enabled: !_saving,
                  decoration: InputDecoration(
                    isDense: true,
                    prefixIcon: const Icon(LucideIcons.search, size: 18),
                    hintText: 'Tìm theo mã hoặc tên',
                    border: const OutlineInputBorder(),
                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
                          )
                        : null,
                  ),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(const Duration(milliseconds: 350), _search);
                  },
                ),
              ),
              if (_searchError != null)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(_searchError!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5)),
                ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    if (!_searching && _results.isEmpty && _searchError == null)
                      const Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Không có hồ sơ phù hợp.', style: TextStyle(color: _muted, fontSize: 13)),
                      ),
                    for (final c in [
                      ..._created.where((c) => c.kind == _kind && !_results.any((r) => r.id == c.id)),
                      ..._results,
                    ])
                      Builder(builder: (_) {
                        final key = '${c.kind.isNotEmpty ? c.kind : _kind}|${c.id}';
                        final linked = widget.existing.contains(key);
                        final desc = RelatedObjectLogic.candidateDescription(c.hint, c.status);
                        return CheckboxListTile(
                          dense: true,
                          controlAffinity: ListTileControlAffinity.leading,
                          value: linked || _picked.containsKey(key),
                          title: Text(RelatedObjectLogic.displayLabel(c.code, c.label), style: const TextStyle(fontSize: 13.5)),
                          subtitle: Text(
                            [?desc, if (linked) 'Đã gắn'].join(' · '),
                            style: const TextStyle(fontSize: 12),
                          ),
                          onChanged: linked || _saving
                              ? null
                              : (v) => setState(() {
                                    if (v == true) {
                                      _picked[key] = RelatedObjectCandidate(
                                        kind: c.kind.isNotEmpty ? c.kind : _kind,
                                        id: c.id,
                                        code: c.code,
                                        label: c.label,
                                        status: c.status,
                                        hint: c.hint,
                                      );
                                    } else {
                                      _picked.remove(key);
                                    }
                                  }),
                        );
                      }),
                  ],
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                  child: Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5)),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                child: FilledButton(
                  onPressed: _saving ? null : _save,
                  child: Text(_saving
                      ? 'Đang gắn…'
                      : (_picked.isEmpty ? 'Lưu' : 'Gắn ${_picked.length} hồ sơ')),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
