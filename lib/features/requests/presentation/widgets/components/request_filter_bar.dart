import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class RequestSubTabButton extends StatelessWidget {
  final int index;
  final int currentIndex;
  final String label;
  final String? badge;
  final int? count;
  final ValueChanged<int> onSelected;

  const RequestSubTabButton({
    super.key,
    required this.index,
    required this.currentIndex,
    required this.label,
    this.badge,
    this.count,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    final isSelected = currentIndex == index;
    return InkWell(
      onTap: () => onSelected(index),
      borderRadius: BorderRadius.circular(10),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.neutral900 : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isSelected ? WebPalette.neutral900 : WebPalette.neutral200,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: WebPalette.neutral900.withValues(alpha: 0.15),
                    blurRadius: 4,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected ? Colors.white : WebPalette.neutral600,
              ),
            ),
            if (badge != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected ? WebPalette.info400X38bdf8 : WebPalette.info100Xe0f2fe,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  badge!,
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? WebPalette.neutral900 : WebPalette.info700X0284c7,
                  ),
                ),
              ),
            ],
            if (count != null && count! > 0) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: isSelected ? WebPalette.danger400Xef4444 : WebPalette.danger50Xfee2e2,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  count.toString(),
                  style: TextStyle(
                    fontSize: 9.5,
                    fontWeight: FontWeight.bold,
                    color: isSelected ? Colors.white : WebPalette.danger500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class RequestFilterBar extends StatelessWidget {
  final TextEditingController searchController;
  final String searchKeyword;
  final ValueChanged<String> onSearchChanged;
  final bool showAdvancedFilters;
  final VoidCallback onToggleAdvancedFilters;
  final String requestTypeFilter;
  final ValueChanged<String> onRequestTypeFilterChanged;
  final String requestStatusFilter;
  final ValueChanged<String> onRequestStatusFilterChanged;
  final DateTime? requestFromDate;
  final DateTime? requestToDate;
  final ValueChanged<DateTime?> onFromDateChanged;
  final ValueChanged<DateTime?> onToDateChanged;
  final VoidCallback onResetFilters;
  final int totalCount;
  final int filteredCount;
  final bool showStatusDropdown;

  const RequestFilterBar({
    super.key,
    required this.searchController,
    required this.searchKeyword,
    required this.onSearchChanged,
    required this.showAdvancedFilters,
    required this.onToggleAdvancedFilters,
    required this.requestTypeFilter,
    required this.onRequestTypeFilterChanged,
    required this.requestStatusFilter,
    required this.onRequestStatusFilterChanged,
    required this.requestFromDate,
    required this.requestToDate,
    required this.onFromDateChanged,
    required this.onToDateChanged,
    required this.onResetFilters,
    required this.totalCount,
    required this.filteredCount,
    this.showStatusDropdown = false,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Container(
                  height: scaledExtent(context, 38),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: TextField(
                    controller: searchController,
                    onChanged: onSearchChanged,
                    style: const TextStyle(fontSize: 12.5),
                    decoration: InputDecoration(
                      hintText: 'requests.filter.search_hint'.tr(),
                      hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                      suffixIcon: searchKeyword.isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral400),
                              onPressed: () {
                                searchController.clear();
                                onSearchChanged('');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 9),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                onTap: onToggleAdvancedFilters,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  height: scaledExtent(context, 38),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: showAdvancedFilters ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: showAdvancedFilters ? WebPalette.info400X3b82f6 : WebPalette.neutral200,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        LucideIcons.slidersHorizontal,
                        size: 16,
                        color: showAdvancedFilters ? WebPalette.info500 : WebPalette.neutral500,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'common.filter'.tr(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: showAdvancedFilters ? WebPalette.info500 : WebPalette.neutral500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          if (showAdvancedFilters) ...[
            const SizedBox(height: 12),
            const Divider(height: 1, color: WebPalette.neutral100),
            const SizedBox(height: 10),
            Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text('requests.filter.type_label'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                ),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    height: scaledExtent(context, 34),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: WebPalette.neutral200),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String>(
                        isExpanded: true,
                        menuMaxHeight: 280,
                        borderRadius: BorderRadius.circular(8),
                        value: requestTypeFilter,
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral800),
                        items: [
                          DropdownMenuItem(value: 'ALL', child: Text('requests.filter.all_types'.tr())),
                          DropdownMenuItem(value: 'nghỉ phép', child: Text('requests.type.leave'.tr())),
                          DropdownMenuItem(value: 'làm thêm', child: Text('requests.type.ot'.tr())),
                          DropdownMenuItem(value: 'công tác', child: Text('requests.type.trip'.tr())),
                          DropdownMenuItem(value: 'vắng mặt', child: Text('hrm_absence.kind'.tr())),
                          DropdownMenuItem(value: 'đổi ca', child: Text('requests.type.shift_change'.tr())),
                          DropdownMenuItem(value: 'giải trình', child: Text('requests.type.explanation'.tr())),
                          DropdownMenuItem(value: 'tạm ứng', child: Text('requests.type.advance'.tr())),
                          DropdownMenuItem(value: 'thông tin', child: Text('requests.type.info'.tr())),
                        ],
                        onChanged: (val) {
                          if (val != null) onRequestTypeFilterChanged(val);
                        },
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (showStatusDropdown) ...[
              Row(
                children: [
                  SizedBox(
                    width: 80,
                    child: Text('requests.filter.status_label'.tr(), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      height: scaledExtent(context, 34),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<String>(
                          isExpanded: true,
                          menuMaxHeight: 280,
                          borderRadius: BorderRadius.circular(8),
                          value: requestStatusFilter,
                          style: const TextStyle(fontSize: 12, color: WebPalette.neutral800),
                          items: [
                            DropdownMenuItem(value: 'ALL', child: Text('requests.filter.all_status'.tr())),
                            DropdownMenuItem(value: 'APPROVED', child: Text('requests.filter.approved_opt'.tr())),
                            DropdownMenuItem(value: 'REJECTED', child: Text('requests.filter.rejected_opt'.tr())),
                            DropdownMenuItem(value: 'CANCELLED', child: Text('requests.filter.cancelled_opt'.tr())),
                          ],
                          onChanged: (val) {
                            if (val != null) onRequestStatusFilterChanged(val);
                          },
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
            ],
            Row(
              children: [
                SizedBox(
                  width: 80,
                  child: Text('requests.filter.time_label'.tr(), style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: requestFromDate ?? DateTime.now(),
                        firstDate: DateTime(2025),
                        lastDate: DateTime(2027),
                      );
                      if (picked != null) {
                        onFromDateChanged(picked);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Text(
                        requestFromDate != null ? '${requestFromDate!.day}/${requestFromDate!.month}/${requestFromDate!.year}' : 'common.from_date'.tr(),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: requestFromDate != null ? WebPalette.neutral800 : WebPalette.neutral400,
                        ),
                      ),
                    ),
                  ),
                ),
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('-', style: TextStyle(color: WebPalette.neutral400)),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: requestToDate ?? DateTime.now(),
                        firstDate: DateTime(2025),
                        lastDate: DateTime(2027),
                      );
                      if (picked != null) {
                        onToDateChanged(picked);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Text(
                        requestToDate != null ? '${requestToDate!.day}/${requestToDate!.month}/${requestToDate!.year}' : 'common.to_date'.tr(),
                        style: TextStyle(
                          fontSize: 11.5,
                          color: requestToDate != null ? WebPalette.neutral800 : WebPalette.neutral400,
                        ),
                      ),
                    ),
                  ),
                ),
                if (requestFromDate != null || requestToDate != null)
                  IconButton(
                    icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.danger400Xef4444),
                    tooltip: 'requests.filter.clear_dates'.tr(),
                    onPressed: () {
                      onFromDateChanged(null);
                      onToDateChanged(null);
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: onResetFilters,
                  child: Text('requests.filter.reset'.tr(), style: TextStyle(fontSize: 12, color: WebPalette.neutral500)),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'requests.filter.showing'.tr(args: {'filtered': filteredCount, 'total': totalCount}),
                style: const TextStyle(fontSize: 11, color: WebPalette.neutral400, fontWeight: FontWeight.w500),
              ),
              if (searchKeyword.isNotEmpty || requestTypeFilter != 'ALL' || requestStatusFilter != 'ALL' || requestFromDate != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100Xeff6ff,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text('requests.filter.active'.tr(), style: TextStyle(fontSize: 10, color: WebPalette.info500, fontWeight: FontWeight.bold)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
