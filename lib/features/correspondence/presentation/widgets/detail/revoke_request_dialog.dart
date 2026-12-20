import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Hộp thoại "Đề nghị huỷ công văn" đã ban hành hoặc lưu trữ đồng bộ 1:1 với Savina Web RevokeRequestButton
class RevokeRequestDialog extends StatefulWidget {
  final LetterDetail letter;

  const RevokeRequestDialog({
    super.key,
    required this.letter,
  });

  static Future<Map<String, dynamic>?> show(BuildContext context, {required LetterDetail letter}) {
    return showDialog<Map<String, dynamic>>(
      context: context,
      builder: (ctx) => RevokeRequestDialog(letter: letter),
    );
  }

  @override
  State<RevokeRequestDialog> createState() => _RevokeRequestDialogState();
}

class _RevokeRequestDialogState extends State<RevokeRequestDialog> {
  String _kind = 'recall'; // 'recall' | 'amend'
  final TextEditingController _reasonController = TextEditingController();
  bool _canSubmit = false;

  @override
  void initState() {
    super.initState();
    _reasonController.addListener(() {
      final valid = _reasonController.text.trim().isNotEmpty;
      if (valid != _canSubmit) {
        setState(() => _canSubmit = valid);
      }
    });
  }

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final approver = widget.letter.steps.reversed.where((s) => s.status == 'done').firstOrNull;
    final subtitle = approver != null
        ? widget.letter.direction == "outgoing"
            ? 'correspondence.revoke.subtitle_issued'.tr(args: {'no': widget.letter.displayNo, 'step': approver.name})
            : 'correspondence.revoke.subtitle_completed'.tr(args: {'no': widget.letter.displayNo, 'step': approver.name})
        : 'correspondence.revoke.subtitle_direct'.tr(args: {'no': widget.letter.displayNo});

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20),
      actionsPadding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: WebPalette.danger50Xfee2e2,
              borderRadius: BorderRadius.circular(6),
            ),
            child: const Icon(LucideIcons.shield, size: 18, color: WebPalette.danger500),
          ),
          const SizedBox(width: 10),
          Text(
            'correspondence.revoke.title'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
          ),
        ],
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              subtitle,
              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500, height: 1.4),
            ),
            const SizedBox(height: 14),

            // 1. Hình thức
            Text(
              'correspondence.revoke.kind_required_label'.tr(),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 8),

            // Option 1: Thu hồi
            _buildChoiceOption(
              key: 'recall',
              title: 'correspondence.revoke.kind_recall'.tr(),
              desc: 'correspondence.revoke.kind_recall_desc'.tr(),
            ),
            const SizedBox(height: 8),

            // Option 2: Sửa đổi, thay thế
            _buildChoiceOption(
              key: 'amend',
              title: 'correspondence.revoke.kind_amend'.tr(),
              desc: 'correspondence.revoke.kind_amend_desc'.tr(),
            ),
            const SizedBox(height: 14),

            // 2. Lý do
            Text(
              'correspondence.revoke.reason_required_label'.tr(),
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
            ),
            const SizedBox(height: 6),
            TextField(
              controller: _reasonController,
              autofocus: true,
              maxLines: 3,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'correspondence.revoke.reason_hint'.tr(),
                hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
                contentPadding: const EdgeInsets.all(12),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text('common.cancel'.tr(), style: const TextStyle(color: WebPalette.neutral500)),
        ),
        ElevatedButton(
          onPressed: _canSubmit
              ? () => Navigator.pop(context, {
                    'kind': _kind,
                    'reason': _reasonController.text.trim(),
                  })
              : null,
          style: ElevatedButton.styleFrom(
            backgroundColor: WebPalette.danger500,
            foregroundColor: Colors.white,
            disabledBackgroundColor: WebPalette.danger200Xfca5a5,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            elevation: 0,
          ),
          child: Text(
            approver != null ? 'correspondence.revoke.submit'.tr() : 'correspondence.panel.cancel_letter'.tr(),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }

  Widget _buildChoiceOption({required String key, required String title, required String desc}) {
    final isSelected = _kind == key;
    return InkWell(
      onTap: () => setState(() => _kind = key),
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: isSelected ? WebPalette.neutral100Xeff6ff : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? WebPalette.info500 : WebPalette.neutral300,
            width: isSelected ? 1.5 : 1.0,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              isSelected ? LucideIcons.circleDot : LucideIcons.circle,
              size: 18,
              color: isSelected ? WebPalette.info500 : WebPalette.neutral400,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: isSelected ? WebPalette.info800X1e3a8a : WebPalette.neutral800,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
