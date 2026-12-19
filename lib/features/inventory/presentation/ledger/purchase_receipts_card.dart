import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/colors.dart';
import '../../../../core/utils/money_input_formatter.dart';
import '../../domain/ledger/purchase_receipt_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

const _k = 'inventory.purchase';

String _qty(double v) => v == v.roundToDouble() ? v.toInt().toString() : formatMoney(v, decimalDigits: 2);

/// "Hồ sơ mua chờ nhập kho (Quy trình)" — web purchase-receipts-panel.tsx: thẻ thu gọn, mở ra là danh sách hồ sơ,
/// nút Nhập kho mở sheet nhập theo hồ sơ.
class LedgerPurchaseReceiptsCard extends StatefulWidget {
  final List<PurchaseReceiptOrder> orders;
  final bool loading;
  final bool canWriteTransactions;
  final void Function(PurchaseReceiptOrder order) onReceive;

  const LedgerPurchaseReceiptsCard({
    super.key,
    required this.orders,
    required this.loading,
    required this.canWriteTransactions,
    required this.onReceive,
  });

  @override
  State<LedgerPurchaseReceiptsCard> createState() => _LedgerPurchaseReceiptsCardState();
}

class _LedgerPurchaseReceiptsCardState extends State<LedgerPurchaseReceiptsCard> {
  bool _open = false;
  static const _green = WebPalette.success600X059669;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: const Border(left: BorderSide(color: _green, width: 4)),
        boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 4, offset: Offset(0, 1))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              const Icon(LucideIcons.squarePlus, size: 18, color: _green),
              const SizedBox(width: 8),
              Expanded(
                child: Text('$_k.card_title'.tr(),
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: AppColors.slate900)),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: WebPalette.success50Xecfdf5, borderRadius: BorderRadius.circular(999)),
                child: Text(
                  widget.loading ? '$_k.loading'.tr() : '$_k.count'.tr(args: {'n': widget.orders.length}),
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: _green),
                ),
              ),
              Icon(_open ? LucideIcons.chevronUp : LucideIcons.chevronDown, color: _green),
            ]),
          ),
        ),
        if (_open)
          for (final order in widget.orders)
            Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: WebPalette.neutral100))),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(order.orderCode,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info600X1d4ed8, fontSize: 13)),
                    Text(order.title, style: const TextStyle(fontSize: 13, color: AppColors.slate800)),
                    const SizedBox(height: 2),
                    Text(
                      '${order.approvalsComplete ? '$_k.approved'.tr() : '$_k.pending'.tr()} · '
                      '${'$_k.progress'.tr(args: {'received': _qty(order.receivedTotal), 'ordered': _qty(order.orderedTotal)})}',
                      style: TextStyle(
                          fontSize: 12, color: order.approvalsComplete ? WebPalette.success700X047857 : WebPalette.warning700Xb45309),
                    ),
                    if (order.documentCodes.isNotEmpty)
                      Text(order.documentCodes.join(', '), style: const TextStyle(fontSize: 11.5, color: AppColors.slate500)),
                  ]),
                ),
                if (widget.canWriteTransactions)
                  FilledButton(
                    onPressed: order.approvalsComplete ? () => widget.onReceive(order) : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: _green,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: Text('$_k.receive'.tr()),
                  ),
              ]),
            ),
      ]),
    );
  }
}
