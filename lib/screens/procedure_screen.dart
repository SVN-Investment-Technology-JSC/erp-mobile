import 'dart:async';
import 'package:flutter/material.dart';
import '../models/procedure_models.dart';
import '../providers/auth_provider.dart';
import '../services/module_business_service.dart';
import '../theme/colors.dart';
import 'procedure/components/procedure_overview_widgets.dart';
import 'procedure/components/procedure_flow_diagram_card.dart';
import 'procedure/components/procedure_instances_view.dart';
import 'procedure/components/procedure_modals.dart';
import 'procedure/services/procedure_runtime_api.dart';
import '../shared/widgets/app_create_fab.dart';
import '../core/i18n/app_i18n.dart';

class ProcedureScreen extends StatefulWidget {
  final int initialTab;
  final String initialStatusFilter;
  const ProcedureScreen({
    super.key,
    this.initialTab = 1,
    this.initialStatusFilter = 'RUNNING',
  });

  @override
  State<ProcedureScreen> createState() => _ProcedureScreenState();
}

class _ProcedureScreenState extends State<ProcedureScreen> {
  final ModuleBusinessService _service = ModuleBusinessService();
  List<ProcedureInstance> _instances = [];
  List<ProcedureDefinition> _definitions = [];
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
  Timer? _liveRefreshTimer;

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    _selectedStatusFilter = widget.initialStatusFilter;
    _loadData();
    _liveRefreshTimer = Timer.periodic(const Duration(seconds: 15), (_) => _silentRefresh());
  }

  @override
  void dispose() {
    _liveRefreshTimer?.cancel();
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
        });
      }
    } catch (_) {}
  }

  void _showSnack(String msg, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(fontSize: 12.5)),
        backgroundColor: isError ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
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
          title: Text('procedure.action.withdraw'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFFD97706))),
          content: Text('procedure.detail.withdraw_confirm_message'.tr(args: {'stepName': stepName})),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.close'.tr())),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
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
      final ws = await _service.getProcedureWorkspace();
      if (mounted) {
        setState(() {
          _instances = ws.instances;
          _definitions = ws.definitions;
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
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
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
          IconButton(
            icon: const Icon(Icons.refresh),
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
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                physics: const AlwaysScrollableScrollPhysics(),
                child: _activeTab == 0 ? _buildOverviewContent() : _buildInstancesContent(),
              ),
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
              color: const Color(0xFFEFF6FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFBFDBFE)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.assignment_outlined, size: 18, color: Color(0xFF2563EB)),
                const SizedBox(width: 8),
                Text(
                  'procedure.screen.view_all_instances'.tr(args: {'count': _instances.length}),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2563EB),
                  ),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.arrow_forward_rounded, size: 16, color: Color(0xFF2563EB)),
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
  Widget _buildInstancesContent() {
    final items = _filteredList;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Controls (Tìm kiếm + Bộ lọc Tabs & Dropdowns đồng bộ Web)
        ProcedureSearchFilterControls(
          searchQuery: _searchQuery,
          onSearchChanged: (val) => setState(() => _searchQuery = val),
          selectedStatusFilter: _selectedStatusFilter,
          onStatusFilterChanged: (filter) => setState(() {
            _selectedStatusFilter = filter;
            _selectedIds.clear();
          }),
          selectedSlaFilter: _selectedSlaFilter,
          onSlaFilterChanged: (filter) => setState(() => _selectedSlaFilter = filter),
          selectedSourceFilter: _selectedSourceFilter,
          onSourceFilterChanged: (filter) => setState(() => _selectedSourceFilter = filter),
          instances: _instances,
        ),
        const SizedBox(height: 10),

        // Thanh công cụ phụ: Gom nhóm Dự án + Chọn hàng loạt (đồng bộ Web)
        Row(
          children: [
            FilterChip(
              selected: _groupByProject,
              onSelected: (v) => setState(() => _groupByProject = v),
              avatar: Icon(
                Icons.folder_outlined,
                size: 15,
                color: _groupByProject ? const Color(0xFF1D4ED8) : const Color(0xFF64748B),
              ),
              label: Text(
                'procedure.group.by_project'.tr(),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _groupByProject ? const Color(0xFF1D4ED8) : const Color(0xFF475569),
                ),
              ),
              selectedColor: const Color(0xFFEFF6FF),
              backgroundColor: Colors.white,
              side: BorderSide(color: _groupByProject ? const Color(0xFF93C5FD) : const Color(0xFFE2E8F0)),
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
                  Icons.checklist_rounded,
                  size: 15,
                  color: _bulkMode ? const Color(0xFFB45309) : const Color(0xFF64748B),
                ),
                label: Text(
                  _bulkMode ? 'common.close'.tr() : 'procedure.bulk.select_mode'.tr(),
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: _bulkMode ? const Color(0xFFB45309) : const Color(0xFF475569),
                  ),
                ),
                selectedColor: const Color(0xFFFFFBEB),
                backgroundColor: Colors.white,
                side: BorderSide(color: _bulkMode ? const Color(0xFFF59E0B) : const Color(0xFFE2E8F0)),
                showCheckmark: false,
                visualDensity: VisualDensity.compact,
              ),
            const Spacer(),
            Text(
              '${items.length}',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
            ),
          ],
        ),

        // Thanh hành động hàng loạt (khi đang chọn >= 1 hồ sơ)
        if (_bulkMode && _selectedIds.isNotEmpty) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF0F172A),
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
                    foregroundColor: const Color(0xFFFCA5A5),
                    side: const BorderSide(color: Color(0xFFFCA5A5)),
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
                    backgroundColor: const Color(0xFF16A34A),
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

        // Danh sách thẻ hồ sơ (có hoặc không có gom nhóm theo Dự án)
        if (items.isEmpty)
          const ProcedureEmptyState()
        else if (_groupByProject)
          _buildGroupedByProjectList(items)
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: items.length,
            separatorBuilder: (_, _) => const SizedBox(height: 12),
            itemBuilder: (context, index) => _buildInstanceCard(items[index]),
          ),
        const SizedBox(height: 20),
      ],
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
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        isCollapsed ? Icons.keyboard_arrow_right : Icons.keyboard_arrow_down,
                        size: 16,
                        color: const Color(0xFFDC2626),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '$label (${list.length})',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFB91C1C),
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
