import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../domain/models/correspondence_models.dart';
import '../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class CorrespondenceKpiCards extends StatelessWidget {
  final CorrespondenceOverview overview;
  final Function(String key)? onSelectFilter;

  const CorrespondenceKpiCards({
    super.key,
    required this.overview,
    this.onSelectFilter,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      _KpiItem(
        label: 'correspondence.kpi.awaiting_me'.tr(),
        value: overview.awaitingMe,
        icon: LucideIcons.squareUser,
        iconColor: WebPalette.warning600Xd97706,
        iconBg: WebPalette.primary100Xfef3c7,
        filterKey: 'mine',
        isUrgent: overview.awaitingMe > 0,
      ),
      _KpiItem(
        label: 'correspondence.kpi.incoming_open'.tr(),
        value: overview.incomingOpen,
        icon: LucideIcons.inbox,
        iconColor: WebPalette.info500,
        iconBg: WebPalette.neutral100Xeff6ff,
        filterKey: 'incoming',
      ),
      _KpiItem(
        label: 'correspondence.kpi.outgoing_open'.tr(),
        value: overview.outgoingOpen,
        icon: LucideIcons.send,
        iconColor: WebPalette.info500X4f46e5,
        iconBg: WebPalette.neutral100Xeef2ff,
        filterKey: 'outgoing',
      ),
      _KpiItem(
        label: 'correspondence.kpi.awaiting_approval'.tr(),
        value: overview.awaitingApproval,
        icon: LucideIcons.hourglass,
        iconColor: WebPalette.warning500Xea580c,
        iconBg: WebPalette.warning100Xffedd5,
        filterKey: 'awaiting_approval',
      ),
      _KpiItem(
        label: 'correspondence.kpi.overdue'.tr(),
        value: overview.overdue,
        icon: LucideIcons.triangleAlert,
        iconColor: WebPalette.danger500,
        iconBg: WebPalette.danger50Xfee2e2,
        filterKey: 'overdue',
        isUrgent: overview.overdue > 0,
      ),
      _KpiItem(
        label: 'correspondence.kpi.archived'.tr(),
        value: overview.archived,
        icon: LucideIcons.package,
        iconColor: WebPalette.success500,
        iconBg: WebPalette.success50Xecfdf5,
        filterKey: 'archived',
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final isWide = constraints.maxWidth >= 600;
        final crossAxisCount = isWide ? 3 : 2;
        final childAspectRatio = scaledAspectRatio(context, isWide ? 2.5 : 2.15);

        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: items.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            childAspectRatio: childAspectRatio,
          ),
          itemBuilder: (context, index) {
            final item = items[index];
            return _buildCard(item);
          },
        );
      },
    );
  }

  Widget _buildCard(_KpiItem item) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: item.isUrgent
              ? WebPalette.danger100Xfecaca
              : WebPalette.neutral200,
          width: item.isUrgent ? 1.2 : 0.8,
        ),
        boxShadow: const [
          BoxShadow(
            color: WebPalette.neutral900A05,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: () {
            if (onSelectFilter != null) {
              onSelectFilter!(item.filterKey);
            }
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Compact Icon Avatar
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: item.iconBg,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    item.icon,
                    size: 19,
                    color: item.iconColor,
                  ),
                ),
                const SizedBox(width: 9),

                // Content Column: Number + Label
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        '${item.value}',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: item.isUrgent
                              ? item.iconColor
                              : WebPalette.neutral900,
                          height: 1.1,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: WebPalette.neutral600,
                          height: 1.2,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _KpiItem {
  final String label;
  final int value;
  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String filterKey;
  final bool isUrgent;

  const _KpiItem({
    required this.label,
    required this.value,
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.filterKey,
    this.isUrgent = false,
  });
}
