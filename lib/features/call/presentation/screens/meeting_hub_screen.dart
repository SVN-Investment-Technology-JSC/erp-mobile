import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/app_toast.dart';
import '../../data/meeting_api_client.dart';
import '../../domain/meeting_api.dart';
import '../../domain/meeting_logic.dart';
import '../call_service.dart';
import '../widgets/meeting_guest_section.dart';
import '../widgets/meeting_share.dart';
import 'meeting_create_screen.dart';

/// Màn "Họp": tham gia bằng link/mã, tạo cuộc họp mới, danh sách "Cuộc họp của tôi".
class MeetingHubScreen extends StatefulWidget {
  const MeetingHubScreen({super.key, this.api, this.me});

  /// Cho thử nghiệm truyền API giả.
  final MeetingApi? api;
  final String? me;

  @override
  State<MeetingHubScreen> createState() => _MeetingHubScreenState();
}

class _MeetingHubScreenState extends State<MeetingHubScreen> {
  late final MeetingApi _api = widget.api ?? MeetingApiClient();
  final _link = TextEditingController();
  List<MeetingInfo> _items = const [];
  bool _loading = true;
  String? _loadError;
  String? _joinError;

  String get _me => widget.me ?? CallService.instance.controller.value?.me ?? '';

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  @override
  void dispose() {
    _link.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final list = await _api.mine();
      if (mounted) setState(() => _items = sortMeetings(list, DateTime.now()));
    } on MeetingApiException catch (e) {
      if (mounted) setState(() => _loadError = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _joinByLink() async {
    final code = parseMeetingCode(_link.text);
    if (code == null) {
      setState(() => _joinError = 'meeting.hub.invalid_link'.tr());
      return;
    }
    setState(() => _joinError = null);
    final ok = await CallService.instance.openMeeting(code);
    if (ok && mounted) _link.clear();
  }

  Future<void> _create() async {
    await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => MeetingCreateScreen(api: widget.api)));
    if (mounted) unawaited(_load());
  }

  Future<void> _setGuests(MeetingInfo m, bool allow) async {
    try {
      final updated = await _api.setGuests(m.id, allow);
      if (!mounted) return;
      setState(() => _items = [for (final e in _items) e.id == m.id ? updated : e]);
      AppToast.show(context, (allow ? 'meeting.guest.enabled' : 'meeting.guest.disabled').tr());
    } on MeetingApiException catch (e) {
      if (mounted) AppToast.show(context, e.message.isNotEmpty ? e.message : 'meeting.guest.toggle_failed'.tr(), isError: true);
    }
  }

  Future<void> _revoke(MeetingInfo m) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('meeting.delete_confirm_title'.tr()),
        content: Text('meeting.delete_confirm_body'.tr(args: {'title': m.title})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFFDC2626)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('meeting.delete'.tr()),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await _api.delete(m.id);
      if (!mounted) return;
      setState(() => _items = _items.where((e) => e.id != m.id).toList());
      AppToast.show(context, 'meeting.deleted'.tr());
    } on MeetingApiException catch (e) {
      if (mounted) AppToast.show(context, e.message, isError: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('meeting.hub.title'.tr()),
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
      ),
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              _joinCard(),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _create,
                icon: const Icon(Icons.video_call_rounded),
                label: Text('meeting.hub.create'.tr()),
              ),
              const SizedBox(height: 20),
              Text('meeting.hub.mine'.tr(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              ..._listBody(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _joinCard() {
    return Card(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFE2E8F0))),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('meeting.hub.join_title'.tr(), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              controller: _link,
              keyboardType: TextInputType.url,
              autocorrect: false,
              textInputAction: TextInputAction.go,
              onSubmitted: (_) => unawaited(_joinByLink()),
              decoration: InputDecoration(
                hintText: 'meeting.hub.join_hint'.tr(),
                errorText: _joinError,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton(onPressed: _joinByLink, child: Text('meeting.hub.join_button'.tr())),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _listBody() {
    if (_loading && _items.isEmpty) {
      return const [Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))];
    }
    if (_loadError != null && _items.isEmpty) {
      return [
        Text(_loadError!, style: const TextStyle(color: Color(0xFFDC2626))),
        TextButton(onPressed: _load, child: Text('meeting.hub.retry'.tr())),
      ];
    }
    if (_items.isEmpty) {
      return [Text('meeting.hub.empty'.tr(), style: const TextStyle(color: Color(0xFF64748B)))];
    }
    return [
      for (final m in _items)
        _MeetingTile(
          meeting: m,
          mine: m.isMine(_me),
          onRevoke: () => unawaited(_revoke(m)),
          onGuests: (allow) => unawaited(_setGuests(m, allow)),
        ),
    ];
  }
}

class _MeetingTile extends StatelessWidget {
  const _MeetingTile({required this.meeting, required this.mine, required this.onRevoke, required this.onGuests});

  final MeetingInfo meeting;
  final bool mine;
  final VoidCallback onRevoke;
  final ValueChanged<bool> onGuests;

  @override
  Widget build(BuildContext context) {
    final status = meeting.statusAt(DateTime.now());
    final usable = status != MeetingStatus.revoked && status != MeetingStatus.expired;
    final (label, color) = switch (status) {
      MeetingStatus.now => ('meeting.status.now'.tr(), const Color(0xFF059669)),
      MeetingStatus.upcoming => ('meeting.status.upcoming'.tr(), const Color(0xFF2563EB)),
      MeetingStatus.open => ('meeting.status.open'.tr(), const Color(0xFF64748B)),
      MeetingStatus.expired => ('meeting.status.expired'.tr(), const Color(0xFF94A3B8)),
      MeetingStatus.revoked => ('meeting.status.revoked'.tr(), const Color(0xFF94A3B8)),
    };
    return Card(
      elevation: 0,
      color: Colors.white,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: const BorderSide(color: Color(0xFFE2E8F0))),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(meeting.title,
                      maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                ),
                const SizedBox(width: 8),
                Text(label, style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
              ],
            ),
            if (meeting.scheduledAt != null)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(formatMeetingTime(meeting.scheduledAt!), style: const TextStyle(color: Color(0xFF64748B), fontSize: 12.5)),
              ),
            const SizedBox(height: 4),
            Text(meeting.link, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Color(0xFF1D4ED8), fontSize: 12.5)),
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              children: [
                if (usable)
                  FilledButton.tonalIcon(
                    onPressed: () => unawaited(CallService.instance.openMeeting(meeting.code, knownTitle: meeting.title)),
                    icon: const Icon(Icons.videocam_rounded, size: 18),
                    label: Text('meeting.join'.tr()),
                  ),
                IconButton(
                  tooltip: 'meeting.copy_link'.tr(),
                  onPressed: () => unawaited(copyMeetingLink(context, meeting.link)),
                  icon: const Icon(Icons.copy_rounded, size: 20),
                ),
                IconButton(
                  tooltip: 'meeting.share_link'.tr(),
                  onPressed: () => unawaited(shareMeeting(context, meeting)),
                  icon: const Icon(Icons.ios_share_rounded, size: 20),
                ),
                if (mine)
                  IconButton(
                    tooltip: 'meeting.delete'.tr(),
                    onPressed: onRevoke,
                    icon: const Icon(Icons.link_off_rounded, size: 20, color: Color(0xFFDC2626)),
                  ),
              ],
            ),
            if (mine && usable) MeetingGuestSection(meeting: meeting, onChanged: onGuests, dense: true),
          ],
        ),
      ),
    );
  }
}
