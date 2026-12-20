import 'dart:async';
import 'package:flutter/material.dart';
import '../../data/models/procedure_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/services/module_business_service.dart';
import '../../../../core/theme/colors.dart';
import '../widgets/components/procedure_overview_widgets.dart';
import '../widgets/components/procedure_flow_diagram_card.dart';
import '../widgets/components/procedure_instances_view.dart';
import '../widgets/dialogs/procedure_modals.dart';
import '../services/procedure_runtime_api.dart';
import '../services/procedure_extras_api.dart';
import '../../utils/procedure_wbs_logic.dart';
import '../../../finance/presentation/utils/finance_csv_exporter.dart';
import 'procedure_settings_screen.dart';
import '../../../../shared/widgets/app_create_fab.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ProcedureScreen extends StatefulWidget {
  final int initialTab;
  final String initialStatusFilter;
  /// Mở thẳng chi tiết hồ sơ này khi vào màn (thông báo `/modules/procedure#workspace/<id>`).
  /// Nhận cả dạng `<id>:<hậu tố>` như mã đích của thông báo; không truyền thì giữ hành vi cũ.
  final String? initialInstanceId;
  const ProcedureScreen({
    super.key,
    this.initialTab = 1,
    this.initialStatusFilter = 'RUNNING',
    this.initialInstanceId,
  });

  /// Mã hồ sơ từ mã đích thông báo: bỏ phần sau dấu `:` (`<id>:<sự kiện>`), trống thì null.
  static String? normalizeInstanceId(String? raw) {
    final value = (raw ?? '').trim();
    if (value.isEmpty) return null;
    final id = value.contains(':') ? value.split(':').first.trim() : value;
    return id.isEmpty ? null : id;
  }

  @override
  State<ProcedureScreen> createState() => _ProcedureScreenState();
}

class _ProcedureScreenState extends State<ProcedureScreen> {
  final ModuleBusinessService _service = ModuleBusinessService();
  List<ProcedureInstance> _instances = [];
  List<ProcedureDefinition> _definitions = [];
  /// Quyền của người dùng trong module (`permissions` của `GET /workspace`).
  Map<String, dynamic> _permissions = const {};
  bool _isExporting = false;
  String? _selectedDefinitionId;
  bool _isLoading = true;
  late String _selectedStatusFilter;
  String _selectedSlaFilter = 'ALL';
  String _selectedSourceFilter = 'ALL';
  String _searchQuery = '';
  late int _activeTab;
  bool _groupByProject = true;
  final Set<String> _collapsedProjects = {};
  bool _bulkMode = false;
  final Set<String> _selectedIds = {};
  bool _isBusyAction = false;
  late final PollingController _livePoll;
  Timer? _historySearchDebounce;

  // Phân trang 15 mục/trang + Lịch sử 1Office (GET /api/procedure/v1/history)
  static const int _pageSize = 15;
  int _nativePage = 0;
  int _historyPage = 0;
  bool _historyLoading = false;
  ProcedureHistoryPage _historyData = const ProcedureHistoryPage();
  ProcedureHistoryCounts _historyCounts = const ProcedureHistoryCounts();

  String? get _historyStatusParam {
    switch (_selectedStatusFilter) {
      case 'COMPLETED':
        return 'completed';
      case 'CANCELLED':
        return 'cancelled';
      case 'ALL':
        return 'all';
      default:
        return null;
    }
  }

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _selectedStatusFilter = widget.initialStatusFilter;
    _loadData();
    _livePoll = PollingController(name: 'procedure_list', interval: const Duration(seconds: 15), onTick: _silentRefresh)..start();
    final initialId = ProcedureScreen.normalizeInstanceId(widget.initialInstanceId);
    if (initialId != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialInstance(initialId));
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Màn hình bị che (route khác đè lên / tab ẩn) thì tạm dừng polling, hiện lại thì chạy bù một lần.
    syncPollingVisibility(_livePoll, context);
  }

  /// Mở chi tiết hồ sơ được chỉ định (một lần), làm mới danh sách sau khi xử lý trong sheet.
  Future<void> _openInitialInstance(String id) async {
    final instance = await _service.getProcedureInstance(id);
    if (!mounted) return;
    if (instance == null) {
      _showSnack('procedure.notification.open_failed'.tr(), isError: true);
      return;
    }
    showProcedureDetailSheet(
      context: context,
      initialItem: instance,
      service: _service,
      onDataChanged: _loadData,
    );
  }

  @override
  void dispose() {
    _livePoll.dispose();
    _historySearchDebounce?.cancel();
    super.dispose();
  }

  Future<void> _silentRefresh() async {
    if (!mounted || _isLoading || _isBusyAction || _bulkMode) return;
    try {
      final ws = await _service.getProcedureWorkspace();
      if (mounted && !_bulkMode) {
        setState(() {
          _instances = ws.instances;
          _definitions = ws.definitions;
          _permissions = ws.permissions;
        });
      }
    } catch (_) {}
  }

  /// Xuất danh sách hồ sơ đang hiển thị (web `exportExcel`): máy chủ lọc theo quyền xuất, tệp chia sẻ qua hệ thống.
  Future<void> _exportVisible() async {
    final ids = _filteredList.map((e) => e.id).toList();
    if (ids.isEmpty || _isExporting) return;
    setState(() => _isExporting = true);
    final res = await ProcedureExtrasApi.exportInstances(_service.dio, ids);
    if (!mounted) return;
    if (res.error != null) {
      setState(() => _isExporting = false);
      _showSnack(res.error!, isError: true);
      return;
    }
    if (res.rows.isEmpty) {
      setState(() => _isExporting = false);
      _showSnack('procedure.export.empty'.tr());
      return;
    }
    try {
      final table = ProcedureWbsLogic.exportTable(res.rows, _exportStatusLabel, _exportDate);
      final now = DateTime.now();
      final stamp = '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      await FinanceCsvExporter.share('Workspace_Ho_So_$stamp', table);
    } catch (_) {
      if (mounted) _showSnack('procedure.export.failed'.tr(), isError: true);
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  static String _exportStatusLabel(String status) {
    switch (status) {
      case 'running':
        return 'procedure.status.running'.tr();
      case 'completed':
        return 'procedure.status.completed'.tr();
      case 'rejected':
        return 'procedure.status.rejected'.tr();
      case 'cancelled':
        return 'procedure.status.cancelled'.tr();
      case 'reversed':
        return 'procedure.status.reversed'.tr();
      default:
        return status;
    }
  }

  static String _exportDate(String iso) {
    final d = DateTime.tryParse(iso)?.toLocal();
    if (d == null) return iso;
    String two(int v) => v.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  Future<void> _openSettings() async {
    final used = _definitions.map((d) => d.category).whereType<String>().where((c) => c.isNotEmpty).toSet();
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ProcedureSettingsScreen(service: _service, usedGroupCodes: used)));
    if (mounted) _loadData();
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 12.5)),
        backgroundColor: isError ? WebPalette.danger500 : WebPalette.success500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _handleQuickAction(ProcedureInstance item, String action) async {
    if (_isBusyAction) return;
    if (action == 'withdraw') {
      final stepName = item.authorization?.withdrawStepName ?? 'trước';
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('procedure.action.withdraw'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.warning600Xd97706)),
          content: Text('procedure.detail.withdraw_confirm_message'.tr(args: {'stepName': stepName})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.close'.tr())),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: WebPalette.warning500, foregroundColor: Colors.white),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('procedure.action.withdraw'.tr()),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    setState(() => _isBusyAction = true);
    final res = await ProcedureRuntimeApi.applyAction(
      _service.dio,
      instanceId: item.id,
      action: action,
    );
    if (!mounted) return;
    setState(() => _isBusyAction = false);
    if (res.isSuccess) {
      _showSnack('procedure.action.success'.tr(args: {'action': action}));
      await _loadData();
    } else {
      _showSnack(res.errorMessage ?? 'procedure.action.failed'.tr(), isError: true);
    }
  }

  Future<void> _handleBulkAction(String action) async {
    if (_selectedIds.isEmpty || _isBusyAction) return;
    setState(() => _isBusyAction = true);
    final res = await ProcedureRuntimeApi.bulkAction(
      _service.dio,
      action: action,
      instanceIds: _selectedIds.toList(),
    );
    if (!mounted) return;
    setState(() {
      _isBusyAction = false;
      _bulkMode = false;
      _selectedIds.clear();
    });
    if (res.errorMessage != null) {
      _showSnack(res.errorMessage!, isError: true);
    } else {
      _showSnack(
        'procedure.bulk.result_summary'.tr(args: {
          'succeeded': res.succeededIds.length,
          'skipped': res.skipped.length,
        }),
      );
      await _loadData();
    }
  }

  // Tải dữ liệu thật 100% từ API, không sử dụng dữ liệu mock
  Future<void> _loadData() async {
    final cached = ModuleBusinessService.cachedProcedureWorkspace;
    if (cached != null && _instances.isEmpty) {
      setState(() {
        _instances = cached.instances;
        _definitions = cached.definitions;
        _permissions = cached.permissions;
        final validDefs = _definitions.where((d) => d.steps.isNotEmpty).toList();
        if (_selectedDefinitionId == null || !validDefs.any((d) => d.id == _selectedDefinitionId)) {
          _selectedDefinitionId = validDefs.isNotEmpty ? validDefs.first.id : null;
        }
        _isLoading = false;
      });
    } else if (_instances.isEmpty) {
      setState(() => _isLoading = true);
    }
    try {
      final histStatus = _historyStatusParam ?? 'all';
      final results = await Future.wait([
        _service.getProcedureWorkspace(),
        ProcedureRuntimeApi.loadHistory(
          _service.dio,
          status: histStatus,
          q: _historyStatusParam != null ? _searchQuery : null,
          offset: _historyStatusParam != null ? _historyPage * _pageSize : 0,
          limit: _historyStatusParam != null ? _pageSize : 1,
        ),
      ]);
      final ws = results[0] as ProcedureWorkspaceData;
      final hist = results[1] as ProcedureHistoryPage;
      if (mounted) {
        setState(() {
          _instances = ws.instances;
          _definitions = ws.definitions;
          _permissions = ws.permissions;
          _historyCounts = hist.counts;
          if (_historyStatusParam != null) {
            _historyData = hist;
          }
          final validDefs = _definitions.where((d) => d.steps.isNotEmpty).toList();
          if (_selectedDefinitionId == null ||
              !validDefs.any((d) => d.id == _selectedDefinitionId)) {
            _selectedDefinitionId = validDefs.isNotEmpty ? validDefs.first.id : null;
          }
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _loadHistoryPage({bool resetPage = false}) async {
    final status = _historyStatusParam;
    if (status == null) return;
    if (resetPage) _historyPage = 0;
    if (mounted) setState(() => _historyLoading = true);
    final page = await ProcedureRuntimeApi.loadHistory(
      _service.dio,
      status: status,
      q: _searchQuery,
      offset: _historyPage * _pageSize,
      limit: _pageSize,
    );
    if (!mounted) return;
    if (_historyStatusParam != status) return;
    setState(() {
      _historyData = page;
      _historyCounts = page.counts;
      _historyLoading = false;
    });
  }

  List<ProcedureInstance> get _filteredList {
    return _instances.where((item) {
      // 1. Tìm kiếm theo mã hồ sơ, tiêu đề, tên quy trình, người tạo
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final matches = item.title.toLowerCase().contains(q) ||
            item.code.toLowerCase().contains(q) ||
            item.definitionName.toLowerCase().contains(q) ||
            item.category.toLowerCase().contains(q) ||
            item.submitterDisplayName.toLowerCase().contains(q);
        if (!matches) return false;
      }

      // 2. Lọc theo Tab trạng thái (Đồng bộ 100% với Web Layout A)
      final currentUserId = AuthProvider.instance?.userId ?? '';
      if (_selectedStatusFilter == 'RUNNING') {
        if (!item.isMyActive(currentUserId)) return false;
      } else if (_selectedStatusFilter == 'SLA_RISK') {
        if (!item.isMyActive(currentUserId)) return false;
        if (!item.isSlaWarning &&
            !item.isSlaBreached &&
            item.slaStatus != 'AT_RISK' &&
            item.slaStatus != 'BREACHED') {
          return false;
        }
      } else if (_selectedStatusFilter == 'WATCHING') {
        if (item.status != 'running' || item.isMyActive(currentUserId)) return false;
      } else if (_selectedStatusFilter == 'MINE_DONE') {
        if (!item.isMyDone(currentUserId)) return false;
      } else if (_selectedStatusFilter == 'COMPLETED') {
        if (!item.isCompleted) return false;
      } else if (_selectedStatusFilter == 'REJECTED') {
        if (item.status != 'rejected') return false;
      } else if (_selectedStatusFilter == 'CANCELLED') {
        if (item.status != 'cancelled') return false;
      } else if (_selectedStatusFilter == 'REVERSED') {
        if (item.status != 'reversed') return false;
      }
      // 'ALL' hiển thị tất cả

      // 3. Lọc theo Dropdown SLA
      if (_selectedSlaFilter == 'ON_TIME') {
        if (item.isSlaWarning ||
            item.isSlaBreached ||
            item.slaStatus == 'AT_RISK' ||
            item.slaStatus == 'BREACHED') {
          return false;
        }
      } else if (_selectedSlaFilter == 'AT_RISK') {
        if (!item.isSlaWarning && item.slaStatus != 'AT_RISK') {
          return false;
        }
      } else if (_selectedSlaFilter == 'BREACHED') {
        if (!item.isSlaBreached && item.slaStatus != 'BREACHED') {
          return false;
        }
      }

      // 4. Lọc theo Dropdown Nguồn
      if (_selectedSourceFilter == 'MANUAL') {
        if (item.source?.toUpperCase() == 'SYSTEM' ||
            item.source?.toLowerCase() == 'automated') {
          return false;
        }
      } else if (_selectedSourceFilter == 'SYSTEM') {
        if (item.source?.toUpperCase() != 'SYSTEM' &&
            item.source?.toLowerCase() != 'automated') {
          return false;
        }
      }

      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final title = _activeTab == 0 ? 'procedure.screen.title_overview'.tr() : 'procedure.screen.title_instances'.tr();
    final subtitle = _activeTab == 0
        ? 'procedure.screen.subtitle_overview'.tr()
        : 'procedure.screen.subtitle_instances'.tr();

    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(LucideIcons.arrowLeft),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
            ),
            Text(
              subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.slate400),
            ),
          ],
        ),
        actions: [
          if (_activeTab == 1 && _permissions['canExportInstances'] == true)
            IconButton(
              icon: _isExporting
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(LucideIcons.download),
              tooltip: 'procedure.export.tooltip'.tr(),
              onPressed: _isExporting || _filteredList.isEmpty ? null : _exportVisible,
            ),
          if (_permissions['canManageDefinitions'] == true)
            IconButton(
              icon: const Icon(LucideIcons.settings),
              tooltip: 'procedure.settings.title'.tr(),
              onPressed: _openSettings,
            ),
          IconButton(
            icon: const Icon(LucideIcons.refreshCw),
            tooltip: 'common.refresh'.tr(),
            onPressed: _loadData,
          ),
        ],
      ),
      floatingActionButton: _activeTab == 1
          ? AppCreateFab(
              heroTag: 'procedure_create_fab',
              label: 'procedure.create.btn_submit'.tr(),
              onPressed: () => showCreateProcedureInstanceDialog(
                context: context,
                definitions: _definitions,
                service: _service,
                onCreated: _loadData,
              ),
            )
          : null,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _activeTab == 0
              ? RefreshIndicator(
                  onRefresh: _loadData,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                    physics: const AlwaysScrollableScrollPhysics(),
                    child: _buildOverviewContent(),
                  ),
                )
              : Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                      child: _buildInstancesControls(),
                    ),
                    Expanded(
                      child: RefreshIndicator(
                        onRefresh: _loadData,
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
                          physics: const AlwaysScrollableScrollPhysics(),
                          child: _buildInstancesContent(),
                        ),
                      ),
                    ),
                  ],
                ),
    );
  }

  // ==========================================
  // TAB 0: TỔNG QUAN (OVERVIEW)
  // ==========================================
  Widget _buildOverviewContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Thống kê 4 thẻ trên cùng
        ProcedureTopMetrics(
          instances: _instances,
          definitions: _definitions,
        ),
        const SizedBox(height: 16),

        // 2. Việc cần làm
        ProcedureActionRequiredCard(
          instances: _instances,
          onItemTap: (item) => showProcedureDetailSheet(
            context: context,
            initialItem: item,
            service: _service,
            onDataChanged: _loadData,
          ),
        ),
        const SizedBox(height: 16),

        // 3. Hồ sơ theo trạng thái + SLA + Đang chờ vai nào
        ProcedureStatusDonutCard(instances: _instances),
        const SizedBox(height: 16),

        // 4. Hồ sơ theo quy trình
        ProcedureByDefinitionCard(instances: _instances),
        const SizedBox(height: 16),

        // 5. Sơ đồ luồng các bước quy trình + Chú thích RACI
        Builder(
          builder: (context) {
            final flowDefs = _definitions.where((d) => d.steps.isNotEmpty).toList();
            return ProcedureFlowDiagramCard(
              definitions: flowDefs,
              selectedDefinitionId: _selectedDefinitionId,
              onSelectProcedure: () => showProcedureSelectorBottomSheet(
                context: context,
                definitions: flowDefs,
                selectedDefinitionId: _selectedDefinitionId,
                onSelected: (defId) => setState(() => _selectedDefinitionId = defId),
              ),
            );
          },
        ),
        const SizedBox(height: 18),

        // Nút chuyển sang Hồ sơ xử lý
        InkWell(
          onTap: () {
            setState(() {
              _activeTab = 1;
              _selectedStatusFilter = 'RUNNING';
            });
          },
          borderRadius: BorderRadius.circular(14),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            decoration: BoxDecoration(
              color: WebPalette.neutral100Xeff6ff,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: WebPalette.info200Xbfdbfe),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(LucideIcons.clipboardList, size: 18, color: WebPalette.info500),
                const SizedBox(width: 8),
                Text(
                  'procedure.screen.view_all_instances'.tr(args: {'count': _instances.length}),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: WebPalette.info500,
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(LucideIcons.arrowRight, size: 16, color: WebPalette.info500),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }

  // ==========================================
  // TAB 1: DANH SÁCH HỒ SƠ XỬ LÝ (INSTANCES)
  // ==========================================
  Widget _buildInstancesControls() {
    return ProcedureSearchFilterControls(
      searchQuery: _searchQuery,
      onSearchChanged: (val) {
        setState(() {
          _searchQuery = val;
          _nativePage = 0;
          _historyPage = 0;
        });
        if (_historyStatusParam != null) {
          _historySearchDebounce?.cancel();
          _historySearchDebounce = Timer(const Duration(milliseconds: 300), () {
            if (mounted) _loadHistoryPage(resetPage: true);
          });
        }
      },
      selectedStatusFilter: _selectedStatusFilter,
      onStatusFilterChanged: (filter) {
        setState(() {
          _selectedStatusFilter = filter;
          _selectedIds.clear();
          _nativePage = 0;
          _historyPage = 0;
        });
        if (_historyStatusParam != null) {
          _loadHistoryPage(resetPage: true);
        }
      },
      selectedSlaFilter: _selectedSlaFilter,
      onSlaFilterChanged: (filter) => setState(() {
        _selectedSlaFilter = filter;
        _nativePage = 0;
      }),
      selectedSourceFilter: _selectedSourceFilter,
      onSourceFilterChanged: (filter) => setState(() {
        _selectedSourceFilter = filter;
        _nativePage = 0;
      }),
      instances: _instances,
      historyCompletedCount: _historyCounts.completed,
      historyCancelledCount: _historyCounts.cancelled,
      historyTotalCount: _historyCounts.total,
    );
  }

  Widget _buildInstancesContent() {
    final items = _filteredList;
    final totalNativePages = (items.length / _pageSize).ceil();
    final safeNativePage = totalNativePages == 0 ? 0 : _nativePage.clamp(0, totalNativePages - 1);
    final startIdx = safeNativePage * _pageSize;
    final endIdx = (startIdx + _pageSize).clamp(0, items.length);
    final pagedItems = items.isEmpty ? const <ProcedureInstance>[] : items.sublist(startIdx, endIdx);

    final showHistory = _historyStatusParam != null;
    final hasHistoryRecords = showHistory && (_historyLoading || _historyData.total > 0 || _historyData.items.isNotEmpty);
    final displayTotalCount = items.length + (showHistory ? _historyData.total : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Thanh công cụ phụ: Gom nhóm Dự án + Chọn hàng loạt (đồng bộ Web)
        Row(
          children: [
            FilterChip(
              selected: _groupByProject,
              onSelected: (v) => setState(() => _groupByProject = v),
              avatar: Icon(
                LucideIcons.folder,
                size: 15,
                color: _groupByProject ? WebPalette.info600X1d4ed8 : WebPalette.neutral500,
              ),
              label: Text(
                'procedure.group.by_project'.tr(),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _groupByProject ? WebPalette.info600X1d4ed8 : WebPalette.neutral600,
                ),
              ),
              selectedColor: WebPalette.neutral100Xeff6ff,
              backgroundColor: Colors.white,
              side: BorderSide(color: _groupByProject ? WebPalette.info300X93c5fd : WebPalette.neutral200),
              showCheckmark: false,
              visualDensity: VisualDensity.compact,
            ),
            const SizedBox(width: 8),
            if (_selectedStatusFilter == 'RUNNING' || _selectedStatusFilter == 'SLA_RISK')
              FilterChip(
                selected: _bulkMode,
                onSelected: (v) => setState(() {
                  _bulkMode = v;
                  if (!v) _selectedIds.clear();
                }),
                avatar: Icon(
                  LucideIcons.listChecks,
                  size: 15,
                  color: _bulkMode ? WebPalette.warning700Xb45309 : WebPalette.neutral500,
                ),
                label: Text(
                  _bulkMode ? 'common.close'.tr() : 'procedure.bulk.select_mode'.tr(),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _bulkMode ? WebPalette.warning700Xb45309 : WebPalette.neutral600,
                  ),
                ),
                selectedColor: WebPalette.primary50,
                backgroundColor: Colors.white,
                side: BorderSide(color: _bulkMode ? WebPalette.warning500 : WebPalette.neutral200),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
              ),
            const Spacer(),
            Text(
              '$displayTotalCount',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral500),
            ),
          ],
        ),

        // Thanh hành động hàng loạt (khi đang chọn >= 1 hồ sơ)
        if (_bulkMode && _selectedIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: WebPalette.neutral900,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Text(
                  'procedure.bulk.selected_count'.tr(args: {'count': _selectedIds.length}),
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white),
                ),
                const Spacer(),
                OutlinedButton(
                  onPressed: _isBusyAction ? null : () => _handleBulkAction('reject'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: WebPalette.danger200Xfca5a5,
                    side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text('common.reject'.tr(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 8),
                ElevatedButton(
                  onPressed: _isBusyAction ? null : () => _handleBulkAction('approve'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.success500,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text('common.approve'.tr(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 12),

        // Danh sách thẻ hồ sơ (phân trang 15 mục/trang)
        if (items.isEmpty && !hasHistoryRecords)
          const ProcedureEmptyState()
        else if (items.isNotEmpty) ...[
          if (_groupByProject)
            _buildGroupedByProjectList(pagedItems)
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: pagedItems.length,
              separatorBuilder: (_, _) => const SizedBox(height: 12),
              itemBuilder: (context, index) => _buildInstanceCard(pagedItems[index]),
            ),
          if (items.length > _pageSize) ...[
            const SizedBox(height: 12),
            _buildPaginationBar(
              currentPage: safeNativePage,
              totalItems: items.length,
              pageSize: _pageSize,
              onPageChanged: (p) => setState(() => _nativePage = p),
            ),
          ],
        ],

        // Khối hồ sơ lịch sử 1Office (server cắt trang 15 mục/trang — 1:1 Web `HistorySection`)
        if (hasHistoryRecords) ...[
          if (items.isNotEmpty) const SizedBox(height: 18),
          _buildOneOfficeHistorySection(),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildOneOfficeHistorySection() {
    final total = _historyData.total;
    final items = _historyData.items;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            children: [
              const Icon(LucideIcons.history, size: 16, color: WebPalette.neutral600),
              const SizedBox(width: 6),
              Text(
                '$total hồ sơ lịch sử 1Office',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w800,
                  color: WebPalette.neutral900,
                ),
              ),
              if (_historyLoading) ...[
                const SizedBox(width: 8),
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
              ],
            ],
          ),
        ),
        if (_historyData.errorMessage != null && items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: WebPalette.danger50Xfef2f2,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.danger100Xfecaca),
            ),
            child: Text(
              _historyData.errorMessage!,
              style: const TextStyle(fontSize: 12, color: WebPalette.danger500),
            ),
          )
        else if (items.isNotEmpty) ...[
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) => _buildInstanceCard(items[index]),
          ),
          if (total > _pageSize) ...[
            const SizedBox(height: 12),
            _buildPaginationBar(
              currentPage: _historyPage,
              totalItems: total,
              pageSize: _pageSize,
              isLoading: _historyLoading,
              onPageChanged: (p) {
                setState(() => _historyPage = p);
                _loadHistoryPage();
              },
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildPaginationBar({
    required int currentPage,
    required int totalItems,
    required int pageSize,
    required ValueChanged<int> onPageChanged,
    bool isLoading = false,
  }) {
    final totalPages = (totalItems / pageSize).ceil().clamp(1, 999999);
    final from = totalItems == 0 ? 0 : currentPage * pageSize + 1;
    final to = ((currentPage + 1) * pageSize).clamp(0, totalItems);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          Text(
            '$from–$to / $totalItems',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral500),
          ),
          const Spacer(),
          IconButton(
            onPressed: (isLoading || currentPage <= 0) ? null : () => onPageChanged(currentPage - 1),
            icon: const Icon(LucideIcons.chevronLeft, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Trang trước',
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              '${currentPage + 1} / $totalPages',
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
            ),
          ),
          IconButton(
            onPressed: (isLoading || currentPage + 1 >= totalPages) ? null : () => onPageChanged(currentPage + 1),
            icon: const Icon(LucideIcons.chevronRight, size: 20),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            tooltip: 'Trang sau',
          ),
        ],
      ),
    );
  }

  Widget _buildGroupedByProjectList(List<ProcedureInstance> items) {
    final Map<String, List<ProcedureInstance>> grouped = {};
    final Map<String, String> labels = {};
    for (final item in items) {
      final key = item.projectGroupKey;
      grouped.putIfAbsent(key, () => []).add(item);
      labels[key] = item.projectGroupLabel;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: grouped.entries.map((entry) {
        final key = entry.key;
        final list = entry.value;
        final label = labels[key] ?? key;
        final isCollapsed = _collapsedProjects.contains(key);

        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => setState(() {
                  if (isCollapsed) {
                    _collapsedProjects.remove(key);
                  } else {
                    _collapsedProjects.add(key);
                  }
                }),
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isCollapsed ? LucideIcons.chevronRight : LucideIcons.chevronDown,
                        size: 16,
                        color: WebPalette.danger500,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$label (${list.length})',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: WebPalette.danger600Xb91c1c,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (!isCollapsed) ...[
                const SizedBox(height: 8),
                ...list.map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _buildInstanceCard(item),
                  ),
                ),
              ],
            ],
          ),
        );
      }).toList(),
    );
  }

  Widget _buildInstanceCard(ProcedureInstance item) {
    final isSelected = _selectedIds.contains(item.id);
    return ProcedureInstanceCard(
      item: item,
      isBulkMode: _bulkMode,
      isSelected: isSelected,
      onToggleSelect: () => setState(() {
        if (isSelected) {
          _selectedIds.remove(item.id);
        } else {
          _selectedIds.add(item.id);
        }
      }),
      onQuickAction: (act) => _handleQuickAction(item, act),
      onTap: () => showProcedureDetailSheet(
        context: context,
        initialItem: item,
        service: _service,
        onDataChanged: _loadData,
      ),
    );
  }
}
