import 'package:flutter/material.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../../core/theme/colors.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class _TabDef {
  final String label;
  final String value;
  final int count;
  final bool isSlaRisk;

  const _TabDef({
    required this.label,
    required this.value,
    required this.count,
    this.isSlaRisk = false,
  });
}

// Thanh tìm kiếm và bộ lọc trạng thái (Đồng bộ 100% với Web)
class ProcedureSearchFilterControls extends StatelessWidget {
  final String searchQuery;
  final ValueChanged<String> onSearchChanged;
  final String selectedStatusFilter;
  final ValueChanged<String> onStatusFilterChanged;
  final String selectedSlaFilter;
  final ValueChanged<String> onSlaFilterChanged;
  final String selectedSourceFilter;
  final ValueChanged<String> onSourceFilterChanged;
  final List<ProcedureInstance> instances;
  final int historyCompletedCount;
  final int historyCancelledCount;
  final int historyTotalCount;

  const ProcedureSearchFilterControls({
    super.key,
    required this.searchQuery,
    required this.onSearchChanged,
    required this.selectedStatusFilter,
    required this.onStatusFilterChanged,
    required this.selectedSlaFilter,
    required this.onSlaFilterChanged,
    required this.selectedSourceFilter,
    required this.onSourceFilterChanged,
    required this.instances,
    this.historyCompletedCount = 0,
    this.historyCancelledCount = 0,
    this.historyTotalCount = 0,
  });

  @override
  Widget build(BuildContext context) {
    final currentUserId = AuthProvider.instance?.userId ?? '';
    final myTurnCount = instances.where((i) => i.isMyActive(currentUserId)).length;
    final slaRiskCount = instances.where((i) =>
        i.isMyActive(currentUserId) &&
        (i.isSlaWarning || i.isSlaBreached || i.slaStatus == 'AT_RISK' || i.slaStatus == 'BREACHED')).length;
    final watchingCount = instances.where((i) => i.status == 'running' && !i.isMyActive(currentUserId)).length;
    final myDoneCount = instances.where((i) => i.isMyDone(currentUserId)).length;
    final completedCount = instances.where((i) => i.isCompleted).length + historyCompletedCount;
    final rejectedCount = instances.where((i) => i.status == 'rejected').length;
    final cancelledCount = instances.where((i) => i.status == 'cancelled').length + historyCancelledCount;
    final reversedCount = instances.where((i) => i.status == 'reversed').length;
    final allCount = instances.length + historyTotalCount;

    final tabs = [
      _TabDef(label: 'procedure.status.running'.tr(), value: 'RUNNING', count: myTurnCount),
      _TabDef(label: 'procedure.status.sla_risk'.tr(), value: 'SLA_RISK', count: slaRiskCount, isSlaRisk: true),
      _TabDef(label: 'procedure.status.watching'.tr(), value: 'WATCHING', count: watchingCount),
      _TabDef(label: 'procedure.status.mine_done'.tr(), value: 'MINE_DONE', count: myDoneCount),
      _TabDef(label: 'procedure.status.completed'.tr(), value: 'COMPLETED', count: completedCount),
      _TabDef(label: 'procedure.status.rejected'.tr(), value: 'REJECTED', count: rejectedCount),
      _TabDef(label: 'procedure.status.cancelled'.tr(), value: 'CANCELLED', count: cancelledCount),
      _TabDef(label: 'procedure.status.reversed'.tr(), value: 'REVERSED', count: reversedCount),
      _TabDef(label: 'procedure.status.all'.tr(), value: 'ALL', count: allCount),
    ];

    return Container(
      padding: const EdgeInsets.all(14),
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
          // 1. Dải tabs trạng thái ngang giống Web (Sleek, responsive pills, no text truncation)
          SizedBox(
            height: scaledExtent(context, 38),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              itemCount: tabs.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final tab = tabs[index];
                return _buildStatusTab(tab.label, tab.value, tab.count, isSlaRisk: tab.isSlaRisk);
              },
            ),
          ),
          const SizedBox(height: 12),

          // 2. Ô tìm kiếm
          TextField(
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'procedure.filter.search_hint'.tr(),
              hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
              prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
              filled: true,
              fillColor: WebPalette.neutral50,
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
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
          ),
          const SizedBox(height: 10),

          // 3. Dropdowns: SLA & Nguồn
          Row(
            children: [
              Expanded(
                child: _buildFilterDropdown(
                  label: _getSlaLabel(selectedSlaFilter),
                  value: selectedSlaFilter,
                  items: [
                    DropdownMenuItem(value: 'ALL', child: Text('procedure.filter.sla_all'.tr(), style: const TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'ON_TIME', child: Text('procedure.filter.sla_on_time'.tr(), style: const TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'AT_RISK', child: Text('procedure.filter.sla_at_risk'.tr(), style: const TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'BREACHED', child: Text('procedure.filter.sla_breached'.tr(), style: const TextStyle(fontSize: 12))),
                  ],
                  onChanged: (val) {
                    if (val != null) onSlaFilterChanged(val);
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _buildFilterDropdown(
                  label: _getSourceLabel(selectedSourceFilter),
                  value: selectedSourceFilter,
                  items: [
                    DropdownMenuItem(value: 'ALL', child: Text('procedure.filter.source_all'.tr(), style: const TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'MANUAL', child: Text('procedure.filter.source_manual'.tr(), style: const TextStyle(fontSize: 12))),
                    DropdownMenuItem(value: 'SYSTEM', child: Text('procedure.filter.source_system'.tr(), style: const TextStyle(fontSize: 12))),
                  ],
                  onChanged: (val) {
                    if (val != null) onSourceFilterChanged(val);
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTab(String label, String value, int count, {bool isSlaRisk = false}) {
    final isSelected = selectedStatusFilter == value;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => onStatusFilterChanged(value),
        borderRadius: BorderRadius.circular(10),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          decoration: BoxDecoration(
            color: isSelected ? WebPalette.primary500Xfbbf24 : WebPalette.neutral50,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? WebPalette.warning500 : WebPalette.neutral200,
              width: isSelected ? 1.2 : 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                  color: isSelected ? WebPalette.warning800X78350f : WebPalette.neutral600,
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: isSelected
                      ? WebPalette.warning500
                      : (isSlaRisk && count > 0 ? WebPalette.danger50Xfee2e2 : WebPalette.neutral200),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  '$count',
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected
                        ? Colors.white
                        : (isSlaRisk && count > 0 ? WebPalette.danger500 : WebPalette.neutral500),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterDropdown({
    required String label,
    required String value,
    required List<DropdownMenuItem<String>> items,
    required ValueChanged<String?> onChanged,
  }) {
    return Container(
      height: 38,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<String>(
          value: value,
          isExpanded: true,
          icon: const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
          items: items,
          onChanged: onChanged,
          selectedItemBuilder: (ctx) => items.map((item) {
            return Row(
              children: [
                const Icon(LucideIcons.search, size: 14, color: WebPalette.neutral400),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w500,
                      color: WebPalette.neutral700,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            );
          }).toList(),
        ),
      ),
    );
  }

  String _getSlaLabel(String val) {
    switch (val) {
      case 'ON_TIME':
        return 'procedure.filter.sla_on_time'.tr();
      case 'AT_RISK':
        return 'procedure.filter.sla_at_risk'.tr();
      case 'BREACHED':
        return 'procedure.filter.sla_breached'.tr();
      default:
        return 'procedure.filter.sla_all'.tr();
    }
  }

  String _getSourceLabel(String val) {
    switch (val) {
      case 'MANUAL':
        return 'procedure.filter.source_manual'.tr();
      case 'SYSTEM':
        return 'procedure.filter.source_system'.tr();
      default:
        return 'procedure.filter.source_all'.tr();
    }
  }
}

// Thẻ hồ sơ quy trình trong danh sách
class ProcedureInstanceCard extends StatelessWidget {
  final ProcedureInstance item;
  final VoidCallback onTap;
  final bool isBulkMode;
  final bool isSelected;
  final VoidCallback? onToggleSelect;
  final Future<void> Function(String action)? onQuickAction;

  const ProcedureInstanceCard({
    super.key,
    required this.item,
    required this.onTap,
    this.isBulkMode = false,
    this.isSelected = false,
    this.onToggleSelect,
    this.onQuickAction,
  });

  @override
  Widget build(BuildContext context) {
    final currentUserId = AuthProvider.instance?.userId ?? '';
    final isMyTurn = item.isMyActive(currentUserId);
    final auth = item.authorization;
    final hasEditableAttrs = (auth?.editableAttributeKeys ?? const []).isNotEmpty;
    final canQuickApprove = isMyTurn && auth?.canApprove == true && !hasEditableAttrs && onQuickAction != null;
    final canQuickComplete = isMyTurn && !canQuickApprove && auth?.canComplete == true && !hasEditableAttrs && onQuickAction != null;
    final canQuickWithdraw = !isMyTurn && item.isRunning && !item.isOneOfficeHistory && auth?.canWithdraw == true && onQuickAction != null;

    Color statusBg = WebPalette.neutral100Xeff6ff;
    Color statusColor = WebPalette.info500;
    String statusText = item.isHistoryOpen ? 'Đang xử lý ở 1Office' : 'procedure.status.running'.tr();

    if (item.isCompleted) {
      statusBg = WebPalette.success50Xecfdf5;
      statusColor = WebPalette.success600X059669;
      statusText = 'procedure.status.completed'.tr();
    } else if (item.isRejected) {
      statusBg = WebPalette.danger50Xfef2f2;
      statusColor = WebPalette.danger500;
      statusText = 'procedure.status.rejected'.tr();
    } else if (item.isCancelled) {
      statusBg = WebPalette.neutral100;
      statusColor = WebPalette.neutral500;
      statusText = 'procedure.card.status_cancelled'.tr();
    }

    Color slaBg = WebPalette.success50Xecfdf5;
    Color slaColor = WebPalette.success600X059669;
    String slaText = item.slaCountdownText ?? 'procedure.sla.on_time'.tr();

    switch (item.slaState) {
      case ProcedureSlaState.none:
        slaBg = WebPalette.neutral100;
        slaColor = WebPalette.neutral400;
        slaText = '—';
        break;
      case ProcedureSlaState.ok:
        slaBg = WebPalette.success50Xecfdf5;
        slaColor = WebPalette.success600X059669;
        slaText = item.slaCountdownText ?? 'procedure.sla.on_time'.tr();
        break;
      case ProcedureSlaState.warning:
        slaBg = WebPalette.primary50;
        slaColor = WebPalette.warning600Xd97706;
        slaText = item.slaCountdownText ?? 'procedure.sla.warning'.tr();
        break;
      case ProcedureSlaState.breached:
        slaBg = WebPalette.danger50Xfef2f2;
        slaColor = WebPalette.danger500;
        slaText = item.slaCountdownText ?? 'procedure.sla.breached'.tr();
        break;
    }

    return InkWell(
      onTap: isBulkMode ? onToggleSelect : onTap,
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.neutral100Xeff6ff : Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected
                ? WebPalette.info500
                : (isMyTurn ? WebPalette.info300X93c5fd : WebPalette.neutral200),
            width: (isSelected || isMyTurn) ? 1.5 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // (Bulk checkbox) + Code + Status + SLA
            Row(
              children: [
                if (isBulkMode) ...[
                  Icon(
                    isSelected ? LucideIcons.squareCheckBig : LucideIcons.square,
                    size: 18,
                    color: isSelected ? WebPalette.info500 : WebPalette.neutral400,
                  ),
                  const SizedBox(width: 6),
                ],
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    item.code,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'monospace',
                      color: AppColors.slate700,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    statusText,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: slaBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.circle, size: 6, color: slaColor),
                      const SizedBox(width: 4),
                      Text(
                        slaText,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
                          color: slaColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),

            // Title
            Text(
              item.title,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: WebPalette.neutral900,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),

            // Current Step & Role
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: WebPalette.neutral50,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.gitCommitHorizontal, size: 14, color: WebPalette.info500),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      item.currentStepLabel,
                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),

            // Definition & Creator
            Row(
              children: [
                const Icon(LucideIcons.network, size: 13, color: AppColors.slate400),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    item.definitionName,
                    style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(LucideIcons.user, size: 13, color: AppColors.slate400),
                const SizedBox(width: 4),
                Text(
                  item.submitterDisplayName,
                  style: const TextStyle(fontSize: 11, color: AppColors.slate500),
                ),
              ],
            ),

            if (isMyTurn) ...[
              const SizedBox(height: 10),
              const Divider(height: 1, color: WebPalette.neutral200),
              const SizedBox(height: 8),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: WebPalette.primary100Xfef3c7,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: WebPalette.primary300Xfde68a),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.zap, size: 12, color: WebPalette.warning600Xd97706),
                        const SizedBox(width: 3),
                        Text(
                          'procedure.card.awaiting_you'.tr(),
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.warning700Xb45309),
                        ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  if (canQuickApprove || canQuickComplete)
                    ElevatedButton(
                      onPressed: () => onQuickAction!(canQuickApprove ? 'approve' : 'complete'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: canQuickApprove ? WebPalette.success500 : WebPalette.primary500Xfbbf24,
                        foregroundColor: canQuickApprove ? Colors.white : WebPalette.warning800X78350f,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: Text(
                        canQuickApprove ? 'common.approve'.tr() : 'procedure.action.complete'.tr(),
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                      ),
                    )
                  else
                    TextButton.icon(
                      onPressed: onTap,
                      icon: const Icon(LucideIcons.pointer, size: 14),
                      label: Text('procedure.card.process_now'.tr(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                      style: TextButton.styleFrom(
                        foregroundColor: WebPalette.info500,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                    ),
                ],
              ),
            ] else if (item.isRunning) ...[
              const SizedBox(height: 10),
              const Divider(height: 1, color: WebPalette.neutral200),
              const SizedBox(height: 8),
              Row(
                children: [
                  const Icon(LucideIcons.clock, size: 13, color: WebPalette.neutral500),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      item.waitingSummaryLabel != null
                          ? 'procedure.card.waiting_for'.tr(args: {'name': item.waitingSummaryLabel!})
                          : 'procedure.status.running'.tr(),
                      style: const TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (canQuickWithdraw)
                    OutlinedButton(
                      onPressed: () => onQuickAction!('withdraw'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: WebPalette.warning700Xb45309,
                        side: const BorderSide(color: WebPalette.warning500),
                        backgroundColor: WebPalette.primary50,
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                      ),
                      child: Text('procedure.action.withdraw'.tr(), style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold)),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// Trạng thái rỗng khi không có kết quả tìm kiếm hoặc danh sách trống
class ProcedureEmptyState extends StatelessWidget {
  final String? title;
  final String? subtitle;

  const ProcedureEmptyState({
    super.key,
    this.title,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(40),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        children: [
          const Icon(LucideIcons.inbox, size: 48, color: AppColors.slate300),
          const SizedBox(height: 12),
          Text(
            title ?? 'procedure.empty.title'.tr(),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: AppColors.slate700),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle ?? 'procedure.empty.subtitle'.tr(),
            style: const TextStyle(fontSize: 12, color: AppColors.slate400),
          ),
        ],
      ),
    );
  }
}
