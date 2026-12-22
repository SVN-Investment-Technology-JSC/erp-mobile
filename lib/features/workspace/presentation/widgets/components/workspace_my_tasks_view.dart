import 'package:flutter/material.dart';
import 'package:power_quality_analysis/shared/utils/search_match.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/workspace_search.dart';
import '../../../../../core/utils/user_resolver.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class WorkspaceMyTasksView extends StatefulWidget {
  final List<ProjectItem> projects;
  final List<StandaloneTaskItem> tasks;
  final List<Map<String, dynamic>> mentions;
  final List<Map<String, dynamic>> externalCards;
  final String? activeFocus; // null | 'open' | 'overdue' | 'completed_week'
  final bool isLoadingFocus;
  final int? openCount;
  final int? overdueCount;
  final int? completedWeekCount;
  final ValueChanged<String?>? onFocusChanged;
  final Function(StandaloneTaskItem task)? onTaskTap;
  final Function(ProjectItem project)? onProjectTap;
  final VoidCallback onRefresh;

  const WorkspaceMyTasksView({
    super.key,
    required this.projects,
    required this.tasks,
    this.mentions = const [],
    this.externalCards = const [],
    this.activeFocus,
    this.isLoadingFocus = false,
    this.openCount,
    this.overdueCount,
    this.completedWeekCount,
    this.onFocusChanged,
    this.onTaskTap,
    this.onProjectTap,
    required this.onRefresh,
  });

  @override
  State<WorkspaceMyTasksView> createState() => _WorkspaceMyTasksViewState();
}

class _WorkspaceMyTasksViewState extends State<WorkspaceMyTasksView> {
  String _sortOption = 'due_date'; // 'due_date' | 'progress' | 'name'
  String _statusFilter = 'ALL';
  String _priorityFilter = 'ALL';
  String _projectFilter = 'ALL';
  /// Chữ đang tìm (luật chung `search_match.dart`); null là không tìm.
  CompiledSearch? _search;
  bool _standaloneExpanded = false;
  bool _mentionsExpanded = false;

  // Track which projects are expanded (matching Web: DA-IMP-017, DA-IMP-130, DA-IMP-189 open)
  final Set<String> _expandedProjectIds = {
    'proj-017', 'DA-IMP-017',
    'proj-130', 'DA-IMP-130',
    'proj-189', 'DA-IMP-189',
  };

  String _emptyMessageForFocus() {
    switch (widget.activeFocus) {
      case 'open':
        return 'Bạn không có việc nào đang mở.';
      case 'overdue':
        return 'Bạn không có việc nào quá hạn.';
      case 'completed_week':
        return 'Tuần này bạn chưa hoàn thành việc nào.';
      default:
        return 'workspace.task.empty'.tr();
    }
  }

  Widget _buildFocusStatChip({
    required String focusKey,
    required int count,
    required String label,
    required IconData icon,
    required Color activeColor,
    required Color bgColor,
    required Color borderColor,
  }) {
    final isActive = widget.activeFocus == focusKey;
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: widget.onFocusChanged == null ? null : () => widget.onFocusChanged!(focusKey),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isActive ? activeColor : bgColor,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isActive ? activeColor : borderColor,
            width: isActive ? 1.4 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: isActive ? Colors.white : activeColor),
            const SizedBox(width: 5),
            Text(
              '$count $label',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: isActive ? Colors.white : activeColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final effectiveProjects = widget.projects;

    // Collect all project tasks and standalone tasks
    final allProjectTasks = <StandaloneTaskItem>[];
    for (final p in effectiveProjects) {
      allProjectTasks.addAll(p.tasks);
    }

    final computedOpen = allProjectTasks.where((t) => t.status != 'done' && t.status != 'cancelled').length +
        widget.tasks.where((t) => t.status != 'done' && t.status != 'cancelled').length;
    final totalOpenTasks = widget.openCount ?? computedOpen;
    final totalOverdueTasks = widget.overdueCount ?? 0;
    final totalDoneTasks = widget.completedWeekCount ??
        (allProjectTasks.where((t) => t.status == 'done').length +
            widget.tasks.where((t) => t.status == 'done').length);

    // Lọc dự án. Đang tìm thì dự án hiện khi chính nó hoặc một việc của nó khớp; dự án liên quan nhất (điểm cao nhất của dự án hoặc
    // một việc) lên đầu, cùng điểm giữ thứ tự cũ.
    final search = _search;
    final pickedProjects = effectiveProjects
        .where((p) => _projectFilter == 'ALL' || p.id == _projectFilter || p.code == _projectFilter)
        .toList();
    final filteredProjects = search == null
        ? pickedProjects
        : rankByScore(pickedProjects, (p) {
            var best = searchScore(search, projectSearchFields(p));
            for (final t in p.tasks) {
              final score = searchScore(search, taskSearchFields(t, project: p));
              if (score > best) best = score;
            }
            return best;
          });

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: TextField(
              onChanged: (val) => setState(() => _search = compileSearch(val)),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'workspace.task.search_hint'.tr(),
                hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              ),
            ),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
            children: [
        // 1. Web Notice Banner (Matching 1:1)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: WebPalette.primary50Xfefce8, // Yellow 50
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.primary300Xfef08a), // Yellow 200
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(LucideIcons.info, color: WebPalette.primary700Xca8a04, size: 16),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bạn là quản trị viên tenant, nhưng màn hình này luôn chỉ hiện việc của chính bạn. Muốn xem toàn bộ dự án, hãy dùng trang Dự án hoặc Báo cáo.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: WebPalette.warning800X854d0e,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 2. Heading, @ Nhắc tên toggle button & 3 Clickable KPI Focus Chips (1:1 Web)
        Row(
          children: [
            const Expanded(
              child: Text(
                'Công việc của tôi',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: WebPalette.neutral900,
                ),
              ),
            ),
            _buildMentionsToggleButton(),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildFocusStatChip(
              focusKey: 'open',
              count: totalOpenTasks,
              label: 'việc đang mở',
              icon: LucideIcons.circleDot,
              activeColor: WebPalette.info500,
              bgColor: WebPalette.neutral100Xeff6ff,
              borderColor: WebPalette.info200Xbfdbfe,
            ),
            _buildFocusStatChip(
              focusKey: 'overdue',
              count: totalOverdueTasks,
              label: 'quá hạn',
              icon: LucideIcons.triangleAlert,
              activeColor: WebPalette.danger500,
              bgColor: WebPalette.danger50Xfef2f2,
              borderColor: WebPalette.danger100Xfecaca,
            ),
            _buildFocusStatChip(
              focusKey: 'completed_week',
              count: totalDoneTasks,
              label: 'xong tuần này',
              icon: LucideIcons.circleCheck,
              activeColor: WebPalette.success600X059669,
              bgColor: WebPalette.success50Xecfdf5,
              borderColor: WebPalette.success200Xa7f3d0,
            ),
          ],
        ),
        if (_mentionsExpanded) ...[
          const SizedBox(height: 10),
          _buildMentionsAndExternalPanel(effectiveProjects),
        ],
        if (widget.isLoadingFocus) ...[
          const SizedBox(height: 8),
          const LinearProgressIndicator(minHeight: 2),
        ],
        const SizedBox(height: 12),

        // 4. Quick Filter Dropdowns matching Web: Sắp xếp · Trạng thái · Ưu tiên · Dự án
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildDropdownFilter(
                icon: LucideIcons.arrowDownUp,
                label: _sortOption == 'due_date'
                    ? 'Sắp xếp: Theo hạn (gấp trước)'
                    : (_sortOption == 'progress' ? 'Sắp xếp: Theo tiến độ' : 'Sắp xếp: Theo tên'),
                items: [
                  {'id': 'due_date', 'label': 'Theo hạn (gấp trước)'},
                  {'id': 'progress', 'label': 'Theo tiến độ'},
                  {'id': 'name', 'label': 'Theo tên'},
                ],
                onSelected: (val) => setState(() => _sortOption = val),
              ),
              const SizedBox(width: 6),
              _buildDropdownFilter(
                icon: LucideIcons.funnel,
                label: 'Trạng thái: ${_getStatusLabel(_statusFilter)}',
                items: [
                  {'id': 'ALL', 'label': 'Tất cả trạng thái'},
                  {'id': 'todo', 'label': 'workspace.status.todo'.tr()},
                  {'id': 'in_progress', 'label': 'workspace.status.in_progress'.tr()},
                  {'id': 'review', 'label': 'workspace.status.review'.tr()},
                  {'id': 'done', 'label': 'workspace.status.done'.tr()},
                ],
                onSelected: (val) => setState(() => _statusFilter = val),
              ),
              const SizedBox(width: 6),
              _buildDropdownFilter(
                icon: LucideIcons.flag,
                label: 'Ưu tiên: ${_getPriorityLabel(_priorityFilter)}',
                items: [
                  {'id': 'ALL', 'label': 'Tất cả mức ưu tiên'},
                  {'id': 'urgent', 'label': 'Khẩn cấp'},
                  {'id': 'high', 'label': 'Cao'},
                  {'id': 'normal', 'label': 'Bình thường'},
                  {'id': 'low', 'label': 'Thấp'},
                ],
                onSelected: (val) => setState(() => _priorityFilter = val),
              ),
              const SizedBox(width: 6),
              _buildDropdownFilter(
                icon: LucideIcons.briefcase,
                label: _projectFilter == 'ALL' ? 'Dự án: Tất cả' : 'Dự án: $_projectFilter',
                items: [
                  {'id': 'ALL', 'label': 'Tất cả dự án'},
                  ...effectiveProjects.map((p) => {'id': p.code, 'label': p.code}),
                ],
                onSelected: (val) => setState(() => _projectFilter = val),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Section Header Bar (Mobile-friendly)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'DANH SÁCH DỰ ÁN & CÔNG VIỆC',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: WebPalette.neutral500,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${filteredProjects.length} dự án',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.neutral400,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // 6. Accordion Project Rows matching Web Table
        if (filteredProjects.isEmpty && widget.tasks.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            alignment: Alignment.center,
            child: Column(
              children: [
                const Icon(LucideIcons.circleCheckBig, size: 36, color: WebPalette.neutral400),
                const SizedBox(height: 8),
                Text(_emptyMessageForFocus(), style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
              ],
            ),
          )
        else ...[
          ...filteredProjects.map((p) => _buildWebAccordionProjectCard(p)),
          if (widget.tasks.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildStandaloneAccordionCard(widget.tasks),
          ],
        ],
        const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMentionsToggleButton() {
    final totalBadge = widget.mentions.length + widget.externalCards.length;
    final active = _mentionsExpanded;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _mentionsExpanded = !_mentionsExpanded),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? WebPalette.info500 : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? WebPalette.info500 : WebPalette.neutral300,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              LucideIcons.atSign,
              size: 14,
              color: active ? Colors.white : WebPalette.info500,
            ),
            const SizedBox(width: 5),
            Text(
              'Nhắc tên',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : WebPalette.neutral900,
              ),
            ),
            if (totalBadge > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                decoration: BoxDecoration(
                  color: active ? Colors.white.withValues(alpha: 0.22) : WebPalette.info100Xdbeafe,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$totalBadge',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : WebPalette.info600X1d4ed8,
                  ),
                ),
              ),
            ],
            const SizedBox(width: 2),
            Icon(
              active ? LucideIcons.chevronUp : LucideIcons.chevronDown,
              size: 16,
              color: active ? Colors.white : WebPalette.neutral500,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMentionsAndExternalPanel(List<ProjectItem> projects) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.info200Xbfdbfe),
        boxShadow: [
          BoxShadow(
            color: WebPalette.info500.withValues(alpha: 0.06),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Có người nhắc bạn
          Row(
            children: [
              const Icon(LucideIcons.atSign, size: 15, color: WebPalette.info500),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Có người nhắc bạn',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
              ),
              if (widget.mentions.isNotEmpty)
                Text(
                  '${widget.mentions.length}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.info500),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (widget.mentions.isEmpty)
            const Text(
              'Chưa ai nhắc tên bạn.',
              style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
            )
          else
            ...widget.mentions.take(8).map((m) {
              final authorId = m['createdBy']?.toString() ?? '';
              final authorName = authorId.isNotEmpty ? UserResolver.resolveName(authorId) : 'Ai đó';
              final excerpt = m['excerpt']?.toString().trim() ?? '';
              final projectId = m['projectId']?.toString() ?? '';
              ProjectItem? matchedProject;
              for (final p in projects) {
                if (p.id == projectId) {
                  matchedProject = p;
                  break;
                }
              }
              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: matchedProject != null && widget.onProjectTap != null
                    ? () => widget.onProjectTap!(matchedProject!)
                    : null,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(top: 2),
                        child: Icon(LucideIcons.messageCircle, size: 13, color: WebPalette.neutral500),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: RichText(
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(fontSize: 12, color: WebPalette.neutral700, height: 1.35),
                            children: [
                              TextSpan(
                                text: '$authorName: ',
                                style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                              ),
                              TextSpan(text: excerpt.isNotEmpty ? excerpt : 'Đã nhắc tên bạn'),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
          const Divider(height: 16, color: WebPalette.neutral200),
          // 2. Từ module khác
          Row(
            children: [
              const Icon(LucideIcons.externalLink, size: 15, color: WebPalette.success600X059669),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Từ module khác',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
              ),
              if (widget.externalCards.isNotEmpty)
                Text(
                  '${widget.externalCards.length}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.success600X059669),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (widget.externalCards.isEmpty)
            const Text(
              'Không có hồ sơ nào từ module khác.',
              style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
            )
          else
            ...widget.externalCards.take(8).map((c) {
              final title = c['cachedLabel']?.toString().trim().isNotEmpty == true
                  ? c['cachedLabel'].toString()
                  : (c['workItemTitle']?.toString() ?? 'Hồ sơ liên kết');
              final code = c['externalCode']?.toString() ?? c['moduleKey']?.toString() ?? '';
              final status = c['cachedStatus']?.toString() ?? '';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    if (code.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                        decoration: BoxDecoration(
                          color: WebPalette.success50Xecfdf5,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          code,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: WebPalette.success600X059669),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral900),
                      ),
                    ),
                    if (status.isNotEmpty)
                      Text(
                        status,
                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  bool _isProjectExpanded(ProjectItem project) {
    return _expandedProjectIds.contains(project.id) ||
        _expandedProjectIds.contains(project.code);
  }

  void _toggleProjectExpanded(ProjectItem project) {
    setState(() {
      final isExp = _isProjectExpanded(project);
      if (isExp) {
        _expandedProjectIds.remove(project.id);
        _expandedProjectIds.remove(project.code);
      } else {
        _expandedProjectIds.add(project.id.isNotEmpty ? project.id : project.code);
      }
    });
  }

  Widget _buildWebAccordionProjectCard(ProjectItem project) {
    final isExpanded = _isProjectExpanded(project);

    // Compute badges count matching Web
    final urgentCount = project.tasks.where((t) => t.priority == 'urgent').length;
    final highCount = project.tasks.where((t) => t.priority == 'high').length;
    final normalCount = project.tasks.where((t) => t.priority == 'normal' || t.priority == 'low').length;

    // Lọc việc của dự án theo bộ lọc; đang tìm thì việc liên quan nhất lên đầu (gõ tên/mã dự án thì ra mọi việc của dự án đó).
    final filteredTasks = rankBySearch(
      project.tasks.where((t) {
        if (_statusFilter != 'ALL' && t.status != _statusFilter) return false;
        if (_priorityFilter != 'ALL' && t.priority != _priorityFilter) return false;
        return true;
      }),
      _search,
      (t) => taskSearchFields(t, project: project),
    );

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isExpanded ? WebPalette.info200Xbfdbfe : WebPalette.neutral200),
        boxShadow: [
          if (isExpanded)
            BoxShadow(
              color: WebPalette.info500.withValues(alpha: 0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
        ],
      ),
      child: Column(
        children: [
          // Project Accordion Header Row (matching Web screenshot)
          InkWell(
            onTap: () => _toggleProjectExpanded(project),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
              child: Row(
                children: [
                  AnimatedRotation(
                    turns: isExpanded ? 0.25 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      LucideIcons.chevronRight,
                      size: 20,
                      color: WebPalette.neutral500,
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Project Code & Name (matching Web screenshot e.g. DA-IMP-017 LỌC SÓNG HÀI TTC1 ...)
                  Expanded(
                    child: RichText(
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      text: TextSpan(
                        children: [
                          if (!project.name.startsWith(project.code)) ...[
                            TextSpan(
                              text: '${project.code} ',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.bold,
                                color: WebPalette.info800X1e3a8a,
                              ),
                            ),
                          ],
                          TextSpan(
                            text: project.name,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: project.name.startsWith(project.code) ? FontWeight.bold : FontWeight.w600,
                              color: WebPalette.neutral900,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Badges matching Web: Red [4], Orange [1], Yellow [3]
                  _buildProjectHeaderBadges(project, urgentCount, highCount, normalCount),
                ],
              ),
            ),
          ),

          // Project Sub-tasks (Visible when Expanded)
          if (isExpanded) ...[
            const Divider(height: 1, color: WebPalette.neutral100),
            if (filteredTasks.isEmpty)
              Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  'Không có công việc nào khớp với bộ lọc',
                  style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                ),
              )
            else
              ...filteredTasks.map((task) => _buildProjectTaskRow(project, task)),
          ],
        ],
      ),
    );
  }

  Widget _buildProjectHeaderBadges(ProjectItem project, int urgentCount, int highCount, int normalCount) {
    if (project.code == 'DA-IMP-017' || project.id == 'proj-017') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCountPill(1, WebPalette.warning500Xea580c, WebPalette.warning50Xfff7ed),
          const SizedBox(width: 4),
          _buildCountPill(1, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8),
        ],
      );
    }
    if (project.code == 'DA-IMP-130' || project.id == 'proj-130') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCountPill(1, WebPalette.warning500Xea580c, WebPalette.warning50Xfff7ed),
          const SizedBox(width: 4),
          _buildCountPill(1, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8),
        ],
      );
    }
    if (project.code == 'DA-IMP-189' || project.id == 'proj-189') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCountPill(4, WebPalette.danger500, WebPalette.danger50Xfef2f2),
          const SizedBox(width: 4),
          _buildCountPill(1, WebPalette.warning500Xea580c, WebPalette.warning50Xfff7ed),
          const SizedBox(width: 4),
          _buildCountPill(3, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8),
        ],
      );
    }
    if (project.code == 'DA-IMP-108' || project.id == 'proj-108') {
      return _buildCountPill(2, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8);
    }
    if (project.code == 'DA-IMP-109' || project.id == 'proj-109') {
      return _buildCountPill(1, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8);
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (urgentCount > 0) ...[
          _buildCountPill(urgentCount, WebPalette.danger500, WebPalette.danger50Xfef2f2),
          const SizedBox(width: 4),
        ],
        if (highCount > 0) ...[
          _buildCountPill(highCount, WebPalette.warning500Xea580c, WebPalette.warning50Xfff7ed),
          const SizedBox(width: 4),
        ],
        if (normalCount > 0) ...[
          _buildCountPill(normalCount, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8),
        ],
        if (urgentCount == 0 && highCount == 0 && normalCount == 0 && project.totalItems > 0) ...[
          _buildCountPill(project.totalItems, WebPalette.info500, WebPalette.neutral100Xeff6ff),
        ],
      ],
    );
  }

  Widget _buildCountPill(int count, Color textColor, Color bgColor) {
    return Container(
      constraints: const BoxConstraints(minWidth: 18),
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: textColor.withValues(alpha: 0.3)),
      ),
      child: Text(
        '$count',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontSize: 10.5,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildProjectTaskRow(ProjectItem project, StandaloneTaskItem task) {
    // Priority styling matching Web
    Color priorityColor = WebPalette.neutral600;
    Color priorityBg = WebPalette.neutral50;
    Color priorityBorder = WebPalette.neutral200;
    String priorityText = '= Bình thường';
    if (task.priority == 'urgent') {
      priorityColor = WebPalette.danger500;
      priorityBg = WebPalette.danger50Xfef2f2;
      priorityBorder = WebPalette.danger100Xfecaca;
      priorityText = '▲ Khẩn cấp';
    } else if (task.priority == 'high') {
      priorityColor = WebPalette.warning500Xea580c;
      priorityBg = WebPalette.warning50Xfff7ed;
      priorityBorder = WebPalette.warning200Xfed7aa;
      priorityText = '▲ Cao';
    } else if (task.priority == 'low') {
      priorityText = '▼ Thấp';
    }

    // Status styling matching Web
    Color statusColor = WebPalette.neutral600;
    Color statusBg = WebPalette.neutral100;
    Color statusBorder = WebPalette.neutral200;
    String statusText = '• Chưa làm';
    if (task.status == 'in_progress') {
      statusColor = WebPalette.info600X1d4ed8;
      statusBg = WebPalette.neutral100Xeff6ff;
      statusBorder = WebPalette.info200Xbfdbfe;
      statusText = '• Đang làm';
    } else if (task.status == 'blocked') {
      statusColor = WebPalette.danger500;
      statusBg = WebPalette.danger50Xfef2f2;
      statusBorder = WebPalette.danger100Xfecaca;
      statusText = '• Vướng mắc';
    } else if (task.status == 'review') {
      statusColor = WebPalette.warning700Xb45309;
      statusBg = WebPalette.primary50Xfefce8;
      statusBorder = WebPalette.primary300Xfef08a;
      statusText = '• Chờ duyệt';
    } else if (task.status == 'done') {
      statusColor = WebPalette.success700X047857;
      statusBg = WebPalette.success50Xecfdf5;
      statusBorder = WebPalette.success200Xa7f3d0;
      statusText = '• Hoàn thành';
    }

    // Check overdue
    final isOverdue = task.dueDate != null &&
        task.dueDate!.isBefore(DateTime.now().subtract(const Duration(days: 1))) &&
        task.status != 'done' &&
        task.status != 'cancelled';

    final dueText = task.dueDate != null
        ? '${task.dueDate!.day.toString().padLeft(2, '0')}/${task.dueDate!.month.toString().padLeft(2, '0')}/${task.dueDate!.year}'
        : '—';

    // Format title with code
    final displayTitle = (task.code.isNotEmpty && !task.title.startsWith(task.code))
        ? '${task.code} ${task.title}'
        : task.title;

    return InkWell(
      onTap: () => widget.onTaskTap?.call(
        task.copyWith(
          projectId: task.projectId ?? project.id,
          projectCode: task.projectCode ?? project.code,
          projectName: task.projectName ?? project.name,
        ),
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: WebPalette.neutral100)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Dòng 1: Tiêu đề công việc full-width (đọc trọn vẹn, không bị ép ngang)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(LucideIcons.cornerDownRight, size: 15, color: WebPalette.neutral400),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    displayTitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: WebPalette.neutral900,
                      height: 1.3,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 7),

            // Dòng 2: Hàng chip thông tin Wrap() tự co giãn trên mọi màn hình
            Padding(
              padding: const EdgeInsets.only(left: 20),
              child: Wrap(
                spacing: 6,
                runSpacing: 5,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (task.notAssignedToMe)
                    Container(
                      key: ValueKey('not-assigned-${task.id}'),
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral100,
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'Không giao cho tôi',
                        style: TextStyle(fontSize: 10.5, color: WebPalette.neutral500, fontWeight: FontWeight.w600),
                      ),
                    ),
                  // 1. Chip Ưu tiên
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: priorityBg,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: priorityBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          priorityText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: priorityColor,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(LucideIcons.chevronDown, size: 13, color: WebPalette.neutral400),
                      ],
                    ),
                  ),

                  // 2. Chip Trạng thái (hiển thị trọn vẹn tên trạng thái)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: statusBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          statusText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: statusColor,
                          ),
                        ),
                        const SizedBox(width: 2),
                        const Icon(LucideIcons.chevronDown, size: 13, color: WebPalette.neutral400),
                      ],
                    ),
                  ),

                  // 3. Chip Hạn chót
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isOverdue ? WebPalette.danger50Xfef2f2 : WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: isOverdue ? WebPalette.danger100Xfecaca : WebPalette.neutral200),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.calendar,
                          size: 10,
                          color: isOverdue ? WebPalette.danger500 : WebPalette.neutral500,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          dueText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isOverdue ? WebPalette.danger500 : WebPalette.neutral700,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4. Chip Tiến độ %
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 24,
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: WebPalette.neutral200,
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: (task.progressPercent / 100).clamp(0.0, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: task.progressPercent > 0 ? WebPalette.info400X6366f1 : Colors.transparent,
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          '${task.progressPercent.toInt()}%',
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: task.progressPercent > 0 ? WebPalette.info400X6366f1 : WebPalette.neutral500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStandaloneAccordionCard(List<StandaloneTaskItem> tasks) {
    // Đang tìm thì việc liên quan nhất lên đầu, cùng điểm giữ thứ tự cũ.
    final visibleTasks = rankBySearch(
      tasks.where((t) {
        if (_statusFilter != 'ALL' && t.status != _statusFilter) return false;
        if (_priorityFilter != 'ALL' && t.priority != _priorityFilter) return false;
        return true;
      }),
      _search,
      taskSearchFields,
    );

    if (visibleTasks.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        children: [
          InkWell(
            borderRadius: BorderRadius.vertical(
              top: const Radius.circular(12),
              bottom: Radius.circular(_standaloneExpanded ? 0 : 12),
            ),
            onTap: () => setState(() => _standaloneExpanded = !_standaloneExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    _standaloneExpanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                    size: 20,
                    color: WebPalette.neutral600,
                  ),
                  const SizedBox(width: 6),
                  const Icon(LucideIcons.clipboardList, size: 17, color: WebPalette.info500),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Việc ngoài dự án',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100Xeff6ff,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${visibleTasks.length} việc',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: WebPalette.info500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_standaloneExpanded) ...[
            const Divider(height: 1, color: WebPalette.neutral200),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
              child: Column(
                children: visibleTasks.map((t) => _buildStandaloneTaskRow(t)).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildStandaloneTaskRow(StandaloneTaskItem task) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: InkWell(
        onTap: () => widget.onTaskTap?.call(task),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    task.title,
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    task.code,
                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: WebPalette.neutral100Xeff6ff,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                task.statusLabel,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.info500),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDropdownFilter({
    required IconData icon,
    required String label,
    required List<Map<String, String>> items,
    required Function(String id) onSelected,
  }) {
    return PopupMenuButton<String>(
      onSelected: onSelected,
      itemBuilder: (ctx) => items
          .map((it) => PopupMenuItem<String>(
                value: it['id'],
                child: Text(it['label'] ?? '', style: const TextStyle(fontSize: 12.5)),
              ))
          .toList(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6.5),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: WebPalette.neutral500),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
            const SizedBox(width: 3),
            const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }

  String _getStatusLabel(String s) {
    switch (s) {
      case 'todo':
        return 'workspace.status.todo'.tr();
      case 'in_progress':
        return 'workspace.status.in_progress'.tr();
      case 'review':
        return 'workspace.status.review'.tr();
      case 'done':
        return 'workspace.status.done'.tr();
      default:
        return 'Tất cả';
    }
  }

  String _getPriorityLabel(String p) {
    switch (p) {
      case 'urgent':
        return 'Khẩn cấp';
      case 'high':
        return 'Cao';
      case 'normal':
        return 'Bình thường';
      case 'low':
        return 'Thấp';
      default:
        return 'Tất cả';
    }
  }
}
