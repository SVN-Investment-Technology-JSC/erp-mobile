import 'package:flutter/material.dart';

import '../../../data/models/social_extra_models.dart';
import '../../../data/services/social_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Phần dùng chung của các màn Chờ duyệt, Nhóm, Báo cáo vi phạm của Mạng nội bộ.

/// Hộp nhập lý do/ghi chú. Có [onSubmit] thì gửi ngay trong hộp (lỗi hiện tại chỗ, hộp không đóng); trả về chữ đã
/// nhập (có thể rỗng) khi xác nhận, null khi huỷ.
Future<String?> socialAskText(
  BuildContext context, {
  required String title,
  required String label,
  required String hint,
  required String confirm,
  required bool required,
  String? helper,
  bool danger = false,
  int maxLength = socialNoteMax,
  Future<void> Function(String text)? onSubmit,
  String failText = 'Không lưu được.',
}) {
  final controller = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (dialogContext) {
      var busy = false;
      String? error;
      return StatefulBuilder(
        builder: (context, setDialogState) {
          Future<void> submit() async {
            final text = controller.text.trim();
            if (required && text.isEmpty) {
              setDialogState(() => error = 'Hãy nhập ${label.toLowerCase()}.');
              return;
            }
            if (onSubmit == null) {
              Navigator.of(dialogContext).pop(text);
              return;
            }
            setDialogState(() {
              busy = true;
              error = null;
            });
            try {
              await onSubmit(text);
              if (dialogContext.mounted) Navigator.of(dialogContext).pop(text);
            } catch (e) {
              setDialogState(() {
                busy = false;
                error = SocialService.errorText(e, failText);
              });
            }
          }

          return AlertDialog(
            title: Text(title),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: controller,
                    minLines: 3,
                    maxLines: 5,
                    maxLength: maxLength,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: required ? '$label *' : label,
                      hintText: hint,
                      helperText: helper,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  if (error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text(error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5)),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: busy ? null : () => Navigator.of(dialogContext).pop(),
                child: const Text('Huỷ'),
              ),
              FilledButton(
                style: danger ? FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white) : null,
                onPressed: busy ? null : submit,
                child: Text(busy ? 'Đang lưu…' : confirm),
              ),
            ],
          );
        },
      );
    },
  ).whenComplete(controller.dispose);
}

class SocialNotice extends StatelessWidget {
  final String text;
  final bool danger;

  const SocialNotice(this.text, {super.key, this.danger = false});

  @override
  Widget build(BuildContext context) {
    final color = danger ? WebPalette.danger500 : WebPalette.warning700Xb45309;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(0, 6, 0, 6),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Text(text, style: TextStyle(fontSize: 12.5, color: color)),
    );
  }
}

class SocialEmptyLine extends StatelessWidget {
  final String text;

  const SocialEmptyLine(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 32),
        child: Center(
          child: Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
        ),
      );
}

class SocialErrorView extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;
  final bool compact;

  const SocialErrorView({super.key, required this.message, required this.onRetry, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(message, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger500)),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: onRetry, child: const Text('Thử lại')),
      ],
    );
    return compact ? Padding(padding: const EdgeInsets.all(12), child: body) : Center(child: body);
  }
}
