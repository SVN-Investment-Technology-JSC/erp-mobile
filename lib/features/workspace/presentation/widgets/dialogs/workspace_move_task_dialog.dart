import 'package:power_quality_analysis/shared/utils/search_match.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../utils/project_access_extension.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/workspace_service.dart';
import '../../../domain/workspace_search.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Modal "Di chuyển CV..." (Move Task Dialog)
/// Đồng bộ 1:1 với Web React packages/features/workspace/src/lib/components/move-dialog.tsx
/// [projectItems] vắng thì hộp thoại tự tải danh sách việc của dự án.
void showWorkspaceMoveTaskDialog(
  BuildContext context, {
  required StandaloneTaskItem task,
  required WorkspaceService service,
  required VoidCallback onMoved,
  List<StandaloneTaskItem>? projectItems,
}) {
  showAppModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => _MoveTaskDialogContent(
      task: task,
      service: service,
      onMoved: onMoved,
      projectItems: projectItems,
    ),
  );
}

/// Một đích hợp lệ, đã xếp theo thứ tự cây (web `buildWorkItemTree`).
class _MoveTarget {
  final StandaloneTaskItem item;
  final int depth;
  const _MoveTarget(this.item, this.depth);
}

/// Node và toàn bộ con cháu (web `branchOf`).
Set<String> _branchOf(List<StandaloneTaskItem> items, String rootId) {
  final childrenOf = <String, List<String>>{};
  for (final it in items) {
    final pid = it.parentId;
    if (pid == null || pid.isEmpty) continue;
    childrenOf.putIfAbsent(pid, () => []).add(it.id);
  }
  final branch = <String>{rootId};
  final queue = [rootId];
  while (queue.isNotEmpty) {
    final current = queue.removeLast();
    for (final child in childrenOf[current] ?? const <String>[]) {
      if (branch.add(child)) queue.add(child);
    }
  }
  return branch;
}

/// Các đích nhận được việc làm con mới, xếp theo cây — cùng luật web `moveTargets`:
/// loại chính nhánh của nó, cha hiện tại, và đích làm cây vượt quá giới hạn độ sâu.
List<_MoveTarget> _moveTargets(List<StandaloneTaskItem> items, StandaloneTaskItem task) {
  final moving = items.firstWhere((it) => it.id == task.id, orElse: () => task);
  final branch = _branchOf(items, moving.id);
  var height = 0;
  for (final it in items) {
    if (branch.contains(it.id)) {
      final h = it.meta.depth - moving.meta.depth;
      if (h > height) height = h;
    }
  }
  bool allowed(StandaloneTaskItem it) =>
      !branch.contains(it.id) &&
      it.id != moving.parentId &&
      it.meta.depth + 1 + height <= ProjectAccess.maxDepth;

  // Dựng cây đầy đủ để giữ thứ tự hiển thị, rồi chỉ giữ các đích hợp lệ.
  final present = items.map((it) => it.id).toSet();
  final childrenOf = <String, List<StandaloneTaskItem>>{};
  final roots = <StandaloneTaskItem>[];
  for (final it in items) {
    final pid = it.parentId;
    if (pid != null && pid.isNotEmpty && present.contains(pid)) {
      childrenOf.putIfAbsent(pid, () => []).add(it);
    } else {
      roots.add(it);
    }
  }
  int bySortOrder(StandaloneTaskItem a, StandaloneTaskItem b) {
    final c = a.meta.sortOrder.compareTo(b.meta.sortOrder);
    return c != 0 ? c : a.code.compareTo(b.code);
  }

  final out = <_MoveTarget>[];
  void emit(StandaloneTaskItem it, int depth) {
    if (allowed(it)) out.add(_MoveTarget(it, depth));
    final children = [...?childrenOf[it.id]]..sort(bySortOrder);
    for (final child in children) {
      emit(child, depth + 1);
    }
  }

  for (final root in [...roots]..sort(bySortOrder)) {
    emit(root, 0);
  }
  return out;
}

String _itemTypeLabel(String itemType) {
  switch (itemType) {
    case 'phase':
      return 'workspace.move.type_phase'.tr();
    case 'milestone':
      return 'workspace.move.type_milestone'.tr();
    default:
      return 'workspace.move.type_task'.tr();
  }
}

class _MoveTaskDialogContent extends StatefulWidget {
  final StandaloneTaskItem task;
  final WorkspaceService service;
  final VoidCallback onMoved;
  final List<StandaloneTaskItem>? projectItems;

  const _MoveTaskDialogContent({
    required this.task,
    required this.service,
    required this.onMoved,
    this.projectItems,
  });

  @override
  State<_MoveTaskDialogContent> createState() => _MoveTaskDialogContentState();
}

class _MoveTaskDialogContentState extends State<_MoveTaskDialogContent> {
  final TextEditingController _searchCtrl = TextEditingController();
  List<_MoveTarget> _candidates = [];
  bool _isLoading = true;
  bool _isSubmitting = false;
  String _selectedTargetId = '';
  String _query = '';
  String? _error;

  static const String rootTarget = '__root__';

  @override
  void initState() {
    super.initState();
    final given = widget.projectItems;
    if (given != null) {
      _candidates = _moveTargets(given, widget.task);
      _isLoading = false;
    } else {
      _loadCandidates();
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCandidates() async {
    final pId = widget.task.projectId;
    if (pId == null || pId.isEmpty) {
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      final list = await widget.service.getProjectWorkItems(pId);
      if (mounted) {
        setState(() {
          _candidates = _moveTargets(list, widget.task);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submit() async {
    if (_selectedTargetId.isEmpty) {
      setState(() => _error = 'workspace.move.pick_target'.tr());
      return;
    }

    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    final targetParentId = _selectedTargetId == rootTarget ? null : _selectedTargetId;

    bool ok = false;
    try {
      ok = await widget.service.moveWorkItem(widget.task.id, parentId: targetParentId);
    } catch (_) {
      ok = false;
    }
    if (!mounted) return;
    if (ok) {
      Navigator.pop(context);
      widget.onMoved();
    } else {
      setState(() {
        _isSubmitting = false;
        _error = widget.service.lastError ?? 'workspace.move.failed'.tr();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final canMoveToRoot = widget.task.parentId != null && widget.task.parentId!.isNotEmpty;

    String labelOf(_MoveTarget t) =>
        '${t.item.code} · ${t.item.title} (${_itemTypeLabel(t.item.meta.itemType)})';
    // Ô tìm theo luật chung (khớp đầu từ, gõ có dấu thì so dấu, mã khớp mọi đoạn); việc liên quan nhất lên đầu.
    final filtered = rankBySearch(
      _candidates,
      compileSearch(_query),
      (t) => [...taskSearchFields(t.item), SearchField(_itemTypeLabel(t.item.meta.itemType))],
    );

    return Container(
      height: MediaQuery.of(context).size.height * 0.75,
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          // Header matching Web 1:1
          Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 16, 14),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: WebPalette.neutral100)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'workspace.move.title'.tr(args: {'code': widget.task.code}),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'workspace.move.subtitle'.tr(args: {'title': widget.task.title}),
                        style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: () => Navigator.pop(context),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: WebPalette.danger50Xfee2e2,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: const Icon(LucideIcons.x, size: 16, color: WebPalette.danger400Xef4444),
                  ),
                ),
              ],
            ),
          ),

          // Label & Search Input
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'workspace.move.field_label'.tr(),
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                ),
                const SizedBox(height: 2),
                Text(
                  'workspace.move.field_hint'.tr(),
                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: _searchCtrl,
                  onChanged: (val) => setState(() => _query = val.trim()),
                  decoration: InputDecoration(
                    prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                    hintText: 'workspace.move.search_hint'.tr(),
                    hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: WebPalette.neutral300),
                    ),
                    filled: true,
                    fillColor: WebPalette.neutral50,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // List of Choices
          Expanded(
            child: _isLoading
                ? const Center(child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.primary600Xeab308))
                : ListView(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    children: [
                      // Choice: Cấp gốc của dự án (nếu việc đang là việc con)
                      if (canMoveToRoot) ...[
                        ListTile(
                          dense: true,
                          leading: const Icon(LucideIcons.network, size: 20, color: WebPalette.info500),
                          title: Text(
                            'workspace.move.root_option'.tr(),
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                          ),
                          trailing: _selectedTargetId == rootTarget
                              ? const Icon(LucideIcons.check, size: 18, color: WebPalette.info500)
                              : null,
                          onTap: () {
                            setState(() {
                              _selectedTargetId = rootTarget;
                              _error = null;
                            });
                          },
                        ),
                        const Divider(height: 1, indent: 16, endIndent: 16, color: WebPalette.neutral100),
                      ],

                      // Valid target tasks
                      ...filtered.map((t) {
                        final isSelected = _selectedTargetId == t.item.id;
                        final label = labelOf(t);
                        return ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.only(left: 16.0 + 14.0 * t.depth, right: 16),
                          leading: const Icon(LucideIcons.cornerDownRight, size: 18, color: WebPalette.neutral500),
                          title: Text(
                            label,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                              color: isSelected ? WebPalette.info500 : WebPalette.neutral900,
                            ),
                          ),
                          trailing: isSelected
                              ? const Icon(LucideIcons.check, size: 18, color: WebPalette.info500)
                              : null,
                          onTap: () {
                            setState(() {
                              _selectedTargetId = t.item.id;
                              _error = null;
                            });
                          },
                        );
                      }),
                      if (filtered.isEmpty && !canMoveToRoot)
                        Padding(
                          padding: const EdgeInsets.all(24.0),
                          child: Center(
                            child: Text(
                              'workspace.move.empty'.tr(),
                              style: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),

          if (_error != null)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: WebPalette.danger50Xfef2f2,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: WebPalette.danger100Xfecaca),
              ),
              child: Text(
                _error!,
                style: const TextStyle(fontSize: 12.5, color: WebPalette.danger600Xb91c1c),
              ),
            ),

          // Footer
          Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: WebPalette.neutral100)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  style: TextButton.styleFrom(
                    foregroundColor: WebPalette.neutral500,
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  ),
                  child: const Text('Huỷ', style: TextStyle(fontSize: 13)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isSubmitting || _selectedTargetId.isEmpty ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.primary600Xeab308,
                    foregroundColor: WebPalette.neutral900,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                  ),
                  child: _isSubmitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2, color: WebPalette.neutral900),
                        )
                      : Text(
                          'workspace.move.submit'.tr(),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
