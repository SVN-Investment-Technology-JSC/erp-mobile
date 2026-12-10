import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../data/meeting_api_client.dart';
import '../../domain/meeting_api.dart';
import '../../domain/meeting_logic.dart';
import '../call_service.dart';
import '../widgets/meeting_guest_section.dart';
import '../widgets/meeting_share.dart';

/// "Tạo cuộc họp": tên (bắt buộc), giờ dự kiến và mô tả (tuỳ chọn). Tạo xong hiện link với Sao chép / Chia sẻ / Vào họp ngay.
class MeetingCreateScreen extends StatefulWidget {
  const MeetingCreateScreen({super.key, this.api});

  /// Cho thử nghiệm truyền API giả.
  final MeetingApi? api;

  @override
  State<MeetingCreateScreen> createState() => _MeetingCreateScreenState();
}

class _MeetingCreateScreenState extends State<MeetingCreateScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  late final MeetingApi _api = widget.api ?? MeetingApiClient();
  DateTime? _scheduledAt;
  bool _allowGuests = false;
  bool _saving = false;
  String? _error;
  MeetingInfo? _created;

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _pickTime() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _scheduledAt ?? now,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_scheduledAt ?? now.add(const Duration(hours: 1))),
    );
    if (time == null || !mounted) return;
    setState(() => _scheduledAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _submit() async {
    final problem = validateMeetingTitle(_title.text);
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final info = await _api.create(title: _title.text, scheduledAt: _scheduledAt, description: _description.text, allowGuests: _allowGuests);
      if (mounted) setState(() => _created = info);
    } on MeetingApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _joinNow(MeetingInfo info) async {
    final nav = Navigator.of(context);
    final ok = await CallService.instance.openMeeting(info.code, knownTitle: info.title);
    if (ok && nav.mounted) nav.pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final created = _created;
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text((created == null ? 'meeting.create.title' : 'meeting.create.done').tr()),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: created == null ? _form() : _result(created),
        ),
      ),
    );
  }

  Widget _form() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _title,
          maxLength: 120,
          textCapitalization: TextCapitalization.sentences,
          decoration: InputDecoration(labelText: 'meeting.create.name'.tr(), border: const OutlineInputBorder()),
        ),
        const SizedBox(height: 8),
        InkWell(
          onTap: _saving ? null : _pickTime,
          borderRadius: BorderRadius.circular(4),
          child: InputDecorator(
            decoration: InputDecoration(
              labelText: 'meeting.create.scheduled'.tr(),
              border: const OutlineInputBorder(),
              suffixIcon: _scheduledAt == null
                  ? const Icon(Icons.event_rounded)
                  : IconButton(
                      tooltip: 'meeting.create.clear_time'.tr(),
                      icon: const Icon(Icons.close_rounded),
                      onPressed: () => setState(() => _scheduledAt = null),
                    ),
            ),
            child: Text(_scheduledAt == null ? 'meeting.create.scheduled_none'.tr() : formatMeetingTime(_scheduledAt!)),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _description,
          minLines: 2,
          maxLines: 4,
          maxLength: 1000,
          decoration: InputDecoration(labelText: 'meeting.create.description'.tr(), border: const OutlineInputBorder()),
        ),
        Text('meeting.create.hint_any_time'.tr(), style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5)),
        const SizedBox(height: 8),
        SwitchListTile.adaptive(
          key: const Key('meetingAllowGuests'),
          contentPadding: EdgeInsets.zero,
          value: _allowGuests,
          onChanged: _saving ? null : (v) => setState(() => _allowGuests = v),
          title: Text('meeting.guest.allow'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text('meeting.guest.allow_hint'.tr(), style: const TextStyle(fontSize: 12.5)),
        ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(_error!, style: const TextStyle(color: Color(0xFFDC2626), fontSize: 13)),
        ],
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _saving ? null : _submit,
          icon: _saving
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Icon(Icons.video_call_rounded),
          label: Text('meeting.create.submit'.tr()),
        ),
      ],
    );
  }

  Widget _result(MeetingInfo info) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(info.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        if (info.scheduledAt != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(formatMeetingTime(info.scheduledAt!), style: const TextStyle(color: Color(0xFF64748B))),
          ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF1F5F9),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: const Color(0xFFE2E8F0)),
          ),
          child: SelectableText(info.link, style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 14.5)),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: () => unawaited(_joinNow(info)),
          icon: const Icon(Icons.videocam_rounded),
          label: Text('meeting.join_now'.tr()),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () => unawaited(shareMeeting(context, info)),
          icon: const Icon(Icons.ios_share_rounded),
          label: Text('meeting.share_link'.tr()),
        ),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: () async {
            await copyMeetingLink(context, info.link);
          },
          icon: const Icon(Icons.copy_rounded),
          label: Text('meeting.copy_link'.tr()),
        ),
        if (info.guestUrl.isNotEmpty) ...[
          const SizedBox(height: 18),
          MeetingGuestSection(meeting: info),
        ],
      ],
    );
  }
}
