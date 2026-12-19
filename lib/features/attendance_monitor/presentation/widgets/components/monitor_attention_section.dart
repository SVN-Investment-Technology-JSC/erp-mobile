import 'package:flutter/material.dart';
import '../../../data/models/hrm_attendance_monitor_models.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MonitorEmployeeAttentionCard extends StatelessWidget {
  final HrmMonitorRow row;
  final VoidCallback onTap;

  const MonitorEmployeeAttentionCard({
    super.key,
    required this.row,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.neutral200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.02),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Avatar with Initials
            Container(
              width: 38,
              height: 38,
              decoration: const BoxDecoration(
                color: WebPalette.info100Xdbeafe,
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                row.initials,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
              ),
            ),
            const SizedBox(width: 10),
            // Họ tên + phòng ban chiếm cả bề rộng còn lại; nhãn trạng thái và "Xem chi tiết" nằm hàng dưới
            // để không ép họ tên bị cắt "…".
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    row.employeeName,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900, height: 1.25),
                    softWrap: true,
                  ),
                  const SizedBox(height: 3),
                  Text(
                    [
                      if (row.departmentName != null && row.departmentName!.isNotEmpty)
                        '${'att_monitor.attention.dept_prefix'.tr()}${row.departmentName}',
                      if (row.positionName != null && row.positionName!.isNotEmpty)
                        row.positionName!,
                    ].join(' · '),
                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.25),
                    softWrap: true,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: row.statusBgColor,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: row.statusBorderColor),
                          ),
                          child: Text(
                            row.statusDisplayLabel,
                            style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: row.statusTextColor),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'common.view_detail'.tr(),
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
                          ),
                          const SizedBox(width: 1),
                          const Icon(LucideIcons.chevronRight, size: 13, color: WebPalette.info500),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MonitorAttentionSection extends StatelessWidget {
  final GlobalKey sectionKey;
  final ScrollController listScrollController;
  final List<HrmMonitorRow> filteredRows;
  final int currentPage;
  final int pageSize;
  final String selectedTab;
  final String selectedDepartment;
  final String selectedStatus;
  final String searchQuery;
  final TextEditingController searchCtrl;
  final List<String> availableDepartments;
  final int Function(String tabKey) countForTab;
  final void Function(String tab) onTabChanged;
  final void Function(String dept) onDepartmentChanged;
  final void Function(String status) onStatusChanged;
  final void Function(String q) onSearchChanged;
  final VoidCallback onClearSearch;
  final void Function(int page) onGoToPage;
  final void Function(HrmMonitorRow row) onRowTap;

  const MonitorAttentionSection({
    super.key,
    required this.sectionKey,
    required this.listScrollController,
    required this.filteredRows,
    required this.currentPage,
    this.pageSize = 10,
    required this.selectedTab,
    required this.selectedDepartment,
    required this.selectedStatus,
    required this.searchQuery,
    required this.searchCtrl,
    required this.availableDepartments,
    required this.countForTab,
    required this.onTabChanged,
    required this.onDepartmentChanged,
    required this.onStatusChanged,
    required this.onSearchChanged,
    required this.onClearSearch,
    required this.onGoToPage,
    required this.onRowTap,
  });

  @override
  Widget build(BuildContext context) {
    final totalItems = filteredRows.length;
    final totalPages = (totalItems / pageSize).ceil().clamp(1, 9999);
    final validCurrentPage = currentPage.clamp(1, totalPages);
    final startIndex = totalItems == 0 ? 0 : (validCurrentPage - 1) * pageSize;
    final endIndex = (startIndex + pageSize).clamp(0, totalItems);
    final pagedList = totalItems == 0 ? <HrmMonitorRow>[] : filteredRows.sublist(startIndex, endIndex);

    return Container(
      key: sectionKey,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: const [
          BoxShadow(color: WebPalette.neutral900A04, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Section Title
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Text(
                  selectedTab == 'CHECKED_IN'
                      ? 'att_monitor.attention.title_checked_in'.tr(args: {'count': totalItems})
                      : (selectedTab == 'ALL'
                          ? 'att_monitor.attention.title_all'.tr(args: {'count': totalItems})
                          : 'att_monitor.attention.title_attention'.tr(args: {'count': totalItems})),
                  style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (totalItems > pageSize) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Text(
                    'att_monitor.attention.page_of'.tr(args: {'page': validCurrentPage, 'total': totalPages}),
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 2),
          Text(
            selectedTab == 'CHECKED_IN'
                ? 'att_monitor.attention.desc_checked_in'.tr()
                : (selectedTab == 'ALL'
                    ? 'att_monitor.attention.desc_all'.tr()
                    : 'att_monitor.attention.desc_attention'.tr()),
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
          ),
          const SizedBox(height: 12),

          // Search Field
          TextField(
            controller: searchCtrl,
            onChanged: onSearchChanged,
            decoration: InputDecoration(
              hintText: 'att_monitor.attention.search_hint'.tr(),
              hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
              prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral400),
              suffixIcon: searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(LucideIcons.x, size: 16),
                      onPressed: onClearSearch,
                    )
                  : null,
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.neutral200)),
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: const BorderSide(color: WebPalette.neutral200)),
              filled: true,
              fillColor: WebPalette.neutral50,
            ),
          ),
          const SizedBox(height: 8),

          // Filters Row: Phòng ban & Trạng thái
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    border: Border.all(color: WebPalette.neutral200),
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.white,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedDepartment,
                      isExpanded: true,
                      menuMaxHeight: 260,
                      borderRadius: BorderRadius.circular(12),
                      icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
                      style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral900),
                      items: availableDepartments.map((dept) {
                        return DropdownMenuItem<String>(
                          value: dept,
                          child: Text(dept == 'ALL' ? 'att_monitor.attention.all_departments'.tr() : dept, overflow: TextOverflow.ellipsis),
                        );
                      }).toList(),
                      onChanged: (val) {
                        if (val != null) onDepartmentChanged(val);
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    border: Border.all(color: WebPalette.neutral200),
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.white,
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: selectedStatus,
                      isExpanded: true,
                      menuMaxHeight: 260,
                      borderRadius: BorderRadius.circular(12),
                      icon: const Icon(LucideIcons.chevronDown, size: 18, color: WebPalette.neutral500),
                      style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral900),
                      items: [
                        DropdownMenuItem(value: 'ALL', child: Text('att_monitor.attention.all_statuses'.tr())),
                        DropdownMenuItem(value: 'CHECKED_IN', child: Text('att_monitor.attention.checked_in'.tr())),
                        DropdownMenuItem(value: 'NOT_CHECKED_IN', child: Text('att_monitor.attention.not_checked_in'.tr())),
                        DropdownMenuItem(value: 'LATE', child: Text('att_monitor.kpi.late'.tr())),
                        DropdownMenuItem(value: 'EARLY_LEAVE', child: Text('att_monitor.kpi.early_leave'.tr())),
                        DropdownMenuItem(value: 'MISSING_PUNCH', child: Text('att_monitor.attention.missing_punch'.tr())),
                        DropdownMenuItem(value: 'ABSENT', child: Text('att_monitor.attention.absent'.tr())),
                      ],
                      onChanged: (val) {
                        if (val != null) onStatusChanged(val);
                      },
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Horizontal Filter Tabs
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildTabPill('ALL', 'common.all'.tr(), countForTab('ALL'), WebPalette.info500, WebPalette.neutral100Xeff6ff),
                const SizedBox(width: 6),
                _buildTabPill('CHECKED_IN', 'att_monitor.attention.checked_in'.tr(), countForTab('CHECKED_IN'), WebPalette.success600X059669, WebPalette.success50Xecfdf5),
                const SizedBox(width: 6),
                _buildTabPill('NOT_CHECKED_IN', 'att_monitor.attention.not_checked_in'.tr(), countForTab('NOT_CHECKED_IN'), WebPalette.danger500, WebPalette.danger50Xfef2f2),
                const SizedBox(width: 6),
                _buildTabPill('LATE', 'att_monitor.kpi.late'.tr(), countForTab('LATE'), WebPalette.warning600Xd97706, WebPalette.primary50),
                const SizedBox(width: 6),
                _buildTabPill('EARLY_LEAVE', 'att_monitor.kpi.early_leave'.tr(), countForTab('EARLY_LEAVE'), WebPalette.warning500Xea580c, WebPalette.warning50Xfff7ed),
                const SizedBox(width: 6),
                _buildTabPill('MISSING_PUNCH', 'att_monitor.attention.missing_punch'.tr(), countForTab('MISSING_PUNCH'), WebPalette.danger500, WebPalette.danger50Xfef2f2),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // List of Rows (Paginated)
          if (filteredRows.isEmpty)
            Container(
              padding: const EdgeInsets.symmetric(vertical: 32),
              alignment: Alignment.center,
              child: Column(
                children: [
                  const Icon(LucideIcons.circleCheck, size: 36, color: WebPalette.success500X10b981),
                  const SizedBox(height: 8),
                  Text(
                    'att_monitor.attention.empty_title'.tr(),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'att_monitor.attention.empty_desc'.tr(),
                    style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                  ),
                ],
              ),
            )
          else ...[
            Container(
              decoration: BoxDecoration(
                color: WebPalette.neutral50Xfafafa,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral100),
              ),
              padding: const EdgeInsets.all(4),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 520),
                child: RawScrollbar(
                  controller: listScrollController,
                  thumbVisibility: true,
                  thumbColor: WebPalette.neutral400,
                  radius: const Radius.circular(4),
                  thickness: 4,
                  child: ListView.separated(
                    controller: listScrollController,
                    shrinkWrap: true,
                    physics: const ClampingScrollPhysics(),
                    padding: const EdgeInsets.all(4),
                    itemCount: pagedList.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, idx) {
                      final row = pagedList[idx];
                      return MonitorEmployeeAttentionCard(
                        row: row,
                        onTap: () => onRowTap(row),
                      );
                    },
                  ),
                ),
              ),
            ),
            if (totalItems > pageSize) ...[
              const SizedBox(height: 12),
              _buildPaginationControls(
                totalItems: totalItems,
                totalPages: totalPages,
                currentPage: validCurrentPage,
                startIndex: startIndex,
                endIndex: endIndex,
              ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _buildTabPill(String id, String label, int count, Color activeColor, Color activeBg) {
    final active = selectedTab == id;
    return InkWell(
      onTap: () => onTabChanged(id),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: active ? activeBg : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: active ? activeColor : WebPalette.neutral300),
        ),
        child: Text(
          '$label ($count)',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: active ? FontWeight.bold : FontWeight.w500,
            color: active ? activeColor : WebPalette.neutral600,
          ),
        ),
      ),
    );
  }

  Widget _buildPaginationControls({
    required int totalItems,
    required int totalPages,
    required int currentPage,
    required int startIndex,
    required int endIndex,
  }) {
    return Container(
      padding: const EdgeInsets.only(top: 14),
      decoration: const BoxDecoration(
        border: Border(top: BorderSide(color: WebPalette.neutral100)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'att_monitor.attention.showing'.tr(args: {'from': startIndex + 1, 'to': endIndex, 'total': totalItems}),
                style: const TextStyle(fontSize: 12, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Text(
                  'att_monitor.attention.per_page'.tr(args: {'count': pageSize}),
                  style: TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              // Nút "Trước"
              _buildPageActionButton(
                label: 'att_monitor.attention.prev'.tr(),
                icon: LucideIcons.chevronLeft,
                enabled: currentPage > 1,
                onTap: () => onGoToPage(currentPage - 1),
              ),
              const SizedBox(width: 8),

              // Danh sách số trang
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: _buildPageNumberPills(totalPages, currentPage),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Nút "Sau"
              _buildPageActionButton(
                label: 'att_monitor.attention.next'.tr(),
                icon: LucideIcons.chevronRight,
                iconAfter: true,
                enabled: currentPage < totalPages,
                onTap: () => onGoToPage(currentPage + 1),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPageActionButton({
    required String label,
    required IconData icon,
    bool iconAfter = false,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: enabled ? onTap : null,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: enabled ? WebPalette.neutral50 : WebPalette.neutral100,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: enabled ? WebPalette.neutral300 : WebPalette.neutral200),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!iconAfter) Icon(icon, size: 16, color: enabled ? WebPalette.neutral900 : WebPalette.neutral400),
            if (!iconAfter) const SizedBox(width: 2),
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: enabled ? WebPalette.neutral900 : WebPalette.neutral400,
              ),
            ),
            if (iconAfter) const SizedBox(width: 2),
            if (iconAfter) Icon(icon, size: 16, color: enabled ? WebPalette.neutral900 : WebPalette.neutral400),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildPageNumberPills(int totalPages, int currentPage) {
    final List<Widget> pills = [];

    if (totalPages <= 6) {
      for (int i = 1; i <= totalPages; i++) {
        pills.add(_buildSinglePagePill(i, i == currentPage));
        if (i < totalPages) pills.add(const SizedBox(width: 4));
      }
      return pills;
    }

    final Set<int> pagesToShow = {1, totalPages, currentPage, currentPage - 1, currentPage + 1};
    final sorted = pagesToShow.where((p) => p >= 1 && p <= totalPages).toList()..sort();

    int? prev;
    for (final p in sorted) {
      if (prev != null && p - prev > 1) {
        pills.add(
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4),
            child: Text('...', style: TextStyle(color: WebPalette.neutral400, fontWeight: FontWeight.bold, fontSize: 12)),
          ),
        );
      }
      pills.add(_buildSinglePagePill(p, p == currentPage));
      pills.add(const SizedBox(width: 4));
      prev = p;
    }
    if (pills.isNotEmpty) pills.removeLast();

    return pills;
  }

  Widget _buildSinglePagePill(int pageNumber, bool isActive) {
    return InkWell(
      onTap: () => onGoToPage(pageNumber),
      borderRadius: BorderRadius.circular(8),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        width: 32,
        height: 32,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isActive ? WebPalette.neutral900 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isActive ? WebPalette.neutral900 : WebPalette.neutral300,
            width: isActive ? 1.5 : 1.0,
          ),
          boxShadow: isActive
              ? const [BoxShadow(color: WebPalette.neutral900A1a, blurRadius: 4, offset: Offset(0, 1))]
              : null,
        ),
        child: Text(
          '$pageNumber',
          style: TextStyle(
            fontSize: 12,
            fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
            color: isActive ? Colors.white : WebPalette.neutral700,
          ),
        ),
      ),
    );
  }
}
