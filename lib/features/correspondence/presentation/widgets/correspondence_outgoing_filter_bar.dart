import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/correspondence_models.dart';
import '../../../workspace/presentation/widgets/searchable_dropdown_field.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Filter Bar cho màn hình Công văn đi (Stages pills, Date capsule, Catalog filter, Book filter, Search & Export)
class CorrespondenceOutgoingFilterBar extends StatefulWidget {
  final String selectedStage;
  final ValueChanged<String> onStageChanged;

  final String selectedMonthKey; // 'this_month' | 'last_month' | 'this_year' | 'all'
  final ValueChanged<String> onMonthChanged;

  final String? selectedKind;
  final ValueChanged<String?> onKindChanged;

  final String? selectedBookId;
  final ValueChanged<String?> onBookChanged;

  final TextEditingController searchController;
  final FocusNode searchFocusNode;
  final ValueChanged<String> onSearchChanged;
  final VoidCallback onExport;

  final List<CatalogItem> kinds;
  final List<RegisterBookModel> books;

  const CorrespondenceOutgoingFilterBar({
    super.key,
    required this.selectedStage,
    required this.onStageChanged,
    required this.selectedMonthKey,
    required this.onMonthChanged,
    required this.selectedKind,
    required this.onKindChanged,
    required this.selectedBookId,
    required this.onBookChanged,
    required this.searchController,
    required this.searchFocusNode,
    required this.onSearchChanged,
    required this.onExport,
    required this.kinds,
    required this.books,
  });

  /// Danh sách các bước lọc công văn đi đồng bộ 1:1 với Web
  static const List<Map<String, String>> stageTabs = [
    {'key': '', 'label': 'common.all'},
    {'key': 'drafting', 'label': 'correspondence.filter.stage_drafting'},
    {'key': 'checking', 'label': 'correspondence.filter.stage_checking'},
    {'key': 'reviewing', 'label': 'correspondence.filter.stage_reviewing'},
    {'key': 'publishing', 'label': 'correspondence.filter.stage_publishing'},
    {'key': 'overdue', 'label': 'correspondence.filter.stage_overdue'},
    {'key': 'archived', 'label': 'correspondence.filter.stage_archived'},
    {'key': 'revoking', 'label': 'correspondence.filter.stage_revoking'},
    {'key': 'cancelled', 'label': 'correspondence.filter.stage_cancelled'},
  ];

  static const List<Map<String, String>> monthOptions = [
    {'key': 'this_month', 'label': 'correspondence.filter.period_this_month'},
    {'key': 'last_month', 'label': 'correspondence.filter.period_last_month'},
    {'key': 'this_year', 'label': 'correspondence.filter.period_this_year'},
    {'key': 'all', 'label': 'correspondence.filter.period_all'},
  ];

  @override
  State<CorrespondenceOutgoingFilterBar> createState() => _CorrespondenceOutgoingFilterBarState();
}

class _CorrespondenceOutgoingFilterBarState extends State<CorrespondenceOutgoingFilterBar> {
  final ScrollController _stageScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollToSelectedStage();
  }

  @override
  void didUpdateWidget(covariant CorrespondenceOutgoingFilterBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedStage != widget.selectedStage) {
      _scrollToSelectedStage();
    }
  }

  @override
  void dispose() {
    _stageScrollController.dispose();
    super.dispose();
  }

  void _scrollToSelectedStage() {
    final idx = CorrespondenceOutgoingFilterBar.stageTabs
        .indexWhere((tab) => tab['key'] == widget.selectedStage);
    if (idx <= 0) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_stageScrollController.hasClients) return;
      final target = (idx * 115.0) - 40.0;
      final maxScroll = _stageScrollController.position.maxScrollExtent;
      _stageScrollController.animateTo(
        target.clamp(0.0, maxScroll),
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: WebPalette.neutral200, width: 0.8),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Stage Tabs (Scrollable horizontal pills)
          SingleChildScrollView(
            controller: _stageScrollController,
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: CorrespondenceOutgoingFilterBar.stageTabs.map((tab) {
                final isSelected = widget.selectedStage == tab['key'];
                final isOverdue = tab['key'] == 'overdue';
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: InkWell(
                    onTap: () => widget.onStageChanged(tab['key']!),
                    borderRadius: BorderRadius.circular(20),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 6.5),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? (isOverdue ? WebPalette.danger500 : WebPalette.info500)
                            : (isOverdue ? WebPalette.danger50Xfef2f2 : WebPalette.neutral100),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: isSelected
                              ? (isOverdue ? WebPalette.danger500 : WebPalette.info500)
                              : (isOverdue ? WebPalette.danger100Xfecaca : WebPalette.neutral200),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (isOverdue) ...[
                            Icon(
                              LucideIcons.triangleAlert,
                              size: 13,
                              color: isSelected ? Colors.white : WebPalette.danger500,
                            ),
                            const SizedBox(width: 4),
                          ],
                          Text(
                            tab['label']!.tr(),
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                              color: isSelected
                                  ? Colors.white
                                  : (isOverdue ? WebPalette.danger500 : WebPalette.neutral600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),

          const Divider(height: 1, thickness: 0.6, color: WebPalette.neutral100),

          // 2. Dropdown Filter Row: Month Capsule, Loại văn bản, Sổ văn bản đi
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
            child: Row(
              children: [
                // Month capsule
                Expanded(
                  flex: 3,
                  child: _buildMonthCapsule(context),
                ),
                const SizedBox(width: 8),

                // Loại văn bản SearchableDropdown
                Expanded(
                  flex: 4,
                  child: SearchableDropdownField<CatalogItem>(
                    value: widget.kinds.where((k) => k.code == widget.selectedKind).firstOrNull,
                    items: widget.kinds,
                    onChanged: (k) => widget.onKindChanged(k.code),
                    itemLabel: (k) => k.name,
                    hintText: 'correspondence.filter.all_kinds'.tr(),
                    icon: LucideIcons.search,
                    showClear: true,
                    onClear: () => widget.onKindChanged(null),
                    maxHeight: 200,
                  ),
                ),

                // Sổ văn bản đi (nếu có hơn 1 sổ)
                if (widget.books.isNotEmpty) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 3,
                    child: SearchableDropdownField<RegisterBookModel>(
                      value: widget.books.where((b) => b.id == widget.selectedBookId).firstOrNull,
                      items: widget.books,
                      onChanged: (b) => widget.onBookChanged(b.id),
                      itemLabel: (b) => b.name,
                      hintText: 'correspondence.filter.all_books'.tr(),
                      icon: LucideIcons.book,
                      showClear: true,
                      onClear: () => widget.onBookChanged(null),
                      maxHeight: 200,
                    ),
                  ),
                ],
              ],
            ),
          ),

          // 3. Search Field & Export Button
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    height: scaledExtent(context, 38),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral50,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.neutral300),
                    ),
                    child: TextField(
                      controller: widget.searchController,
                      focusNode: widget.searchFocusNode,
                      onChanged: widget.onSearchChanged,
                      style: const TextStyle(fontSize: 12.5),
                      decoration: InputDecoration(
                        isDense: true,
                        hintText: 'correspondence.filter.search_hint_outgoing'.tr(),
                        hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                        prefixIcon: const Icon(LucideIcons.search, size: 16, color: WebPalette.neutral500),
                        suffixIcon: widget.searchController.text.isNotEmpty
                            ? InkWell(
                                onTap: () {
                                  widget.searchController.clear();
                                  widget.onSearchChanged('');
                                },
                                child: const Icon(LucideIcons.x, size: 15, color: WebPalette.neutral400),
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
                  onTap: widget.onExport,
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8.5),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: WebPalette.neutral300),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(LucideIcons.clipboardList, size: 15, color: WebPalette.neutral600),
                        const SizedBox(width: 5),
                        Text(
                          'correspondence.filter.export_register'.tr(),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: WebPalette.neutral700,
                          ),
                        ),
                      ],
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

  /// Unified Date Capsule theo chuẩn Rule 5.3
  Widget _buildMonthCapsule(BuildContext context) {
    final currentLabel = CorrespondenceOutgoingFilterBar.monthOptions.firstWhere(
      (m) => m['key'] == widget.selectedMonthKey,
      orElse: () => CorrespondenceOutgoingFilterBar.monthOptions[0],
    )['label']!.tr();

    return InkWell(
      onTap: () => _showMonthPickerSheet(context),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: scaledExtent(context, 38),
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                currentLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.neutral800,
                ),
              ),
            ),
            const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }

  void _showMonthPickerSheet(BuildContext context) {
    showAppModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Text(
                  'correspondence.filter.pick_period'.tr(),
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.neutral900,
                  ),
                ),
              ),
              const Divider(height: 1),
              ...CorrespondenceOutgoingFilterBar.monthOptions.map((opt) {
                final isSelected = opt['key'] == widget.selectedMonthKey;
                return ListTile(
                  dense: true,
                  title: Text(
                    opt['label']!.tr(),
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected ? WebPalette.info700X0284c7 : WebPalette.neutral700,
                    ),
                  ),
                  trailing: isSelected
                      ? const Icon(LucideIcons.check, color: WebPalette.info700X0284c7, size: 18)
                      : null,
                  onTap: () {
                    Navigator.pop(ctx);
                    widget.onMonthChanged(opt['key']!);
                  },
                );
              }),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}
