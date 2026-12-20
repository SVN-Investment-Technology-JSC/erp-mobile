import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../shared/widgets/app_create_fab.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/widgets/no_access_view.dart';
import '../../../auth/data/models/platform_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/data/services/platform_service.dart';
import '../../../user_management/data/user_security_service.dart';
import '../../../user_management/domain/user_security_models.dart';
import '../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../../../shared/widgets/user_avatar.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

part '../widgets/sheets/role_detail_sheet.dart';
part '../widgets/sheets/permission_detail_sheet.dart';
part '../widgets/sheets/permission_form_sheets.dart';
part '../widgets/sheets/role_form_sheets.dart';

class RolePermissionScreen extends StatefulWidget {
  const RolePermissionScreen({super.key});

  @override
  State<RolePermissionScreen> createState() => _RolePermissionScreenState();
}

class _RolePermissionScreenState extends State<RolePermissionScreen> with SingleTickerProviderStateMixin {
  final PlatformService _platformService = PlatformService();
  late TabController _tabController;
  final ScrollController _rolesScrollController = ScrollController();

  bool _isLoading = true;
  List<TenantRole> _roles = [];
  List<TenantPermission> _permissions = [];
  List<TenantUser> _users = [];
  Map<String, String> _actionLabels = const {};
  List<ModuleCatalogItem> _modules = [];

  TenantRole? _selectedRole;
  String _searchQuery = '';
  String _permissionSearchQuery = '';
  String _roleFilter = 'system'; // 'system' | 'custom'
  final Map<String, String> _roleDetailTabMap = {};
  String? _selectedMemberUserIdToAdd;
  bool _isAssigningMember = false;

  /// The role detail bottom sheet is built once by showAppModalBottomSheet, so it must be told to rebuild
  /// whenever this screen's state changes (picked user, assigning flag, reloaded roles...).
  final ValueNotifier<int> _sheetTick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sheetTick.value++;
  }

  // ignore: unused_element
  List<Map<String, dynamic>> get _moduleDefs {
    if (_modules.isEmpty) return const [];
    final known = {for (final d in _presentationModuleDefs) d['key']: d};
    return _modules.map((m) {
      final k = known[m.key];
      return <String, dynamic>{
        'key': m.key,
        'name': m.name.isNotEmpty ? m.name : (k?['name'] ?? m.key),
        'desc': m.description.isNotEmpty ? m.description : (k?['desc'] ?? ''),
        'icon': k?['icon'] ?? LucideIcons.layoutGrid,
        'color': k?['color'] ?? WebPalette.info500,
      };
    }).toList();
  }

  List<Map<String, dynamic>> get _presentationModuleDefs => [
    {
      'key': 'hrm',
      'name': 'roles.module_hrm_name'.tr(),
      'desc': 'roles.module_hrm_desc'.tr(),
      'icon': LucideIcons.layers,
      'color': WebPalette.info500,
    },
    {
      'key': 'inventory',
      'name': 'Inventory',
      'desc': 'roles.module_inventory_desc'.tr(),
      'icon': LucideIcons.package,
      'color': WebPalette.info500X4f46e5,
    },
    {
      'key': 'maintenance',
      'name': 'Maintenance',
      'desc': 'roles.module_maintenance_desc'.tr(),
      'icon': LucideIcons.wrench,
      'color': WebPalette.info500,
    },
    {
      'key': 'procedure-engine',
      'name': 'Procedure Engine',
      'desc': 'roles.module_procedure_desc'.tr(),
      'icon': LucideIcons.network,
      'color': WebPalette.info500X4f46e5,
    },
    {
      'key': 'workspace',
      'name': 'Workspace',
      'desc': 'roles.module_workspace_desc'.tr(),
      'icon': LucideIcons.layoutDashboard,
      'color': WebPalette.info500,
    },
  ];

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _sheetTick.dispose();
    _tabController.dispose();
    _rolesScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final results = await Future.wait([
        _platformService.getTenantRoles(),
        _platformService.getTenantPermissions(),
        _platformService.getTenantUsers(),
        _platformService.getModuleCatalog(),
        // Nhãn tiếng Việt chuẩn của từng quyền (như web); lỗi thì dùng nhãn suy ra cũ.
        UserSecurityService.instance.actionCatalog().catchError((Object _) => <PermissionActionDef>[]),
      ]);

      setState(() {
        _roles = results[0] as List<TenantRole>;
        _permissions = results[1] as List<TenantPermission>;
        _users = results[2] as List<TenantUser>;
        _modules = results[3] as List<ModuleCatalogItem>;
        _actionLabels = {for (final a in results[4] as List<PermissionActionDef>) a.key: a.label};

        if (_roles.isNotEmpty && (_selectedRole == null || !_roles.any((r) => r.id == _selectedRole!.id))) {
          _selectedRole = _roles.first;
        } else if (_roles.isNotEmpty && _selectedRole != null) {
          _selectedRole = _roles.firstWhere((r) => r.id == _selectedRole!.id, orElse: () => _roles.first);
        }
        _isLoading = false;
      });
    } catch (_) {
      setState(() => _isLoading = false);
    }
  }

  List<TenantRole> get _filteredRoles {
    return _roles.where((role) {
      final matchesSearch = _searchQuery.isEmpty ||
          role.name.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          role.key.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          (role.description?.toLowerCase().contains(_searchQuery.toLowerCase()) ?? false);

      if (!matchesSearch) return false;

      if (_roleFilter == 'system') return role.isSystem;
      if (_roleFilter == 'custom') return !role.isSystem;
      return true;
    }).toList();
  }


  @override
  Widget build(BuildContext context) {
    final auth = Provider.of<AuthProvider>(context);
    // Same rule as the web: the authorization page needs tenant.manage.
    final canManage = auth.canManageTenant;
    if (!auth.canViewRoles) {
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(backgroundColor: WebPalette.neutral900, foregroundColor: Colors.white, elevation: 0),
      body: NoAccessView(message: 'perm.no_access_roles'.tr()),
    );
    }

    final systemRoleCount = _roles.where((r) => r.isSystem).length;
    final customRoleCount = _roles.where((r) => !r.isSystem).length;

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        elevation: 0,
        backgroundColor: Colors.white,
        titleSpacing: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: WebPalette.neutral800),
          onPressed: () => Navigator.pop(context),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'roles.breadcrumb'.tr(),
                  style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w500),
                ),
              ],
            ),
            const SizedBox(height: 2),
            Text(
              'roles.title'.tr(),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, color: WebPalette.neutral600),
            tooltip: 'common.refresh'.tr(),
            onPressed: _loadData,
          ),
        ],
      ),
      floatingActionButton: canManage
          ? AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                final isPermTab = _tabController.index == 1;
                return AppCreateFab(
                  heroTag: 'role_perm_create_fab_${isPermTab ? "perm" : "role"}',
                  label: isPermTab ? 'Tạo permission' : 'roles.create_role'.tr(),
                  onPressed: () => isPermTab
                      ? _showCreatePermissionSheet(context)
                      : _showCreateRoleSheet(context),
                );
              },
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: WebPalette.info500))
          : Column(
              children: [
                // Top Fixed 2 Tab Lớn (Cố định ở đỉnh, luôn luôn nhìn thấy)
                Container(
                  color: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: AnimatedBuilder(
                    animation: _tabController,
                    builder: (context, _) => _buildLargeTabs(),
                  ),
                ),
                const Divider(height: 1, color: WebPalette.neutral200),

                // 2 Màn hình độc lập (Chuyển đổi qua lại khi switch tab)
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      // Màn hình 1: Quản trị Vai trò (Full Screen)
                      _buildRolesScreen(canManage, systemRoleCount, customRoleCount),

                      // Màn hình 2: Quản trị Permission (Full Screen)
                      _buildPermissionsScreen(canManage),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildLargeTabs() {
    final selectedIndex = _tabController.index;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: WebPalette.neutral100, // Slate 100
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          // Tab 1: Vai trò
          Expanded(
            child: _buildLargeTabItem(
              icon: LucideIcons.shield,
              label: 'Vai trò',
              count: _roles.length,
              isSelected: selectedIndex == 0,
              badgeBg: selectedIndex == 0 ? WebPalette.primary300Xfef08a : WebPalette.neutral200,
              badgeFg: selectedIndex == 0 ? WebPalette.warning800X854d0e : WebPalette.neutral500,
              onTap: () {
                _tabController.animateTo(0);
                setState(() {});
              },
            ),
          ),
          const SizedBox(width: 4),
          // Tab 2: Permission
          Expanded(
            child: _buildLargeTabItem(
              icon: LucideIcons.keyRound,
              label: 'Permission',
              count: _permissions.length,
              isSelected: selectedIndex == 1,
              badgeBg: selectedIndex == 1 ? const Color(0xFFF3E8FF) : WebPalette.neutral200,
              badgeFg: selectedIndex == 1 ? const Color(0xFF6B21A8) : WebPalette.neutral500,
              onTap: () {
                _tabController.animateTo(1);
                setState(() {});
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildLargeTabItem({
    required IconData icon,
    required String label,
    required int count,
    required bool isSelected,
    required Color badgeBg,
    required Color badgeFg,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? Colors.white : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1.5),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: isSelected ? WebPalette.info500 : WebPalette.neutral500,
            ),
            const SizedBox(width: 7),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                  color: isSelected ? WebPalette.neutral900 : WebPalette.neutral500,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$count',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: badgeFg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildStatCards(int systemCount, int customCount) {
    return LayoutBuilder(
      builder: (context, constraints) {
        return Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _buildSummaryCard(
                    icon: LucideIcons.shield,
                    iconColor: WebPalette.info500,
                    iconBg: WebPalette.neutral100Xeff6ff,
                    title: 'roles.stat_total_roles'.tr(),
                    value: '${_roles.length}',
                    subtext: 'roles.stat_total_roles_sub'.tr(args: {'system': systemCount, 'custom': customCount}),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildSummaryCard(
                    icon: LucideIcons.keyRound,
                    iconColor: const Color(0xFF9333EA),
                    iconBg: WebPalette.neutral50Xfaf5ff,
                    title: 'roles.stat_permission'.tr(),
                    value: '${_permissions.length}',
                    subtext: 'roles.stat_permission_sub'.tr(),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _buildSummaryCard(
                    icon: LucideIcons.layers,
                    iconColor: WebPalette.success600X059669,
                    iconBg: WebPalette.success50Xecfdf5,
                    title: 'roles.stat_modules'.tr(),
                    value: '${_modules.where((m) => m.isActive).length} / ${_modules.length}',
                    subtext: 'kích hoạt',
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildSummaryCard(
                    icon: LucideIcons.users,
                    iconColor: const Color(0xFF7C3AED),
                    iconBg: WebPalette.neutral100Xf5f3ff,
                    title: 'roles.stat_users'.tr(),
                    value: '${_users.length}',
                    subtext: 'người dùng',
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildSummaryCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String value,
    required String subtext,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: iconColor, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.grey.shade500, letterSpacing: 0.5),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      value,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                    ),
                    if (subtext.isNotEmpty) ...[
                      const SizedBox(width: 4),
                      Flexible(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 1.5),
                          child: Text(
                            subtext,
                            style: TextStyle(fontSize: 10, color: Colors.grey.shade600),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRolesScreen(bool canManage, int systemRoleCount, int customRoleCount) {
    final filtered = _filteredRoles;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child:
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    hintText: 'roles.search_hint'.tr(),
                    hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                    prefixIcon: Icon(LucideIcons.search, size: 20, color: Colors.grey.shade400),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    isDense: true,
                    filled: true,
                    fillColor: WebPalette.neutral50,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: WebPalette.neutral200),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: WebPalette.neutral200),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: const BorderSide(color: WebPalette.info500),
                    ),
                  ),
                  onChanged: (val) => setState(() => _searchQuery = val),
                ),
                const SizedBox(height: 10),

                // 2 Tab nhỏ trong tab Vai trò: Hệ thống & Tùy chỉnh
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            setState(() => _roleFilter = 'system');
                            if (_rolesScrollController.hasClients) {
                              _rolesScrollController.jumpTo(0);
                            }
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: _roleFilter == 'system' ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: _roleFilter == 'system'
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.05),
                                        blurRadius: 3,
                                        offset: const Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.shieldCheck,
                                  size: 15,
                                  color: _roleFilter == 'system' ? WebPalette.info500 : WebPalette.neutral500,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'Hệ thống',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: _roleFilter == 'system' ? FontWeight.w700 : FontWeight.w500,
                                      color: _roleFilter == 'system' ? WebPalette.neutral900 : WebPalette.neutral500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: _roleFilter == 'system' ? WebPalette.neutral100Xeff6ff : WebPalette.neutral200,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$systemRoleCount',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _roleFilter == 'system' ? WebPalette.info500 : WebPalette.neutral500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: InkWell(
                          onTap: () {
                            setState(() => _roleFilter = 'custom');
                            if (_rolesScrollController.hasClients) {
                              _rolesScrollController.jumpTo(0);
                            }
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 150),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              color: _roleFilter == 'custom' ? Colors.white : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: _roleFilter == 'custom'
                                  ? [
                                      BoxShadow(
                                        color: Colors.black.withValues(alpha: 0.05),
                                        blurRadius: 3,
                                        offset: const Offset(0, 1),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  LucideIcons.slidersHorizontal,
                                  size: 15,
                                  color: _roleFilter == 'custom' ? WebPalette.warning600Xd97706 : WebPalette.neutral500,
                                ),
                                const SizedBox(width: 5),
                                Flexible(
                                  child: Text(
                                    'Tùy chỉnh',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: _roleFilter == 'custom' ? FontWeight.w700 : FontWeight.w500,
                                      color: _roleFilter == 'custom' ? WebPalette.neutral900 : WebPalette.neutral500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: _roleFilter == 'custom' ? WebPalette.primary100Xfef3c7 : WebPalette.neutral200,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    '$customRoleCount',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: _roleFilter == 'custom' ? WebPalette.warning700Xb45309 : WebPalette.neutral500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadData,
            color: WebPalette.info500,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                // Banner giới thiệu
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100Xeff6ff,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(LucideIcons.shieldCheck, color: WebPalette.info500, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'roles.intro'.tr(),
                          style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600, height: 1.35),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),

                // 4 Stat Cards Grid (2x2)
                _buildStatCards(systemRoleCount, customRoleCount),
                const SizedBox(height: 14),

          // Danh sách các vai trò (Cuộn tự do, không bị bó cứng)
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                children: [
                  Icon(LucideIcons.shield, size: 40, color: Colors.grey.shade300),
                  const SizedBox(height: 8),
                  Text('roles.not_found'.tr(), style: TextStyle(color: Colors.grey.shade600, fontSize: 13.5)),
                ],
              ),
            )
          else
            ...filtered.map((role) {
              final isSelected = _selectedRole?.id == role.id;
              return _buildRoleCardItem(role, isSelected, canManage);
            }),
        ],
      ),
    ),
        ),
      ],
    );
  }

  Widget _buildRoleCardItem(TenantRole role, bool isSelected, bool canManage) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isSelected ? WebPalette.neutral50 : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isSelected ? WebPalette.info500 : WebPalette.neutral200,
          width: isSelected ? 1.5 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: isSelected
                ? WebPalette.info500.withValues(alpha: 0.06)
                : Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          onTap: () {
            setState(() => _selectedRole = role);
            _showRoleDetailModal(role, canManage);
          },
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Icon(
                      role.isSystem ? LucideIcons.shieldCheck : LucideIcons.shield,
                      size: 16,
                      color: isSelected
                          ? WebPalette.info500
                          : (role.isSystem ? WebPalette.info400X3b82f6 : WebPalette.neutral500),
                    ),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        role.name,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: isSelected ? WebPalette.info500 : WebPalette.neutral900,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 6),
                    _buildSystemBadge(role.isSystem),
                  ],
                ),
                if (role.description?.isNotEmpty == true &&
                    role.description != 'roles.no_description'.tr() &&
                    role.description != 'Không có mô tả chi tiết.') ...[
                  const SizedBox(height: 4),
                  Text(
                    role.description!,
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
                const SizedBox(height: 7),
                Row(
                  children: [
                    _buildTagChip(
                      icon: LucideIcons.user,
                      text: 'roles.users_count'.tr(args: {'count': role.userIds.length}),
                    ),
                    const SizedBox(width: 6),
                    _buildTagChip(
                      icon: LucideIcons.blocks,
                      text: role.moduleKeys.contains('*')
                          ? 'roles.all_modules'.tr()
                          : 'roles.modules_count'.tr(args: {'count': role.moduleKeys.length}),
                    ),
                    const Spacer(),
                    Text(
                      'Chi tiết',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                        color: isSelected ? WebPalette.info500 : WebPalette.neutral500,
                      ),
                    ),
                    const SizedBox(width: 1),
                    Icon(
                      LucideIcons.chevronRight,
                      size: 15,
                      color: isSelected ? WebPalette.info500 : WebPalette.neutral400,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }



  Widget _buildPermissionsScreen(bool canManage) {
    final filtered = _permissions.where((p) {
      if (_permissionSearchQuery.isEmpty) return true;
      final q = _permissionSearchQuery.toLowerCase();
      final matchName = p.name.toLowerCase().contains(q);
      final matchKey = p.key?.toLowerCase().contains(q) ?? false;
      final matchDesc = p.description?.toLowerCase().contains(q) ?? false;
      final matchAction = p.actionKeys.any((a) => a.toLowerCase().contains(q));
      return matchName || matchKey || matchDesc || matchAction;
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: TextField(
              decoration: InputDecoration(
                hintText: 'Tìm theo tên quyền, mã permission, hành động...',
                hintStyle: TextStyle(fontSize: 13, color: Colors.grey.shade400),
                prefixIcon: Icon(LucideIcons.search, size: 20, color: Colors.grey.shade400),
                contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                isDense: true,
                filled: true,
                fillColor: WebPalette.neutral50,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: WebPalette.neutral200),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: WebPalette.neutral200),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Color(0xFF9333EA)),
                ),
              ),
              onChanged: (val) => setState(() => _permissionSearchQuery = val.trim()),
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadData,
            color: WebPalette.info500,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                // Banner Permission Info
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral50Xfaf5ff,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(LucideIcons.keyRound, color: Color(0xFF9333EA), size: 20),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Danh mục Permission Tiêu chuẩn',
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Hệ thống gồm ${_permissions.length} quyền tiêu chuẩn quản lý các hành động cốt lõi và module.',
                              style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
          const SizedBox(height: 14),

          // Danh sách Permission Cards
          if (filtered.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                children: [
                  Icon(LucideIcons.keyRound, size: 40, color: Colors.grey.shade300),
                  const SizedBox(height: 8),
                  const Text('Không tìm thấy permission phù hợp', style: TextStyle(color: WebPalette.neutral500, fontSize: 13.5)),
                ],
              ),
            )
          else
            ...filtered.map((perm) {
              final usedRoles = _roles.where((r) {
                return r.permissionIds.contains(perm.id) ||
                    perm.roleIds.contains(r.id) ||
                    (r.key.isNotEmpty && perm.roleIds.contains(r.key)) ||
                    (perm.actionKeys.isNotEmpty && r.actionKeys.any((a) => perm.actionKeys.contains(a))) ||
                    (perm.key != null && perm.key!.isNotEmpty && r.actionKeys.contains(perm.key));
              }).toList();

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.neutral200),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.02),
                      blurRadius: 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  borderRadius: BorderRadius.circular(12),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => _showPermissionDetailModal(perm, canManage),
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                  color: WebPalette.neutral50Xfaf5ff,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: const Icon(LucideIcons.keyRound, color: Color(0xFF9333EA), size: 18),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      perm.name,
                                      style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${usedRoles.length} vai trò   •   ${perm.actionKeys.length} hành động',
                                      style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
                                    ),
                                  ],
                                ),
                              ),
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildSystemBadge(perm.isSystem),
                                  const SizedBox(width: 4),
                                  const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral400),
                                ],
                              ),
                            ],
                          ),
                          if (perm.description != null && perm.description!.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              perm.description!,
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    ),
        ),
      ],
    );
  }

  Widget _buildSystemBadge(bool isSystem) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: isSystem ? WebPalette.neutral100 : WebPalette.neutral100Xeff6ff,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: isSystem ? WebPalette.neutral200 : WebPalette.info200Xbfdbfe),
      ),
      child: Text(
        isSystem ? 'roles.system'.tr() : 'roles.custom'.tr(),
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: isSystem ? WebPalette.neutral500 : WebPalette.info500,
        ),
      ),
    );
  }

  Widget _buildTagChip({required IconData icon, required String text}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: WebPalette.neutral500),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(fontSize: 11, color: WebPalette.neutral600, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }



  String _slugify(String text) {
    return text
        .toLowerCase()
        .replaceAll(RegExp(r'[àáạảãâầấậẩẫăằắặẳẵ]'), 'a')
        .replaceAll(RegExp(r'[èéẹẻẽêềếệểễ]'), 'e')
        .replaceAll(RegExp(r'[ìíịỉĩ]'), 'i')
        .replaceAll(RegExp(r'[òóọỏõôồốộổỗơờớợởỡ]'), 'o')
        .replaceAll(RegExp(r'[ùúụủũưừứựửữ]'), 'u')
        .replaceAll(RegExp(r'[ỳýỵỷỹ]'), 'y')
        .replaceAll(RegExp(r'[đ]'), 'd')
        .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
        .trim()
        .replaceAll(RegExp(r'\s+'), '-');
  }
}
