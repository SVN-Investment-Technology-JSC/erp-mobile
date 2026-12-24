import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import 'connect_call_colors.dart';
import 'connect_goi_hop.dart';
import 'connect_goi_hop_api.dart';

/// Một lựa chọn "Họp với" (trang Họp online chung của khách: chọn cuộc trò chuyện).
class ConnectMeetingConversationOption {
  const ConnectMeetingConversationOption({required this.id, required this.title});
  final String id;
  final String title;
}

/// Thân yêu cầu tạo cuộc họp của biểu mẫu.
class ConnectMeetingDraft {
  const ConnectMeetingDraft({required this.conversationId, required this.title, this.description, this.scheduledAt, required this.durationMinutes});
  final String conversationId;
  final String title;
  final String? description;

  /// null = "Họp ngay".
  final DateTime? scheduledAt;
  final int durationMinutes;
}

/// Biểu mẫu "📹 Họp ngay" / "🗓 Lên lịch họp" (khách và nhân viên dùng chung, như `MeetingForm` của web): Họp ngay | Lên lịch họp,
/// Tên cuộc họp, (Họp với), Bắt đầu, Thời lượng, Nội dung (không bắt buộc), [Huỷ] [Bắt đầu họp | Lên lịch].
class ConnectMeetingForm extends StatefulWidget {
  const ConnectMeetingForm({
    super.key,
    required this.initialSchedule,
    required this.maxScheduleDays,
    required this.defaultMinutes,
    required this.defaultTitle,
    required this.onSubmit,
    required this.onCancel,
    this.conversationId,
    this.conversations,
    this.now,
  });

  final bool initialSchedule;
  final int maxScheduleDays;
  final int defaultMinutes;
  final String defaultTitle;
  final String? conversationId;

  /// Có thì cho chọn cuộc trò chuyện ("Họp với").
  final List<ConnectMeetingConversationOption>? conversations;
  final Future<void> Function(ConnectMeetingDraft draft) onSubmit;
  final VoidCallback onCancel;
  final DateTime Function()? now;

  @override
  State<ConnectMeetingForm> createState() => _ConnectMeetingFormState();
}

class _ConnectMeetingFormState extends State<ConnectMeetingForm> {
  late bool _schedule = widget.initialSchedule;
  final TextEditingController _title = TextEditingController();
  final TextEditingController _description = TextEditingController();
  late DateTime _start = connectDefaultMeetingStart(_now());
  late int _minutes = kConnectMeetingDurations.contains(widget.defaultMinutes) ? widget.defaultMinutes : 60;
  late String? _conversation = widget.conversationId ?? widget.conversations?.firstOrNull?.id;
  String? _error;
  bool _busy = false;

  DateTime _now() => (widget.now ?? DateTime.now)();

  @override
  void didUpdateWidget(covariant ConnectMeetingForm oldWidget) {
    super.didUpdateWidget(oldWidget);
    _conversation ??= widget.conversations?.firstOrNull?.id;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickStart() async {
    final now = _now();
    final day = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(Duration(days: widget.maxScheduleDays)),
    );
    if (day == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_start));
    if (time == null || !mounted) return;
    setState(() => _start = DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    final now = _now();
    final problem = _schedule ? connectMeetingScheduleError(_start, now, widget.maxScheduleDays) : null;
    if (problem != null) return setState(() => _error = problem);
    final conversation = _conversation;
    if (conversation == null || conversation.isEmpty) return setState(() => _error = 'Chọn cuộc trò chuyện để mời họp.');
    setState(() {
      _busy = true;
      _error = null;
    });
    final title = _title.text.trim().isEmpty ? widget.defaultTitle : _title.text.trim();
    try {
      await widget.onSubmit(ConnectMeetingDraft(
        conversationId: conversation,
        title: title.length > 120 ? title.substring(0, 120) : title,
        description: _description.text.trim().isEmpty ? null : _description.text.trim(),
        scheduledAt: _schedule ? _start : null,
        durationMinutes: _minutes,
      ));
    } catch (e) {
      if (mounted) setState(() => _error = connectGoiHopError(e, 'Chưa tạo được cuộc họp.'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  InputDecoration _input([String? hint]) => InputDecoration(
    hintText: hint,
    isDense: true,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: ConnectCallColors.inputBorder)),
  );

  Widget _label(String text) => Padding(
    padding: const EdgeInsets.only(top: 10, bottom: 4),
    child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: ConnectCallColors.text)),
  );

  @override
  Widget build(BuildContext context) {
    String two(int n) => n.toString().padLeft(2, '0');
    final startText = '${two(_start.day)}/${two(_start.month)}/${_start.year} ${two(_start.hour)}:${two(_start.minute)}';
    final durations = {...kConnectMeetingDurations, _minutes}.toList()..sort();
    return Container(
      key: const Key('connectMeetingForm'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: ConnectCallColors.cardBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: ConnectCallColors.cardBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            key: const Key('connectMeetingMode'),
            showSelectedIcon: false,
            style: SegmentedButton.styleFrom(selectedBackgroundColor: ConnectCallColors.primary, selectedForegroundColor: ConnectCallColors.onPrimary),
            segments: const [ButtonSegment(value: false, label: Text('Họp ngay')), ButtonSegment(value: true, label: Text('Lên lịch họp'))],
            selected: {_schedule},
            onSelectionChanged: _busy ? null : (s) => setState(() => _schedule = s.first),
          ),
          _label('Tên cuộc họp'),
          TextField(
            key: const Key('connectMeetingTitle'),
            controller: _title,
            maxLength: 120,
            maxLengthEnforcement: MaxLengthEnforcement.enforced,
            decoration: _input(widget.defaultTitle).copyWith(counterText: ''),
          ),
          if (widget.conversations != null && widget.conversationId == null) ...[
            _label('Họp với'),
            DropdownButtonFormField<String>(
              key: const Key('connectMeetingConversation'),
              initialValue: _conversation,
              isExpanded: true,
              decoration: _input(),
              items: [for (final c in widget.conversations!) DropdownMenuItem(value: c.id, child: Text(c.title, overflow: TextOverflow.ellipsis))],
              onChanged: _busy ? null : (v) => setState(() => _conversation = v),
            ),
          ],
          if (_schedule) ...[
            _label('Bắt đầu'),
            OutlinedButton.icon(
              key: const Key('connectMeetingStart'),
              style: OutlinedButton.styleFrom(alignment: Alignment.centerLeft, foregroundColor: ConnectCallColors.text, backgroundColor: Colors.white, minimumSize: const Size.fromHeight(46)),
              onPressed: _busy ? null : _pickStart,
              icon: const Icon(LucideIcons.calendarDays, size: 18),
              label: Text(startText),
            ),
          ],
          _label('Thời lượng'),
          DropdownButtonFormField<int>(
            key: const Key('connectMeetingDuration'),
            initialValue: _minutes,
            decoration: _input(),
            items: [for (final m in durations) DropdownMenuItem(value: m, child: Text(connectMeetingDurationLabel(m)))],
            onChanged: _busy ? null : (v) => setState(() => _minutes = v ?? _minutes),
          ),
          _label('Nội dung (không bắt buộc)'),
          TextField(key: const Key('connectMeetingDescription'), controller: _description, minLines: 2, maxLines: 4, maxLength: 1000, decoration: _input().copyWith(counterText: '')),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(_error!, key: const Key('connectMeetingFormError'), style: const TextStyle(color: ConnectCallColors.danger, fontSize: 13)),
            ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(foregroundColor: ConnectCallColors.outlineFg, side: const BorderSide(color: ConnectCallColors.outlineBorder), minimumSize: const Size.fromHeight(46)),
                  onPressed: _busy ? null : widget.onCancel,
                  child: const Text('Huỷ'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton(
                  key: const Key('connectMeetingSubmit'),
                  style: FilledButton.styleFrom(backgroundColor: ConnectCallColors.primary, foregroundColor: ConnectCallColors.onPrimary, minimumSize: const Size.fromHeight(46)),
                  onPressed: _busy ? null : _submit,
                  child: Text(_busy ? 'Đang tạo…' : (_schedule ? 'Lên lịch' : 'Bắt đầu họp')),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Thẻ một cuộc họp như mẫu: tên đậm (+ nhãn trạng thái), "Hôm nay 14:00–15:00 · 5 người tham gia", [Tham gia] [Sao chép link] (+ Huỷ).
class ConnectMeetingListCard extends StatelessWidget {
  const ConnectMeetingListCard({super.key, required this.meeting, required this.now, this.onJoin, this.onCopy, this.onCancel});

  final ConnectMeetingView meeting;
  final DateTime now;
  final VoidCallback? onJoin;
  final VoidCallback? onCopy;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final tag = connectMeetingStatusTag(meeting, now);
    final open = meeting.isOpen(now);
    return Container(
      key: Key('connectMeetingCard_${meeting.id}'),
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: ConnectCallColors.cardBg, borderRadius: BorderRadius.circular(10), border: Border.all(color: ConnectCallColors.cardBorder)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            children: [
              Text(meeting.title, style: const TextStyle(fontWeight: FontWeight.w700, color: ConnectCallColors.text, fontSize: 14)),
              if (tag != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: tag == 'Đang diễn ra' ? ConnectCallColors.liveTagBg : ConnectCallColors.offTagBg, borderRadius: BorderRadius.circular(4)),
                  child: Text(tag, style: TextStyle(fontSize: 10.5, color: tag == 'Đang diễn ra' ? ConnectCallColors.success : ConnectCallColors.muted)),
                ),
            ],
          ),
          const SizedBox(height: 2),
          Text(
            '${formatConnectMeetingTime(meeting.scheduledAt, meeting.endAt, now: now)} · ${meeting.participantCount} người tham gia',
            style: const TextStyle(color: ConnectCallColors.muted, fontSize: 12),
          ),
          if (meeting.orderCode != null) Text('Đơn hàng ${meeting.orderCode}', style: const TextStyle(color: ConnectCallColors.muted, fontSize: 12)),
          if (open && (onJoin != null || onCopy != null || (onCancel != null && meeting.canCancel)))
            Wrap(
              spacing: 4,
              children: [
                if (onJoin != null) _link('Tham gia', onJoin!, key: Key('connectMeetingJoin_${meeting.id}')),
                if (onCopy != null) _link('Sao chép link', onCopy!, key: Key('connectMeetingCopy_${meeting.id}')),
                if (onCancel != null && meeting.canCancel) _link('Huỷ', onCancel!, danger: true, key: Key('connectMeetingCancel_${meeting.id}')),
              ],
            ),
        ],
      ),
    );
  }

  Widget _link(String text, VoidCallback onTap, {bool danger = false, Key? key}) => TextButton(
    key: key,
    style: TextButton.styleFrom(
      foregroundColor: danger ? ConnectCallColors.danger : ConnectCallColors.link,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      minimumSize: const Size(44, 40),
      textStyle: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5),
    ),
    onPressed: onTap,
    child: Text('[$text]'),
  );
}
