import 'package:flutter/material.dart';
import '../../../data/models/hrm_models.dart';
import '../../../data/models/hrm_personnel_decision_model.dart';
import '../../../data/services/hrm_service.dart';
import '../widgets/personnel_decision_card.dart';
import '../widgets/personnel_decision_detail_sheet.dart';
import '../widgets/personnel_decision_dialog.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class HrmPersonnelDecisionsView extends StatefulWidget {
  final List<HrmEmployeeItem> employees;
  final List<HrmPositionItem> positions;

  const HrmPersonnelDecisionsView({
    super.key,
    required this.employees,
    required this.positions,
  });

  @override
  State<HrmPersonnelDecisionsView> createState() => _HrmPersonnelDecisionsViewState();
}

class _HrmPersonnelDecisionsViewState extends State<HrmPersonnelDecisionsView> {
  final HrmService _service = HrmService();

  List<HrmPersonnelDecision> _decisions = [];
  bool _isLoading = true;

  String _searchQuery = '';
  String _unitFilter = 'ALL';
  String _typeFilter = 'ALL';
  String _statusFilter = 'ALL';

  Map<String, String> get _typeFilterLabels => {
    'ALL': 'hrm_decisions.type_all'.tr(),
    'APPOINT': 'hrm_decisions.type_appoint'.tr(),
    'PROMOTE': 'hrm_decisions.type_promote'.tr(),
    'TRANSFER': 'hrm_decisions.type_transfer'.tr(),
    'CONCURRENT': 'hrm_decisions.type_concurrent'.tr(),
    'DISMISS': 'hrm_decisions.type_dismiss'.tr(),
    'REVOKE': 'hrm_decisions.type_revoke'.tr(),
    'SALARY_ADJUST': 'hrm_decisions.type_salary_adjust'.tr(),
    'REWARD': 'hrm_decisions.type_reward'.tr(),
    'DISCIPLINE': 'hrm_decisions.type_discipline'.tr(),
    'RECEPTION': 'hrm_decisions.type_reception'.tr(),
    'TERMINATION': 'hrm_decisions.type_termination'.tr(),
  };

  Map<String, String> get _statusFilterLabels => {
    'ALL': 'hrm_decisions.status_all'.tr(),
    'DRAFT': 'hrm_decisions.status_draft'.tr(),
    'APPROVED': 'hrm_decisions.status_approved'.tr(),
    'APPLY_PENDING': 'hrm_decisions.status_apply_pending'.tr(),
    'APPLIED': 'hrm_decisions.status_applied'.tr(),
    'REJECTED': 'common.reject'.tr(),
    'CANCELLED': 'hrm_decisions.status_cancelled'.tr(),
  };

  @override
  void initState() {
    super.initState();
    UserResolver.ensureLoaded();
    _loadDecisions();
  }

  Future<void> _loadDecisions({bool forceRefresh = false}) async {
    setState(() => _isLoading = true);
    try {
      final list = await _service.getPersonnelDecisions(forceRefresh: forceRefresh);
      if (mounted) {
        setState(() {
          _decisions = list;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // --- STATS COMPUTATION (1:1 Web) ---
  int get _totalCount => _decisions.length;
  int get _openCount => _decisions.where((d) => d.isOpen).length;
  int get _appliedCount => _decisions.where((d) => d.status == 'APPLIED').length;
  int get _closedCount => _decisions.where((d) => d.status == 'REJECTED' || d.status == 'CANCELLED').length;
  int get _unitCount => _decisions.map((d) => d.unitName).toSet().length;

  List<String> get _allUnits {
    final s = <String>{};
    for (final d in _decisions) {
      s.add(d.unitName);
    }
    final sorted = s.toList()..sort();
    return ['ALL', ...sorted];
  }

  // --- FILTERED ROWS ---
  List<HrmPersonnelDecision> get _filteredDecisions {
    var list = _decisions;

    if (_unitFilter != 'ALL') {
      list = list.where((d) => d.unitName == _unitFilter).toList();
    }
    if (_typeFilter != 'ALL') {
      list = list.where((d) => d.decisionType == _typeFilter).toList();
    }
    if (_statusFilter != 'ALL') {
      list = list.where((d) => d.status == _statusFilter).toList();
    }
    if (_searchQuery.trim().isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((d) =>
        d.decisionNo.toLowerCase().contains(q) ||
        (d.employeeName ?? '').toLowerCase().contains(q) ||
        d.members.any((m) => (m.employeeName ?? '').toLowerCase().contains(q)) ||
        (d.employeeCode ?? '').toLowerCase().contains(q) ||
        d.reason.toLowerCase().contains(q)
      ).toList();
    }

    return list;
  }


  // --- ACTIONS ---
  void _openDetail(HrmPersonnelDecision decision) {
    final caps = HrmCapabilities.instance;
    final canManage = caps.can('hrm.appointment.manage');
    final canApprove = caps.can('hrm.appointment.approve');
    PersonnelDecisionDetailSheet.show(
      context,
      decision: decision,
      onEdit: canManage ? () => _openDialog(decision) : null,
      onApprove: canApprove ? () => _handleApprove(decision) : null,
      onReject: canApprove ? () => _handleReject(decision) : null,
      onCancel: canManage ? () => _handleCancel(decision) : null,
      onRetry: canApprove ? () => _handleRetry(decision) : null,
    );
  }

  void _openDialog([HrmPersonnelDecision? decision]) {
    PersonnelDecisionDialog.show(
      context,
      decision: decision,
      employees: widget.employees,
      positions: widget.positions,
      onSuccess: () => _loadDecisions(forceRefresh: true),
    );
  }

  Future<void> _handleApprove(HrmPersonnelDecision d) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('hrm_decisions.approve_title'.tr()),
        content: Text('hrm_decisions.approve_msg'.tr(args: {'no': d.decisionNo})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.close'.tr())),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.success600X059669, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('hrm_decisions.approve_confirm'.tr()),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await _service.approvePersonnelDecision(d.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.success600X059669, content: Text('hrm_decisions.approve_success'.tr())),
        );
        _loadDecisions(forceRefresh: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.danger500, content: Text('hrm_decisions.approve_error'.tr(args: {'error': '$e'}))),
        );
      }
    }
  }

  Future<void> _handleReject(HrmPersonnelDecision d) async {
    final reasonCtrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('hrm_decisions.reject_title'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('hrm_decisions.reject_msg'.tr(args: {'no': d.decisionNo})),
            const SizedBox(height: 10),
            TextField(
              controller: reasonCtrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'hrm_decisions.reject_reason_hint'.tr(),
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.close'.tr())),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, reasonCtrl.text.trim()),
            child: Text('common.reject'.tr()),
          ),
        ],
      ),
    );
    if (reason == null || reason.isEmpty) return;

    try {
      await _service.rejectPersonnelDecision(d.id, reason);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.danger500, content: Text('hrm_decisions.reject_success'.tr())),
        );
        _loadDecisions(forceRefresh: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.danger500, content: Text('hrm_decisions.reject_error'.tr(args: {'error': '$e'}))),
        );
      }
    }
  }

  Future<void> _handleCancel(HrmPersonnelDecision d) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('hrm_decisions.cancel_title'.tr()),
        content: Text('hrm_decisions.cancel_msg'.tr(args: {'no': d.decisionNo})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.back'.tr())),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('hrm_decisions.cancel_decision'.tr()),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      await _service.cancelPersonnelDecision(d.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('hrm_decisions.cancel_success'.tr())),
        );
        _loadDecisions(forceRefresh: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.danger500, content: Text('hrm_decisions.cancel_error'.tr(args: {'error': '$e'}))),
        );
      }
    }
  }

  Future<void> _handleRetry(HrmPersonnelDecision d) async {
    try {
      await _service.retryApplyPersonnelDecision(d.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.warning600Xd97706, content: Text('hrm_decisions.retry_sent'.tr())),
        );
        _loadDecisions(forceRefresh: true);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(backgroundColor: WebPalette.danger500, content: Text('hrm_decisions.retry_error'.tr(args: {'error': '$e'}))),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(40),
          child: CircularProgressIndicator(color: WebPalette.info500),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // 1. Header Overview & "+ Tạo quyết định"
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'hrm_decisions.header_title'.tr(),
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                      letterSpacing: -0.2,
                    ),
                  ),
                  SizedBox(height: 2),
                  Text(
                    'hrm_decisions.header_desc'.tr(),
                    style: TextStyle(fontSize: 11, color: WebPalette.neutral500, height: 1.35),
                  ),
                ],
              ),
            ),
            if (HrmCapabilities.instance.can('hrm.appointment.manage')) ...[
              const SizedBox(width: 8),
              ElevatedButton.icon(
                onPressed: () => _openDialog(),
                style: ElevatedButton.styleFrom(
                  backgroundColor: WebPalette.primary600Xeab308, // Yellow/Gold matching web
                  foregroundColor: WebPalette.warning950X451a03,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                ),
                icon: const Icon(LucideIcons.plus, size: 16),
                label: Text('hrm_decisions.create_decision'.tr(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
              ),
            ],
          ],
        ),
        const SizedBox(height: 14),

        // 2. 4 KPI Overview Cards (Matching Web 1:1)
        Row(
          children: [
            Expanded(
              child: _buildKpiCard(
                title: 'hrm_decisions.stat_total'.tr(),
                count: '$_totalCount',
                subtitle: 'hrm_decisions.unit_count'.tr(args: {'count': _unitCount}),
                icon: LucideIcons.copy,
                color: WebPalette.info500,
                bgColor: WebPalette.neutral100Xeff6ff,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildKpiCard(
                title: 'hrm_decisions.stat_processing'.tr(),
                count: '$_openCount',
                subtitle: 'hrm_decisions.stat_processing_sub'.tr(),
                icon: LucideIcons.clipboardClock,
                color: WebPalette.warning600Xd97706,
                bgColor: WebPalette.primary50,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _buildKpiCard(
                title: 'hrm_decisions.status_applied'.tr(),
                count: '$_appliedCount',
                subtitle: 'hrm_decisions.stat_applied_sub'.tr(),
                icon: LucideIcons.circleCheck,
                color: WebPalette.success600X059669,
                bgColor: WebPalette.success50Xecfdf5,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _buildKpiCard(
                title: 'hrm_decisions.stat_rejected'.tr(),
                count: '$_closedCount',
                subtitle: 'hrm_decisions.stat_rejected_sub'.tr(),
                icon: LucideIcons.circleX,
                color: WebPalette.danger500,
                bgColor: WebPalette.danger50Xfef2f2,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        // 3. Search & Filter Bar
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: WebPalette.neutral200),
          ),
          child: Column(
            children: [
              // Search field
              TextField(
                onChanged: (val) => setState(() => _searchQuery = val),
                decoration: InputDecoration(
                  hintText: 'hrm_decisions.search_hint'.tr(),
                  hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                  prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                  filled: true,
                  fillColor: WebPalette.neutral50,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                ),
              ),
              const SizedBox(height: 10),

              // Filters Row (Dropdowns)
              Row(
                children: [
                  // Unit filter
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _unitFilter,
                      isExpanded: true,
                      menuMaxHeight: 280,
                      borderRadius: BorderRadius.circular(10),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: WebPalette.neutral300)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: WebPalette.neutral300)),
                      ),
                      items: _allUnits.map((u) {
                        return DropdownMenuItem(
                          value: u,
                          child: Text(u == 'ALL' ? 'hrm_decisions.all_units'.tr() : u, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _unitFilter = val);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Type filter
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _typeFilter,
                      isExpanded: true,
                      menuMaxHeight: 280,
                      borderRadius: BorderRadius.circular(10),
                      decoration: InputDecoration(
                        isDense: true,
                        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: WebPalette.neutral300)),
                        enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: WebPalette.neutral300)),
                      ),
                      items: _typeFilterLabels.entries.map((e) {
                        return DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)));
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) setState(() => _typeFilter = val);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              // Status Filter
              DropdownButtonFormField<String>(
                initialValue: _statusFilter,
                isExpanded: true,
                menuMaxHeight: 280,
                borderRadius: BorderRadius.circular(10),
                decoration: InputDecoration(
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: WebPalette.neutral300)),
                  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(6), borderSide: const BorderSide(color: WebPalette.neutral300)),
                ),
                items: _statusFilterLabels.entries.map((e) {
                  return DropdownMenuItem(value: e.key, child: Text(e.value, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11)));
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _statusFilter = val);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // 4. Content List (Hiển thị dạng danh sách trực tiếp)
        if (_filteredDecisions.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              children: [
                Icon(LucideIcons.clipboardX, size: 40, color: WebPalette.neutral400),
                SizedBox(height: 10),
                Text('hrm_decisions.empty'.tr(), style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: _filteredDecisions.length,
            separatorBuilder: (_, index) => const SizedBox(height: 10),
            itemBuilder: (ctx, idx) {
              final d = _filteredDecisions[idx];
              final canManage = HrmCapabilities.instance.can('hrm.appointment.manage');
              final canApprove = HrmCapabilities.instance.can('hrm.appointment.approve');
              return PersonnelDecisionCard(
                decision: d,
                onDetail: () => _openDetail(d),
                onEdit: (canManage && d.canEdit) ? () => _openDialog(d) : null,
                onApprove: (canApprove && d.canApprove) ? () => _handleApprove(d) : null,
                onReject: (canApprove && d.canApprove) ? () => _handleReject(d) : null,
                onCancel: (canManage && d.canCancel) ? () => _handleCancel(d) : null,
                onRetry: (canApprove && d.canRetry) ? () => _handleRetry(d) : null,
              );
            },
          ),
      ],
    );
  }

  Widget _buildKpiCard({
    required String title,
    required String count,
    required String subtitle,
    required IconData icon,
    required Color color,
    required Color bgColor,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: bgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: color),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(title, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: WebPalette.neutral500)),
                Text(count, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900, height: 1.15)),
                Text(subtitle, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 9.5, color: WebPalette.neutral400)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
