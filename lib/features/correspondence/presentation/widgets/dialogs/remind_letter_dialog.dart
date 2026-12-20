import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_letter_logic.dart';
import '../../utils/correspondence_error.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Hộp thoại "Đôn đốc xử lý" như `RemindDialog` của web: chọn lý do (bắt buộc), ở bước phòng ban
/// thì chọn phòng cần nhắc (trống là mọi phòng chưa gửi kết quả), nhập lời nhắn (bắt buộc).
/// Trả true khi đã gửi lời nhắc.
class RemindLetterDialog extends StatefulWidget {
  final String letterId;
  final String displayNo;
  final String stageLabel;
  /// Phòng còn phải gửi kết quả (xem [CorrespondenceLetterLogic.remindableAssignments]).
  final List<LetterAssignment> pending;
  final ICorrespondenceRepository? repository;

  const RemindLetterDialog({
    super.key,
    required this.letterId,
    required this.displayNo,
    required this.stageLabel,
    this.pending = const [],
    this.repository,
  });

  static const List<String> reasons = ['late', 'urgent', 'other'];

  static Future<bool> show(
    BuildContext context, {
    required String letterId,
    required String displayNo,
    required String stageLabel,
    List<LetterAssignment> pending = const [],
  }) async {
    final sent = await showDialog<bool>(
      context: context,
      builder: (_) => RemindLetterDialog(
        letterId: letterId,
        displayNo: displayNo,
        stageLabel: stageLabel,
        pending: pending,
      ),
    );
    return sent == true;
  }

  @override
  State<RemindLetterDialog> createState() => _RemindLetterDialogState();
}

class _RemindLetterDialogState extends State<RemindLetterDialog> {
  final TextEditingController _noteController = TextEditingController();
  String _reason = '';
  final Set<String> _units = {};
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  bool get _canSubmit => _reason.isNotEmpty && _noteController.text.trim().isNotEmpty && !_busy;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = widget.repository ?? CorrespondenceRepositoryImpl();
      await repo.remindLetter(
        widget.letterId,
        _reason,
        _noteController.text,
        assignmentIds: _units.toList(),
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = correspondenceErrorMessage(e, 'correspondence.detail_screen.remind_failed'.tr());
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('correspondence.remind.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'correspondence.remind.subtitle'.tr(args: {'no': widget.displayNo, 'stage': widget.stageLabel}),
              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              initialValue: _reason.isEmpty ? null : _reason,
              isExpanded: true,
              decoration: InputDecoration(
                labelText: 'correspondence.remind.reason_label'.tr(),
                hintText: 'correspondence.remind.reason_placeholder'.tr(),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                for (final reason in RemindLetterDialog.reasons)
                  DropdownMenuItem(value: reason, child: Text('correspondence.remind.reason_$reason'.tr(), style: const TextStyle(fontSize: 13))),
              ],
              onChanged: _busy ? null : (value) => setState(() => _reason = value ?? ''),
            ),
            if (widget.pending.length > 1) ...[
              const SizedBox(height: 12),
              Text('correspondence.remind.units_label'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
              for (final item in widget.pending)
                CheckboxListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: _units.contains(item.id),
                  title: Text(item.unitName, style: const TextStyle(fontSize: 13)),
                  onChanged: _busy
                      ? null
                      : (checked) => setState(() {
                            if (checked == true) {
                              _units.add(item.id);
                            } else {
                              _units.remove(item.id);
                            }
                          }),
                ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _noteController,
              maxLines: 3,
              maxLength: 1000,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'correspondence.remind.note_label'.tr(),
                hintText: _reason == 'urgent' ? 'correspondence.remind.note_hint_urgent'.tr() : 'correspondence.remind.note_hint'.tr(),
                border: const OutlineInputBorder(),
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 6),
              Text(_error!, style: const TextStyle(fontSize: 12, color: WebPalette.danger500)),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context, false), child: Text('common.cancel'.tr())),
        ElevatedButton(
          onPressed: _canSubmit ? _submit : null,
          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info700X0284c7, foregroundColor: Colors.white),
          child: _busy
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('correspondence.detail_screen.remind_submit'.tr()),
        ),
      ],
    );
  }
}
