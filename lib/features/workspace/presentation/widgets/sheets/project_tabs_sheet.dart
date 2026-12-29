import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';

import '../../../domain/project_tabs.dart';
import 'project_tab_form_sheet.dart';

/// Nơi lưu của cửa sổ Tuỳ chỉnh tab (controller lưu lên máy chủ cùng khoá với web). Trả lời nhắn lỗi, null khi xong.
typedef ProjectTabsSaver = Future<String?> Function(List<ProjectTab> tabs, {String? selectId});

/// Mở cửa sổ "Tuỳ chỉnh tab" (web `ProjectTabsDialog`).
Future<void> showProjectTabsSheet(
  BuildContext context, {
  required List<ProjectTab> tabs,
  required Map<String, int> counts,
  required ProjectTabsSaver onSave,
  required Future<Map<String, List<ProjectTabOption>>> Function() loadOptions,
}) =>
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProjectTabsSheet(tabs: tabs, counts: counts, onSave: onSave, loadOptions: loadOptions),
    );

/// Cửa sổ "Tuỳ chỉnh tab": mọi tab (có sẵn và tự tạo), công tắc ghim, kéo để đổi thứ tự, ổ khoá là tab cố định; sửa / xoá
/// tab tự tạo. Như web / 1Office: "Thêm tab" lưu và ghim ngay, chọn tab mới rồi đóng cửa sổ; "Lưu tab" (sửa) lưu ngay,
/// cửa sổ vẫn mở. Ghim / bỏ ghim, thứ tự, xoá, "Mặc định" là bản nháp tới khi bấm "Cập nhật"; đóng khi còn sửa dở thì hỏi.
class ProjectTabsSheet extends StatefulWidget {
  final List<ProjectTab> tabs;
  final Map<String, int> counts;
  final ProjectTabsSaver onSave;
  final Future<Map<String, List<ProjectTabOption>>> Function() loadOptions;

  const ProjectTabsSheet({
    super.key,
    required this.tabs,
    required this.counts,
    required this.onSave,
    required this.loadOptions,
  });

  @override
  State<ProjectTabsSheet> createState() => _ProjectTabsSheetState();
}

class _ProjectTabsSheetState extends State<ProjectTabsSheet> {
  late List<ProjectTab> _saved = widget.tabs;
  late List<ProjectTab> _draft = widget.tabs;
  bool _busy = false;
  Future<Map<String, List<ProjectTabOption>>>? _options;

  bool get _dirty => !sameTabs(_draft, _saved);

  Future<Map<String, List<ProjectTabOption>>> get _optionsFuture => _options ??= widget.loadOptions();

  void _toast(String text, {bool error = false}) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(
      content: Text(text),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error ? WebPalette.danger500 : null,
    ));
  }

  Future<void> _add() async {
    final input = await showProjectTabFormSheet(context, tabs: _draft, options: _optionsFuture);
    if (input == null || !mounted) return;
    final id = newCustomTabId(_draft);
    final next = addCustomTab(_draft, input, id);
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    final error = await widget.onSave(next, selectId: id);
    // Tab mới đã ghim và được chọn trên thanh tab: đóng cửa sổ như web.
    navigator.pop();
    messenger?.showSnackBar(SnackBar(
      content: Text(error ?? 'Đã thêm tab "${input.name.trim()}"'),
      behavior: SnackBarBehavior.floating,
      backgroundColor: error != null ? WebPalette.danger500 : null,
    ));
  }

  Future<void> _edit(ProjectTab tab) async {
    final input = await showProjectTabFormSheet(context, tabs: _draft, editing: tab, options: _optionsFuture);
    if (input == null || !mounted) return;
    final next = updateCustomTab(_draft, tab.id, input);
    // Lưu ngay cả bản nháp đang có để những gì đã chỉnh không bị bỏ lại (như web).
    setState(() {
      _draft = next;
      _busy = true;
    });
    final error = await widget.onSave(next);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _saved = next;
    });
    _toast(error ?? 'Đã lưu tab', error: error != null);
  }

  Future<void> _commit() async {
    final next = _draft;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _busy = true);
    final error = await widget.onSave(next);
    navigator.pop();
    if (error != null) {
      messenger?.showSnackBar(SnackBar(
        content: Text(error),
        behavior: SnackBarBehavior.floating,
        backgroundColor: WebPalette.danger500,
      ));
    }
  }

  Future<bool> _confirmDiscard() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Bỏ thay đổi?'),
        content: const Text('Thay đổi về tab chưa cập nhật sẽ mất.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Ở lại')),
          TextButton(
            key: const ValueKey('project-tabs-discard'),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Bỏ thay đổi', style: TextStyle(color: WebPalette.danger500)),
          ),
        ],
      ),
    );
    return ok == true;
  }

  String _meta(ProjectTab tab) {
    final parts = <String>[
      if (!tab.builtin) ...[
        kProjectTabRoleLabels[tab.role] ?? tab.role,
        projectTabStatusChoiceLabel(tab.status),
        if (conditionCount(tab.groups) > 0) '${conditionCount(tab.groups)} điều kiện',
      ],
      if (widget.counts[tab.id] != null) '${widget.counts[tab.id]} dự án',
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_dirty || _busy,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final navigator = Navigator.of(context);
        if (await _confirmDiscard()) navigator.pop();
      },
      child: Container(
        key: const ValueKey('project-tabs-sheet'),
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 4, 0),
              child: Row(
                children: [
                  const Expanded(
                    child: Text(
                      'Tuỳ chỉnh tab',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Đóng',
                    icon: const Icon(LucideIcons.x, size: 20),
                    onPressed: () => Navigator.maybePop(context),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('project-tabs-add'),
                    onPressed: _busy ? null : _add,
                    icon: const Icon(LucideIcons.plus, size: 16),
                    label: const Text('Thêm tab'),
                  ),
                  TextButton.icon(
                    key: const ValueKey('project-tabs-reset'),
                    onPressed: _busy ? null : () => setState(() => _draft = resolveProjectTabs(null)),
                    icon: const Icon(LucideIcons.rotateCcw, size: 15),
                    label: const Text('Mặc định'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: ReorderableListView.builder(
                key: const ValueKey('project-tabs-list'),
                shrinkWrap: true,
                buildDefaultDragHandles: false,
                itemCount: _draft.length,
                onReorder: (from, to) => setState(() => _draft = reorderTab(_draft, from, to)),
                itemBuilder: (context, index) => _row(_draft[index], index),
              ),
            ),
            Container(
              padding: EdgeInsets.fromLTRB(16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: WebPalette.neutral200))),
              child: SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const ValueKey('project-tabs-commit'),
                  onPressed: _busy || !_dirty ? null : _commit,
                  style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
                  child: const Text('Cập nhật'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _row(ProjectTab tab, int index) {
    final meta = _meta(tab);
    return Container(
      key: ValueKey('project-tab-row-${tab.id}'),
      padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
      decoration: BoxDecoration(
        color: tab.enabled ? Colors.white : WebPalette.neutral50,
        border: const Border(bottom: BorderSide(color: WebPalette.neutral100)),
      ),
      child: Row(
        children: [
          ReorderableDragStartListener(
            index: index,
            child: const Padding(
              padding: EdgeInsets.all(8),
              child: Icon(LucideIcons.gripVertical, size: 18, color: WebPalette.neutral400),
            ),
          ),
          if (tab.locked)
            const SizedBox(
              width: 48,
              child: Tooltip(
                message: 'Tab cố định',
                child: Icon(LucideIcons.lock, size: 16, color: WebPalette.neutral500),
              ),
            )
          else
            Switch(
              key: ValueKey('project-tab-pin-${tab.id}'),
              value: tab.enabled,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              onChanged: _busy ? null : (_) => setState(() => _draft = toggleTab(_draft, tab.id)),
            ),
          const SizedBox(width: 6),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    tab.title,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      color: tab.enabled ? WebPalette.neutral900 : WebPalette.neutral500,
                    ),
                  ),
                  if (meta.isNotEmpty)
                    Text(meta, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.3)),
                ],
              ),
            ),
          ),
          if (!tab.builtin) ...[
            IconButton(
              key: ValueKey('project-tab-edit-${tab.id}'),
              tooltip: 'Sửa',
              visualDensity: VisualDensity.compact,
              icon: const Icon(LucideIcons.pencil, size: 16, color: WebPalette.neutral600),
              onPressed: _busy ? null : () => _edit(tab),
            ),
            IconButton(
              key: ValueKey('project-tab-delete-${tab.id}'),
              tooltip: 'Xoá',
              visualDensity: VisualDensity.compact,
              icon: const Icon(LucideIcons.trash2, size: 16, color: WebPalette.danger500),
              onPressed: _busy ? null : () => setState(() => _draft = removeCustomTab(_draft, tab.id)),
            ),
          ],
        ],
      ),
    );
  }
}
