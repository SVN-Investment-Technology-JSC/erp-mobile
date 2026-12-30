import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'task_detail_format.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

String _assigneeOf(StandaloneTaskItem item) => item.assigneeUserId.isEmpty
    ? 'workspace.task_detail.unassigned'.tr()
    : (item.assigneeName ?? UserResolver.resolveName(item.assigneeUserId));

/// "Công việc con · done/total" của việc dự án (web `ChildItems`): con trực tiếp, xếp theo
/// sortOrder rồi mã; chưa có con thì không chiếm chỗ (nút thêm đã ở khối đầu).
class TaskChildItems extends StatelessWidget {
  final StandaloneTaskItem parent;
  final List<StandaloneTaskItem> items;
  final bool canAdd;
  final ValueChanged<StandaloneTaskItem> onOpen;
  final VoidCallback onAdd;

  const TaskChildItems({
    super.key,
    required this.parent,
    required this.items,
    required this.canAdd,
    required this.onOpen,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    final children = items.where((i) => i.parentId == parent.id).toList()
      ..sort((a, b) {
        final c = a.meta.sortOrder.compareTo(b.meta.sortOrder);
        return c != 0 ? c : a.code.compareTo(b.code);
      });
    if (children.isEmpty) return const SizedBox.shrink();
    final done = children.where((i) => i.status == 'done').length;

    return TaskPanel(
      title: Text.rich(TextSpan(children: [
        TextSpan(text: 'workspace.task_detail.children.title'.tr()),
        TextSpan(
          text: ' · $done/${children.length}',
          style: const TextStyle(fontWeight: FontWeight.normal, color: kTaskMuted),
        ),
      ])),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var i = 0; i < children.length; i++) ...[
            _ProjectChildCard(child: children[i], onTap: () => onOpen(children[i])),
            if (i < children.length - 1) const SizedBox(height: 8),
          ],
          if (canAdd) ...[
            const SizedBox(height: 4),
            TextButton.icon(
              onPressed: onAdd,
              icon: const Icon(LucideIcons.plus, size: 14),
              label: Text('workspace.task_detail.children.add'.tr(), style: const TextStyle(fontSize: 12.5)),
            ),
          ],
        ],
      ),
    );
  }
}

class _ProjectChildCard extends StatelessWidget {
  final StandaloneTaskItem child;
  final VoidCallback onTap;

  const _ProjectChildCard({required this.child, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final overdue = taskIsOverdue(child);
    final dueColor = overdue ? kTaskDanger : kTaskMuted;

    return Material(
      color: WebPalette.neutral50,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Text(
                      child.code,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: kTaskMuted,
                      ),
                    ),
                  ),
                  const Spacer(),
                  Flexible(
                    child: TaskPill(label: child.statusLabel, tone: taskStatusTone(child)),
                  ),
                  const SizedBox(width: 4),
                  const Icon(LucideIcons.chevronRight, size: 15, color: WebPalette.neutral400),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                child.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: kTaskInk,
                  height: 1.35,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.user, size: 12, color: kTaskMuted),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          _assigneeOf(child),
                          style: const TextStyle(fontSize: 11.5, color: kTaskMuted),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(LucideIcons.calendar, size: 12, color: dueColor),
                      const SizedBox(width: 4),
                      Text(
                        taskFormatShortDate(child.dueDate),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: overdue ? FontWeight.w600 : FontWeight.normal,
                          color: dueColor,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Việc con" của Công việc khác (web `standalone-tasks-view.tsx`): luôn hiện, có số đã xong/tổng,
/// mỗi dòng: mã, tiêu đề, trạng thái, người phụ trách, %, hạn.
class StandaloneChildItems extends StatelessWidget {
  final StandaloneTaskItem parent;
  final List<StandaloneTaskItem> children;
  final bool canAdd;
  final ValueChanged<StandaloneTaskItem> onOpen;
  final VoidCallback onAdd;

  const StandaloneChildItems({
    super.key,
    required this.parent,
    required this.children,
    required this.canAdd,
    required this.onOpen,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return TaskPanel(
      title: Row(
        children: [
          const Icon(LucideIcons.network, size: 15, color: kTaskMuted),
          const SizedBox(width: 6),
          Text('workspace.task_detail.children.standalone_title'.tr()),
          if (parent.childCount > 0) ...[
            const SizedBox(width: 6),
            Text('${parent.childCount - parent.openChildCount}/${parent.childCount}',
                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: kTaskMuted)),
          ],
          const Spacer(),
          if (canAdd)
            OutlinedButton.icon(
              onPressed: onAdd,
              icon: const Icon(LucideIcons.plus, size: 13),
              label: Text('workspace.task_detail.children.add'.tr(), style: const TextStyle(fontSize: 12)),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                minimumSize: Size.zero,
              ),
            ),
        ],
      ),
      child: children.isEmpty
          ? Text(
              (canAdd ? 'workspace.task_detail.children.empty_can_add' : 'workspace.task_detail.children.empty').tr(),
              style: const TextStyle(fontSize: 12.5, color: kTaskMuted),
            )
          : Column(
              children: [
                for (final child in children)
                  InkWell(
                    onTap: () => onOpen(child),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text.rich(TextSpan(children: [
                            TextSpan(
                                text: '${child.code}  ',
                                style: const TextStyle(fontWeight: FontWeight.w600, color: kTaskMuted)),
                            TextSpan(text: child.title),
                          ]), style: const TextStyle(fontSize: 12.5, color: kTaskInk)),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              TaskPill(label: child.statusLabel, tone: taskStatusTone(child)),
                              Text(_assigneeOf(child), style: const TextStyle(fontSize: 11.5, color: kTaskMuted)),
                              Text('${taskNum(child.progressPercent.round())}%',
                                  style: const TextStyle(fontSize: 11.5, color: kTaskMuted)),
                              if (child.dueDate != null)
                                Text(
                                  'workspace.task_detail.children.due'.tr(args: {'date': taskFormatDate(child.dueDate)}),
                                  style: TextStyle(
                                      fontSize: 11.5, color: taskIsOverdue(child) ? kTaskDanger : kTaskMuted),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
    );
  }
}
