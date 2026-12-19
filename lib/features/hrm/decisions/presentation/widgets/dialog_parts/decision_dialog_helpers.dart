import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

Widget buildDecisionFieldLabel(String label) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        color: WebPalette.neutral700,
      ),
    ),
  );
}

String formatDecisionMoney(dynamic val) {
  if (val == null) return '----';
  final n = val is num ? val : double.tryParse(val.toString().replaceAll('.', ''));
  if (n == null) return '----';
  return '${n.toInt().toString().replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.')} đ';
}
