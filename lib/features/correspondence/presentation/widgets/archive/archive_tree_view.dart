import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hiển thị cây thư mục Kho lưu trữ (Năm › Công văn đến/đi › Hồ sơ) đồng bộ 1:1 với Web
class ArchiveTreeView extends StatelessWidget {
  final ArchiveTree tree;
  final String searchQuery;
  final bool onlyArchived;
  final Set<String> openKeys;
  final ValueChanged<String> onToggleKey;
  final ValueChanged<ArchiveDossier> onSelectDossier;

  const ArchiveTreeView({
    super.key,
    required this.tree,
    required this.searchQuery,
    required this.onlyArchived,
    required this.openKeys,
    required this.onToggleKey,
    required this.onSelectDossier,
  });

  @override
  Widget build(BuildContext context) {
    final searching = searchQuery.trim().isNotEmpty;
    final needle = searchQuery.trim().toLowerCase();

    bool keep(ArchiveDossier dossier) {
      if (onlyArchived && dossier.stage != 'archived') return false;
      if (needle.isEmpty) return true;
      final candidates = <String>[
        dossier.folderName,
        dossier.displayNo,
        if (dossier.partner != null && dossier.partner!.isNotEmpty) dossier.partner!,
        if (dossier.archiveCode != null && dossier.archiveCode!.isNotEmpty) dossier.archiveCode!,
        ...dossier.files.map((f) => f.fileName),
      ].map((s) => s.toLowerCase());
      return candidates.any((c) => c.contains(needle));
    }

    // Lọc theo search và onlyArchived
    final filteredYears = tree.years
        .map((year) {
          final filteredGroups = year.groups
              .map((group) {
                final matchingDossiers = group.dossiers.where(keep).toList();
                return ArchiveDirectionGroup(
                  direction: group.direction,
                  label: group.label,
                  dossiers: matchingDossiers,
                );
              })
              .where((group) => group.dossiers.isNotEmpty)
              .toList();

          return ArchiveYearGroup(
            year: year.year,
            groups: filteredGroups,
          );
        })
        .where((year) => year.groups.isNotEmpty)
        .toList();

    final totalDossiers = filteredYears.fold<int>(
      0,
      (sum, y) => sum + y.groups.fold<int>(0, (s, g) => s + g.dossiers.length),
    );

    if (filteredYears.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 40),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(LucideIcons.folderX, size: 40, color: WebPalette.neutral400),
              const SizedBox(height: 12),
              Text(
                searching
                    ? 'correspondence.archive.no_search_results'.tr()
                    : 'correspondence.archive.empty'.tr(),
                style: const TextStyle(fontSize: 13, color: WebPalette.neutral500),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Root Header (Văn thư - X hồ sơ)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: WebPalette.neutral100,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            children: [
              const Icon(LucideIcons.folderOpen, size: 18, color: WebPalette.info700X0284c7),
              const SizedBox(width: 8),
              Text(
                tree.rootName,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.neutral900,
                ),
              ),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.neutral300),
                ),
                child: Text(
                  'correspondence.archive.dossier_count'.tr(args: {'count': totalDossiers}),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.neutral600,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),

        // Tree Nodes
        ...filteredYears.map((year) {
          final yearKey = 'y-${year.year}';
          final isYearOpen = searching || openKeys.contains(yearKey);

          return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Year Row
                _buildTreeNodeRow(
                  icon: isYearOpen ? LucideIcons.folderOpen : LucideIcons.folder,
                  iconColor: WebPalette.warning500,
                  label: '${year.year}',
                  isOpen: isYearOpen,
                  isExpandable: true,
                  onTap: () => onToggleKey(yearKey),
                ),

                // Direction Groups (Công văn đến / Công văn đi)
                if (isYearOpen)
                  Padding(
                    padding: const EdgeInsets.only(left: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: year.groups.map((group) {
                        final groupKey = 'g-${year.year}-${group.direction}';
                        final isGroupOpen = searching || openKeys.contains(groupKey);

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // Group Row
                            _buildTreeNodeRow(
                              icon: isGroupOpen
                                  ? LucideIcons.folderOpen
                                  : LucideIcons.folder,
                              iconColor: group.direction == 'incoming'
                                  ? WebPalette.info700X0284c7
                                  : WebPalette.success600X059669,
                              label: group.label,
                              count: group.dossiers.length,
                              isOpen: isGroupOpen,
                              isExpandable: true,
                              onTap: () => onToggleKey(groupKey),
                            ),

                            // Dossier Rows
                            if (isGroupOpen)
                              Padding(
                                padding: const EdgeInsets.only(left: 16),
                                child: Column(
                                  children: group.dossiers.map((dossier) {
                                    final isArchived = dossier.stage == 'archived';
                                    return _buildDossierRow(
                                      dossier: dossier,
                                      isArchived: isArchived,
                                      onTap: () => onSelectDossier(dossier),
                                    );
                                  }).toList(),
                                ),
                              ),
                          ],
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildTreeNodeRow({
    required IconData icon,
    required Color iconColor,
    required String label,
    int? count,
    required bool isOpen,
    required bool isExpandable,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
        child: Row(
          children: [
            if (isExpandable)
              Icon(
                isOpen ? LucideIcons.chevronDown : LucideIcons.chevronRight,
                size: 16,
                color: WebPalette.neutral500,
              )
            else
              const SizedBox(width: 16),
            const SizedBox(width: 4),
            Icon(icon, size: 17, color: iconColor),
            const SizedBox(width: 6),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: WebPalette.neutral800,
              ),
            ),
            if (count != null) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.neutral500,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildDossierRow({
    required ArchiveDossier dossier,
    required bool isArchived,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        margin: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: WebPalette.neutral200, width: 0.8),
        ),
        child: Row(
          children: [
            Icon(
              LucideIcons.folder,
              size: 18,
              color: isArchived ? WebPalette.success500X10b981 : WebPalette.neutral400,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                dossier.folderName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.neutral900,
                ),
              ),
            ),
            if (dossier.files.isNotEmpty) ...[
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100Xeff6ff,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(LucideIcons.paperclip, size: 10, color: WebPalette.info700X0284c7),
                    Text(
                      '${dossier.files.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: WebPalette.info700X0284c7,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(width: 4),
            const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.neutral400),
          ],
        ),
      ),
    );
  }
}
