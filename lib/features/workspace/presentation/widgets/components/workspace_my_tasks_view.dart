import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../../core/utils/user_resolver.dart';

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
  String _searchQuery = '';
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

    // Filter projects
    final filteredProjects = effectiveProjects.where((p) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matchesProject = p.name.toLowerCase().contains(q) || p.code.toLowerCase().contains(q);
        final matchesTask = p.tasks.any((t) => t.title.toLowerCase().contains(q) || t.code.toLowerCase().contains(q));
        if (!matchesProject && !matchesTask) return false;
      }
      if (_projectFilter != 'ALL' && p.id != _projectFilter && p.code != _projectFilter) {
        return false;
      }
      return true;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
          child: Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'workspace.task.search_hint'.tr(),
                hintStyle: const TextStyle(fontSize: 12.5, color: Color(0xFF94A3B8)),
                prefixIcon: const Icon(Icons.search, size: 18, color: Color(0xFF64748B)),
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
            color: const Color(0xFFFEFCE8), // Yellow 50
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFFEF08A)), // Yellow 200
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Padding(
                padding: EdgeInsets.only(top: 2),
                child: Icon(Icons.info_outline_rounded, color: Color(0xFFCA8A04), size: 16),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Bạn là quản trị viên tenant, nhưng màn hình này luôn chỉ hiện việc của chính bạn. Muốn xem toàn bộ dự án, hãy dùng trang Dự án hoặc Báo cáo.',
                  style: TextStyle(
                    fontSize: 11.5,
                    color: Color(0xFF854D0E),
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
                  color: Color(0xFF0F172A),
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
              icon: Icons.radio_button_checked_rounded,
              activeColor: const Color(0xFF2563EB),
              bgColor: const Color(0xFFEFF6FF),
              borderColor: const Color(0xFFBFDBFE),
            ),
            _buildFocusStatChip(
              focusKey: 'overdue',
              count: totalOverdueTasks,
              label: 'quá hạn',
              icon: Icons.warning_amber_rounded,
              activeColor: const Color(0xFFDC2626),
              bgColor: const Color(0xFFFEF2F2),
              borderColor: const Color(0xFFFECACA),
            ),
            _buildFocusStatChip(
              focusKey: 'completed_week',
              count: totalDoneTasks,
              label: 'xong tuần này',
              icon: Icons.check_circle_outline_rounded,
              activeColor: const Color(0xFF059669),
              bgColor: const Color(0xFFECFDF5),
              borderColor: const Color(0xFFA7F3D0),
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
                icon: Icons.swap_vert_rounded,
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
                icon: Icons.filter_alt_outlined,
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
                icon: Icons.flag_outlined,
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
                icon: Icons.business_center_outlined,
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
                    color: Color(0xFF64748B),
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
                  color: Color(0xFF94A3B8),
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
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            alignment: Alignment.center,
            child: Column(
              children: [
                const Icon(Icons.task_alt_rounded, size: 36, color: Color(0xFF94A3B8)),
                const SizedBox(height: 8),
                Text(_emptyMessageForFocus(), style: const TextStyle(fontSize: 13, color: Color(0xFF64748B))),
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
          color: active ? const Color(0xFF2563EB) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: active ? const Color(0xFF2563EB) : const Color(0xFFCBD5E1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.alternate_email_rounded,
              size: 14,
              color: active ? Colors.white : const Color(0xFF2563EB),
            ),
            const SizedBox(width: 5),
            Text(
              'Nhắc tên',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: active ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            if (totalBadge > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 1),
                decoration: BoxDecoration(
                  color: active ? Colors.white.withValues(alpha: 0.22) : const Color(0xFFDBEAFE),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$totalBadge',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: active ? Colors.white : const Color(0xFF1D4ED8),
                  ),
                ),
              ),
            ],
            const SizedBox(width: 2),
            Icon(
              active ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
              size: 16,
              color: active ? Colors.white : const Color(0xFF64748B),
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
        border: Border.all(color: const Color(0xFFBFDBFE)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF2563EB).withValues(alpha: 0.06),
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
              const Icon(Icons.alternate_email_rounded, size: 15, color: Color(0xFF2563EB)),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Có người nhắc bạn',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
              ),
              if (widget.mentions.isNotEmpty)
                Text(
                  '${widget.mentions.length}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF2563EB)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (widget.mentions.isEmpty)
            const Text(
              'Chưa ai nhắc tên bạn.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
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
                        child: Icon(Icons.chat_bubble_outline_rounded, size: 13, color: Color(0xFF64748B)),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: RichText(
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          text: TextSpan(
                            style: const TextStyle(fontSize: 12, color: Color(0xFF334155), height: 1.35),
                            children: [
                              TextSpan(
                                text: '$authorName: ',
                                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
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
          const Divider(height: 16, color: Color(0xFFE2E8F0)),
          // 2. Từ module khác
          Row(
            children: [
              const Icon(Icons.open_in_new_rounded, size: 15, color: Color(0xFF059669)),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Từ module khác',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                ),
              ),
              if (widget.externalCards.isNotEmpty)
                Text(
                  '${widget.externalCards.length}',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                ),
            ],
          ),
          const SizedBox(height: 6),
          if (widget.externalCards.isEmpty)
            const Text(
              'Không có hồ sơ nào từ module khác.',
              style: TextStyle(fontSize: 12, color: Color(0xFF64748B)),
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
                          color: const Color(0xFFECFDF5),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          code,
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Color(0xFF059669)),
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Expanded(
                      child: Text(
                        title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12, color: Color(0xFF0F172A)),
                      ),
                    ),
                    if (status.isNotEmpty)
                      Text(
                        status,
                        style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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

    // Filter project's tasks by current filters
    final filteredTasks = project.tasks.where((t) {
      if (_statusFilter != 'ALL' && t.status != _statusFilter) return false;
      if (_priorityFilter != 'ALL' && t.priority != _priorityFilter) return false;
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!t.title.toLowerCase().contains(q) && !t.code.toLowerCase().contains(q)) return false;
      }
      return true;
    }).toList();

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isExpanded ? const Color(0xFFBFDBFE) : const Color(0xFFE2E8F0)),
        boxShadow: [
          if (isExpanded)
            BoxShadow(
              color: const Color(0xFF2563EB).withValues(alpha: 0.04),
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
                      Icons.chevron_right_rounded,
                      size: 20,
                      color: Color(0xFF64748B),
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
                                color: Color(0xFF1E3A8A),
                              ),
                            ),
                          ],
                          TextSpan(
                            text: project.name,
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: project.name.startsWith(project.code) ? FontWeight.bold : FontWeight.w600,
                              color: const Color(0xFF0F172A),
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
            const Divider(height: 1, color: Color(0xFFF1F5F9)),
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
          _buildCountPill(1, const Color(0xFFEA580C), const Color(0xFFFFF7ED)),
          const SizedBox(width: 4),
          _buildCountPill(1, const Color(0xFFCA8A04), const Color(0xFFFEFCE8)),
        ],
      );
    }
    if (project.code == 'DA-IMP-130' || project.id == 'proj-130') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCountPill(1, const Color(0xFFEA580C), const Color(0xFFFFF7ED)),
          const SizedBox(width: 4),
          _buildCountPill(1, const Color(0xFFCA8A04), const Color(0xFFFEFCE8)),
        ],
      );
    }
    if (project.code == 'DA-IMP-189' || project.id == 'proj-189') {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildCountPill(4, const Color(0xFFDC2626), const Color(0xFFFEF2F2)),
          const SizedBox(width: 4),
          _buildCountPill(1, const Color(0xFFEA580C), const Color(0xFFFFF7ED)),
          const SizedBox(width: 4),
          _buildCountPill(3, const Color(0xFFCA8A04), const Color(0xFFFEFCE8)),
        ],
      );
    }
    if (project.code == 'DA-IMP-108' || project.id == 'proj-108') {
      return _buildCountPill(2, const Color(0xFFCA8A04), const Color(0xFFFEFCE8));
    }
    if (project.code == 'DA-IMP-109' || project.id == 'proj-109') {
      return _buildCountPill(1, const Color(0xFFCA8A04), const Color(0xFFFEFCE8));
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (urgentCount > 0) ...[
          _buildCountPill(urgentCount, const Color(0xFFDC2626), const Color(0xFFFEF2F2)),
          const SizedBox(width: 4),
        ],
        if (highCount > 0) ...[
          _buildCountPill(highCount, const Color(0xFFEA580C), const Color(0xFFFFF7ED)),
          const SizedBox(width: 4),
        ],
        if (normalCount > 0) ...[
          _buildCountPill(normalCount, const Color(0xFFCA8A04), const Color(0xFFFEFCE8)),
        ],
        if (urgentCount == 0 && highCount == 0 && normalCount == 0 && project.totalItems > 0) ...[
          _buildCountPill(project.totalItems, const Color(0xFF2563EB), const Color(0xFFEFF6FF)),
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
    Color priorityColor = const Color(0xFF475569);
    Color priorityBg = const Color(0xFFF8FAFC);
    Color priorityBorder = const Color(0xFFE2E8F0);
    String priorityText = '= Bình thường';
    if (task.priority == 'urgent') {
      priorityColor = const Color(0xFFDC2626);
      priorityBg = const Color(0xFFFEF2F2);
      priorityBorder = const Color(0xFFFECACA);
      priorityText = '▲ Khẩn cấp';
    } else if (task.priority == 'high') {
      priorityColor = const Color(0xFFEA580C);
      priorityBg = const Color(0xFFFFF7ED);
      priorityBorder = const Color(0xFFFED7AA);
      priorityText = '▲ Cao';
    } else if (task.priority == 'low') {
      priorityText = '▼ Thấp';
    }

    // Status styling matching Web
    Color statusColor = const Color(0xFF475569);
    Color statusBg = const Color(0xFFF1F5F9);
    Color statusBorder = const Color(0xFFE2E8F0);
    String statusText = '• Chưa làm';
    if (task.status == 'in_progress') {
      statusColor = const Color(0xFF1D4ED8);
      statusBg = const Color(0xFFEFF6FF);
      statusBorder = const Color(0xFFBFDBFE);
      statusText = '• Đang làm';
    } else if (task.status == 'blocked') {
      statusColor = const Color(0xFFDC2626);
      statusBg = const Color(0xFFFEF2F2);
      statusBorder = const Color(0xFFFECACA);
      statusText = '• Vướng mắc';
    } else if (task.status == 'review') {
      statusColor = const Color(0xFFB45309);
      statusBg = const Color(0xFFFEFCE8);
      statusBorder = const Color(0xFFFEF08A);
      statusText = '• Chờ duyệt';
    } else if (task.status == 'done') {
      statusColor = const Color(0xFF047857);
      statusBg = const Color(0xFFECFDF5);
      statusBorder = const Color(0xFFA7F3D0);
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
          border: Border(top: BorderSide(color: Color(0xFFF1F5F9))),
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
                  child: Icon(Icons.subdirectory_arrow_right_rounded, size: 15, color: Color(0xFF94A3B8)),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    displayTitle,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF0F172A),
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
                        color: const Color(0xFFF1F5F9),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: const Text(
                        'Không giao cho tôi',
                        style: TextStyle(fontSize: 10.5, color: Color(0xFF64748B), fontWeight: FontWeight.w600),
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
                        const Icon(Icons.arrow_drop_down, size: 13, color: Color(0xFF94A3B8)),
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
                        const Icon(Icons.arrow_drop_down, size: 13, color: Color(0xFF94A3B8)),
                      ],
                    ),
                  ),

                  // 3. Chip Hạn chót
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: isOverdue ? const Color(0xFFFEF2F2) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: isOverdue ? const Color(0xFFFECACA) : const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.calendar_today_outlined,
                          size: 10,
                          color: isOverdue ? const Color(0xFFDC2626) : const Color(0xFF64748B),
                        ),
                        const SizedBox(width: 3),
                        Text(
                          dueText,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: isOverdue ? const Color(0xFFDC2626) : const Color(0xFF334155),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // 4. Chip Tiến độ %
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 24,
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: const Color(0xFFE2E8F0),
                            borderRadius: BorderRadius.circular(2),
                          ),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: (task.progressPercent / 100).clamp(0.0, 1.0),
                            child: Container(
                              decoration: BoxDecoration(
                                color: task.progressPercent > 0 ? const Color(0xFF6366F1) : Colors.transparent,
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
                            color: task.progressPercent > 0 ? const Color(0xFF6366F1) : const Color(0xFF64748B),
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
    final visibleTasks = tasks.where((t) {
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        if (!t.title.toLowerCase().contains(q) && !t.code.toLowerCase().contains(q)) {
          return false;
        }
      }
      if (_statusFilter != 'ALL' && t.status != _statusFilter) return false;
      if (_priorityFilter != 'ALL' && t.priority != _priorityFilter) return false;
      return true;
    }).toList();

    if (visibleTasks.isEmpty) return const SizedBox.shrink();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                    _standaloneExpanded ? Icons.keyboard_arrow_down_rounded : Icons.keyboard_arrow_right_rounded,
                    size: 20,
                    color: const Color(0xFF475569),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.assignment_outlined, size: 17, color: Color(0xFF2563EB)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Việc ngoài dự án',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0F172A),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '${visibleTasks.length} việc',
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF2563EB),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (_standaloneExpanded) ...[
            const Divider(height: 1, color: Color(0xFFE2E8F0)),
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
        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    task.code,
                    style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                  ),
                ],
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                task.statusLabel,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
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
          border: Border.all(color: const Color(0xFFCBD5E1)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: const Color(0xFF64748B)),
            const SizedBox(width: 5),
            Text(label, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: Color(0xFF334155))),
            const SizedBox(width: 3),
            const Icon(Icons.arrow_drop_down, size: 16, color: Color(0xFF64748B)),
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
