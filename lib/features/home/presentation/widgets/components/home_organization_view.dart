import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../auth/data/models/platform_models.dart';
import '../../../../auth/data/services/platform_service.dart';
import 'package:provider/provider.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../organization/presentation/screens/org_chart_workspace_screen.dart';
import '../dialogs/home_org_appointment_dialog.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

class HomeOrganizationView extends StatefulWidget {
  final OrganizationSnapshot? snapshot;
  final PlatformService platformService;
  final VoidCallback onRefresh;

  const HomeOrganizationView({
    super.key,
    required this.snapshot,
    required this.platformService,
    required this.onRefresh,
  });

  @override
  State<HomeOrganizationView> createState() => _HomeOrganizationViewState();
}

class _HomeOrganizationViewState extends State<HomeOrganizationView> {
  int _orgStructureTab = 0; // 0: Cây tổ chức, 1: Bổ nhiệm
  String _orgSearchQuery = '';
  final TextEditingController _orgSearchController = TextEditingController();

  String _assignmentSearchQuery = '';
  final TextEditingController _assignmentSearchController = TextEditingController();
  String _assignmentRoleFilter = 'ALL';
  String _assignmentStatusFilter = 'active';

  @override
  void dispose() {
    _orgSearchController.dispose();
    _assignmentSearchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final snapshot = widget.snapshot;
    if (snapshot == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: CircularProgressIndicator(),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Breadcrumbs
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          runSpacing: 4,
          children: [
            Text('Tenant Portal', style: TextStyle(fontSize: 11.5, color: AppColors.slate500)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Icon(LucideIcons.chevronRight, size: 14, color: AppColors.slate400),
            ),
            Text('home.org.breadcrumb_admin'.tr(), style: TextStyle(fontSize: 11.5, color: AppColors.slate500)),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 4),
              child: Icon(LucideIcons.chevronRight, size: 14, color: AppColors.slate400),
            ),
            Text('home.org.org_chart'.tr(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppColors.slate700)),
          ],
        ),
        const SizedBox(height: 8),

        // 2. Title & Subtitle
        Text(
          'home.org.org_chart'.tr(),
          style: TextStyle(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: WebPalette.neutral900,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'home.org.subtitle'.tr(),
          style: TextStyle(fontSize: 12.5, color: AppColors.slate500),
        ),
        const SizedBox(height: 16),

        // 3. Sub-tabs bar matching Web
        Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: WebPalette.neutral200, width: 1.5)),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildOrgSubTabButton(
                  index: 0,
                  title: 'home.org.tab_trees'.tr(),
                  icon: LucideIcons.network,
                  slot: MobileIconSlots.organizationTabTrees,
                ),
                const SizedBox(width: 8),
                _buildOrgSubTabButton(
                  index: 1,
                  title: 'home.org.tab_assignments'.tr(),
                  icon: LucideIcons.userPlus,
                  slot: MobileIconSlots.organizationTabAssignments,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // 4. Sub-tab Content
        if (_orgStructureTab == 0)
          _buildOrgTreesTab(snapshot)
        else
          _buildOrgAssignmentsTab(snapshot),
      ],
    );
  }

  Widget _buildOrgSubTabButton({
    required int index,
    required String title,
    required IconData icon,
    String? slot,
  }) {
    final isSelected = _orgStructureTab == index;
    return InkWell(
      onTap: () => setState(() => _orgStructureTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isSelected ? WebPalette.info500 : Colors.transparent,
              width: 2.5,
            ),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            BrandSlotIcon.lucide(
              slot,
              icon,
              size: 16,
              color: isSelected ? WebPalette.info500 : AppColors.slate500,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected ? WebPalette.info500 : AppColors.slate600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // TAB 1: CÂY TỔ CHỨC (Matching Web Table / List view)
  Widget _buildOrgTreesTab(OrganizationSnapshot snapshot) {
    // Real organization trees (core-snapshot `trees`); node counts come from the nodes of each tree.
    final orgTrees = [
      for (final t in snapshot.trees)
        {
          'id': t.id,
          'code': t.code,
          'name': t.name,
          'isPrimary': t.isPrimary,
          'description': t.description ?? '',
          'type': (t.isPrimary ? 'home.org.type_main' : 'home.org.type_secondary').tr(),
          'nodeCount': '${snapshot.nodes.where((n) => n.treeId == t.id).length}',
          'status': t.status == 'active' ? 'home.org.status_active'.tr() : t.status,
        },
    ];

    final filteredTrees = orgTrees.where((t) {
      if (_orgSearchQuery.isEmpty) return true;
      final query = _orgSearchQuery.toLowerCase();
      return (t['name'] as String).toLowerCase().contains(query) ||
          (t['code'] as String).toLowerCase().contains(query) ||
          (t['description'] as String).toLowerCase().contains(query);
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Search & Action Bar
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: scaledExtent(context, 40),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral300),
                        ),
                        child: TextField(
                          controller: _orgSearchController,
                          onChanged: (val) => setState(() => _orgSearchQuery = val),
                          style: const TextStyle(fontSize: 12.5),
                          decoration: InputDecoration(
                            hintText: 'home.org.search_tree_hint'.tr(),
                            hintStyle: TextStyle(fontSize: 12, color: AppColors.slate400),
                            prefixIcon: Icon(LucideIcons.search, size: 18, color: AppColors.slate400),
                            border: InputBorder.none,
                            contentPadding: EdgeInsets.symmetric(vertical: 10),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('home.org.add_tree_wip'.tr())),
                        );
                      },
                      icon: BrandSlotIcon.lucide(MobileIconSlots.organizationTreeCreate, LucideIcons.plus, size: 16),
                      label: Text('home.org.add_tree'.tr(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        elevation: 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // List of Tree Cards
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: filteredTrees.length,
            separatorBuilder: (context, idx) => const Divider(height: 1, color: WebPalette.neutral100),
            itemBuilder: (context, index) {
              final item = filteredTrees[index];
              final isPrimary = item['isPrimary'] == true;

              return Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Code + Name + Primary Badge
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            item['code'] as String,
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.slate700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  item['name'] as String,
                                  style: const TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.bold,
                                    color: WebPalette.neutral900,
                                  ),
                                ),
                              ),
                              if (isPrimary) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: WebPalette.neutral100Xeff6ff,
                                    borderRadius: BorderRadius.circular(4),
                                    border: Border.all(color: WebPalette.info300X93c5fd),
                                  ),
                                  child: Text(
                                    'home.org.badge_main'.tr(),
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.bold,
                                      color: WebPalette.info600X1d4ed8,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Description
                    if ((item['description'] as String).isNotEmpty) ...[
                      Text(
                        item['description'] as String,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.slate500),
                      ),
                      const SizedBox(height: 10),
                    ],

                    // Metadata badges (Loại sơ đồ, Số node, Trạng thái)
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        // Loại sơ đồ
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: isPrimary ? WebPalette.neutral100Xeef2ff : WebPalette.neutral100,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            item['type'] as String,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: isPrimary ? WebPalette.info500X4f46e5 : WebPalette.neutral600,
                            ),
                          ),
                        ),

                        // Số Node
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral50,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: WebPalette.neutral200),
                          ),
                          child: Text(
                            '${item['nodeCount']} node',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                        ),

                        // Trạng thái
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: WebPalette.success50Xecfdf5,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: WebPalette.success200Xa7f3d0),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 5,
                                height: 5,
                                decoration: const BoxDecoration(
                                  color: WebPalette.success600X059669,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                item['status'] as String,
                                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Actions Row (Xem chi tiết, Sửa, Xóa)
                    Row(
                      children: [
                        ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => OrgChartWorkspaceScreen(
                                  snapshot: snapshot,
                                  treeId: item['id'] as String,
                                  treeName: item['name'] as String,
                                  treeCode: item['code'] as String,
                                  isPrimary: isPrimary,
                                  onDataChanged: widget.onRefresh,
                                ),
                              ),
                            );
                          },
                          icon: BrandSlotIcon.lucide(MobileIconSlots.organizationTreeOpen, LucideIcons.eye, size: 14),
                          label: Text('common.view_detail'.tr(), style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                          style: ElevatedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton(
                          onPressed: () {},
                          icon: BrandSlotIcon.lucide(MobileIconSlots.organizationTreeEdit, LucideIcons.pencil, size: 18, color: AppColors.slate500),
                          tooltip: 'common.edit'.tr(),
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                        ),
                        IconButton(
                          onPressed: () {},
                          icon: BrandSlotIcon.lucide(MobileIconSlots.organizationTreeDelete, LucideIcons.trash2, size: 18, color: WebPalette.danger400Xef4444),
                          tooltip: 'common.delete'.tr(),
                          constraints: const BoxConstraints(minWidth: 34, minHeight: 34),
                          padding: EdgeInsets.zero,
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // Footer
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  'home.org.showing_trees'.tr(args: {'shown': filteredTrees.length, 'total': orgTrees.length}),
                  style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                ),
                Text(
                  'home.org.click_to_open'.tr(),
                  style: TextStyle(fontSize: 10.5, color: WebPalette.info500, fontWeight: FontWeight.w500),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // TAB 2: BỔ NHIỆM (Assignments List View - Synchronized with React Web)
  Widget _buildOrgAssignmentsTab(OrganizationSnapshot snapshot) {
    // Filter assignments
    final filteredAssignments = snapshot.assignments.where((a) {
      final user = snapshot.users.firstWhere(
        (u) => u.id == a.userId,
        orElse: () => TenantUser(
          id: a.userId,
          fullName: 'home.org.employee'.tr(),
          email: '',
          systemRole: 'tenant-user',
          status: 'active',
          isActive: true,
          createdAt: '',
          updatedAt: '',
        ),
      );
      final node = snapshot.nodes.firstWhere(
        (n) => n.id == a.nodeId,
        orElse: () => OrgNode(
          id: a.nodeId,
          treeId: 't-1',
          nodeTypeId: 'nt-dept',
          code: 'NODE',
          name: 'home.org.unit'.tr(),
          status: 'active',
        ),
      );

      // Search Query
      if (_assignmentSearchQuery.isNotEmpty) {
        final query = _assignmentSearchQuery.toLowerCase().trim();
        final matchesUser = user.fullName.toLowerCase().contains(query) || user.email.toLowerCase().contains(query);
        final matchesNode = node.name.toLowerCase().contains(query) || node.code.toLowerCase().contains(query);
        final matchesNote = (a.note ?? '').toLowerCase().contains(query);
        if (!matchesUser && !matchesNode && !matchesNote) return false;
      }

      // Role filter
      if (_assignmentRoleFilter == 'primary' && !a.isPrimary) return false;
      if (_assignmentRoleFilter == 'concurrent' && a.isPrimary) return false;

      // Status filter
      if (_assignmentStatusFilter != 'ALL') {
        if (_assignmentStatusFilter == 'inactive') {
          if (a.status != 'inactive' && a.status != 'disabled') return false;
        } else if (a.status != _assignmentStatusFilter) {
          return false;
        }
      }

      return true;
    }).toList();

    final primaryCount = snapshot.assignments.where((a) => a.isPrimary).length;
    final concurrentCount = snapshot.assignments.where((a) => !a.isPrimary).length;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Controls (Search bar, Filters & Action Button matching Web)
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Search & Button
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: scaledExtent(context, 42),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.neutral300),
                        ),
                        child: TextField(
                          controller: _assignmentSearchController,
                          onChanged: (val) => setState(() => _assignmentSearchQuery = val),
                          style: const TextStyle(fontSize: 12.5),
                          decoration: InputDecoration(
                            hintText: 'home.org.search_assign_hint'.tr(),
                            hintStyle: const TextStyle(fontSize: 12, color: AppColors.slate400),
                            prefixIcon: const Icon(LucideIcons.search, size: 18, color: AppColors.slate400),
                            suffixIcon: _assignmentSearchQuery.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(LucideIcons.x, size: 16, color: AppColors.slate400),
                                    onPressed: () {
                                      _assignmentSearchController.clear();
                                      setState(() => _assignmentSearchQuery = '');
                                    },
                                  )
                                : null,
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                        ),
                      ),
                    ),
                    if (context.watch<AuthProvider>().canCreateOrganization) ...[
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: () => _showCreateAppointmentDialog(snapshot),
                      icon: BrandSlotIcon.lucide(MobileIconSlots.organizationAssignmentCreate, LucideIcons.plus, size: 16),
                      label: Text(
                        'home.org.assign_user'.tr(),
                        style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
                      ),
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        elevation: 0,
                      ),
                    ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),

                // Filter Dropdowns / Chips Bar
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: Row(
                    children: [
                      // Role filter
                      _buildAssignmentFilterChip(
                        label: 'home.org.all_roles'.tr(),
                        isSelected: _assignmentRoleFilter == 'ALL',
                        onTap: () => setState(() => _assignmentRoleFilter = 'ALL'),
                      ),
                      const SizedBox(width: 6),
                      _buildAssignmentFilterChip(
                        label: 'home.org.primary_assignment'.tr(),
                        isSelected: _assignmentRoleFilter == 'primary',
                        onTap: () => setState(() => _assignmentRoleFilter = 'primary'),
                      ),
                      const SizedBox(width: 6),
                      _buildAssignmentFilterChip(
                        label: 'home.org.concurrent'.tr(),
                        isSelected: _assignmentRoleFilter == 'concurrent',
                        onTap: () => setState(() => _assignmentRoleFilter = 'concurrent'),
                      ),
                      const SizedBox(width: 12),
                      Container(width: 1, height: 20, color: WebPalette.neutral200),
                      const SizedBox(width: 12),

                      // Status filter matching Web: Tất cả, Hoạt động, Không hoạt động, Đã kết thúc
                      _buildAssignmentFilterChip(
                        label: 'home.org.all_status'.tr(),
                        isSelected: _assignmentStatusFilter == 'ALL',
                        onTap: () => setState(() => _assignmentStatusFilter = 'ALL'),
                      ),
                      const SizedBox(width: 6),
                      _buildAssignmentFilterChip(
                        label: 'home.org.status_active'.tr(),
                        isSelected: _assignmentStatusFilter == 'active',
                        onTap: () => setState(() => _assignmentStatusFilter = 'active'),
                      ),
                      const SizedBox(width: 6),
                      _buildAssignmentFilterChip(
                        label: 'home.org.status_inactive'.tr(),
                        isSelected: _assignmentStatusFilter == 'inactive',
                        onTap: () => setState(() => _assignmentStatusFilter = 'inactive'),
                      ),
                      const SizedBox(width: 6),
                      _buildAssignmentFilterChip(
                        label: 'home.org.status_ended'.tr(),
                        isSelected: _assignmentStatusFilter == 'ended',
                        onTap: () => setState(() => _assignmentStatusFilter = 'ended'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // 2. Assignment List
          if (filteredAssignments.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
              child: Center(
                child: Column(
                  children: [
                    Icon(LucideIcons.userSearch, size: 40, color: AppColors.slate300),
                    SizedBox(height: 8),
                    Text(
                      'home.org.no_assignments'.tr(),
                      style: TextStyle(fontSize: 13, color: AppColors.slate500, fontWeight: FontWeight.w500),
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: filteredAssignments.length,
              separatorBuilder: (context, idx) => const Divider(height: 1, color: WebPalette.neutral100),
              itemBuilder: (context, index) {
                final assignment = filteredAssignments[index];
                final user = snapshot.users.firstWhere(
                  (u) => u.id == assignment.userId,
                  orElse: () => TenantUser(
                    id: assignment.userId,
                    fullName: 'home.org.employee'.tr(),
                    email: '',
                    systemRole: 'tenant-user',
                    status: 'active',
                    isActive: true,
                    createdAt: '',
                    updatedAt: '',
                  ),
                );
                final node = snapshot.nodes.firstWhere(
                  (n) => n.id == assignment.nodeId,
                  orElse: () => OrgNode(
                    id: assignment.nodeId,
                    treeId: 't-1',
                    nodeTypeId: 'nt-dept',
                    code: 'NODE',
                    name: 'home.org.unit'.tr(),
                    status: 'active',
                  ),
                );

                // Initials for avatar e.g. "QH", "TU", "NQ"
                final nameParts = user.fullName.trim().split(' ');
                final initials = nameParts.length >= 2
                    ? '${nameParts[nameParts.length - 2][0]}${nameParts.last[0]}'.toUpperCase()
                    : (user.fullName.isNotEmpty ? user.fullName[0].toUpperCase() : 'U');

                final isPrimary = assignment.isPrimary;

                // Status configuration
                Color badgeBg;
                Color badgeBorder;
                Color badgeDot;
                Color badgeTextColor;
                String badgeLabel;

                if (assignment.status == 'active') {
                  badgeBg = WebPalette.success50Xecfdf5;
                  badgeBorder = WebPalette.success200Xa7f3d0;
                  badgeDot = WebPalette.success600X059669;
                  badgeTextColor = WebPalette.success600X059669;
                  badgeLabel = 'home.org.status_active'.tr();
                } else if (assignment.status == 'ended') {
                  badgeBg = WebPalette.neutral100;
                  badgeBorder = WebPalette.neutral300;
                  badgeDot = WebPalette.neutral500;
                  badgeTextColor = WebPalette.neutral500;
                  badgeLabel = 'home.org.status_ended'.tr();
                } else {
                  badgeBg = WebPalette.danger50Xfef2f2;
                  badgeBorder = WebPalette.danger100Xfecaca;
                  badgeDot = WebPalette.danger500;
                  badgeTextColor = WebPalette.danger500;
                  badgeLabel = 'home.org.status_inactive'.tr();
                }

                // Date range duration
                String durationText = 'home.org.no_expiry'.tr();
                if (assignment.startDate != null || assignment.endDate != null) {
                  final startFormatted = assignment.startDate != null && assignment.startDate!.length >= 10
                      ? '${assignment.startDate!.substring(8, 10)}/${assignment.startDate!.substring(5, 7)}/${assignment.startDate!.substring(0, 4)}'
                      : '';
                  final endFormatted = assignment.endDate != null && assignment.endDate!.length >= 10
                      ? '${assignment.endDate!.substring(8, 10)}/${assignment.endDate!.substring(5, 7)}/${assignment.endDate!.substring(0, 4)}'
                      : '';
                  if (startFormatted.isNotEmpty && endFormatted.isNotEmpty) {
                    durationText = '$startFormatted - $endFormatted';
                  } else if (startFormatted.isNotEmpty) {
                    durationText = 'home.org.from_date'.tr(args: {'date': startFormatted});
                  } else if (endFormatted.isNotEmpty) {
                    durationText = 'home.org.to_date'.tr(args: {'date': endFormatted});
                  }
                }

                return Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Row: Avatar + Name/Email + Role Badge
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: WebPalette.neutral100Xeff6ff, // Sky blue tint
                              shape: BoxShape.circle,
                              border: Border.all(color: WebPalette.info100Xdbeafe),
                            ),
                            child: Center(
                              child: Text(
                                initials,
                                style: const TextStyle(
                                  color: WebPalette.info600X1d4ed8,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  user.fullName,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: WebPalette.neutral900,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  user.email.isNotEmpty ? user.email : 'home.org.no_email'.tr(),
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    color: WebPalette.neutral500,
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // Role Badge (Kiêm nhiệm vs Bổ nhiệm chính)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isPrimary ? WebPalette.neutral100Xeff6ff : WebPalette.primary50,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(
                                color: isPrimary ? WebPalette.info300X93c5fd : WebPalette.primary400Xfcd34d,
                                width: 1,
                              ),
                            ),
                            child: Text(
                              isPrimary ? 'home.org.primary_assignment'.tr() : 'home.org.concurrent'.tr(),
                              style: TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.bold,
                                color: isPrimary ? WebPalette.info600X1d4ed8 : WebPalette.warning600Xd97706,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Position title and code
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.neutral200),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              node.name,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: WebPalette.neutral800,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              node.code,
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: WebPalette.neutral500,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),

                      // Meta details & Actions
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Wrap(
                              spacing: 6,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                // Status Badge
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                  decoration: BoxDecoration(
                                    color: badgeBg,
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(color: badgeBorder),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          color: badgeDot,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Text(
                                        badgeLabel,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: FontWeight.bold,
                                          color: badgeTextColor,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),

                                // Duration
                                Text(
                                  '· $durationText',
                                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                ),

                                if (assignment.note != null && assignment.note!.isNotEmpty)
                                  Text(
                                    '· ${assignment.note}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 4),

                          // Edit & Delete actions
                          if (context.watch<AuthProvider>().canUpdateOrganization)
                          IconButton(
                            icon: BrandSlotIcon.lucide(MobileIconSlots.organizationAssignmentEdit, LucideIcons.pencil, size: 17, color: WebPalette.neutral500),
                            tooltip: 'home.org.edit_assignment'.tr(),
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: EdgeInsets.zero,
                            onPressed: () => _showCreateAppointmentDialog(snapshot, assignment),
                          ),
                          if (context.watch<AuthProvider>().canDeleteOrganization)
                          IconButton(
                            icon: BrandSlotIcon.lucide(MobileIconSlots.organizationAssignmentDelete, LucideIcons.trash2, size: 17, color: WebPalette.danger400Xef4444),
                            tooltip: 'home.org.delete_assignment'.tr(),
                            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                            padding: EdgeInsets.zero,
                            onPressed: () => _confirmDeleteAssignment(assignment, user.fullName, node.name),
                          ),
                        ],
                      ),
                    ],
                  ),
                );
              },
            ),
          const Divider(height: 1, color: WebPalette.neutral100),

          // 3. Footer Statistics matching Web
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Text(
                  'home.org.showing_assignments'.tr(args: {'shown': filteredAssignments.length, 'total': snapshot.assignments.length}),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
                ),
                Text(
                  'home.org.primary_concurrent_count'.tr(args: {'primary': primaryCount, 'concurrent': concurrentCount}),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral900, fontWeight: FontWeight.bold),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAssignmentFilterChip({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.neutral900 : WebPalette.neutral100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? WebPalette.neutral900 : WebPalette.neutral300,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
            color: isSelected ? Colors.white : WebPalette.neutral700,
          ),
        ),
      ),
    );
  }

  // MODAL: BỔ NHIỆM NGƯỜI DÙNG VÀO TỔ CHỨC
  void _showCreateAppointmentDialog(OrganizationSnapshot snapshot, [OrgAssignment? existing]) {
    showOrgAppointmentDialog(
      context: context,
      platformService: widget.platformService,
      onRefresh: widget.onRefresh,
      snapshot: snapshot,
      existing: existing,
    );
  }

  // DELETE ASSIGNMENT CONFIRMATION
  void _confirmDeleteAssignment(OrgAssignment assignment, String userName, String nodeName) {
    confirmDeleteOrgAssignment(
      context: context,
      platformService: widget.platformService,
      onRefresh: widget.onRefresh,
      assignment: assignment,
      userName: userName,
      nodeName: nodeName,
    );
  }
}
