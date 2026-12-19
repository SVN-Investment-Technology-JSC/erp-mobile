import 'package:flutter/material.dart';

import '../../../../../core/utils/app_toast.dart';
import '../../../data/models/social_extra_models.dart';
import '../../../data/services/social_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Hộp "Báo cáo vi phạm" bài viết, bình luận hoặc nhóm (máy chủ `POST /api/social/v1/reports`).
///
/// Chọn một lý do gợi ý (không bắt buộc) và/hoặc viết ghi chú; lý do gửi lên là chuỗi ghép của hai phần, dài
/// [socialReportReasonMin]..[socialReportReasonMax] ký tự. Máy chủ từ chối báo cáo bài/bình luận của chính mình, và mỗi
/// người chỉ có một báo cáo mở cho mỗi đối tượng: lời máy chủ hiện ngay trong hộp. Trả về true khi đã gửi.
Future<bool> showSocialReportDialog(
  BuildContext context, {
  required String targetType,
  required String targetId,
  String? title,
  String? description,
}) async {
  final sent = await showDialog<bool>(
    context: context,
    builder: (_) => _ReportDialog(
      targetType: targetType,
      targetId: targetId,
      title: title ?? _defaultTitle(targetType),
      description: description,
    ),
  );
  if (sent == true && context.mounted) {
    AppToast.success(context, 'Đã gửi báo cáo. Quản trị viên sẽ xem xét.');
  }
  return sent == true;
}

String _defaultTitle(String targetType) => switch (targetType) {
      'comment' => 'Báo cáo bình luận',
      'group' => 'Báo cáo nhóm',
      _ => 'Báo cáo bài viết',
    };

class _ReportDialog extends StatefulWidget {
  final String targetType;
  final String targetId;
  final String title;
  final String? description;

  const _ReportDialog({
    required this.targetType,
    required this.targetId,
    required this.title,
    this.description,
  });

  @override
  State<_ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends State<_ReportDialog> {
  final TextEditingController _note = TextEditingController();
  String? _suggested;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String get _reason => socialComposeReportReason(_suggested, _note.text);

  Future<void> _submit() async {
    final problem = socialReportReasonError(_reason);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await SocialService().createReport(targetType: widget.targetType, targetId: widget.targetId, reason: _reason);
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = SocialService.errorText(e, 'Không gửi được báo cáo.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final length = _reason.length;
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.description ?? 'Báo cáo được gửi tới người quản trị xem xét; người bị báo cáo không biết ai gửi.',
              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 0,
              children: [
                for (final reason in socialReportSuggestedReasons)
                  ChoiceChip(
                    label: Text(reason, style: const TextStyle(fontSize: 12.5)),
                    selected: _suggested == reason,
                    onSelected: _busy
                        ? null
                        : (selected) => setState(() {
                              _suggested = selected ? reason : null;
                              _error = null;
                            }),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _note,
              enabled: !_busy,
              minLines: 2,
              maxLines: 4,
              maxLength: socialReportReasonMax,
              onChanged: (_) => setState(() => _error = null),
              decoration: InputDecoration(
                labelText: _suggested == null ? 'Lý do *' : 'Ghi chú thêm',
                hintText: 'Mô tả vấn đề bạn thấy',
                border: const OutlineInputBorder(),
                counterText: '$length/$socialReportReasonMax',
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(_error!, style: const TextStyle(color: WebPalette.danger500, fontSize: 12.5)),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.of(context).pop(false), child: const Text('Huỷ')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
          onPressed: _busy ? null : _submit,
          child: Text(_busy ? 'Đang gửi…' : 'Gửi báo cáo'),
        ),
      ],
    );
  }
}
