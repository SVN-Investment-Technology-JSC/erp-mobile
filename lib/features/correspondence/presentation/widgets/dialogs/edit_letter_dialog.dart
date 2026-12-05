import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/repositories/correspondence_repository_impl.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import '../../../utils/correspondence_letter_logic.dart';
import '../../utils/correspondence_error.dart';

/// "Sửa thông tin công văn" như `EditLetterDialog` của web (chỉ hiện khi `actions.edit`):
/// công văn đến sửa thông tin vào sổ (đơn vị gửi, số ký hiệu, ngày văn bản, trích yếu, ngày đến, hạn);
/// công văn đi sửa trích yếu, nơi nhận, hạn ban hành và danh nghĩa gửi. Số đã cấp không đổi.
/// Trả về công văn sau khi lưu, hoặc null khi đóng.
class EditLetterDialog extends StatefulWidget {
  final LetterDetail letter;
  final ICorrespondenceRepository? repository;

  const EditLetterDialog({super.key, required this.letter, this.repository});

  static Future<LetterDetail?> show(BuildContext context, LetterDetail letter) {
    return showDialog<LetterDetail>(
      context: context,
      builder: (_) => EditLetterDialog(letter: letter),
    );
  }

  @override
  State<EditLetterDialog> createState() => _EditLetterDialogState();
}

class _EditLetterDialogState extends State<EditLetterDialog> {
  late final TextEditingController _senderOrg;
  late final TextEditingController _senderRef;
  late final TextEditingController _subject;
  late final TextEditingController _recipient;
  late String _senderDate;
  late String _receivedOn;
  late String _dueOn;
  late String _sentAs;
  bool _busy = false;
  String? _error;

  LetterDetail get _letter => widget.letter;
  bool get _incoming => _letter.direction == 'incoming';

  @override
  void initState() {
    super.initState();
    _senderOrg = TextEditingController(text: _letter.senderOrg);
    _senderRef = TextEditingController(text: _letter.senderRef ?? '');
    _subject = TextEditingController(text: _letter.subject);
    _recipient = TextEditingController(text: _letter.recipient ?? '');
    _senderDate = _letter.senderDate ?? '';
    _receivedOn = _letter.receivedOn;
    _dueOn = _letter.dueOn ?? '';
    _sentAs = _letter.sentAs == 'person' ? 'person' : 'unit';
  }

  @override
  void dispose() {
    _senderOrg.dispose();
    _senderRef.dispose();
    _subject.dispose();
    _recipient.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _payload => CorrespondenceLetterLogic.editPayload(
        incoming: _incoming,
        subject: _subject.text,
        dueOn: _dueOn,
        senderOrg: _senderOrg.text,
        senderRef: _senderRef.text,
        senderDate: _senderDate,
        receivedOn: _receivedOn,
        recipient: _recipient.text,
        sentAs: _sentAs,
      );

  bool get _valid {
    if (_subject.text.trim().isEmpty) return false;
    if (_incoming) return _senderOrg.text.trim().isNotEmpty && _receivedOn.isNotEmpty;
    return _recipient.text.trim().isNotEmpty;
  }

  Future<void> _save() async {
    if (!_valid || _busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final repo = widget.repository ?? CorrespondenceRepositoryImpl();
      final updated = await repo.updateLetter(_letter.id, _payload);
      if (!mounted) return;
      Navigator.pop(context, updated);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = correspondenceErrorMessage(e, 'correspondence.edit.failed'.tr());
      });
    }
  }

  Future<void> _pickDate(String current, ValueChanged<String> onPicked) async {
    final now = DateTime.now();
    final first = DateTime(now.year - 10);
    final last = DateTime(now.year + 10);
    var initial = DateTime.tryParse(current) ?? now;
    if (initial.isBefore(first)) initial = first;
    if (initial.isAfter(last)) initial = last;
    final picked = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
    if (picked != null) onPicked(CorrespondenceDateUtils.localToday(picked));
  }

  Widget _text(TextEditingController controller, String label, {bool required = false, int maxLines = 1, int? maxLength}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        maxLength: maxLength,
        enabled: !_busy,
        onChanged: (_) => setState(() {}),
        style: const TextStyle(fontSize: 13.5),
        decoration: InputDecoration(
          labelText: required ? '$label *' : label,
          border: const OutlineInputBorder(),
          isDense: true,
          counterText: '',
        ),
      ),
    );
  }

  Widget _date(String label, String value, ValueChanged<String> onPicked, {bool required = false, bool clearable = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        onTap: _busy ? null : () => _pickDate(value, (v) => setState(() => onPicked(v))),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: required ? '$label *' : label,
            border: const OutlineInputBorder(),
            isDense: true,
            suffixIcon: clearable && value.isNotEmpty && !_busy
                ? IconButton(
                    icon: const Icon(Icons.clear, size: 16),
                    onPressed: () => setState(() => onPicked('')),
                  )
                : const Icon(Icons.calendar_today_outlined, size: 16),
          ),
          child: Text(
            value.isEmpty ? '' : CorrespondenceDateUtils.formatDay(value),
            style: const TextStyle(fontSize: 13.5),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final subtitle = _incoming
        ? 'correspondence.edit.subtitle_incoming'.tr(args: {'no': _letter.incomingNo})
        : 'correspondence.edit.subtitle_outgoing'.tr(args: {'no': _letter.displayNo});
    return AlertDialog(
      title: Text('correspondence.edit.title'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(subtitle, style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
            const SizedBox(height: 12),
            if (_incoming) ...[
              _text(_senderOrg, 'correspondence.edit.sender_org'.tr(), required: true, maxLength: 255),
              _text(_senderRef, 'correspondence.edit.sender_ref'.tr(), maxLength: 120),
              _date('correspondence.edit.sender_date'.tr(), _senderDate, (v) => _senderDate = v, clearable: true),
            ],
            _text(_subject, 'correspondence.edit.subject'.tr(), required: true, maxLines: 3, maxLength: 1000),
            if (_incoming) ...[
              _date('correspondence.edit.received_on'.tr(), _receivedOn, (v) => _receivedOn = v, required: true),
              _date('correspondence.edit.due_on'.tr(), _dueOn, (v) => _dueOn = v, clearable: true),
            ] else ...[
              _text(_recipient, 'correspondence.edit.recipient'.tr(), required: true, maxLength: 255),
              _date('correspondence.edit.publish_due'.tr(), _dueOn, (v) => _dueOn = v, clearable: true),
              DropdownButtonFormField<String>(
                initialValue: _sentAs,
                isExpanded: true,
                decoration: InputDecoration(
                  labelText: 'correspondence.edit.sent_as'.tr(),
                  border: const OutlineInputBorder(),
                  isDense: true,
                ),
                items: [
                  DropdownMenuItem(value: 'person', child: Text('correspondence.edit.sent_as_person'.tr(), style: const TextStyle(fontSize: 13))),
                  DropdownMenuItem(value: 'unit', child: Text('correspondence.edit.sent_as_unit'.tr(), style: const TextStyle(fontSize: 13))),
                ],
                onChanged: _busy ? null : (value) => setState(() => _sentAs = value ?? _sentAs),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: const TextStyle(fontSize: 12, color: Color(0xFFDC2626))),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: _busy ? null : () => Navigator.pop(context), child: Text('common.cancel'.tr())),
        ElevatedButton(
          onPressed: _valid && !_busy ? _save : null,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF0284C7), foregroundColor: Colors.white),
          child: _busy
              ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : Text('correspondence.edit.submit'.tr()),
        ),
      ],
    );
  }
}
