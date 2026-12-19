import 'package:flutter/material.dart';
import '../../../../../core/utils/money_input_formatter.dart';
import '../../../../../core/utils/payslip_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chi tiết từng lần bị trừ của khoản phạt theo bậc (web phiếu lương): mặc định thu gọn, bấm "Xem chi tiết (n lần)" mở
/// bảng Ngày / Phút muộn / Lần / Số tiền; cột phút chỉ có khi máy chủ gửi số phút (đi muộn).
class PayslipPenaltyEvents extends StatefulWidget {
  final List<PayslipPenaltyEvent> events;
  const PayslipPenaltyEvents({super.key, required this.events});

  @override
  State<PayslipPenaltyEvents> createState() => _PayslipPenaltyEventsState();
}

class _PayslipPenaltyEventsState extends State<PayslipPenaltyEvents> {
  bool _open = false;

  static const _head = TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: WebPalette.neutral500);
  static const _cell = TextStyle(fontSize: 11, color: WebPalette.neutral700);

  @override
  Widget build(BuildContext context) {
    final events = widget.events;
    if (events.isEmpty) return const SizedBox.shrink();
    final withMinutes = events.any((e) => e.minutes != null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: const Key('payslipPenaltyToggle'),
          onTap: () => setState(() => _open = !_open),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _open ? 'Thu gọn' : 'Xem chi tiết (${events.length} lần)',
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.info500),
                ),
                Icon(_open ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 16, color: WebPalette.info500),
              ],
            ),
          ),
        ),
        if (_open)
          Container(
            key: const Key('payslipPenaltyTable'),
            margin: const EdgeInsets.only(top: 2),
            decoration: BoxDecoration(
              color: WebPalette.neutral50,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Table(
              columnWidths: {
                0: const FlexColumnWidth(1.5),
                if (withMinutes) 1: const FlexColumnWidth(1.1),
                (withMinutes ? 2 : 1): const FlexColumnWidth(0.7),
                (withMinutes ? 3 : 2): const FlexColumnWidth(1.4),
              },
              children: [
                _row(['Ngày', if (withMinutes) 'Phút muộn', 'Lần', 'Số tiền'], _head),
                for (final e in events)
                  _row([
                    e.dateLabel,
                    if (withMinutes) e.minutes == null ? '—' : formatMoney(e.minutes!),
                    '${e.occurrence}',
                    '${formatMoney(e.amount)} đ',
                  ], _cell),
              ],
            ),
          ),
      ],
    );
  }

  TableRow _row(List<String> cells, TextStyle style) => TableRow(children: [
        for (var i = 0; i < cells.length; i++)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
            child: Text(
              cells[i],
              textAlign: i == 0 ? TextAlign.left : TextAlign.right,
              style: style,
            ),
          ),
      ]);
}
