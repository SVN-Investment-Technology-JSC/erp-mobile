import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MonitorDepartmentStatsSection extends StatelessWidget {
  final List<Map<String, dynamic>> departmentStats;
  final String updatedTime;

  const MonitorDepartmentStatsSection({
    super.key,
    required this.departmentStats,
    required this.updatedTime,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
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
          Text(
            'att_monitor.dept.title'.tr(),
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 10),

          if (departmentStats.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Text(
                'att_monitor.dept.empty'.tr(),
                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
              ),
            )
          else ...[
            // Header
            Row(
              children: [
                Expanded(flex: 5, child: Text('att_monitor.dept.col_department'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500))),
                Expanded(flex: 4, child: Text('att_monitor.dept.col_checked_in_total'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500))),
                SizedBox(width: 40, child: Text('att_monitor.dept.col_rate'.tr(), textAlign: TextAlign.right, style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500))),
              ],
            ),
            const SizedBox(height: 8),

            // Rows
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: departmentStats.length,
              separatorBuilder: (_, _) => const Divider(height: 12, color: WebPalette.neutral100),
              itemBuilder: (context, idx) {
                final item = departmentStats[idx];
                final name = item['name'] as String;
                final checkedIn = item['checkedIn'] as int;
                final total = item['total'] as int;
                final rate = item['rate'] as double;

                final rateColor = rate >= 90
                    ? WebPalette.success600X059669
                    : (rate >= 50 ? WebPalette.info500 : WebPalette.warning600Xd97706);

                return Row(
                  children: [
                    Expanded(
                      flex: 5,
                      child: Text(
                        name,
                        style: const TextStyle(fontSize: 12, color: WebPalette.neutral900, fontWeight: FontWeight.w500),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Expanded(
                      flex: 4,
                      child: Row(
                        children: [
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(4),
                              child: LinearProgressIndicator(
                                value: total > 0 ? (checkedIn / total).clamp(0.0, 1.0) : 0,
                                backgroundColor: WebPalette.neutral100,
                                valueColor: AlwaysStoppedAnimation<Color>(rateColor),
                                minHeight: 6,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '$checkedIn/$total',
                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          ),
                        ],
                      ),
                    ),
                    SizedBox(
                      width: 40,
                      child: Text(
                        '${rate.toStringAsFixed(0)}%',
                        textAlign: TextAlign.right,
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: rateColor),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],

          if (updatedTime.isNotEmpty) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                const Icon(LucideIcons.clock, size: 14, color: WebPalette.neutral400),
                const SizedBox(width: 6),
                Text(
                  'att_monitor.dept.updated_at'.tr(args: {'time': updatedTime}),
                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral400),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
