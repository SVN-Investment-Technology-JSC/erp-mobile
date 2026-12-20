import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/datasources/workspace_project_api.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'project_report_group_chip.dart';
import 'project_work_model.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khối đầu của trang dự án (web project-header.tsx + project-progress-bar.tsx).
class ProjectHeader extends StatelessWidget {
  final ProjectItem project;
  final List<ProjectMemberItem> members;
  final int documentCount;
  final ProjectProgressInfo? progress;
  final VoidCallback onOpenMembers;

  /// Có giá trị khi người xem có quyền "Có thể cập nhật trạng thái dự án".
  final Future<void> Function(String status)? onChangeStatus;

  /// Có giá trị thì chip "Nhóm báo cáo" bấm được để đổi nhóm (web: mọi thành viên, người tạo và quản trị); `null` là bỏ nhóm.
  /// Trả lời nhắn lỗi nếu không lưu được.
  final Future<String?> Function(String? reportGroupId)? onChangeReportGroup;

  const ProjectHeader({
    super.key,
    required this.project,
    required this.members,
    required this.documentCount,
    required this.onOpenMembers,
    this.progress,
    this.onChangeStatus,
    this.onChangeReportGroup,
  });

  static const int _avatarsShown = 3;

  String _memberName(ProjectMemberItem m) =>
      (m.fullName ?? '').trim().isNotEmpty ? m.fullName!.trim() : UserResolver.resolveName(m.userId);

  @override
  Widget build(BuildContext context) {
    final p = project;
    final dates = (p.startDate != null || p.endDate != null)
        ? '${formatFullDate(p.startDate).isEmpty ? '—' : formatFullDate(p.startDate)} → '
            '${formatFullDate(p.endDate).isEmpty ? '—' : formatFullDate(p.endDate)}'
        : null;
    final facts = <(IconData, String, bool)>[
      (LucideIcons.hash, p.code, true),
      if ((p.projectType ?? '').isNotEmpty) (LucideIcons.tag, p.projectType!, false),
      (LucideIcons.listChecks, 'workspace.project_detail.meta_items'.tr(args: {'count': '${p.totalItems}'}), false),
      (LucideIcons.users, 'workspace.project_detail.meta_members'.tr(args: {'count': '${members.length}'}), false),
      (LucideIcons.fileText, 'workspace.project_detail.meta_documents'.tr(args: {'count': '$documentCount'}), false),
      if (dates != null) (LucideIcons.calendarRange, dates, false),
    ];

    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: const Color(0xFF7C3AED),
                child: Text(nameInitials(p.name),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900, height: 1.25)),
                    const SizedBox(height: 4),
                    onChangeStatus != null
                        ? _StatusPicker(status: p.status, onChange: onChangeStatus!)
                        : ToneBadge(label: projectStatusLabel(p.status), tone: projectStatusTone(p.status), caps: true),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(child: ProjectProgressBar(project: p, info: progress)),
              const SizedBox(width: 12),
              _avatars(),
              const SizedBox(width: 6),
              OutlinedButton(
                onPressed: onOpenMembers,
                style: OutlinedButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  side: const BorderSide(color: WebPalette.neutral300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text('workspace.work_tab.members_button'.tr(),
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            children: [
              for (final f in facts)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(f.$1, size: 13, color: WebPalette.neutral500),
                    const SizedBox(width: 3),
                    Text(f.$2,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: f.$3 ? WebPalette.neutral900 : WebPalette.neutral500,
                          fontWeight: f.$3 ? FontWeight.w700 : FontWeight.w500,
                        )),
                  ],
                ),
            ],
          ),
          ProjectReportGroupChip(
            key: ValueKey('report-group-${p.id}'),
            reportGroupId: p.reportGroupId,
            onChange: onChangeReportGroup,
          ),
        ],
      ),
    );
  }

  Widget _avatars() {
    final shown = members.take(_avatarsShown).toList();
    final more = members.length - shown.length;
    final count = shown.length + (more > 0 ? 1 : 0);
    if (count == 0) return const SizedBox.shrink();
    return SizedBox(
      height: 26,
      width: 26 + (count - 1) * 18.0,
      child: Stack(
        children: [
          for (var i = 0; i < count; i++)
            Positioned(
              left: i * 18.0,
              child: Tooltip(
                message: i < shown.length ? _memberName(shown[i]) : '',
                child: CircleAvatar(
                  radius: 13,
                  backgroundColor: Colors.white,
                  child: i < shown.length
                      ? UserAvatar(
                          userId: shown[i].userId,
                          name: _memberName(shown[i]),
                          size: 23,
                          background: WebPalette.primary600Xeab308,
                          foreground: Colors.white,
                          fontSize: 9,
                        )
                      : CircleAvatar(
                          radius: 11.5,
                          backgroundColor: WebPalette.neutral200,
                          child: Text(
                            '+$more',
                            style: const TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                          ),
                        ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Thanh tiến độ dự án: lớp đậm là thực tế, lớp sáng phía sau là dự kiến theo thời gian;
/// chậm hơn dự kiến thì số chuyển màu cảnh báo. Giữ lâu để xem đủ số và cách tính.
class ProjectProgressBar extends StatelessWidget {
  final ProjectItem project;
  final ProjectProgressInfo? info;

  const ProjectProgressBar({super.key, required this.project, this.info});

  @override
  Widget build(BuildContext context) {
    final actual = project.progressPercent.round();
    final expected = info?.expectedProgressPercent?.round();
    final late = expected != null && actual < expected;
    final method = info?.progressMethod;
    final lines = [
      'workspace.work_tab.progress_actual'.tr(args: {'value': '$actual'}),
      expected == null
          ? 'workspace.work_tab.progress_expected_none'.tr()
          : 'workspace.work_tab.progress_expected'.tr(args: {'value': '$expected'}),
      if (method != null && method.isNotEmpty)
        'workspace.work_tab.progress_method'.tr(args: {'method': _methodLabel(method)}),
    ];
    return Tooltip(
      message: lines.join('\n'),
      triggerMode: TooltipTriggerMode.tap,
      child: Row(
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(4),
              child: SizedBox(
                height: 7,
                child: LayoutBuilder(
                  builder: (ctx, c) => Stack(
                    children: [
                      Container(color: WebPalette.neutral200),
                      if (expected != null)
                        Container(
                          width: c.maxWidth * (expected.clamp(0, 100) / 100),
                          color: WebPalette.info200Xbfdbfe,
                        ),
                      Container(
                        width: c.maxWidth * (actual.clamp(0, 100) / 100),
                        color: actual >= 100 ? WebPalette.success500X10b981 : WebPalette.info500,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text('$actual%',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: late ? WebPalette.danger600Xb91c1c : WebPalette.neutral900,
              )),
        ],
      ),
    );
  }

  static String _methodLabel(String method) {
    const known = ['avg_tasks', 'weighted_days', 'weighted_weight', 'weighted_hours'];
    return known.contains(method) ? 'workspace.work_tab.method_$method'.tr() : method;
  }
}

/// Huy hiệu trạng thái bấm được; "Đã huỷ" không có ở đây (huỷ đi qua "Huỷ dự án").
class _StatusPicker extends StatefulWidget {
  final String status;
  final Future<void> Function(String status) onChange;

  const _StatusPicker({required this.status, required this.onChange});

  @override
  State<_StatusPicker> createState() => _StatusPickerState();
}

class _StatusPickerState extends State<_StatusPicker> {
  bool _saving = false;

  Future<void> _pick(String next) async {
    if (next == widget.status) return;
    setState(() => _saving = true);
    try {
      await widget.onChange(next);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = projectStatusTone(widget.status);
    return PopupMenuButton<String>(
      enabled: !_saving,
      tooltip: 'workspace.work_tab.change_project_status'.tr(),
      onSelected: _pick,
      itemBuilder: (ctx) => [
        for (final s in kProjectStatuses.where((s) => s != 'cancelled'))
          PopupMenuItem(
            value: s,
            child: Row(
              children: [
                ToneBadge(label: projectStatusLabel(s), tone: projectStatusTone(s), caps: true),
                const Spacer(),
                if (s == widget.status) const Icon(LucideIcons.check, size: 16, color: WebPalette.neutral900),
              ],
            ),
          ),
      ],
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 2, 4, 2),
        decoration: BoxDecoration(color: tone.bg, borderRadius: BorderRadius.circular(999)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(projectStatusLabel(widget.status).toUpperCase(),
                style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: tone.fg)),
            Icon(LucideIcons.chevronDown, size: 14, color: tone.fg),
          ],
        ),
      ),
    );
  }
}

/// Banner dự án lưu trữ (web projects-view.tsx archivedBanner) kèm nút "Mở lưu trữ".
class ProjectArchivedBanner extends StatelessWidget {
  final bool canUnarchive;
  final VoidCallback? onUnarchive;

  const ProjectArchivedBanner({super.key, required this.canUnarchive, this.onUnarchive});

  @override
  Widget build(BuildContext context) {
    final hint = canUnarchive
        ? 'workspace.project_detail.archived_hint_can_unarchive'.tr()
        : 'workspace.project_detail.archived_hint_no_permission'.tr();
    return Container(
      width: double.infinity,
      color: WebPalette.primary50,
      padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
      child: Row(
        children: [
          Expanded(
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                  text: 'workspace.project_detail.archived_banner'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
                TextSpan(text: ' $hint'),
              ]),
              style: const TextStyle(fontSize: 11.5, color: WebPalette.warning800X92400e),
            ),
          ),
          if (canUnarchive && onUnarchive != null)
            TextButton.icon(
              onPressed: onUnarchive,
              icon: const Icon(LucideIcons.archiveRestore, size: 15),
              label: Text('workspace.work_tab.unarchive'.tr(), style: const TextStyle(fontSize: 12)),
            ),
        ],
      ),
    );
  }
}
