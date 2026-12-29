import 'package:power_quality_analysis/shared/utils/search_match.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/workspace_models.dart';
import '../../../domain/project_involvement.dart';
import '../../../domain/project_tabs.dart';
import '../../../domain/workspace_search.dart';
import '../../controllers/workspace_controller.dart';
import '../sheets/project_tabs_sheet.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class WorkspaceProjectsTabView extends StatefulWidget {
  final WorkspaceController controller;
  final ValueChanged<ProjectItem> onProjectTap;

  const WorkspaceProjectsTabView({
    super.key,
    required this.controller,
    required this.onProjectTap,
  });

  @override
  State<WorkspaceProjectsTabView> createState() => _WorkspaceProjectsTabViewState();
}

class _WorkspaceProjectsTabViewState extends State<WorkspaceProjectsTabView> {
  // Track expanded project groups
  final Set<String> _expandedGroups = {};
  bool _initializedExpansion = false;
  /// Tab đang xem ở lần dựng trước: đổi tab thì mở lại mọi nhóm của tab mới.
  String? _lastTabId;
  final GlobalKey _activeTabKey = GlobalKey();
  late final TextEditingController _searchCtrl;

  @override
  void initState() {
    super.initState();
    _searchCtrl = TextEditingController(text: widget.controller.projectSearch);
    _lastTabId = widget.controller.activeProjectTab.id;
  }

  @override
  void didUpdateWidget(covariant WorkspaceProjectsTabView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller.projectSearch != _searchCtrl.text) {
      _searchCtrl.text = widget.controller.projectSearch;
    }
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final allProjects = controller.projects;

    // Tab Danh sách dự án (cấu hình của người dùng trên server, như web): lọc theo vai trò, trạng thái, điều kiện của tab.
    final activeTab = controller.activeProjectTab;
    if (activeTab.id != _lastTabId) {
      _lastTabId = activeTab.id;
      _expandedGroups.clear();
      _initializedExpansion = false;
      // Tab vừa chọn (kể cả tab vừa thêm từ Tuỳ chỉnh tab) nằm trong khung nhìn của thanh tab.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _activeTabKey.currentContext;
        if (ctx != null && ctx.mounted) Scrollable.ensureVisible(ctx, alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd);
      });
    }
    final viewer = controller.projectTabViewer.memoized();
    final barTabs = controller.visibleProjectTabs;
    // Chưa tải dự án lưu trữ thì tab chỉ theo trạng thái lấy tổng của máy chủ, tab khác cần lưu trữ chưa có số.
    final tabCounts = controller.projectTabCounts(barTabs);
    final inTab = allProjects.where((p) => matchesProjectTab(p, activeTab, viewer)).toList();

    // Lọc dự án. Ô tìm theo luật chung (khớp đầu từ, gõ có dấu thì so dấu, mã khớp mọi đoạn); điểm liên quan để xếp kết quả.
    final search = compileSearch(controller.projectSearch);
    final searchRank = Map<ProjectItem, int>.identity();
    final filtered = inTab.where((p) {
      if (search != null) {
        final score = searchScore(search, projectSearchFields(p));
        if (score == 0) return false;
        searchRank[p] = score;
      }
      if (controller.projectStatusFilter != 'ALL' && p.status != controller.projectStatusFilter) {
        return false;
      }
      if (controller.projectRoleFilter != 'any' && !controller.matchesProjectRoleFilter(p)) {
        return false;
      }
      if (controller.projectGroupFilter != 'ALL') {
        final groupName = p.projectType != null && p.projectType!.trim().isNotEmpty
            ? p.projectType!.trim()
            : 'Chưa phân loại';
        if (groupName != controller.projectGroupFilter) {
          return false;
        }
      }
      return true;
    }).toList();

    // Sắp dự án: đang tìm thì dự án liên quan nhất lên đầu, cùng điểm thì theo mã/tên như cũ.
    int compareProjects(ProjectItem a, ProjectItem b) {
      if (search != null) {
        final byRank = (searchRank[b] ?? 0) - (searchRank[a] ?? 0);
        if (byRank != 0) return byRank;
      }
      if (controller.projectSort == 'code') {
        return a.code.compareTo(b.code);
      }
      return a.name.compareTo(b.name);
    }

    filtered.sort(compareProjects);

    // Group projects by Nhóm (projectType)
    final Map<String, List<ProjectItem>> groupedProjects = {};
    for (final p in filtered) {
      final group = p.projectType != null && p.projectType!.trim().isNotEmpty
          ? p.projectType!.trim()
          : 'Chưa phân loại';
      groupedProjects.putIfAbsent(group, () => []).add(p);
    }

    // Sort groups alphabetically matching Web (Bán hàng ngoài EVN -> Bán hàng trong EVN -> Dịch vụ Thí nghiệm...)
    final sortedGroupKeys = groupedProjects.keys.toList()..sort();
    for (final k in sortedGroupKeys) {
      groupedProjects[k]!.sort(compareProjects);
    }

    // Default open all groups on first load
    if (!_initializedExpansion && sortedGroupKeys.isNotEmpty) {
      _expandedGroups.addAll(sortedGroupKeys);
      _initializedExpansion = true;
    }

    // Số liệu của tab đang xem.
    final totalProjects = inTab.length;
    final runningProjects = inTab.where((p) => p.status == 'active' || p.status == 'deploying').length;
    final completedProjects = inTab.where((p) => p.status == 'completed' || p.status == 'done').length;

    // Extract unique groups and count projects per group for filter
    final availableGroups = <String>{};
    final Map<String, int> groupProjectCounts = {};
    for (final p in inTab) {
      final g = p.projectType != null && p.projectType!.trim().isNotEmpty
          ? p.projectType!.trim()
          : 'Chưa phân loại';
      availableGroups.add(g);
      groupProjectCounts[g] = (groupProjectCounts[g] ?? 0) + 1;
    }
    final sortedGroups = availableGroups.toList()..sort();

    final isArchived = activeTab.status == 'archived';
    final tabReady = controller.activeProjectTabReady;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
          child: Column(
            children: [
              // 1. Top Sub-Tabs: [Dự án] • [Khách hàng] (Matching Web). Chữ to / màn hẹp: xuống dòng thay vì tràn.
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _buildSubTab(
                    label: 'Dự án',
                    isSelected: true,
                    onTap: () {},
                  ),
                  _buildSubTab(
                    label: 'Khách hàng',
                    isSelected: false,
                    onTap: () => controller.setTab(3),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // 2. Thanh tab Dự án (tab đang bật theo cấu hình của người dùng, như web) và số liệu của tab đang xem.
              Row(
                children: [
                  Expanded(
                    child: _buildProjectTabStrip(
                      tabs: barTabs,
                      activeId: activeTab.id,
                      counts: tabCounts,
                      onSelect: controller.setProjectTab,
                    ),
                  ),
                  const SizedBox(width: 6),
                  // Tuỳ chỉnh tab: thêm (ghim ngay), ghim / bỏ ghim, đổi tên, xoá, sắp thứ tự; lưu cùng khoá với web.
                  SizedBox.square(
                    dimension: scaledExtent(context, 34),
                    child: IconButton.outlined(
                      key: const Key('project-tabs-customize'),
                      tooltip: 'Tuỳ chỉnh tab',
                      padding: EdgeInsets.zero,
                      style: IconButton.styleFrom(
                        side: const BorderSide(color: WebPalette.neutral200),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                      icon: const Icon(LucideIcons.slidersHorizontal, size: 16, color: WebPalette.neutral700),
                      onPressed: () => showProjectTabsSheet(
                        context,
                        tabs: controller.projectTabs,
                        counts: controller.projectTabCounts(controller.projectTabs),
                        onSave: controller.saveProjectTabs,
                        loadOptions: controller.loadTabConditionOptions,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerRight,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '$totalProjects dự án',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Đang chạy $runningProjects',
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.success600X059669),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Hoàn thành $completedProjects',
                        style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),

              // 3. Search Bar
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: controller.setProjectSearch,
                  style: const TextStyle(fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Tìm dự án hoặc mã số...',
                    hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                    prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                    suffixIcon: controller.projectSearch.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
                            onPressed: () {
                              _searchCtrl.clear();
                              controller.setProjectSearch('');
                            },
                          )
                        : null,
                    border: InputBorder.none,
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 2, 14, 12),
            children: [

        // 4. Quick Filters Matching Web: Sắp xếp · Trạng thái · Nhóm
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              // Sắp xếp
              _buildDropdownFilter(
                icon: LucideIcons.arrowDownUp,
                label: controller.projectSort == 'name'
                    ? 'Sắp xếp: Theo tên'
                    : 'Sắp xếp: Theo mã',
                items: [
                  {'id': 'name', 'label': 'Theo tên'},
                  {'id': 'code', 'label': 'Theo mã'},
                ],
                onSelected: controller.setProjectSort,
              ),
              const SizedBox(width: 6),

              // Trạng thái
              _buildDropdownFilter(
                icon: LucideIcons.funnel,
                label: 'Trạng thái: ${_getStatusLabel(controller.projectStatusFilter)}',
                items: [
                  {'id': 'ALL', 'label': 'Tất cả trạng thái'},
                  {'id': 'active', 'label': 'Đang triển khai / Đang chạy'},
                  {'id': 'completed', 'label': 'Hoàn thành'},
                  {'id': 'draft', 'label': 'Khởi tạo'},
                  {'id': 'planning', 'label': 'Đang lập kế hoạch'},
                  {'id': 'on_hold', 'label': 'Tạm dừng'},
                  {'id': 'cancelled', 'label': 'Đã huỷ'},
                ],
                onSelected: controller.setProjectStatusFilter,
              ),
              const SizedBox(width: 6),

              // Vai trò của người xem (web: tab "Bạn quản trị", "Bạn thực hiện"...)
              _buildDropdownFilter(
                icon: LucideIcons.idCard,
                label: 'Vai trò: ${_roleLabel(controller.projectRoleFilter)}',
                items: [
                  for (final role in kProjectRoleFilters)
                    {
                      'id': role,
                      'label': () {
                        final count = role == 'any' ? null : controller.projectRoleCount(role);
                        return count == null ? _roleLabel(role) : '${_roleLabel(role)} ($count)';
                      }(),
                    },
                ],
                onSelected: controller.setProjectRoleFilter,
              ),
              const SizedBox(width: 6),

              // Nhóm (Scrollable & Searchable Bottom Sheet)
              InkWell(
                onTap: () => _showGroupFilterSheet(
                  context: context,
                  currentGroup: controller.projectGroupFilter,
                  groups: sortedGroups,
                  groupCounts: groupProjectCounts,
                  onSelected: controller.setProjectGroupFilter,
                ),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
                  decoration: BoxDecoration(
                    color: controller.projectGroupFilter != 'ALL'
                        ? WebPalette.neutral100Xeff6ff
                        : Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: controller.projectGroupFilter != 'ALL'
                          ? WebPalette.info400X3b82f6
                          : WebPalette.neutral300,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.folder,
                        size: 13,
                        color: controller.projectGroupFilter != 'ALL'
                            ? WebPalette.info600X1d4ed8
                            : WebPalette.neutral500,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        controller.projectGroupFilter == 'ALL'
                            ? 'Nhóm: Tất cả'
                            : 'Nhóm: ${controller.projectGroupFilter}',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: controller.projectGroupFilter != 'ALL'
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: controller.projectGroupFilter != 'ALL'
                              ? WebPalette.info600X1d4ed8
                              : WebPalette.neutral700,
                        ),
                      ),
                      const SizedBox(width: 3),
                      Icon(
                        LucideIcons.chevronDown,
                        size: 14,
                        color: controller.projectGroupFilter != 'ALL'
                            ? WebPalette.info600X1d4ed8
                            : WebPalette.neutral500,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 5. Accordion Project Groups matching Web Table 1:1
        if (groupedProjects.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 40),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              children: [
                const Icon(LucideIcons.folderX, size: 40, color: WebPalette.neutral400),
                const SizedBox(height: 8),
                Text(
                  !tabReady
                      ? 'Đang tải dữ liệu của tab…'
                      : isArchived
                          ? 'Không có dự án lưu trữ nào khớp với bộ lọc'
                          : 'workspace.project.empty'.tr(),
                  style: const TextStyle(color: WebPalette.neutral500, fontSize: 13),
                ),
              ],
            ),
          )
        else
          ...sortedGroupKeys.map((groupName) {
            final projectsInGroup = groupedProjects[groupName] ?? [];
            return _buildGroupAccordionCard(groupName, projectsInGroup);
          }),
        const SizedBox(height: 24),
            ],
          ),
        ),
      ],
    );
  }

  // Sub Tab button (Dự án / Khách hàng)
  Widget _buildSubTab({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6.5),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.neutral900 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: isSelected ? WebPalette.neutral900 : WebPalette.neutral200),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.bold,
            color: isSelected ? Colors.white : WebPalette.neutral600,
          ),
        ),
      ),
    );
  }

  /// Thanh tab cuộn ngang: tên tab kèm số dự án (khi đã đếm được), tab đang xem nổi lên như nút chọn của web.
  Widget _buildProjectTabStrip({
    required List<ProjectTab> tabs,
    required String activeId,
    required Map<String, int> counts,
    required ValueChanged<String> onSelect,
  }) {
    return Container(
      key: const Key('project-tab-strip'),
      // Cỡ chữ lớn của máy thì thanh cao theo, không cắt chữ.
      height: scaledExtent(context, 34),
      decoration: BoxDecoration(
        color: WebPalette.neutral100,
        borderRadius: BorderRadius.circular(8),
      ),
      padding: const EdgeInsets.all(2.5),
      // Số tab ít (tối đa vài chục): dựng hết để tab nào cũng cuộn tới được.
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final tab in tabs)
              Semantics(
                selected: tab.id == activeId,
                button: true,
                child: KeyedSubtree(
                  key: tab.id == activeId ? _activeTabKey : null,
                  child: _buildSegmentButton(
                    key: ValueKey('project-tab-${tab.id}'),
                    label: counts[tab.id] == null ? tab.title : '${tab.title} ${counts[tab.id]}',
                    isActive: tab.id == activeId,
                    onTap: () => onSelect(tab.id),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // Nút một tab trên thanh tab Dự án.
  Widget _buildSegmentButton({
    Key? key,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Container(
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: isActive ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(6),
          boxShadow: isActive
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.05),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            color: isActive ? WebPalette.neutral900 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }

  // Group Accordion Card (Matching Web Groups: Bán hàng ngoài EVN, Dịch vụ bảo trì...)
  Widget _buildGroupAccordionCard(String groupName, List<ProjectItem> projects) {
    final isExpanded = _expandedGroups.contains(groupName);

    // Compute badges in group matching Web (red / orange / yellow)
    int urgentItems = 0;
    int openItems = 0;
    for (final p in projects) {
      urgentItems += p.overdueItems;
      openItems += (p.totalItems - p.closedItems);
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: isExpanded ? WebPalette.info200Xbfdbfe : WebPalette.neutral200),
        boxShadow: isExpanded
            ? [
                BoxShadow(
                  color: WebPalette.info500.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ]
            : null,
      ),
      child: Column(
        children: [
          // Group Header
          InkWell(
            onTap: () {
              setState(() {
                if (isExpanded) {
                  _expandedGroups.remove(groupName);
                } else {
                  _expandedGroups.add(groupName);
                }
              });
            },
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      groupName,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),

                  // Badges matching Web: Red [urgent], Orange [open], Yellow [total]
                  if (urgentItems > 0) ...[
                    _buildCountPill(urgentItems, WebPalette.danger500, WebPalette.danger50Xfef2f2),
                    const SizedBox(width: 4),
                  ],
                  if (openItems > 0) ...[
                    _buildCountPill(openItems, WebPalette.warning500Xea580c, WebPalette.warning50Xfff7ed),
                    const SizedBox(width: 4),
                  ],
                  _buildCountPill(projects.length, WebPalette.primary700Xca8a04, WebPalette.primary50Xfefce8),
                ],
              ),
            ),
          ),

          // Group Projects List (when expanded)
          if (isExpanded) ...[
            const Divider(height: 1, color: WebPalette.neutral100),
            ...projects.map((project) => _buildProjectRow(project)),
          ],
        ],
      ),
    );
  }

  // Project Row within Group
  Widget _buildProjectRow(ProjectItem project) {
    Color statusColor;
    Color statusBg;
    switch (project.status) {
      case 'active':
      case 'deploying':
      case 'in_progress':
        statusColor = WebPalette.info600X1d4ed8;
        statusBg = WebPalette.neutral100Xeff6ff;
        break;
      case 'paused':
      case 'blocked':
        statusColor = WebPalette.warning600Xd97706;
        statusBg = WebPalette.primary100Xfef3c7;
        break;
      case 'completed':
      case 'done':
        statusColor = WebPalette.success700X047857;
        statusBg = WebPalette.success100Xd1fae5;
        break;
      case 'cancelled':
        statusColor = WebPalette.neutral500;
        statusBg = WebPalette.neutral100;
        break;
      default:
        statusColor = WebPalette.neutral600;
        statusBg = WebPalette.neutral100;
        break;
    }

    return InkWell(
      onTap: () => widget.onProjectTap(project),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: WebPalette.neutral100)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Project Code & Status Badge & Progress
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100Xeff6ff,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: WebPalette.info200Xbfdbfe),
                  ),
                  child: Text(
                    project.code,
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
                  ),
                ),
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    project.statusLabel,
                    style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: statusColor),
                  ),
                ),
                const Spacer(),
                Text(
                  '${project.progressPercent.toStringAsFixed(0)}%',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                ),
                const SizedBox(width: 4),
                const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.neutral400),
              ],
            ),
            const SizedBox(height: 6),

            // Row 2: Full Project Name
            Text(
              project.name,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral900,
                height: 1.3,
              ),
            ),
            const SizedBox(height: 6),

            // Row 3: Customer + Tasks Closed / Overdue
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (project.customerName != null && project.customerName!.isNotEmpty)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.building2, size: 12, color: WebPalette.neutral500),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(
                          project.customerName!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                        ),
                      ),
                    ],
                  ),
                Text(
                  '${project.closedItems}/${project.totalItems} việc đã đóng',
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                ),
                if (project.overdueItems > 0)
                  Text(
                    '· ${project.overdueItems} quá hạn',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.danger500),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // Count badge pill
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
          fontSize: 10,
          fontWeight: FontWeight.bold,
          color: textColor,
        ),
      ),
    );
  }

  // Dropdown filter button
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
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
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
      case 'active':
        return 'Đang triển khai';
      case 'completed':
        return 'Hoàn thành';
      case 'draft':
        return 'Khởi tạo';
      case 'planning':
        return 'Đang lập kế hoạch';
      case 'on_hold':
        return 'Tạm dừng';
      case 'cancelled':
        return 'Đã huỷ';
      default:
        return 'Tất cả';
    }
  }

  /// Tên các vai trò như web `PROJECT_TAB_ROLE_LABELS`.
  String _roleLabel(String role) {
    switch (role) {
      case 'manage':
        return 'Bạn quản trị';
      case 'do':
        return 'Bạn thực hiện';
      case 'follow':
        return 'Bạn theo dõi';
      case 'dept':
        return 'Phòng ban bạn';
      case 'pending':
        return 'Chờ bạn thực hiện';
      default:
        return 'Mọi vai trò';
    }
  }

  // Modal Bottom Sheet: Searchable & Scrollable Project Groups
  void _showGroupFilterSheet({
    required BuildContext context,
    required String currentGroup,
    required List<String> groups,
    required Map<String, int> groupCounts,
    required ValueChanged<String> onSelected,
  }) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        String searchQuery = '';
        return StatefulBuilder(
          builder: (context, setSheetState) {
            final filteredGroups = groups.where((g) {
              if (searchQuery.trim().isEmpty) return true;
              return g.toLowerCase().contains(searchQuery.trim().toLowerCase());
            }).toList();

            return Container(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(context).size.height * 0.78,
              ),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Drag Indicator
                    const SizedBox(height: 10),
                    Center(
                      child: Container(
                        width: 38,
                        height: 4,
                        decoration: BoxDecoration(
                          color: WebPalette.neutral300,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Header: Title & Close Button
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.folder, size: 20, color: WebPalette.neutral900),
                          const SizedBox(width: 8),
                          const Text(
                            'Lọc theo Nhóm dự án',
                            style: TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: WebPalette.neutral900,
                            ),
                          ),
                          const Spacer(),
                          IconButton(
                            icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                            onPressed: () => Navigator.pop(ctx),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Search Input
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        height: scaledExtent(context, 42),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: TextField(
                          onChanged: (val) {
                            setSheetState(() {
                              searchQuery = val;
                            });
                          },
                          style: const TextStyle(fontSize: 13),
                          decoration: InputDecoration(
                            hintText: 'Tìm kiếm nhóm...',
                            hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                            prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                            suffixIcon: searchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral500),
                                    onPressed: () {
                                      setSheetState(() {
                                        searchQuery = '';
                                      });
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Divider(height: 1, color: WebPalette.neutral200),

                    // Scrollable List of Groups
                    Flexible(
                      child: ListView(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        children: [
                          // "Tất cả các nhóm" option
                          if (searchQuery.trim().isEmpty || 'tất cả các nhóm'.contains(searchQuery.toLowerCase()))
                            _buildGroupSheetItem(
                              label: 'Tất cả các nhóm',
                              count: null,
                              isSelected: currentGroup == 'ALL',
                              onTap: () {
                                onSelected('ALL');
                                Navigator.pop(ctx);
                              },
                            ),

                          if (filteredGroups.isEmpty && searchQuery.isNotEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: Text(
                                  'Không tìm thấy nhóm phù hợp',
                                  style: TextStyle(fontSize: 13, color: WebPalette.neutral400),
                                ),
                              ),
                            )
                          else
                            ...filteredGroups.map((g) {
                              final isSelected = currentGroup == g;
                              final count = groupCounts[g];
                              return _buildGroupSheetItem(
                                label: g,
                                count: count,
                                isSelected: isSelected,
                                onTap: () {
                                  onSelected(g);
                                  Navigator.pop(ctx);
                                },
                              );
                            }),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  // Group Sheet Item
  Widget _buildGroupSheetItem({
    required String label,
    required int? count,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        color: isSelected ? WebPalette.neutral100Xeff6ff : Colors.transparent,
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                  color: isSelected ? WebPalette.info600X1d4ed8 : WebPalette.neutral800,
                ),
              ),
            ),
            if (count != null) ...[
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected ? WebPalette.info100Xdbeafe : WebPalette.neutral100,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? WebPalette.info600X1d4ed8 : WebPalette.neutral500,
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            if (isSelected)
              const Icon(LucideIcons.circleCheck, size: 18, color: WebPalette.info600X1d4ed8)
            else
              const SizedBox(width: 18),
          ],
        ),
      ),
    );
  }
}

