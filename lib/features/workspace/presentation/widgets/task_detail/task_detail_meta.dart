import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:power_quality_analysis/shared/widgets/user_avatar.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/text_scale.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../components/workspace_tag_picker.dart' show getTagColor;
import 'task_detail_format.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Dòng thông tin dưới khối đầu (web `node-header.tsx` › `nodeMeta`): phụ trách, cùng thực hiện,
/// kế hoạch, nhãn, số việc lá đã xong trên nhánh, số quá hạn và ô tiến độ.
class TaskDetailMeta extends StatelessWidget {
  final StandaloneTaskItem item;
  final List<StandaloneTaskItem> projectItems;
  /// Danh mục nhãn `{id, name, color}`; nhãn của việc tra theo `tagIds`.
  final List<Map<String, dynamic>> tagCatalog;
  /// Bấm ô tiến độ (báo tiến độ / khối lượng); null là chỉ xem.
  final VoidCallback? onProgressTap;
  /// Lời giải thích khi ô tiến độ bị khoá (web `progressCellMode().reason`).
  final String? progressLockedReason;

  const TaskDetailMeta({
    super.key,
    required this.item,
    required this.projectItems,
    this.tagCatalog = const [],
    this.onProgressTap,
    this.progressLockedReason,
  });

  String _name(String id) => UserResolver.resolveName(id);

  @override
  Widget build(BuildContext context) {
    final branch = taskBranchOf(projectItems, item.id);
    final scope = projectItems.where((i) => branch.contains(i.id) && i.id != item.id).toList();
    final parentIds = scope.map((i) => i.parentId).whereType<String>().toSet();
    final leaves = scope.where((i) => !parentIds.contains(i.id) && i.status != 'cancelled').toList();
    final done = leaves.where((i) => i.status == 'done').length;
    final overdue = scope.where(taskIsOverdue).length;
    final tags = item.tagIds
        .map((id) => tagCatalog.where((t) => t['id']?.toString() == id).firstOrNull)
        .whereType<Map<String, dynamic>>()
        .toList();

    const label = TextStyle(fontSize: 12, color: kTaskMuted);
    const bold = TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: kTaskInk);

    Widget pair(String l, String v) => Text.rich(TextSpan(children: [
          TextSpan(text: '$l ', style: label),
          TextSpan(text: v, style: bold),
        ]));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Wrap(
        spacing: 14,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          pair(
            'workspace.task_detail.meta.assignee'.tr(),
            item.assigneeUserId.isEmpty
                ? 'workspace.task_detail.unassigned'.tr()
                : (item.assigneeName ?? _name(item.assigneeUserId)),
          ),
          if (item.participantUserIds.isNotEmpty)
            _ParticipantsSummary(
              participantIds: item.participantUserIds,
              resolveName: _name,
              labelStyle: label,
              boldStyle: bold,
            ),
          pair('workspace.task_detail.meta.plan'.tr(), taskDateRange(item.plannedStart, item.dueDate)),
          if (tags.isNotEmpty)
            Wrap(
              spacing: 6,
              children: [
                for (final t in tags)
                  Text(
                    t['name']?.toString() ?? '',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: getTagColor(t['name']?.toString() ?? '', t['color']?.toString()),
                    ),
                  ),
              ],
            ),
          Text.rich(TextSpan(children: [
            if (leaves.isNotEmpty) ...[
              TextSpan(text: '$done/${leaves.length}', style: bold),
              TextSpan(text: ' ${'workspace.task_detail.meta.leaves_done'.tr()}', style: label),
            ] else
              TextSpan(text: 'workspace.task_detail.meta.no_children'.tr(), style: label),
            if (overdue > 0)
              TextSpan(
                text: ' · ${'workspace.task_detail.meta.overdue'.tr(args: {'count': overdue})}',
                style: const TextStyle(fontSize: 12, color: kTaskDanger),
              ),
          ])),
          if (item.isReversed)
            Text('workspace.task_detail.meta.not_counted'.tr(), style: label)
          else
            TaskProgressCell(
              item: item,
              onTap: onProgressTap,
              lockedReason: progressLockedReason,
            ),
        ],
      ),
    );
  }
}

/// Ô tiến độ: thanh + số phần trăm; bấm được khi có [onTap], khoá thì giải thích bằng tooltip.
class TaskProgressCell extends StatelessWidget {
  final StandaloneTaskItem item;
  final VoidCallback? onTap;
  final String? lockedReason;
  const TaskProgressCell({super.key, required this.item, this.onTap, this.lockedReason});

  @override
  Widget build(BuildContext context) {
    final pct = item.progressPercent.clamp(0.0, 100.0);
    Widget cell = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 90,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: pct / 100,
              minHeight: 6,
              backgroundColor: WebPalette.neutral200,
              color: WebPalette.info600X1d4ed8,
            ),
          ),
        ),
        const SizedBox(width: 6),
        Text('${taskNum(pct.round())}%',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: kTaskInk)),
        if (onTap != null) ...[
          const SizedBox(width: 2),
          const Icon(LucideIcons.pencil, size: 13, color: WebPalette.info600X1d4ed8),
        ],
      ],
    );
    final semanticsLabel = 'workspace.task_detail.meta.progress_of'.tr(args: {'code': item.code});
    if (onTap != null) {
      cell = InkWell(onTap: onTap, child: Padding(padding: const EdgeInsets.all(2), child: cell));
    } else if (lockedReason != null && lockedReason!.isNotEmpty) {
      cell = Tooltip(message: lockedReason!, triggerMode: TooltipTriggerMode.tap, child: cell);
    }
    return Semantics(label: semanticsLabel, child: cell);
  }
}

class _ParticipantsSummary extends StatelessWidget {
  final List<String> participantIds;
  final String Function(String id) resolveName;
  final TextStyle labelStyle;
  final TextStyle boldStyle;

  const _ParticipantsSummary({
    required this.participantIds,
    required this.resolveName,
    required this.labelStyle,
    required this.boldStyle,
  });

  void _showAllParticipants(BuildContext context) {
    showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final maxHeight = MediaQuery.of(ctx).size.height * 0.6;
        return Container(
          constraints: BoxConstraints(maxHeight: maxHeight),
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${'workspace.task_detail.meta.participants'.tr()} (${participantIds.length})',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: kTaskInk,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 18, color: kTaskMuted),
                      onPressed: () => Navigator.pop(ctx),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: WebPalette.neutral200),
              Flexible(
                child: ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + MediaQuery.of(ctx).padding.bottom),
                  itemCount: participantIds.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (_, index) {
                    final id = participantIds[index];
                    final name = resolveName(id);
                    return Row(
                      children: [
                        UserAvatar(userId: id, name: name, size: 32),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            name,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: kTaskInk,
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final maxVisible = textScaleOf(context) >= 1.35 ? 1 : 2;
    final visibleIds = participantIds.take(maxVisible).toList();
    final remaining = participantIds.length - visibleIds.length;
    final visibleNames = visibleIds.map(resolveName).join(', ');

    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '${'workspace.task_detail.meta.participants'.tr()} ', style: labelStyle),
          TextSpan(text: visibleNames, style: boldStyle),
          if (remaining > 0) ...[
            const TextSpan(text: ' '),
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: InkWell(
                onTap: () => _showAllParticipants(context),
                borderRadius: BorderRadius.circular(999),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.info100Xdbeafe,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '+$remaining',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: WebPalette.info600X1d4ed8,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
