import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Nhãn + màu trạng thái công việc như web `workspace-labels.ts` (WORK_ITEM_STATUS_LABELS / _TONE).
/// Dùng chung cho nhật ký hoạt động và tab Phụ thuộc.
class WorkItemStatusTone {
  final Color bg;
  final Color fg;
  const WorkItemStatusTone(this.bg, this.fg);
}

const Map<String, WorkItemStatusTone> kWorkItemStatusTones = {
  'todo': WorkItemStatusTone(WebPalette.neutral400X9ca3afA2e, WebPalette.neutral600X4b5563),
  'in_progress': WorkItemStatusTone(WebPalette.info400X3b82f6A26, WebPalette.info600X1d4ed8),
  'blocked': WorkItemStatusTone(WebPalette.danger400Xef4444A26, WebPalette.danger600Xb91c1c),
  'review': WorkItemStatusTone(WebPalette.warning500A2e, WebPalette.warning800X92400e),
  'done': WorkItemStatusTone(WebPalette.success500X10b981A26, WebPalette.success700X047857),
  'cancelled': WorkItemStatusTone(WebPalette.neutral100Xf3f4f6, WebPalette.neutral500X6b7280),
};

/// Màu "Đã huỷ hiệu lực" (web `workItemStatusTone` khi có reversal).
const WorkItemStatusTone kReversedTone = WorkItemStatusTone(WebPalette.warning50Xfff7ed, WebPalette.warning700X9a3412);

const _knownStatuses = {'todo', 'in_progress', 'blocked', 'review', 'done', 'cancelled'};

/// Nhãn trạng thái công việc (web WORK_ITEM_STATUS_LABELS); giá trị lạ giữ nguyên.
String workItemStatusText(String? status) {
  if (status == null || status.isEmpty) return '';
  return _knownStatuses.contains(status) ? 'workspace.activity.status.$status'.tr() : status;
}

WorkItemStatusTone workItemStatusToneOf(String? status) =>
    kWorkItemStatusTones[status] ?? kWorkItemStatusTones['todo']!;

/// Web `workItemStatusLabel(item)`: việc huỷ hiệu lực vẫn là `cancelled` nhưng hiện riêng.
String workItemStatusLabelOf(StandaloneTaskItem item) =>
    item.isReversed ? 'workspace.activity.reversed'.tr() : workItemStatusText(item.status);
