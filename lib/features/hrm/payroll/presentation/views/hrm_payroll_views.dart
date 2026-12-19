import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/permissions/hrm_permissions.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/data/services/hrm_service.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
part 'hrm_payroll_sheets_views.dart';
part 'hrm_payroll_standalone_views.dart';

/// Màn hình quản lý Tiền lương & Chi trả (Payroll) chuẩn Web 1:1
class HrmPayrollView extends StatefulWidget {
  final List<Map<String, dynamic>> payrollPeriods;
  final List<HrmSalaryAdvanceItem> advances;
  final List<HrmEmployeeItem> employees;
  final HrmService hrmService;
  final Future<void> Function() onRefreshData;
  final void Function(String view) onNavigateToView;
  final String Function(double?) formatCurrency;

  const HrmPayrollView({
    super.key,
    required this.payrollPeriods,
    required this.advances,
    required this.employees,
    required this.hrmService,
    required this.onRefreshData,
    required this.onNavigateToView,
    required this.formatCurrency,
  });

  @override
  State<HrmPayrollView> createState() => _HrmPayrollViewState();
}

class _HrmPayrollViewState extends State<HrmPayrollView> {
  int _payrollSubTab = 0; // 0: Bảng lương, 1: Ứng và thu hồi
  String _payrollMonthFilter = 'ALL';
  String _payrollStatusFilter = 'ALL';
  String _payrollSearchQuery = '';
  final TextEditingController _payrollSearchCtrl = TextEditingController();

  @override
  void dispose() {
    _payrollSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // 1. Calculate KPI counts
    final openCount = widget.payrollPeriods.where((p) {
      final s = (p['status'] ?? p['state'] ?? '').toString().toUpperCase();
      return s == 'OPEN' || s == 'DRAFT' || s == 'IN_PROGRESS';
    }).length;

    final pendingCalcCount = widget.payrollPeriods.where((p) {
      final s = (p['status'] ?? p['state'] ?? '').toString().toUpperCase();
      return s == 'PENDING_CALCULATION' || s == 'READY';
    }).length;

    final pendingLockCount = widget.payrollPeriods.where((p) {
      final s = (p['status'] ?? p['state'] ?? '').toString().toUpperCase();
      return s == 'CALCULATED' || s == 'PENDING_LOCK' || s == 'REVIEW';
    }).length;

    final publishedCount = widget.payrollPeriods.where((p) {
      final s = (p['status'] ?? p['state'] ?? '').toString().toUpperCase();
      return s == 'PUBLISHED' || s == 'CLOSED' || s == 'LOCKED' || s == 'PAID';
    }).length;

    // 2. Filter periods
    final filteredPeriods = widget.payrollPeriods.where((p) {
      if (_payrollMonthFilter != 'ALL') {
        final m = (p['month'] ?? '').toString();
        if (m.isNotEmpty && m != _payrollMonthFilter) return false;
      }
      if (_payrollStatusFilter != 'ALL') {
        final s = (p['status'] ?? p['state'] ?? '').toString().toUpperCase();
        if (s != _payrollStatusFilter) return false;
      }
      if (_payrollSearchQuery.isNotEmpty) {
        final q = _payrollSearchQuery.toLowerCase();
        final code = (p['code'] ?? p['periodCode'] ?? '').toString().toLowerCase();
        final name = (p['name'] ?? p['title'] ?? '').toString().toLowerCase();
        if (!code.contains(q) && !name.contains(q)) return false;
      }
      return true;
    }).toList();

    return RefreshIndicator(
      onRefresh: widget.onRefreshData,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        physics: const AlwaysScrollableScrollPhysics(),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // --- HEADER TITLE & SUBTITLE ---
            Text(
              'hrm_ops.payroll.title'.tr(),
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: WebPalette.neutral900,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'hrm_ops.payroll.subtitle'.tr(),
              style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35),
            ),
            const SizedBox(height: 12),

            // --- TOP ACTIONS BAR (phân quyền 1:1 với Web) ---
            Builder(
              builder: (_) {
                final caps = HrmCapabilities.instance;
                final canConfig = caps.canAny(const ['hrm.payroll.configure', 'hrm.salary.read', 'hrm.salary.manage']);
                final canCreate = caps.can('hrm.payroll.calculate');
                if (!canConfig && !canCreate) return const SizedBox.shrink();
                return Row(
                  children: [
                    if (canConfig)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _showPayrollConfigBottomSheet,
                          icon: const Icon(LucideIcons.settings, size: 15, color: WebPalette.neutral700),
                          label: Text(
                            'hrm_ops.payroll.config_btn'.tr(),
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: WebPalette.neutral700,
                            ),
                          ),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                            side: const BorderSide(color: WebPalette.neutral300),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            backgroundColor: Colors.white,
                          ),
                        ),
                      ),
                    if (canConfig && canCreate) const SizedBox(width: 8),
                    if (canCreate)
                      ElevatedButton.icon(
                        onPressed: _showCreatePayrollPeriodDialog,
                        icon: const Icon(LucideIcons.plus, size: 16, color: WebPalette.neutral900),
                        label: Text(
                          'hrm_ops.payroll.create_period'.tr(),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WebPalette.primary600Xeab308, // Web gold yellow
                          foregroundColor: WebPalette.neutral900,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),

            // --- SUB TABS: BẢNG LƯƠNG | ỨNG VÀ THU HỒI (phân quyền 1:1 Web) ---
            Builder(
              builder: (_) {
                final canRuns = HrmCapabilities.instance.tabAllowed('/payroll', 'runs');
                final canAdv = HrmCapabilities.instance.tabAllowed('/payroll', 'advances');
                if (!canRuns && canAdv && _payrollSubTab == 0) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _payrollSubTab = 1);
                  });
                } else if (canRuns && !canAdv && _payrollSubTab == 1) {
                  WidgetsBinding.instance.addPostFrameCallback((_) {
                    if (mounted) setState(() => _payrollSubTab = 0);
                  });
                }
                return Container(
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
                  ),
                  child: Row(
                    children: [
                      if (canRuns) _buildPayrollSubTabItem(0, 'hrm_ops.payroll.tab.payroll'.tr()),
                      if (canRuns && canAdv) const SizedBox(width: 20),
                      if (canAdv) _buildPayrollSubTabItem(1, 'hrm_ops.payroll.tab.advances'.tr()),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 14),

            // --- TAB CONTENT ---
            if (_payrollSubTab == 1) ...[
              _buildSalaryAdvancesContent(),
            ] else ...[
              // 4 STAT CARDS (2x2 GRID)
              Row(
                children: [
                  Expanded(
                    child: _buildPayrollStatCard(
                      title: 'hrm_ops.payroll.status.open'.tr(),
                      count: openCount,
                      icon: LucideIcons.calendar,
                      iconColor: WebPalette.info500,
                      iconBg: WebPalette.neutral100Xeff6ff,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildPayrollStatCard(
                      title: 'hrm_ops.payroll.status.pending_calc'.tr(),
                      count: pendingCalcCount,
                      icon: LucideIcons.fileText,
                      iconColor: WebPalette.warning600Xd97706,
                      iconBg: WebPalette.primary100Xfef3c7,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _buildPayrollStatCard(
                      title: 'hrm_ops.payroll.status.pending_lock'.tr(),
                      count: pendingLockCount,
                      icon: LucideIcons.clock,
                      iconColor: const Color(0xFF7C3AED),
                      iconBg: const Color(0xFFF3E8FF),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _buildPayrollStatCard(
                      title: 'hrm_ops.payroll.status.published'.tr(),
                      count: publishedCount,
                      icon: LucideIcons.circleCheck,
                      iconColor: WebPalette.success600X059669,
                      iconBg: WebPalette.success50Xecfdf5,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              // FILTER BAR (Month, Search, Status)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        // Month Dropdown
                        Expanded(
                          flex: 5,
                          child: Container(
                            height: scaledExtent(context, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: WebPalette.neutral50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: WebPalette.neutral300),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _payrollMonthFilter,
                                isExpanded: true,
                                menuMaxHeight: 280,
                                borderRadius: BorderRadius.circular(10),
                                icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: WebPalette.neutral900,
                                  fontWeight: FontWeight.w500,
                                ),
                                items: [
                                  DropdownMenuItem(value: 'ALL', child: Text('hrm_ops.payroll.filter.all_months'.tr())),
                                  DropdownMenuItem(
                                    value: '2026-10',
                                    child: Text('hrm_ops.payroll.filter.month_10'.tr()),
                                  ),
                                  DropdownMenuItem(
                                    value: '2026-09',
                                    child: Text('hrm_ops.payroll.filter.month_09'.tr()),
                                  ),
                                  DropdownMenuItem(
                                    value: '2026-08',
                                    child: Text('hrm_ops.payroll.filter.month_08'.tr()),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _payrollMonthFilter = v);
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Status Dropdown
                        Expanded(
                          flex: 5,
                          child: Container(
                            height: scaledExtent(context, 38),
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: WebPalette.neutral50,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(color: WebPalette.neutral300),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _payrollStatusFilter,
                                isExpanded: true,
                                menuMaxHeight: 280,
                                borderRadius: BorderRadius.circular(10),
                                icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  color: WebPalette.neutral900,
                                  fontWeight: FontWeight.w500,
                                ),
                                items: [
                                  DropdownMenuItem(
                                    value: 'ALL',
                                    child: Text('hrm_ops.payroll.filter.all_statuses'.tr()),
                                  ),
                                  DropdownMenuItem(value: 'OPEN', child: Text('hrm_ops.payroll.status.open'.tr())),
                                  DropdownMenuItem(
                                    value: 'PENDING_CALCULATION',
                                    child: Text('hrm_ops.payroll.status.pending_calc'.tr()),
                                  ),
                                  DropdownMenuItem(
                                    value: 'CALCULATED',
                                    child: Text('hrm_ops.payroll.status.pending_lock'.tr()),
                                  ),
                                  DropdownMenuItem(
                                    value: 'PUBLISHED',
                                    child: Text('hrm_ops.payroll.status.published'.tr()),
                                  ),
                                ],
                                onChanged: (v) {
                                  if (v != null) setState(() => _payrollStatusFilter = v);
                                },
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    // Search box
                    SizedBox(
                      height: scaledExtent(context, 38),
                      child: TextField(
                        controller: _payrollSearchCtrl,
                        onChanged: (val) => setState(() => _payrollSearchQuery = val.trim()),
                        style: const TextStyle(fontSize: 12),
                        decoration: InputDecoration(
                          hintText: 'hrm_ops.payroll.search.hint'.tr(),
                          hintStyle: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                          prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                          suffixIcon: _payrollSearchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(LucideIcons.x, size: 16),
                                  onPressed: () {
                                    _payrollSearchCtrl.clear();
                                    setState(() => _payrollSearchQuery = '');
                                  },
                                )
                              : null,
                          contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 10),
                          filled: true,
                          fillColor: WebPalette.neutral50,
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: WebPalette.neutral300),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(8),
                            borderSide: const BorderSide(color: WebPalette.info500),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),

              // MAIN CONTENT: LIST OR EMPTY STATE
              if (filteredPeriods.isEmpty) ...[
                // 1:1 PIXEL-PERFECT WEB EMPTY STATE
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Document icon with blue calculator badge (matching web)
                      Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          Container(
                            width: 72,
                            height: 72,
                            decoration: BoxDecoration(
                              color: WebPalette.primary100Xfef3c7,
                              borderRadius: BorderRadius.circular(18),
                            ),
                            child: const Icon(LucideIcons.fileText, size: 38, color: WebPalette.warning600Xd97706),
                          ),
                          Container(
                            padding: const EdgeInsets.all(5),
                            decoration: BoxDecoration(
                              color: WebPalette.info500,
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: const Icon(LucideIcons.calculator, size: 14, color: Colors.white),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'hrm_ops.payroll.empty.title'.tr(),
                        style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      const SizedBox(height: 6),
                      Padding(
                        padding: EdgeInsets.symmetric(horizontal: 16),
                        child: Text(
                          'hrm_ops.payroll.empty.desc'.tr(),
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: 12, color: WebPalette.neutral500, height: 1.4),
                        ),
                      ),
                      if (HrmCapabilities.instance.can('hrm.payroll.calculate')) ...[
                        const SizedBox(height: 18),
                        ElevatedButton.icon(
                          onPressed: _showCreatePayrollPeriodDialog,
                          icon: const Icon(LucideIcons.plus, size: 16, color: WebPalette.neutral900),
                          label: Text(
                            'hrm_ops.payroll.empty.create_first'.tr(),
                            style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: WebPalette.primary600Xeab308,
                            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 11),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                            elevation: 0,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ] else ...[
                // PERIOD LIST CARDS
                ListView.separated(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: filteredPeriods.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, idx) {
                    final p = filteredPeriods[idx];
                    return _buildPayrollPeriodCard(p);
                  },
                ),
              ],
              const SizedBox(height: 16),

              // 3-STEP PROCESS WORKFLOW BANNER (QUY TRÌNH TẠO KỲ LƯƠNG)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(7),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: WebPalette.neutral300),
                          ),
                          child: const Icon(LucideIcons.bookOpen, size: 17, color: WebPalette.neutral600),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'hrm_ops.payroll.guide.title'.tr(),
                                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                              SizedBox(height: 2),
                              Text(
                                'hrm_ops.payroll.guide.subtitle'.tr(),
                                style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    _buildPayrollProcessStep(
                      stepNum: '1',
                      title: 'hrm_ops.payroll.guide.step1.title'.tr(),
                      desc: 'hrm_ops.payroll.guide.step1.desc'.tr(),
                      isLast: false,
                    ),
                    _buildPayrollProcessStep(
                      stepNum: '2',
                      title: 'hrm_ops.payroll.guide.step2.title'.tr(),
                      desc: 'hrm_ops.payroll.guide.step2.desc'.tr(),
                      isLast: false,
                    ),
                    _buildPayrollProcessStep(
                      stepNum: '3',
                      title: 'hrm_ops.payroll.guide.step3.title'.tr(),
                      desc: 'hrm_ops.payroll.guide.step3.desc'.tr(),
                      isLast: true,
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 24),
          ],
        ),
      ),
    );
  }

  // --- SUB TAB BUTTON ITEM ---
  Widget _buildPayrollSubTabItem(int index, String label) {
    final isActive = _payrollSubTab == index;
    return InkWell(
      onTap: () => setState(() => _payrollSubTab = index),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: isActive ? WebPalette.warning600Xd97706 : Colors.transparent, width: 2.5),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            color: isActive ? WebPalette.warning700Xb45309 : WebPalette.neutral500,
          ),
        ),
      ),
    );
  }

  // --- KPI STAT CARD ---
  Widget _buildPayrollStatCard({
    required String title,
    required int count,
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(color: iconBg, borderRadius: BorderRadius.circular(8)),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(height: 10),
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '$count',
                style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
              const SizedBox(width: 4),
              Text('hrm_ops.payroll.period_unit'.tr(), style: TextStyle(fontSize: 10.5, color: WebPalette.neutral400)),
            ],
          ),
        ],
      ),
    );
  }

  // --- PROCESS WORKFLOW STEP ITEM ---
  Widget _buildPayrollProcessStep({
    required String stepNum,
    required String title,
    required String desc,
    required bool isLast,
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 22,
              height: 22,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: WebPalette.neutral100Xeff6ff,
                border: Border.all(color: WebPalette.info400X3b82f6, width: 1.5),
              ),
              alignment: Alignment.center,
              child: Text(
                stepNum,
                style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
              ),
            ),
            if (!isLast)
              Container(
                width: 1.5,
                height: 28,
                color: WebPalette.neutral300,
                margin: const EdgeInsets.symmetric(vertical: 2),
              ),
          ],
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: EdgeInsets.only(bottom: isLast ? 0 : 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
                const SizedBox(height: 2),
                Text(desc, style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, height: 1.3)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // --- SALARY ADVANCES CONTENT FOR TAB 1 ---
  Widget _buildSalaryAdvancesContent() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'hrm_ops.payroll.advances.list_title'.tr(),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
                Text(
                  'hrm_ops.payroll.advances.total'.tr(args: {'count': widget.advances.length}),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                ),
              ],
            ),
            ElevatedButton.icon(
              onPressed: () {
                ScaffoldMessenger.of(
                  context,
                ).showSnackBar(SnackBar(content: Text('hrm_ops.payroll.advances.create_hint'.tr())));
              },
              icon: const Icon(LucideIcons.plus, size: 15),
              label: Text('hrm_ops.payroll.advances.create_btn'.tr(), style: TextStyle(fontSize: 11.5)),
              style: ElevatedButton.styleFrom(
                backgroundColor: WebPalette.neutral900,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (widget.advances.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              children: [
                Icon(LucideIcons.receiptText, size: 40, color: WebPalette.neutral400),
                SizedBox(height: 10),
                Text(
                  'hrm_ops.payroll.advances.empty_title'.tr(),
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
                SizedBox(height: 4),
                Text(
                  'hrm_ops.payroll.advances.empty_desc'.tr(),
                  style: TextStyle(fontSize: 11, color: WebPalette.neutral500),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          )
        else
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: widget.advances.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final adv = widget.advances[index];
              return Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          adv.employeeName,
                          style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        Text(
                          widget.formatCurrency(adv.amount),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WebPalette.info500),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(adv.reason, style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral600)),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'hrm_ops.payroll.advances.repayment_period'.tr(args: {'period': adv.repaymentPeriod}),
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                        ),
                        Text(
                          'hrm_ops.payroll.advances.repaid'.tr(
                            args: {'amount': widget.formatCurrency(adv.repaidAmount)},
                          ),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }

  // --- PERIOD LIST CARD ---
  Widget _buildPayrollPeriodCard(Map<String, dynamic> p) {
    final code = p['code'] ?? p['periodCode'] ?? 'KL-2026';
    final name = p['name'] ?? p['title'] ?? 'hrm_ops.payroll.period.default_name'.tr();
    final status = (p['status'] ?? p['state'] ?? 'OPEN').toString().toUpperCase();
    final paymentDate = p['paymentDate'] ?? p['expectedPaymentDate'] ?? '05/11/2026';
    final empCount = p['employeeCount'] ?? p['totalEmployees'] ?? 0;
    final totalNet = (p['totalNet'] ?? p['netAmount'] ?? 0.0) as num;

    Color badgeBg;
    Color badgeText;
    String statusLabel;
    switch (status) {
      case 'OPEN':
      case 'DRAFT':
        badgeBg = WebPalette.neutral100Xeff6ff;
        badgeText = WebPalette.info600X1d4ed8;
        statusLabel = 'hrm_ops.payroll.status.open_short'.tr();
        break;
      case 'PENDING_CALCULATION':
      case 'READY':
        badgeBg = WebPalette.primary100Xfef3c7;
        badgeText = WebPalette.warning700Xb45309;
        statusLabel = 'hrm_ops.payroll.status.pending_calc'.tr();
        break;
      case 'CALCULATED':
      case 'PENDING_LOCK':
        badgeBg = const Color(0xFFF3E8FF);
        badgeText = const Color(0xFF6B21A8);
        statusLabel = 'hrm_ops.payroll.status.pending_lock'.tr();
        break;
      case 'PUBLISHED':
      case 'CLOSED':
      case 'PAID':
        badgeBg = WebPalette.success50Xecfdf5;
        badgeText = WebPalette.success700X047857;
        statusLabel = 'hrm_ops.payroll.status.published'.tr();
        break;
      default:
        badgeBg = WebPalette.neutral100;
        badgeText = WebPalette.neutral600;
        statusLabel = status;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(color: WebPalette.neutral900, borderRadius: BorderRadius.circular(6)),
                    child: Text(
                      code.toString(),
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    name.toString(),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: badgeBg, borderRadius: BorderRadius.circular(6)),
                child: Text(
                  statusLabel,
                  style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: badgeText),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'hrm_ops.payroll.period.pay_date'.tr(args: {'date': paymentDate}),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
              ),
              Text(
                'hrm_ops.payroll.period.headcount'.tr(args: {'count': empCount}),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'hrm_ops.payroll.period.total_net'.tr(),
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: WebPalette.neutral700),
              ),
              Text(
                widget.formatCurrency(totalNet.toDouble()),
                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: WebPalette.success600X059669),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Divider(height: 1, color: WebPalette.neutral100),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: () => _showPayrollPeriodDetailBottomSheet(p),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  side: const BorderSide(color: WebPalette.neutral300),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                ),
                child: Text('common.view_detail'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral700)),
              ),
              const SizedBox(width: 6),
              if ((status == 'OPEN' || status == 'DRAFT') && HrmCapabilities.instance.can('hrm.payroll.calculate'))
                ElevatedButton(
                  onPressed: () async {
                    final id = p['id']?.toString() ?? '';
                    if (id.isEmpty) return;
                    final ok = await widget.hrmService.calculatePayrollPeriod(id);
                    if (!mounted) return;
                    if (ok) await widget.onRefreshData();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'hrm_ops.payroll.period.calculating'.tr(
                                  args: {'code': p['code'] ?? p['periodCode'] ?? ''},
                                )
                              : 'Không thể tính lương cho kỳ này. Vui lòng thử lại.',
                        ),
                        backgroundColor: ok ? WebPalette.success600X059669 : Colors.redAccent,
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                  child: Text(
                    'hrm_ops.payroll.period.calc_btn'.tr(),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
              if (status == 'CALCULATED' && HrmCapabilities.instance.can('hrm.payroll.finalize'))
                ElevatedButton(
                  onPressed: () async {
                    final id = p['id']?.toString() ?? '';
                    if (id.isEmpty) return;
                    final ok = await widget.hrmService.finalizePayrollPeriod(id);
                    if (!mounted) return;
                    if (ok) await widget.onRefreshData();
                    if (!mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          ok
                              ? 'hrm_ops.payroll.period.finalized'.tr(
                                  args: {'code': p['code'] ?? p['periodCode'] ?? ''},
                                )
                              : 'Không thể chốt lương cho kỳ này. Vui lòng thử lại.',
                        ),
                        backgroundColor: ok ? WebPalette.success600X059669 : Colors.redAccent,
                      ),
                    );
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF7C3AED),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                  child: Text(
                    'hrm_ops.payroll.period.lock_btn'.tr(),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
