import '../../../../core/share/incoming_share_service.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/home_hero_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../auth/data/models/platform_models.dart';
import '../../../hrm/data/models/hrm_models.dart';
import '../../../hrm/data/services/hrm_service.dart';
import '../../../hrm/requests/data/approval_hidden_store.dart';
import '../../../hrm/requests/data/hrm_approval_progress_service.dart';
import '../../../hrm/requests/domain/approval_need_action.dart';
import '../../../hrm/requests/domain/approval_progress_logic.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../auth/data/services/platform_service.dart';
import '../../../../core/services/module_business_service.dart';
import '../../../../core/permissions/hrm_permissions.dart';
import '../widgets/components/home_module_stats.dart';
import '../../../../core/theme/colors.dart';
import '../../../inventory/presentation/screens/inventory_screen.dart';
import '../../../analysis/presentation/screens/main_analysis_screen.dart';
import '../../../maintenance/presentation/screens/maintenance_screen.dart';
import '../../../procedure/presentation/screens/procedure_screen.dart';
import '../../../attendance/presentation/screens/attendance_screen.dart';
import '../../../hrm/presentation/screens/hrm_hub_screen.dart';
import '../../../auth/presentation/screens/login_screen.dart';
import '../../../role_permission/presentation/screens/role_permission_screen.dart';
import '../../../user_management/presentation/screens/user_management_screen.dart';
import '../../../requests/presentation/screens/my_requests_screen.dart';
import '../../../workspace/presentation/screens/workspace_screen.dart';
import '../../../assistant/presentation/screens/assistant_chat_screen.dart';
import '../../../crm/presentation/crm_nav.dart';
import '../../../crm/presentation/crm_routes.dart';
import '../../../crm/presentation/utils/crm_scope.dart';
import '../../../finance/presentation/utils/finance_scope.dart';
import '../../../inventory/presentation/utils/inventory_scope.dart';
import '../../../correspondence/presentation/screens/correspondence_overview_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_mine_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_tracking_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_incoming_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_outgoing_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_archive_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_report_screen.dart';
import '../widgets/components/home_mobile_profile_view.dart';
import '../widgets/components/home_mobile_modules_view.dart';
import '../widgets/components/home_organization_view.dart';
import '../widgets/components/home_desktop_users_view.dart';
import '../widgets/components/home_mobile_dashboard_view.dart';
import '../widgets/components/home_desktop_dashboard_view.dart';
import '../../../shared_docs/presentation/shared_documents_screen.dart';
import '../../../shared_docs/presentation/shared_nas_screen.dart';
import '../../../social/presentation/widgets/components/social_feed_view.dart';
import '../../../calendar/presentation/screens/calendar_screen.dart';
import '../../../report/presentation/screens/report_list_screen.dart';
import '../../../mail/presentation/screens/mail_screen.dart';
import '../../../organization/presentation/screens/org_chart_workspace_screen.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/widgets/user_avatar.dart';
import '../../../../core/app_update/app_update_service.dart';
import '../../../../core/app_update/app_update_widgets.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import '../../../../core/theme/web_theme/brand_slot_icons.dart';
import '../../../../core/theme/web_theme/mobile_icon_slots.dart';
import '../../../audit/presentation/screens/audit_log_screen.dart';
import '../../../account/presentation/widgets/staff_contact_gate.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with WidgetsBindingObserver {
  // Navigation states
  int _mobileNavIndex = 0; // 0: Home, 1: Modules, 2: People, 3: Profile
  String _desktopTab = 'Dashboard';

  final PlatformService _platformService = PlatformService();

  // Data states
  List<TenantUser> _users = [];
  List<ModuleCatalogItem> _modules = [];
  OrganizationSnapshot? _orgSnapshot;
  bool _isLoadingData = false;
  HomeModuleStats? _moduleStats;
  List<HrmRequestItem> _pendingHrmRequestsRaw = [];
  Map<String, DirectApprovalSummary> _directApprovals = const {};

  /// Thẻ "Đơn từ": chỉ đơn thật sự cần tôi hành động (bỏ đơn tôi đã duyệt phần mình / vừa duyệt).
  List<HrmRequestItem> get _pendingHrmRequests {
    final c = HrmCapabilities.instance;
    return requestsNeedingMyAction(
      _pendingHrmRequestsRaw,
      direct: _directApprovals,
      hiddenKeys: ApprovalHiddenStore.instance.keys,
      caps: (
        userId: c.userId,
        approveAll: c.can('hrm.request.approve.all'),
        approve: c.can('hrm.request.approve'),
        loaded: c.loaded,
      ),
    );
  }

  void _onApprovalHiddenChanged() {
    if (mounted) setState(() {});
  }

  final ModuleBusinessService _businessService = ModuleBusinessService();
  final HrmService _hrmService = HrmService();
  DateTime? _lastDataLoadTime;

  final ScrollController _attentionScrollController = ScrollController();
  final ScrollController _requestsScrollController = ScrollController();
  final ScrollController _homeOrgScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ApprovalHiddenStore.instance.addListener(_onApprovalHiddenChanged);
    _hydrateCachedCoreData();
    _loadAllPlatformData();
    // Tệp chia sẻ từ app khác: chỉ mở màn chọn người nhận khi Trang chủ đã dựng xong (đăng nhập xong màn đăng nhập thay cả
    // ngăn xếp bằng Trang chủ, mở sớm hơn là bị xoá mất).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      IncomingShareService.instance.homeReady();
      // Nhân viên bắt buộc có số di động (Hồ sơ cá nhân) + email cá nhân đã xác nhận; kiểm lại mỗi lần mở app tới khi đủ.
      if (mounted) unawaited(StaffContactGate.check(context));
    });
  }

  /// Nạp nhanh dữ liệu đã cache trên máy để Trang chủ hiện ngay lập tức (0ms) trước khi đồng bộ mạng.
  Future<void> _hydrateCachedCoreData() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cachedModules = prefs.getString('cached_module_catalog_json');
      final cachedUsers = prefs.getString('cached_tenant_users_json');
      List<ModuleCatalogItem>? modules;
      List<TenantUser>? users;
      if (cachedModules != null && cachedModules.isNotEmpty) {
        final raw = jsonDecode(cachedModules);
        if (raw is List && raw.isNotEmpty) {
          modules = raw.map((e) => ModuleCatalogItem.fromJson(e as Map<String, dynamic>)).toList();
        }
      }
      if (cachedUsers != null && cachedUsers.isNotEmpty) {
        final raw = jsonDecode(cachedUsers);
        if (raw is List && raw.isNotEmpty) {
          users = raw.map((e) => TenantUser.fromJson(e as Map<String, dynamic>)).toList();
        }
      }
      if (!mounted) return;
      if (modules != null || users != null) {
        setState(() {
          if (modules != null && _modules.isEmpty) _modules = modules;
          if (users != null && _users.isEmpty) _users = users;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    ApprovalHiddenStore.instance.removeListener(_onApprovalHiddenChanged);
    WidgetsBinding.instance.removeObserver(this);
    _attentionScrollController.dispose();
    _requestsScrollController.dispose();
    _homeOrgScrollController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      final now = DateTime.now();
      // Auto-resync when returning to foreground if more than 20 seconds elapsed
      if (_lastDataLoadTime == null || now.difference(_lastDataLoadTime!).inSeconds > 20) {
        _resyncOnResume();
      }
    }
  }

  Future<void> _resyncOnResume() async {
    if (mounted) {
      _loadAllPlatformData(silent: true);
    }
  }

  bool _canAttend(BuildContext context) {
    // If modules catalog is loaded and explicitly doesn't have active HRM, hide
    if (_modules.isNotEmpty && !_hasModule('hrm')) {
      return false;
    }
    final auth = context.watch<AuthProvider>();
    // Admins and owners can always attend/test attendance
    if (auth.isAdmin || auth.isTenantAdmin || auth.isPlatformAdmin) {
      return true;
    }
    final hrmCaps = context.watch<HrmCapabilities>();
    // Allow if user has HRM permission, or if capabilities are still loading / cache is empty
    if (!hrmCaps.loaded || hrmCaps.actions.isEmpty) {
      return true;
    }
    return hrmCaps.pageAllowed('/my-work') ||
        hrmCaps.can('hrm.self.read') ||
        hrmCaps.can('hrm.self.attendance') ||
        hrmCaps.can('hrm.attendance.read');
  }

  /// The catalog is already filtered by the server to the modules this user's roles can open.
  bool _hasModule(String key) {
    if (_modules.isEmpty) return true;
    final k = key.toLowerCase();
    return _modules.any((m) {
      final mk = m.key.toLowerCase();
      if (k == 'hrm') {
        return (mk == 'hrm' ||
                mk == 'human-resource' ||
                mk == 'human_resource' ||
                mk.contains('hrm')) &&
            m.isActive;
      }
      return (mk == k || mk.replaceAll('-', '_') == k.replaceAll('-', '_')) &&
          m.isActive;
    });
  }

  Future<void> _loadOrgSnapshotIfNeeded() async {
    if (_orgSnapshot != null && _orgSnapshot!.nodes.isNotEmpty) return;
    try {
      final snap = await _platformService.getOrganizationSnapshot();
      if (!mounted) return;
      if (snap.nodes.isNotEmpty || _orgSnapshot == null) {
        setState(() => _orgSnapshot = snap);
      }
    } catch (_) {}
  }

  Future<void> _loadAllPlatformData({bool silent = false}) async {
    // Tuỳ chỉnh khối chào của người dùng (không chặn việc tải Trang chủ; lỗi thì giữ giao diện cũ).
    unawaited(HomeHeroController.instance.load());
    if (!silent && _modules.isEmpty) {
      setState(() => _isLoadingData = true);
    }

    // 1. Chỉ chờ đúng 2 API chính nhẹ nhất của Trang chủ (danh mục phân hệ + người dùng)
    await Future.wait([
      _platformService.getModuleCatalog().then((newModules) {
        if (!mounted) return;
        if (newModules.isNotEmpty || _modules.isEmpty) {
          setState(() => _modules = newModules);
        }
      }),
      _platformService.getTenantUsers().then((newUsers) {
        if (!mounted) return;
        if (newUsers.isNotEmpty || _users.isEmpty) {
          setState(() => _users = newUsers);
        }
      }),
    ]);

    if (mounted) {
      setState(() {
        _isLoadingData = false;
        _lastDataLoadTime = DateTime.now();
      });
    }

    // 2. Các API phụ phục vụ đúng các thẻ đang hiển thị trên Trang chủ chạy ngầm (không chặn spinner)
    _loadHomeBackgroundStats();
  }

  /// Chạy ngầm các thống kê phụ theo đúng phân hệ đang bật; các API nặng không dùng trên Mobile Trang chủ
  /// (materials?all=true, maintenance schedules, org snapshot) chỉ tải khi mở đúng mục đó hoặc ở chế độ Desktop.
  void _loadHomeBackgroundStats() {
    if (!mounted) return;
    final isDesktop = MediaQuery.sizeOf(context).width >= 900;

    if (_hasModule('hrm')) {
      final capsFuture = HrmCapabilities.instance.load(force: true).catchError((_) {});
      Future.wait<Object?>([
        _hrmService.getRequests(status: 'pending').catchError((_) => <HrmRequestItem>[]),
        HrmApprovalProgressService.instance.fetchDirectApprovals(),
        capsFuture,
      ]).then((res) {
        if (!mounted) return;
        setState(() {
          _pendingHrmRequestsRaw = res[0] as List<HrmRequestItem>;
          _directApprovals = res[1] as Map<String, DirectApprovalSummary>;
        });
      });
    }

    if (_hasModule('procedure') || _hasModule('procedure-engine')) {
      _businessService.getProcedureWorkspace().then((ws) {
        if (!mounted) return;
        setState(() {
          _moduleStats = (_moduleStats ?? const HomeModuleStats()).copyWith(
            procedureInstances: ws.instances,
            publishedDefinitions: ws.definitions.where((d) => d.status == 'published').length,
          );
        });
      }).catchError((_) {});
    }

    if (_hasModule('maintenance')) {
      _businessService.getMaintenanceIncidents().then((incidents) {
        if (!mounted) return;
        setState(() {
          _moduleStats = (_moduleStats ?? const HomeModuleStats()).copyWith(incidents: incidents);
        });
      }).catchError((_) {});
    }

    // Desktop dashboard cần thêm sơ đồ tổ chức, lịch bảo trì và tồn kho; Mobile chỉ tải khi người dùng mở mục tương ứng.
    if (isDesktop) {
      _loadOrgSnapshotIfNeeded();
      if (_hasModule('maintenance')) {
        _businessService.getMaintenanceSchedules().then((schedules) {
          if (!mounted) return;
          setState(() {
            _moduleStats = (_moduleStats ?? const HomeModuleStats()).copyWith(schedules: schedules);
          });
        }).catchError((_) {});
      }
      if (_hasModule('inventory')) {
        _businessService.getInventoryMaterials().then((materials) {
          if (!mounted) return;
          setState(() {
            _moduleStats = (_moduleStats ?? const HomeModuleStats()).copyWith(materials: materials);
          });
        }).catchError((_) {});
      }
    }

    // Pre-warm nhẹ nhàng quyền & danh mục (CRM / Tài chính / Kho) sau 600ms để vào các mục con không phải chờ /status.
    Future<void>.delayed(const Duration(milliseconds: 600), () {
      if (!mounted) return;
      if (_hasModule('crm') || _hasModule('sales')) {
        CrmScope.instance.ensureStatus().then((s) {
          if (s != null && s.tablesReady) CrmScope.instance.ensureDirectory();
        }).catchError((_) {});
      }
      if (_hasModule('finance')) {
        FinanceScope.instance.ensureCapabilities().catchError((_) => null);
      }
      if (_hasModule('inventory')) {
        InventoryScope.instance.ensureCapabilities().catchError((_) => InventoryScope.instance.capabilities.value);
      }
    });
  }


  void _openModule(String key) {
    if (key == 'procedure' || key == 'procedure-engine') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ProcedureScreen()));
    } else if (key == 'inventory') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const InventoryScreen()));
    } else if (key == 'maintenance') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MaintenanceScreen()));
    } else if (key == 'power-quality') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MainAnalysisScreen()));
    } else if (key == 'hrm' || key == 'human-resource') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const HrmHubScreen()));
    } else if (key == 'attendance' || key == 'hrm-attendance') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceScreen()));
    } else if (key == 'requests' || key == 'hrm-requests' || key == 'my-requests' || key == 'don-tu') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MyRequestsScreen()));
    } else if (key == 'approvals' || key == 'hrm-approvals') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const HrmHubScreen(initialTabIndex: 2)));
    } else if (key == 'employees' || key == 'shifts' || key == 'payslips') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const HrmHubScreen(initialTabIndex: 3)));
    } else if (key == 'roles' || key == 'permissions' || key == 'role-permission' || key == 'authorization' || key == 'rbac') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const RolePermissionScreen()));
    } else if (key == 'my-tasks' || key == 'cong-viec-cua-toi') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 0)));
    } else if (key == 'tasks' || key == 'standalone-tasks' || key == 'cong-viec' || key == 'other-tasks' || key == 'cong-viec-khac') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 1)));
    } else if (key == 'workspace' || key == 'projects' || key == 'project' || key == 'du-an') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 2)));
    } else if (key == 'customers' || key == 'contracts' || key == 'khach-hang' || key == 'hop-dong') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 3)));
    } else if (key == 'shared' || key == 'tai-lieu-cong-ty' || key == 'company-documents') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SharedDocumentsScreen()));
    } else if (key == 'nas' || key == 'kho-nas' || key == 'nas-storage') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const SharedNasScreen()));
    } else if (key == 'documents' || key == 'tai-lieu') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 4)));
    } else if (key == 'workspace-reports' || key == 'bao-cao-cong-viec') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 5)));
    } else if (key == 'crm' || key == 'sales' || key == 'ban-hang' || key == 'khach-hang-crm') {
      // Web: vào `/modules/crm` không hash thì mở trang mặc định (Khách hàng).
      CrmRoutes.open(context, kCrmDefaultView);
    } else if (key == 'report' || key == 'reports' || key == 'bao-cao') {
      // Ứng dụng lõi Báo cáo tuỳ biến (web `/reports`): danh sách và xem báo cáo.
      Navigator.push(context, MaterialPageRoute(builder: (_) => const ReportListScreen()));
    } else if (key == 'mail' || key == 'thu' || key == 'email') {
      // Ứng dụng lõi Mail (web `/mail`): hộp thư công ty qua IMAP/SMTP.
      Navigator.push(context, MaterialPageRoute(builder: (_) => const MailScreen()));
    } else if (key == 'calendar' || key == 'lich-bieu' || key == 'lb') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CalendarScreen()));
    } else if (key == 'assistant' || key == 'savina-agent' || key == 'ai' || key == 'tro-ly') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const AssistantChatScreen()));
    } else if (key == 'correspondence' || key == 'van-thu' || key == 'correspondence/overview') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceOverviewScreen()));
    } else if (key == 'correspondence/mine') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceMineScreen()));
    } else if (key == 'correspondence/tracking' || key == 'theo-doi-don-doc') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceTrackingScreen()));
    } else if (key == 'correspondence/incoming' || key == 'cong-van-den') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceIncomingScreen()));
    } else if (key == 'correspondence/outgoing' || key == 'cong-van-di') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceOutgoingScreen()));
    } else if (key == 'correspondence/archive' || key == 'kho-luu-tru') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceArchiveScreen()));
    } else if (key == 'correspondence/reports' || key == 'bao-cao-van-thu') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const CorrespondenceReportScreen()));
    } else if (key.startsWith('correspondence') || key == 'cong-van') {
      ScaffoldMessenger.of(context).hideCurrentSnackBar();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('home_shell.module_preparing'.tr(args: {'key': 'Văn thư & Sổ công văn'})),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('home_shell.module_preparing'.tr(args: {'key': key}))),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isDesktop = screenWidth >= 1024;
    final authProvider = context.watch<AuthProvider>();
    final userName = authProvider.fullName ?? 'home_shell.default_admin'.tr();
    final userInitials = userName.isNotEmpty ? userName[0].toUpperCase() : 'A';
    final tenantDisplay = (authProvider.tenantSlug ?? 'svn').toUpperCase();

    if (isDesktop) {
      return _buildDesktopLayout(authProvider, userName, userInitials, tenantDisplay);
    }

    // Mobile / Tablet layout
    return Scaffold(
      backgroundColor: WebPalette.neutral100,
      drawer: _buildMobileDrawer(authProvider, userName, userInitials, tenantDisplay),
      body: SafeArea(
        child: _isLoadingData
            ? const Center(child: CircularProgressIndicator())
            : _buildMobileBody(userName, userInitials, tenantDisplay),
      ),
      bottomNavigationBar: _buildMobileBottomBar(),
    );
  }

  // ==========================================
  // MOBILE NAVIGATION & BODY
  // ==========================================
  // ==========================================
  // MOBILE NAVIGATION & BODY
  // ==========================================
  Widget _buildMobileBottomBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      // Nhãn thanh dưới chỉ phóng tối đa 1.15x (còn lại tự co vừa ô) để 4 mục + nút giữa luôn vừa chiều ngang.
      child: MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.15)),
        child: SafeArea(
        top: false,
        child: SizedBox(
          height: 66,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              // Row of 4 Navigation Items
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  // Tab 0: Trang chủ
                  _buildBottomNavItem(
                    slot: MobileIconSlots.shellHome,
                    icon: LucideIcons.house,
                    activeIcon: LucideIcons.house,
                    label: 'home_shell.nav.home'.tr(),
                    isSelected: _mobileNavIndex == 0,
                    onTap: () => setState(() => _mobileNavIndex = 0),
                  ),

                  // Tab 1: Phân hệ
                  _buildBottomNavItem(
                    slot: MobileIconSlots.navApplications,
                    icon: LucideIcons.layoutGrid,
                    activeIcon: LucideIcons.layoutGrid,
                    label: 'home_shell.nav.modules'.tr(),
                    isSelected: _mobileNavIndex == 1,
                    onTap: () => setState(() => _mobileNavIndex = 1),
                  ),

                  // Space in center for raised button
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: _canAttend(context) ? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceScreen())) : null,
                    child: const SizedBox(width: 68, height: 66),
                  ),

                  // Tab 2: Mạng nội bộ (Social Feed - Enterprise Social Network)
                  _buildBottomNavItem(
                    slot: MobileIconSlots.sidebarSocialFeed,
                    icon: LucideIcons.newspaper,
                    activeIcon: LucideIcons.newspaper,
                    label: 'home_shell.nav.social'.tr(),
                    isSelected: _mobileNavIndex == 2,
                    onTap: () => setState(() => _mobileNavIndex = 2),
                  ),

                  // Tài khoản
                  _buildBottomNavItem(
                    slot: MobileIconSlots.navAccount,
                    icon: LucideIcons.user,
                    activeIcon: LucideIcons.user,
                    label: 'home_shell.nav.account'.tr(),
                    isSelected: _mobileNavIndex == 3,
                    onTap: () => setState(() => _mobileNavIndex = 3),
                    // Chấm đỏ khi có bản mới (mục Phiên bản nằm trong tab Tài khoản).
                    updateDot: true,
                  ),
                ],
              ),

              // Raised Center Button: Chấm công (needs the HRM module and hrm.self.read, like the web "Công của tôi")
              if (_canAttend(context))
              Positioned(
                top: -18,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AttendanceScreen())),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 54,
                        height: 54,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          // Màu chủ đạo của công ty (như nút chính trên web), chữ/icon màu tương phản.
                          gradient: const LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              WebPalette.primary500,
                              WebPalette.primary600,
                            ],
                          ),
                          border: Border.all(color: Colors.white, width: 3.5),
                          boxShadow: [
                            BoxShadow(
                              color: WebPalette.primary500.withValues(alpha: 0.35),
                              blurRadius: 12,
                              offset: const Offset(0, 5),
                            ),
                          ],
                        ),
                        child: BrandSlotIcon.lucide(
                          MobileIconSlots.hrmPunch,
                          LucideIcons.fingerprint,
                          color: Theme.of(context).colorScheme.onPrimary,
                          size: 30,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'home_shell.nav.attendance'.tr(),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: WebPalette.neutral900,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }

  Widget _buildBottomNavItem({
    required String slot,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
    bool updateDot = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final glyph = BrandSlotIcon.lucide(
      slot,
      isSelected ? activeIcon : icon,
      size: 22,
      color: isSelected ? scheme.onPrimary : WebPalette.neutral400,
    );
    // Mục đang chọn: viên nền màu chủ đạo của công ty, icon màu tương phản (như mục đang chọn trên web).
    final Widget iconWidget = isSelected
        ? DecoratedBox(
            decoration: BoxDecoration(color: scheme.primary, borderRadius: BorderRadius.circular(999)),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2), child: glyph),
          )
        : glyph;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        splashColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              updateDot ? AppUpdateDot(controller: AppUpdateService.instance.controller, child: iconWidget) : iconWidget,
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  maxLines: 1,
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                    color: isSelected ? WebPalette.neutral900 : WebPalette.neutral400,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMobileBody(String userName, String userInitials, String tenantDisplay) {
    switch (_mobileNavIndex) {
      case 0:
        return RefreshIndicator(
          onRefresh: _loadAllPlatformData,
          child: _buildMobileDashboardView(userName, userInitials, tenantDisplay),
        );
      case 1:
        return RefreshIndicator(
          onRefresh: _loadAllPlatformData,
          child: _buildMobileModulesView(),
        );
      case 2:
        return const SocialFeedView();
      case 3:
        return RefreshIndicator(
          onRefresh: _loadAllPlatformData,
          child: _buildMobileProfileView(userName, tenantDisplay),
        );
      default:
        return RefreshIndicator(
          onRefresh: _loadAllPlatformData,
          child: _buildMobileDashboardView(userName, userInitials, tenantDisplay),
        );
    }
  }

  // ==========================================
  // MOBILE VIEW 1: HOME DASHBOARD (Synchronized with React Web)
  // ==========================================
  Widget _buildMobileDashboardView(String userName, String userInitials, String tenantDisplay) {
    return HomeMobileDashboardView(
      userName: userName,
      userInitials: userInitials,
      tenantDisplay: tenantDisplay,
      users: _users,
      modules: _modules,
      orgSnapshot: _orgSnapshot,
      isLoadingData: _isLoadingData,
      moduleStats: _moduleStats,
      pendingRequests: _pendingHrmRequests,
      attentionScrollController: _attentionScrollController,
      requestsScrollController: _requestsScrollController,
      homeOrgScrollController: _homeOrgScrollController,
      onOpenModule: _openModule,
      onNavigateTab: (idx) => setState(() => _mobileNavIndex = idx),
      onRefreshRequests: _loadAllPlatformData,
    );
  }

  // ==========================================
  // MOBILE VIEW 2: MODULES CATALOG (GRID MENU STYLE LIKE IMAGE 1)
  // ==========================================
  Widget _buildMobileModulesView() {
    return HomeMobileModulesView(
      modules: _modules,
      modulesLoaded: !_isLoadingData,
      onSelectOrgChart: () => setState(() => _mobileNavIndex = 2),
      onOpenDashboard: () => setState(() => _mobileNavIndex = 0),
      onOpenModule: _openModule,
    );
  }

  // ==========================================
  // MOBILE VIEW 4: PROFILE & SETTINGS
  // ==========================================
  Widget _buildMobileProfileView(String userName, String tenantDisplay) {
    return HomeMobileProfileView(
      userName: userName,
      tenantDisplay: tenantDisplay,
    );
  }

  // ==========================================
  // MOBILE NAVIGATION DRAWER (1:1 Web Sidebar)
  // ==========================================
  Widget _buildMobileDrawer(AuthProvider auth, String userName, String userInitials, String tenantDisplay) {
    return Drawer(
      backgroundColor: WebPalette.neutral900,
      child: SafeArea(
        child: Column(
          children: [
            // Header with tenant info
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
              decoration: const BoxDecoration(
                border: Border(bottom: BorderSide(color: WebPalette.neutral800)),
              ),
              child: Row(
                children: [
                  UserAvatar(
                    userId: auth.userId,
                    name: userName,
                    size: 42,
                    background: WebPalette.info500,
                    foreground: Colors.white,
                    fontSize: 18,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          userName,
                          style: const TextStyle(color: Colors.white, fontSize: 14.5, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Quản trị viên · $tenantDisplay',
                          style: const TextStyle(color: WebPalette.neutral400, fontSize: 11.5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            // Navigation List matching 1:1 Web Sidebar
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                children: [
                  // MỤC 1: TỔNG QUAN & ỨNG DỤNG
                  _buildDrawerSectionTitle('TỔNG QUAN & ỨNG DỤNG'),
                  _buildDrawerItem(
                    title: 'Bảng điều khiển',
                    slot: MobileIconSlots.navDashboard,
                    icon: LucideIcons.layoutGrid,
                    isSelected: _mobileNavIndex == 0,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _mobileNavIndex = 0);
                    },
                  ),
                  _buildDrawerItem(
                    title: 'Mạng nội bộ',
                    slot: MobileIconSlots.sidebarSocialFeed,
                    icon: LucideIcons.newspaper,
                    isSelected: _mobileNavIndex == 2,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _mobileNavIndex = 2);
                    },
                  ),
                  _buildDrawerItem(
                    title: 'Ứng dụng phân hệ',
                    slot: MobileIconSlots.navApplications,
                    icon: LucideIcons.package,
                    isSelected: _mobileNavIndex == 1,
                    onTap: () {
                      Navigator.pop(context);
                      setState(() => _mobileNavIndex = 1);
                    },
                  ),

                  const SizedBox(height: 18),

                  // MỤC 2: TỔ CHỨC & BỘ MÁY
                  if (auth.canViewOrganization) ...[
                    _buildDrawerSectionTitle('TỔ CHỨC & BỘ MÁY'),
                    _buildDrawerItem(
                      title: 'Sơ đồ tổ chức',
                      slot: MobileIconSlots.navOrganization,
                      icon: LucideIcons.workflow,
                      onTap: () {
                        Navigator.pop(context);
                        if (_orgSnapshot != null) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => OrgChartWorkspaceScreen(snapshot: _orgSnapshot!),
                            ),
                          );
                        } else {
                          _loadOrgSnapshotIfNeeded();
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => Scaffold(
                                appBar: AppBar(title: Text('home_shell.nav.org'.tr())),
                                body: _buildOrganizationView(),
                              ),
                            ),
                          );
                        }
                      },
                    ),
                    const SizedBox(height: 18),
                  ],

                  // MỤC 3: QUẢN TRỊ DANH TÍNH & TRUY CẬP
                  if (auth.canViewUsers || auth.canViewRoles || auth.isTenantAdmin) ...[
                    _buildDrawerSectionTitle('QUẢN TRỊ DANH TÍNH & TRUY CẬP'),
                    if (auth.canViewUsers)
                      _buildDrawerItem(
                        title: 'Tài khoản người dùng',
                        slot: MobileIconSlots.navUsers,
                        icon: LucideIcons.users,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const UserManagementScreen()));
                        },
                      ),
                    if (auth.canViewRoles)
                      _buildDrawerItem(
                        title: 'Vai trò & phân quyền',
                        slot: MobileIconSlots.navAuthorization,
                        icon: LucideIcons.shield,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const RolePermissionScreen()));
                        },
                      ),
                    // Nhật ký hoạt động của mọi người: chỉ quản trị doanh nghiệp (vai trò hệ thống), như web.
                    if (auth.isTenantAdmin)
                      _buildDrawerItem(
                        title: 'Nhật ký hoạt động',
                        slot: MobileIconSlots.navAudit,
                        icon: LucideIcons.scrollText,
                        onTap: () {
                          Navigator.pop(context);
                          Navigator.push(context, MaterialPageRoute(builder: (_) => const AuditLogScreen(admin: true)));
                        },
                      ),
                  ],
                ],
              ),
            ),

            // Logout Footer
            const Divider(color: WebPalette.neutral800, height: 1),
            Padding(
              padding: const EdgeInsets.all(16),
              child: InkWell(
                onTap: () async {
                  await auth.logout();
                  if (mounted) {
                    Navigator.pushAndRemoveUntil(
                      context,
                      MaterialPageRoute(builder: (context) => const LoginScreen()),
                      (route) => false,
                    );
                  }
                },
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 16),
                  decoration: BoxDecoration(
                    border: Border.all(color: WebPalette.neutral800),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.shellLogout, LucideIcons.logOut, color: Colors.white60, size: 18),
                      const SizedBox(width: 8),
                      const Text(
                        'Đăng xuất',
                        style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDrawerSectionTitle(String title) {
    return Padding(
      padding: const EdgeInsets.only(left: 10, right: 10, bottom: 8, top: 4),
      child: Text(
        title,
        style: const TextStyle(
          color: WebPalette.neutral500,
          fontSize: 11,
          fontWeight: FontWeight.bold,
          letterSpacing: 0.8,
        ),
      ),
    );
  }

  Widget _buildDrawerItem({
    required String title,
    required String slot,
    required IconData icon,
    bool isSelected = false,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? WebPalette.neutral800 : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              BrandSlotIcon.lucide(
                slot,
                icon,
                size: 20,
                color: isSelected ? Colors.white : WebPalette.neutral400,
              ),
              const SizedBox(width: 12),
              Text(
                title,
                style: TextStyle(
                  color: isSelected ? Colors.white : WebPalette.neutral300,
                  fontSize: 13.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // DESKTOP LAYOUT (Preserved for tablets / PCs)
  // ==========================================
  Widget _buildDesktopLayout(AuthProvider authProvider, String userName, String userInitials, String tenantDisplay) {
    return Scaffold(
      backgroundColor: AppColors.slate50,
      body: Row(
        children: [
          _buildSidebar(authProvider),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildHeader(userName),
                Expanded(
                  child: _isLoadingData
                      ? const Center(child: CircularProgressIndicator())
                      : RefreshIndicator(
                          onRefresh: _loadAllPlatformData,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(24),
                            physics: const AlwaysScrollableScrollPhysics(),
                            child: _buildCurrentTabView(userName),
                          ),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCurrentTabView(String userName) {
    switch (_desktopTab) {
      case 'Dashboard':
        return _buildDashboardView(userName);
      case 'Ứng dụng':
        return _buildApplicationsView();
      case 'Sơ đồ tổ chức':
        return _buildOrganizationView();
      case 'Người dùng':
        return _buildUsersView();
      case 'Vai trò & Phân quyền':
        return const RolePermissionScreen();
      case 'Nhật ký hoạt động':
        return const AuditLogScreen(admin: true);
      case 'Báo cáo':
        return const MainAnalysisScreen();
      case 'Cài đặt':
        return _buildSettingsView();
      default:
        return _buildDashboardView(userName);
    }
  }

  // Desktop Sidebar
  Widget _buildSidebar(AuthProvider auth) {
    final tenantDisplay = (auth.tenantSlug ?? 'svn').toLowerCase();

    return Container(
      width: 260,
      color: AppColors.slate900,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppColors.slate800)),
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: Colors.blue.shade600,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Text('E', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 18)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Enterprise Portal',
                        style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.bold),
                      ),
                      Text(
                        'home_shell.tenant_admin_label'.tr(args: {'tenant': tenantDisplay}),
                        style: const TextStyle(color: AppColors.slate400, fontSize: 11),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              children: [
                _buildDesktopMenuItem('Dashboard', LucideIcons.layoutDashboard, slot: MobileIconSlots.navDashboard),
                _buildDesktopMenuItem('Ứng dụng', LucideIcons.layoutGrid, slot: MobileIconSlots.navApplications),
                if (auth.canViewOrganization) _buildDesktopMenuItem('Sơ đồ tổ chức', LucideIcons.network, slot: MobileIconSlots.navOrganization),
                if (auth.canViewUsers) _buildDesktopMenuItem('Người dùng', LucideIcons.users, slot: MobileIconSlots.navUsers),
                if (auth.canViewRoles) _buildDesktopMenuItem('Vai trò & Phân quyền', LucideIcons.shieldCheck, slot: MobileIconSlots.navAuthorization),
                if (auth.isTenantAdmin) _buildDesktopMenuItem('Nhật ký hoạt động', LucideIcons.scrollText, slot: MobileIconSlots.navAudit),

                const SizedBox(height: 8),
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                  child: Text(
                    'home_shell.section_modules'.tr(),
                    style: TextStyle(color: AppColors.slate500, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                  ),
                ),
                if (_hasModule('workspace')) _buildModuleShortcut('home_shell.shortcut.workspace'.tr(), LucideIcons.briefcase, 'workspace'),
                if (_hasModule('procedure-engine') || _hasModule('procedure')) _buildModuleShortcut('home_shell.shortcut.procedure'.tr(), LucideIcons.network, 'procedure'),
                if (_hasModule('inventory')) _buildModuleShortcut('home_shell.shortcut.inventory'.tr(), LucideIcons.package, 'inventory'),
                if (_hasModule('maintenance')) _buildModuleShortcut('home_shell.shortcut.maintenance'.tr(), LucideIcons.wrench, 'maintenance'),
                _buildModuleShortcut('home_shell.shortcut.analysis'.tr(), LucideIcons.chartColumn, 'power-quality'),

                const SizedBox(height: 8),
                const Divider(color: AppColors.slate800, height: 1),
                const SizedBox(height: 8),

                _buildDesktopMenuItem('Báo cáo', LucideIcons.chartColumn, slot: MobileIconSlots.navReports),
                _buildDesktopMenuItem('Cài đặt', LucideIcons.settings, slot: MobileIconSlots.tabletSettings),
              ],
            ),
          ),
          const Divider(color: AppColors.slate800, height: 1),
          Padding(
            padding: const EdgeInsets.all(16),
            child: InkWell(
              onTap: () async {
                await auth.logout();
                if (mounted) {
                  Navigator.pushAndRemoveUntil(
                    context,
                    MaterialPageRoute(builder: (context) => const LoginScreen()),
                    (route) => false,
                  );
                }
              },
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                decoration: BoxDecoration(
                  border: Border.all(color: AppColors.slate800),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    BrandSlotIcon.lucide(MobileIconSlots.shellLogout, LucideIcons.logOut, color: Colors.white60, size: 18),
                    SizedBox(width: 8),
                    Text(
                      'home_shell.logout'.tr(),
                      style: TextStyle(color: Colors.white70, fontSize: 13, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _tabLabel(String id) {
    switch (id) {
      case 'Dashboard':
        return 'home_shell.tab.dashboard'.tr();
      case 'Ứng dụng':
        return 'home_shell.tab.apps'.tr();
      case 'Sơ đồ tổ chức':
        return 'home_shell.tab.org'.tr();
      case 'Người dùng':
        return 'home_shell.tab.users'.tr();
      case 'Vai trò & Phân quyền':
        return 'home_shell.tab.roles'.tr();
      case 'Báo cáo':
        return 'home_shell.tab.reports'.tr();
      case 'Cài đặt':
        return 'home_shell.tab.settings'.tr();
      default:
        return id;
    }
  }

  Widget _buildDesktopMenuItem(String title, IconData icon, {String? slot}) {
    final isActive = _desktopTab == title;
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        dense: true,
        leading: BrandSlotIcon.lucide(slot, icon, color: isActive ? Colors.white : AppColors.slate400, size: 18),
        title: Text(
          _tabLabel(title),
          style: TextStyle(
            color: isActive ? Colors.white : AppColors.slate300,
            fontWeight: isActive ? FontWeight.bold : FontWeight.normal,
            fontSize: 13,
          ),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        selected: isActive,
        selectedTileColor: Colors.white.withValues(alpha: 0.08),
        onTap: () => setState(() => _desktopTab = title),
      ),
    );
  }

  Widget _buildModuleShortcut(String title, IconData icon, String moduleKey) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        dense: true,
        leading: BrandSlotIcon.lucide(MobileIconSlots.forModuleKey(moduleKey), icon, color: AppColors.emerald, size: 18),
        title: Text(title, style: const TextStyle(color: AppColors.slate300, fontSize: 12.5)),
        trailing: const Icon(LucideIcons.chevronRight, size: 10, color: AppColors.slate500),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        onTap: () => _openModule(moduleKey),
      ),
    );
  }

  // Header
  Widget _buildHeader(String name) {
    return Container(
      height: 70,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppColors.slate200)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              Text(
                _tabLabel(_desktopTab),
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.slate800),
              ),
            ],
          ),
          Row(
            children: [
              IconButton(
                icon: BrandSlotIcon.lucide(MobileIconSlots.tabletRefresh, LucideIcons.refreshCw, color: AppColors.slate600, size: 20),
                tooltip: 'home_shell.reload_data'.tr(),
                onPressed: _loadAllPlatformData,
              ),
              const SizedBox(width: 8),
              UserAvatar(
                userId: AuthProvider.instance?.userId,
                name: name,
                size: 34,
                background: AppColors.slate200,
                foreground: AppColors.slate800,
                fontSize: 13,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // Desktop Dashboard
  Widget _buildDashboardView(String userName) {
    return HomeDesktopDashboardView(
      userName: userName,
      users: _users,
      modules: _modules,
      onOpenModule: _openModule,
      onSelectTab: (tab) => setState(() => _desktopTab = tab),
    );
  }

  // Applications
  Widget _buildApplicationsView() {
    return HomeDesktopApplicationsView(
      modules: _modules,
      platformService: _platformService,
      onOpenModule: _openModule,
      onRefresh: _loadAllPlatformData,
    );
  }

  // Users Management
  Widget _buildUsersView() {
    return HomeDesktopUsersView(
      users: _users,
      platformService: _platformService,
      onRefresh: _loadAllPlatformData,
    );
  }

  Widget _buildOrganizationView() {
    return HomeOrganizationView(
      snapshot: _orgSnapshot,
      platformService: _platformService,
      onRefresh: _loadAllPlatformData,
    );
  }

  Widget _buildSettingsView() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const SizedBox(height: 40),
          Icon(LucideIcons.settings, size: 48, color: AppColors.slate300),
          const SizedBox(height: 12),
          Text('home_shell.settings.title'.tr(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.slate800)),
          const SizedBox(height: 4),
          Text('home_shell.settings.subtitle'.tr(), style: TextStyle(fontSize: 12, color: AppColors.slate500)),
        ],
      ),
    );
  }
}

