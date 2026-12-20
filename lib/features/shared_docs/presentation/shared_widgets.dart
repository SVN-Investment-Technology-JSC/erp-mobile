import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

class SharedBadge extends StatelessWidget {
  final String text;
  final Color color;
  const SharedBadge({super.key, required this.text, required this.color});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.only(top: 2),
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(20)),
        child: Text(text, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: color)),
      );
}

/// Ô viết tắt loại tệp cạnh tên tài liệu.
class FileBadgeBox extends StatelessWidget {
  final String label;
  const FileBadgeBox({super.key, required this.label});

  Color get _color => switch (label) {
        'PDF' => WebPalette.danger500,
        'DOC' => WebPalette.info500,
        'XLS' => WebPalette.success600X059669,
        'PPT' => WebPalette.warning500Xea580c,
        'IMG' => const Color(0xFF7C3AED),
        _ => WebPalette.neutral500,
      };

  @override
  Widget build(BuildContext context) => Container(
        width: 40,
        height: 40,
        alignment: Alignment.center,
        decoration: BoxDecoration(color: _color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(8)),
        child: Text(label, style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: _color)),
      );
}

Future<bool?> confirmDialog(BuildContext context, {required String title, required String body, required String okLabel, bool danger = false}) => showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          FilledButton(
            style: danger ? FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white) : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(okLabel),
          ),
        ],
      ),
    );
