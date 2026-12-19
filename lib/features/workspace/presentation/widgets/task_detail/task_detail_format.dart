import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Nhãn, màu và định dạng dùng chung cho hộp chi tiết công việc (web `workspace-labels.ts`).
class TaskTone {
  final Color bg;
  final Color fg;
  const TaskTone(this.bg, this.fg);
}

const _reversedTone = TaskTone(WebPalette.warning50Xfff7ed, WebPalette.warning700X9a3412);

const Map<String, TaskTone> _statusTones = {
  'todo': TaskTone(WebPalette.neutral400X9ca3afA2e, WebPalette.neutral600X4b5563),
  'in_progress': TaskTone(WebPalette.info400X3b82f6A26, WebPalette.info600X1d4ed8),
  'blocked': TaskTone(WebPalette.danger400Xef4444A26, WebPalette.danger600Xb91c1c),
  'review': TaskTone(WebPalette.warning500A2e, WebPalette.warning800X92400e),
  'done': TaskTone(WebPalette.success500X10b981A26, WebPalette.success700X047857),
  'cancelled': TaskTone(WebPalette.neutral100Xf3f4f6, WebPalette.neutral500X6b7280),
};

const Map<String, TaskTone> _priorityTones = {
  'urgent': TaskTone(WebPalette.danger50Xfee2e2, WebPalette.danger700X991b1b),
  'high': TaskTone(WebPalette.warning100Xffedd5, WebPalette.warning700X9a3412),
  'normal': TaskTone(WebPalette.info100Xdbeafe, WebPalette.info600X1d4ed8),
  'low': TaskTone(WebPalette.neutral100, WebPalette.neutral600),
};

TaskTone taskStatusTone(StandaloneTaskItem item) =>
    item.isReversed ? _reversedTone : (_statusTones[item.status] ?? _statusTones['todo']!);

TaskTone taskPriorityTone(String priority) => _priorityTones[priority] ?? _priorityTones['low']!;

/// Nhãn trạng thái thô (dòng nhật ký): "Chưa làm", "Đang làm"...
String taskStatusLabelOf(String status) => 'workspace.task_detail.status_label.$status'.tr();

String taskItemTypeLabel(String itemType) => 'workspace.task_detail.item_type.$itemType'.tr();

/// web `WORK_ITEM_PROGRESS_METHOD_INFO[...].label`.
String taskProgressMethodLabel(String? method) =>
    'workspace.task_detail.progress_method.${method ?? 'manual'}'.tr();

String _two(int v) => v.toString().padLeft(2, '0');

DateTime _local(DateTime d) => d.isUtc ? d.toLocal() : d;

/// `21/09/2026`; chuỗi rỗng khi không có ngày.
String taskFormatDate(DateTime? d) {
  if (d == null) return '';
  final v = _local(d);
  return '${_two(v.day)}/${_two(v.month)}/${v.year}';
}

/// `21/09` cho dòng chật; '—' khi không có ngày.
String taskFormatShortDate(DateTime? d) {
  if (d == null) return '—';
  final v = _local(d);
  return '${_two(v.day)}/${_two(v.month)}';
}

/// `14:05 21/09/2026` theo giờ máy.
String taskFormatDateTime(DateTime? d) {
  if (d == null) return '—';
  final v = _local(d);
  return '${_two(v.hour)}:${_two(v.minute)} ${taskFormatDate(v)}';
}

/// web `dateRange`: '—' khi thiếu cả hai, '…' cho đầu còn thiếu.
String taskDateRange(DateTime? start, DateTime? end) {
  final from = taskFormatDate(start);
  final to = taskFormatDate(end);
  if (from.isEmpty && to.isEmpty) return '—';
  return '${from.isEmpty ? '…' : from} → ${to.isEmpty ? '…' : to}';
}

/// Số gọn: 8.0 → "8", 2.5 → "2.5".
String taskNum(num? v) {
  if (v == null) return '0';
  return v == v.roundToDouble() ? v.toInt().toString() : v.toString();
}

/// web `isOverdue`: chưa xong/chưa huỷ và hạn kế hoạch đã qua (so theo ngày).
bool taskIsOverdue(StandaloneTaskItem item) {
  if (item.status == 'done' || item.status == 'cancelled') return false;
  final due = item.dueDate;
  if (due == null) return false;
  final d = _local(due);
  final now = DateTime.now();
  return DateTime(d.year, d.month, d.day).isBefore(DateTime(now.year, now.month, now.day));
}

/// Chính việc và mọi việc con cháu của nó (web `branchOf`).
Set<String> taskBranchOf(List<StandaloneTaskItem> items, String id) {
  final branch = {id};
  var grew = true;
  while (grew) {
    grew = false;
    for (final item in items) {
      final p = item.parentId;
      if (p != null && branch.contains(p) && branch.add(item.id)) grew = true;
    }
  }
  return branch;
}

/// Nhãn nút chuyển trạng thái của Công việc khác (web `transitionLabel`).
String standaloneTransitionLabel(String from, String to, bool isAssigner) {
  String k(String s) => 'workspace.task_detail.transition.$s'.tr();
  if (to == 'done') return isAssigner && from == 'review' ? k('approve') : k('complete');
  if (to == 'review') return k('submit');
  if (to == 'blocked') return k('block');
  if (to == 'cancelled') return k('cancel');
  if (to == 'in_progress') {
    if (from == 'todo') return k('start');
    if (from == 'review') return isAssigner ? k('return') : k('withdraw');
    if (from == 'done') return k('reopen');
    return k('resume');
  }
  return from == 'cancelled' ? k('reopen') : k('to_todo');
}

/// Huy hiệu bo tròn (trạng thái, ưu tiên).
class TaskPill extends StatelessWidget {
  final String label;
  final TaskTone tone;
  const TaskPill({super.key, required this.label, required this.tone});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(999)),
      child: Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: tone.fg)),
    );
  }
}

/// Khung panel trắng có tiêu đề (web `styles.panel` + `h3`).
class TaskPanel extends StatelessWidget {
  final Widget? title;
  final Widget child;
  const TaskPanel({super.key, this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null) ...[
            DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              child: title!,
            ),
            const SizedBox(height: 8),
          ],
          child,
        ],
      ),
    );
  }
}

const kTaskMuted = WebPalette.neutral500;
const kTaskInk = WebPalette.neutral900;
const kTaskDanger = WebPalette.danger500;
