import 'package:flutter/material.dart';
import '../../../data/models/hrm_leave_balance_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

Widget _buildCompStatCell(String label, String value, {Color? color}) {
  return Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(fontSize: 9.5, color: WebPalette.neutral500)),
      const SizedBox(height: 1),
      Text(
        value,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.bold,
          color: color ?? WebPalette.neutral900,
        ),
      ),
    ],
  );
}

class EmployeeCompOffCard extends StatelessWidget {
  final HrmCompOffBalanceItem row;
  final VoidCallback onTap;
  final String Function(double) formatNumber;
  final bool hideSharedExpiry;

  const EmployeeCompOffCard({
    super.key,
    required this.row,
    required this.onTap,
    required this.formatNumber,
    this.hideSharedExpiry = false,
  });

  @override
  Widget build(BuildContext context) {
    Color stateTextColor;
    Color stateBgColor;
    String stateLabel;

    if (row.available > 0) {
      stateTextColor = WebPalette.success700X047857;
      stateBgColor = WebPalette.success100Xd1fae5;
      stateLabel = 'Còn ${formatNumber(row.available)} ngày';
    } else if (row.available == 0) {
      stateTextColor = WebPalette.neutral600;
      stateBgColor = WebPalette.neutral100;
      stateLabel = 'Hết quỹ';
    } else {
      stateTextColor = WebPalette.danger600Xb91c1c;
      stateBgColor = WebPalette.danger50Xfee2e2;
      stateLabel = 'Âm ${formatNumber(-row.available)} ngày';
    }

    final deptName = (row.department ?? '').trim().isNotEmpty ? row.department!.trim() : 'Chưa phân phòng ban';

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: const [
          BoxShadow(
            color: WebPalette.neutral900A06,
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Row 1: Avatar, Name, Code, Department, Status Badge
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: WebPalette.neutral900,
                    child: Text(
                      row.avatarInitials,
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                row.employeeName,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                              decoration: BoxDecoration(
                                color: WebPalette.neutral100,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                row.employeeCode,
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: WebPalette.neutral600),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            const Icon(LucideIcons.building2, size: 12, color: WebPalette.neutral500),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                deptName,
                                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                    decoration: BoxDecoration(
                      color: stateBgColor,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: stateTextColor.withValues(alpha: 0.3)),
                    ),
                    child: Text(
                      stateLabel,
                      style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: stateTextColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),

              // Row 2: Metrics Strip (Còn tồn, Đã nhận, Đã dùng, Đã điều chỉnh, Giữ chỗ — đồng bộ 1:1 Web)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _buildCompStatCell(
                      'Còn tồn',
                      formatNumber(row.available),
                      color: row.available > 0
                          ? WebPalette.info900X021e73
                          : (row.available == 0 ? WebPalette.neutral500 : WebPalette.danger500),
                    ),
                    _buildCompStatCell('Đã nhận', formatNumber(row.accrued)),
                    _buildCompStatCell(
                      'Đã dùng',
                      formatNumber(row.used),
                      color: row.used > 0 ? WebPalette.danger500 : null,
                    ),
                    _buildCompStatCell(
                      'Đã điều chỉnh',
                      row.adjusted > 0 ? '+${formatNumber(row.adjusted)}' : formatNumber(row.adjusted),
                      color: row.adjusted != 0 ? WebPalette.info500 : null,
                    ),
                    _buildCompStatCell(
                      'Giữ chỗ',
                      formatNumber(row.reserved),
                      color: row.reserved > 0 ? WebPalette.warning600Xd97706 : null,
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: WebPalette.neutral300),
                      ),
                      child: const Text(
                        'Xem sổ',
                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.info900X021e73),
                      ),
                    ),
                  ],
                ),
              ),

              // Expiry notice if not using shared expiry header
              if (!hideSharedExpiry && row.nextExpiry != null) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: WebPalette.primary100Xfef3c7,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    children: [
                      const Icon(LucideIcons.hourglass, size: 13, color: WebPalette.warning700Xb45309),
                      const SizedBox(width: 5),
                      Expanded(
                        child: Text(
                          'Sắp hết hạn: ${formatNumber(row.nextExpiry!.days)} ngày (hạn ${row.nextExpiry!.on})',
                          style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w600, color: WebPalette.warning700Xb45309),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
