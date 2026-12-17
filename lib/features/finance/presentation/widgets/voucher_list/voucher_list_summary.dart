import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/finance_models.dart';
import '../../utils/finance_format.dart';
import '../common/finance_ui.dart';

/// Thẻ "Tổng kết kỳ" (web: 4 ô số liệu + dòng tổng tiền đã duyệt trong bộ lọc).
class VoucherListSummary extends StatelessWidget {
  final FinanceVoucherList data;
  const VoucherListSummary({super.key, required this.data});

  @override
  Widget build(BuildContext context) {
    // Web: Tổng số phiếu, Đã duyệt, Nháp (gộp nháp + chờ duyệt + bị từ chối theo hai trạng thái hiển thị).
    final counts = financeDisplayStatusCounts(data.statusCounts);
    final amounts = financeDisplayStatusAmounts(data.statusAmounts);
    final total = data.statusCounts.values.fold<int>(0, (sum, n) => sum + n);
    String count(int n) => 'finance.voucher_list.count_vouchers'.tr(args: {'count': n});

    final tiles = [
      FinanceStatTile(
        label: 'finance.voucher_list.summary_approved'.tr(),
        value: count(counts[FinanceVoucherStatus.approved] ?? 0),
        hint: formatFinanceMoney(amounts[FinanceVoucherStatus.approved] ?? 0),
      ),
      FinanceStatTile(
        label: 'finance.voucher_list.summary_open'.tr(),
        value: count(counts[FinanceVoucherStatus.draft] ?? 0),
        hint: formatFinanceMoney(amounts[FinanceVoucherStatus.draft] ?? 0),
      ),
    ];

    return FinanceCard(
      title: 'finance.voucher_list.summary_title'.tr(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          FinanceStatTile(label: 'finance.voucher_list.summary_total'.tr(), value: count(total)),
          const SizedBox(height: 8),
          Row(children: [Expanded(child: tiles[0]), const SizedBox(width: 8), Expanded(child: tiles[1])]),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text('finance.voucher_list.approved_total'.tr(),
                    style: const TextStyle(fontSize: 12, color: FinanceColors.muted)),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerRight,
                  child: Text(formatFinanceMoney(data.approvedTotal),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: FinanceColors.text)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
