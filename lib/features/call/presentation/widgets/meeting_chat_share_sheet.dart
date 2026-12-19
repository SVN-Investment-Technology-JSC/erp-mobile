import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../../domain/meeting_chat_share.dart';
import '../../domain/meeting_logic.dart';
import '../../domain/meeting_people.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Bảng "Chia sẻ vào chat" của một phòng họp (cùng luật với web): chọn NHIỀU nơi nhận (nhóm/hội thoại sẵn có và từng người, tìm không dấu;
/// người chưa có hội thoại thì mở 1-1 rồi gửi), ghi chú tuỳ chọn; chủ phòng ([mine]) có "Kèm link cho khách" khi phòng đang bật khách (mặc định
/// tắt). Gửi lần lượt; nơi lỗi hiện lý do + "Thử lại" riêng, nơi đã gửi không gửi lại; gửi đủ thì đóng và báo "Đã chia sẻ vào N cuộc trò chuyện.".
Future<void> showMeetingChatShareSheet(
  BuildContext context, {
  required MeetingInfo meeting,
  required bool mine,
  required MeetingChatGateway gateway,
  MeetingPeopleDirectory? directory,
  String me = '',
}) {
  return showAppModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
    builder: (_) => MeetingChatShareSheet(meeting: meeting, mine: mine, gateway: gateway, directory: directory, me: me),
  );
}

class MeetingChatShareSheet extends StatefulWidget {
  const MeetingChatShareSheet({super.key, required this.meeting, required this.mine, required this.gateway, this.directory, this.me = ''});

  final MeetingInfo meeting;
  final bool mine;
  final MeetingChatGateway gateway;
  final MeetingPeopleDirectory? directory;
  final String me;

  @override
  State<MeetingChatShareSheet> createState() => _MeetingChatShareSheetState();
}

class _MeetingChatShareSheetState extends State<MeetingChatShareSheet> {
  final _search = TextEditingController();
  final _note = TextEditingController();
  List<MeetingChatConversation>? _conversations;
  String? _loadError;
  bool _includeGuest = false;
  bool _busy = false;
  final List<MeetingShareTarget> _picked = [];
  Map<String, MeetingShareResult> _results = const {};

  bool get _canGuest => widget.mine && widget.meeting.guestUrl.isNotEmpty;
  String get _body => meetingChatShareText(widget.meeting, note: _note.text, includeGuest: _canGuest && _includeGuest, mine: widget.mine);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await widget.gateway.conversations();
      if (mounted) setState(() => _conversations = list);
    } catch (_) {
      if (mounted) setState(() => _loadError = 'meeting.share.load_failed'.tr());
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _note.dispose();
    super.dispose();
  }

  String _titleOf(MeetingChatConversation c) {
    if (c.kind == 'direct') {
      final peer = c.peerUserId ?? '';
      final name = widget.directory?.people[peer]?.name;
      return (name ?? c.title ?? '').trim().isNotEmpty ? (name ?? c.title)!.trim() : 'meeting.share.someone'.tr();
    }
    if (c.kind == 'company') return (c.title ?? '').trim().isNotEmpty ? c.title!.trim() : 'meeting.share.company'.tr();
    return (c.title ?? '').trim().isNotEmpty ? c.title!.trim() : 'meeting.share.group'.tr();
  }

  bool _isPicked(String key) => _picked.any((t) => t.key == key);

  void _toggle(MeetingShareTarget t) {
    if (_busy || (_results[t.key]?.ok ?? false)) return;
    setState(() {
      if (_isPicked(t.key)) {
        _picked.removeWhere((x) => x.key == t.key);
      } else if (_picked.length >= kMeetingShareMaxTargets) {
        AppToast.show(context, 'meeting.share.too_many'.tr(args: {'n': kMeetingShareMaxTargets}), isError: true);
      } else {
        _picked.add(t);
      }
    });
  }

  List<MeetingShareTarget> get _pending => [
    for (final t in _picked)
      if (!(_results[t.key]?.ok ?? false)) t,
  ];

  Future<void> _send(List<MeetingShareTarget> targets) async {
    if (_busy || targets.isEmpty) return;
    setState(() => _busy = true);
    final next = await shareMeetingToTargets(targets, _body, widget.gateway, done: _results);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _results = next;
    });
    final failed = [
      for (final t in _picked)
        if (next[t.key] != null && !next[t.key]!.ok) t,
    ];
    if (failed.isEmpty && _picked.every((t) => next[t.key]?.ok ?? false)) {
      final n = meetingSharedCount(next);
      AppToast.show(context, 'meeting.share.done'.tr(args: {'n': n}));
      Navigator.pop(context);
      return;
    }
    if (failed.isNotEmpty) AppToast.show(context, 'meeting.share.failed'.tr(args: {'names': failed.map((t) => t.label).join(', ')}), isError: true);
  }

  List<MeetingShareTarget> _options() {
    final convs = _conversations ?? const [];
    final q = foldMeetingSearch(_search.text.trim());
    final rows = [
      for (final c in convs)
        MeetingShareTarget(
          key: 'c:${c.id}',
          label: _titleOf(c),
          conversationId: c.id,
          subtitle: c.kind == 'group' ? 'meeting.share.members'.tr(args: {'n': c.memberCount}) : '',
        ),
    ].where((t) => q.isEmpty || foldMeetingSearch(t.label).contains(q)).toList();
    final dir = widget.directory;
    if (q.isEmpty || dir == null) return rows;
    final direct = {
      for (final c in convs)
        if ((c.peerUserId ?? '').isNotEmpty) c.peerUserId!.toLowerCase(),
    };
    final me = widget.me.toLowerCase();
    final people = [
      for (final p in dir.people.values)
        if (p.userId.toLowerCase() != me && !direct.contains(p.userId.toLowerCase()) && foldMeetingSearch(p.name).contains(q))
          MeetingShareTarget(key: 'u:${p.userId}', label: p.name, userId: p.userId, subtitle: 'meeting.share.no_conversation'.tr()),
    ].take(12);
    return [...rows, ...people];
  }

  @override
  Widget build(BuildContext context) {
    final pending = _pending;
    final failed = pending.where((t) => _results[t.key] != null).toList();
    final sendLabel = _busy
        ? 'meeting.share.sending'.tr()
        : failed.isNotEmpty && failed.length == pending.length
        ? 'meeting.share.resend'.tr(args: {'n': failed.length})
        : pending.isNotEmpty
        ? 'meeting.share.send_n'.tr(args: {'n': pending.length})
        : 'meeting.share.send'.tr();
    return LayoutBuilder(
      builder: (context, box) {
        final height = math.min(MediaQuery.of(context).size.height * 0.9, box.maxHeight.isFinite ? box.maxHeight : double.infinity);
        final options = _options();
        // Phần trên (xem trước tin, ghi chú, nơi đã chọn, ô tìm) cuộn CÙNG danh sách: màn thấp/bàn phím mở vẫn không tràn; chân Huỷ/Gửi cố định.
        final head = <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'meeting.share.title'.tr(),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.slate900),
                  ),
                ),
                IconButton(
                  tooltip: 'meeting.people.cancel'.tr(),
                  constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
                  icon: const Icon(LucideIcons.x),
                  onPressed: _busy ? null : () => Navigator.pop(context),
                ),
              ],
            ),
          ),
          Container(
            key: const Key('meetingSharePreview'),
            margin: const EdgeInsets.symmetric(horizontal: 16),
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            decoration: const BoxDecoration(
              color: AppColors.slate50,
              border: Border(left: BorderSide(color: AppColors.emerald600, width: 3)),
            ),
            child: Text(
              _body,
              maxLines: 5,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: AppColors.slate700),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: TextField(
              key: const Key('meetingShareNote'),
              controller: _note,
              maxLength: kMeetingShareNoteMax,
              enabled: !_busy,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(isDense: true, counterText: '', hintText: 'meeting.share.note_hint'.tr(), border: const OutlineInputBorder()),
            ),
          ),
          if (_canGuest)
            CheckboxListTile(
              key: const Key('meetingShareGuest'),
              dense: true,
              contentPadding: const EdgeInsets.symmetric(horizontal: 8),
              controlAffinity: ListTileControlAffinity.leading,
              value: _includeGuest,
              onChanged: _busy ? null : (v) => setState(() => _includeGuest = v ?? false),
              title: Text('meeting.share.include_guest'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
            ),
          if (_picked.isNotEmpty)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Wrap(spacing: 6, runSpacing: 6, children: [for (final t in _picked) _targetChip(t)]),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: TextField(
              key: const Key('meetingShareSearch'),
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(LucideIcons.search, size: 18),
                hintText: 'meeting.share.search'.tr(),
                border: const OutlineInputBorder(),
              ),
            ),
          ),
        ];
        return SizedBox(
          height: height,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  key: const Key('meetingShareList'),
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    ...head,
                    if (_conversations == null)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(child: _loadError != null ? Text(_loadError!) : const CircularProgressIndicator()),
                      )
                    else if (options.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                          child: Text(
                            (_search.text.trim().isEmpty ? 'meeting.share.empty' : 'meeting.share.no_match').tr(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: AppColors.slate500),
                          ),
                        ),
                      ),
                    for (final t in options) _optionRow(t),
                  ],
                ),
              ),
              const Divider(height: 1),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _picked.isEmpty ? 'meeting.share.none'.tr() : 'meeting.share.picked'.tr(args: {'n': _picked.length}),
                          key: const Key('meetingShareCount'),
                          style: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.slate700),
                        ),
                      ),
                      TextButton(
                        key: const Key('meetingShareCancel'),
                        style: TextButton.styleFrom(minimumSize: const Size(56, 44)),
                        onPressed: _busy ? null : () => Navigator.pop(context),
                        child: Text((_results.isEmpty ? 'meeting.people.cancel' : 'meeting.share.close').tr()),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: FilledButton(
                          key: const Key('meetingShareSend'),
                          style: FilledButton.styleFrom(minimumSize: const Size(72, 44), backgroundColor: AppColors.emerald600, foregroundColor: Colors.white),
                          onPressed: _busy || pending.isEmpty ? null : () => _send(pending),
                          child: Text(sendLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _optionRow(MeetingShareTarget t) {
    final on = _isPicked(t.key);
    final sent = _results[t.key]?.ok ?? false;
    return InkWell(
      key: Key('meetingShareOption-${t.key}'),
      onTap: _busy || sent ? null : () => _toggle(t),
      child: Container(
        constraints: const BoxConstraints(minHeight: 48),
        color: on ? AppColors.emerald50 : null,
        padding: const EdgeInsets.fromLTRB(16, 6, 12, 6),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    t.label,
                    style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: AppColors.slate800),
                  ),
                  if (t.subtitle.isNotEmpty) Text(t.subtitle, style: const TextStyle(fontSize: 12, color: AppColors.slate500)),
                ],
              ),
            ),
            if (on) const Icon(LucideIcons.circleCheck, color: AppColors.emerald600, size: 20),
          ],
        ),
      ),
    );
  }

  Widget _targetChip(MeetingShareTarget t) {
    final r = _results[t.key];
    final ok = r?.ok ?? false;
    final bad = r != null && !ok;
    final color = ok ? AppColors.emerald700 : (bad ? WebPalette.danger600Xb91c1c : AppColors.slate700);
    return Container(
      key: Key('meetingShareTarget-${t.key}'),
      padding: const EdgeInsets.fromLTRB(10, 2, 2, 2),
      decoration: BoxDecoration(
        color: bad ? WebPalette.danger50Xfef2f2 : AppColors.slate50,
        borderRadius: BorderRadius.circular(bad ? 10 : 18),
        border: Border.all(color: ok ? AppColors.emerald200 : (bad ? WebPalette.danger200Xfca5a5 : AppColors.slate200)),
      ),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 4,
        children: [
          Text(
            t.label,
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color),
          ),
          if (ok) Text('meeting.share.sent'.tr(), style: TextStyle(fontSize: 12, color: color)),
          if (bad)
            Text(
              'meeting.share.error'.tr(args: {'message': r.error ?? ''}),
              style: TextStyle(fontSize: 12, color: color),
            ),
          if (bad)
            TextButton(
              key: Key('meetingShareRetry-${t.key}'),
              style: TextButton.styleFrom(minimumSize: const Size(44, 44), foregroundColor: color),
              onPressed: _busy ? null : () => _send([t]),
              child: Text('meeting.share.retry'.tr()),
            ),
          if (!ok)
            IconButton(
              key: Key('meetingShareRemove-${t.key}'),
              tooltip: 'meeting.setup.participant_remove'.tr(),
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              padding: EdgeInsets.zero,
              icon: Icon(LucideIcons.x, size: 16, color: color),
              onPressed: _busy ? null : () => _toggle(t),
            ),
        ],
      ),
    );
  }
}
