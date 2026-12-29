import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../domain/leave_fund_preview.dart';

/// Ô quỹ nghỉ ngay dưới lý do nghỉ: còn bao nhiêu, đơn này bao nhiêu, sau đơn còn bao nhiêu; vượt quỹ thì báo đỏ.
class LeaveFundSummary extends StatelessWidget {
  final List<LeaveFundPreview> previews;
  final bool loading;

  /// Nhãn khi đang tải (biết loại quỹ nhưng chưa có số).
  final String loadingLabel;

  const LeaveFundSummary({
    super.key,
    required this.previews,
    this.loading = false,
    this.loadingLabel = 'Quỹ phép',
  });

  static String titleOf(LeaveFundPreview p) =>
      p.kind == LeaveFundKind.compOff ? 'Quỹ nghỉ bù' : 'Quỹ phép năm ${p.year ?? ''}'.trim();

  @override
  Widget build(BuildContext context) {
    if (previews.isEmpty && !loading) return const SizedBox.shrink();
    final blocked = previews.any((p) => p.blocked);
    return Container(
      key: const Key('leave-fund-summary'),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: blocked ? WebPalette.danger50Xfef2f2 : WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: blocked ? WebPalette.danger100Xfecdd3 : WebPalette.neutral200),
      ),
      child: previews.isEmpty
          ? Text(
              '$loadingLabel: đang tải…',
              style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (int i = 0; i < previews.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _FundLine(preview: previews[i]),
                ],
              ],
            ),
    );
  }
}

class _FundLine extends StatelessWidget {
  final LeaveFundPreview preview;
  const _FundLine({required this.preview});

  @override
  Widget build(BuildContext context) {
    final p = preview;
    const base = TextStyle(fontSize: 12.5, color: WebPalette.neutral800, height: 1.35);
    const strong = TextStyle(fontWeight: FontWeight.w800, color: WebPalette.info700X1e40af);
    final heldLabel = p.kind == LeaveFundKind.compOff ? 'Giữ chỗ' : 'Chờ duyệt';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 2,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              LeaveFundSummary.titleOf(p),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.neutral500),
            ),
            if (p.held > 0.005)
              Text(
                '$heldLabel ${formatFundDays(p.held)} ngày',
                style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
              ),
          ],
        ),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            style: base,
            children: [
              const TextSpan(text: 'Còn '),
              TextSpan(text: '${formatFundDays(p.available)} ngày', style: strong),
              if (p.requested > 0.005) ...[
                const TextSpan(text: ' · Đơn này '),
                TextSpan(text: '${formatFundDays(p.requested)} ngày', style: strong),
                const TextSpan(text: ' → '),
                TextSpan(
                  text: '${formatFundDays(p.after)} ngày',
                  style: strong.copyWith(color: p.after < -0.005 ? WebPalette.danger500 : WebPalette.info700X1e40af),
                ),
              ],
            ],
          ),
        ),
        if (p.problem != null) ...[
          const SizedBox(height: 3),
          Text(
            p.problem!,
            key: const Key('leave-fund-problem'),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.danger500, height: 1.3),
          ),
        ],
      ],
    );
  }
}
