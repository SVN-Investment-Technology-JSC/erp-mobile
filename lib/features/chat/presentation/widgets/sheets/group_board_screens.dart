import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../../core/theme/text_scale.dart';
import '../../../../../core/utils/user_resolver.dart';
import '../../../data/models/chat_group_models.dart';
import '../../../data/services/group_board_api.dart';
import '../../providers/chat_provider.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Tên người (tạo ghi chú, bình chọn): nguồn ngoài ERP (kênh khách) truyền [nameOf] riêng, không dùng danh bạ ERP.
typedef GroupBoardNameOf = String Function(String userId);

String _personName(BuildContext context, String userId, [GroupBoardNameOf? nameOf]) {
  if (nameOf != null) return nameOf(userId);
  final p = context.read<ChatProvider>().personById(userId);
  if (p != null && p.fullName.isNotEmpty) return p.fullName;
  final r = UserResolver.resolveName(userId, fallback: '');
  return r.isNotEmpty && !UserResolver.isUuid(r) ? r : 'Người dùng';
}

String _dateTime(String iso) {
  final t = DateTime.tryParse(iso)?.toLocal();
  if (t == null) return '';
  String two(int v) => v.toString().padLeft(2, '0');
  return '${two(t.day)}/${two(t.month)}/${t.year} ${two(t.hour)}:${two(t.minute)}';
}

void _snack(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? Colors.redAccent : null, behavior: SnackBarBehavior.floating));
}

Future<bool> _confirm(BuildContext context, String title, String action) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: ElevatedButton.styleFrom(backgroundColor: Colors.redAccent, foregroundColor: Colors.white),
          child: Text(action),
        ),
      ],
    ),
  );
  return ok == true;
}

/* --------------------------------- Ghi chú --------------------------------- */

/// Màn "Ghi chú" của nhóm: danh sách (ghim trước), tạo, sửa, ghim, xoá.
class GroupNotesScreen extends StatefulWidget {
  final String conversationId;
  final String myUserId;

  /// Tạo/sửa ghi chú (trưởng/phó nhóm, hoặc thành viên khi nhóm cho phép).
  final bool canWrite;
  final bool isAdmin;

  /// Nguồn dữ liệu (mặc định chat nội bộ) và cách tra tên (mặc định danh bạ ERP).
  final GroupBoardApi? api;
  final GroupBoardNameOf? nameOf;

  const GroupNotesScreen({super.key, required this.conversationId, required this.myUserId, required this.canWrite, required this.isAdmin, this.api, this.nameOf});

  @override
  State<GroupNotesScreen> createState() => _GroupNotesScreenState();
}

class _GroupNotesScreenState extends State<GroupNotesScreen> {
  late final GroupBoardApi _service = widget.api ?? InternalGroupBoardApi(widget.conversationId);
  List<ChatNote> _notes = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await _service.notes();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = res.error;
      if (res.data != null) _notes = res.data!;
    });
  }

  bool _canDelete(ChatNote note) => widget.isAdmin || note.createdBy.toLowerCase() == widget.myUserId.toLowerCase();

  Future<void> _edit([ChatNote? note]) async {
    final result = await showDialog<({String title, String body})>(
      context: context,
      builder: (_) => _NoteDialog(note: note),
    );
    if (result == null || !mounted) return;
    final res = note == null
        ? await _service.createNote(title: result.title, body: result.body)
        : await _service.updateNote(note.id, title: result.title, body: result.body);
    if (!mounted) return;
    if (!res.ok) return _snack(context, res.error!, error: true);
    await _load();
  }

  Future<void> _togglePin(ChatNote note) async {
    final res = await _service.updateNote(note.id, pinned: !note.pinned);
    if (!mounted) return;
    if (!res.ok) return _snack(context, res.error!, error: true);
    await _load();
  }

  Future<void> _delete(ChatNote note) async {
    if (!await _confirm(context, 'Xóa ghi chú này?', 'Xóa') || !mounted) return;
    final res = await _service.deleteNote(note.id);
    if (!mounted) return;
    if (!res.ok) return _snack(context, res.error!, error: true);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral100Xf4f6fa,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0.5,
        title: const Text('Ghi chú', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
        actions: [
          if (widget.canWrite)
            IconButton(
              key: const Key('groupNoteAdd'),
              icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupNoteCreate, LucideIcons.plus),
              tooltip: 'Tạo ghi chú',
              onPressed: () => _edit(),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _error != null && _notes.isEmpty
          ? Center(
              child: Text(_error!, style: const TextStyle(color: WebPalette.neutral500)),
            )
          : _notes.isEmpty
          ? const Center(
              child: Text('Chưa có ghi chú nào', style: TextStyle(color: WebPalette.neutral400)),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _notes.length,
                separatorBuilder: (_, _) => const SizedBox(height: 10),
                itemBuilder: (_, i) {
                  final note = _notes[i];
                  return Container(
                    key: Key('groupNote-${note.id}'),
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                    decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: widget.canWrite ? () => _edit(note) : null,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if (note.pinned)
                                  Padding(
                                    padding: EdgeInsets.only(bottom: 4),
                                    child: Row(
                                      children: [
                                        BrandSlotIcon.lucide(MobileIconSlots.chatGroupNotePinned, LucideIcons.pin, size: 13, color: WebPalette.info500),
                                        SizedBox(width: 4),
                                        Text(
                                          'Đã ghim',
                                          style: TextStyle(fontSize: 11.5, color: WebPalette.info500, fontWeight: FontWeight.w600),
                                        ),
                                      ],
                                    ),
                                  ),
                                if (note.title.trim().isNotEmpty)
                                  Text(
                                    note.title.trim(),
                                    style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                                  ),
                                Text(
                                  note.body,
                                  maxLines: 6,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral700),
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${_personName(context, note.updatedBy, widget.nameOf)} · ${_dateTime(note.updatedAt)}',
                                  style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                                ),
                              ],
                            ),
                          ),
                        ),
                        if (widget.canWrite || _canDelete(note))
                          PopupMenuButton<String>(
                            icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupNoteMenu, LucideIcons.ellipsis, color: WebPalette.neutral500),
                            onSelected: (v) {
                              if (v == 'pin') _togglePin(note);
                              if (v == 'edit') _edit(note);
                              if (v == 'delete') _delete(note);
                            },
                            itemBuilder: (_) => [
                              if (widget.canWrite) PopupMenuItem(value: 'pin', child: Text(note.pinned ? 'Bỏ ghim' : 'Ghim ghi chú')),
                              if (widget.canWrite) const PopupMenuItem(value: 'edit', child: Text('Sửa')),
                              if (_canDelete(note))
                                const PopupMenuItem(
                                  value: 'delete',
                                  child: Text('Xóa', style: TextStyle(color: Colors.redAccent)),
                                ),
                            ],
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
    );
  }
}

class _NoteDialog extends StatefulWidget {
  final ChatNote? note;
  const _NoteDialog({this.note});

  @override
  State<_NoteDialog> createState() => _NoteDialogState();
}

class _NoteDialogState extends State<_NoteDialog> {
  late final _title = TextEditingController(text: widget.note?.title ?? '');
  late final _body = TextEditingController(text: widget.note?.body ?? '');

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.note == null ? 'Tạo ghi chú' : 'Sửa ghi chú', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              key: const Key('groupNoteTitle'),
              controller: _title,
              maxLength: 120,
              decoration: const InputDecoration(hintText: 'Tiêu đề (không bắt buộc)', isDense: true, counterText: ''),
            ),
            const SizedBox(height: 10),
            TextField(
              key: const Key('groupNoteBody'),
              controller: _body,
              maxLength: 5000,
              minLines: 4,
              maxLines: 8,
              autofocus: true,
              decoration: const InputDecoration(hintText: 'Nội dung ghi chú', isDense: true, border: OutlineInputBorder()),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: () {
            if (_body.text.trim().isEmpty) return;
            Navigator.pop(context, (title: _title.text.trim(), body: _body.text.trim()));
          },
          child: const Text('Lưu'),
        ),
      ],
    );
  }
}

/* -------------------------------- Bình chọn -------------------------------- */

/// Màn "Bình chọn" của nhóm: danh sách, tạo, bỏ phiếu, thêm lựa chọn, khoá, xoá.
class GroupPollsScreen extends StatefulWidget {
  final String conversationId;
  final String myUserId;
  final bool canCreate;
  final bool isAdmin;

  /// Nguồn dữ liệu (mặc định chat nội bộ) và cách tra tên (mặc định danh bạ ERP).
  final GroupBoardApi? api;
  final GroupBoardNameOf? nameOf;

  const GroupPollsScreen({super.key, required this.conversationId, required this.myUserId, required this.canCreate, required this.isAdmin, this.api, this.nameOf});

  @override
  State<GroupPollsScreen> createState() => _GroupPollsScreenState();
}

class _GroupPollsScreenState extends State<GroupPollsScreen> {
  late final GroupBoardApi _service = widget.api ?? InternalGroupBoardApi(widget.conversationId);
  List<ChatPoll> _polls = const [];
  bool _loading = true;
  String? _error;
  final Set<String> _busy = {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final res = await _service.polls();
    if (!mounted) return;
    setState(() {
      _loading = false;
      _error = res.error;
      if (res.data != null) _polls = res.data!;
    });
  }

  void _replace(ChatPoll poll) => setState(() => _polls = [for (final p in _polls) p.id == poll.id ? poll : p]);

  Future<void> _vote(ChatPoll poll, ChatPollOption option) async {
    if (_busy.contains(poll.id) || poll.closed) return;
    final mine = poll.myVotes;
    if (poll.multiple) {
      mine.contains(option.id) ? mine.remove(option.id) : mine.add(option.id);
    } else {
      final already = mine.contains(option.id);
      mine
        ..clear()
        ..addAll(already ? const <String>[] : [option.id]);
    }
    setState(() => _busy.add(poll.id));
    final res = await _service.vote(poll.id, mine.toList());
    if (!mounted) return;
    setState(() => _busy.remove(poll.id));
    if (res.ok && res.data != null) {
      _replace(res.data!);
    } else {
      _snack(context, res.error ?? 'Không bình chọn được.', error: true);
      await _load();
    }
  }

  Future<void> _addOption(ChatPoll poll) async {
    final label = await _askText(context, 'Thêm lựa chọn', 'Nhập lựa chọn');
    if (label == null || label.isEmpty || !mounted) return;
    final res = await _service.addOption(poll.id, label);
    if (!mounted) return;
    if (res.ok && res.data != null) {
      _replace(res.data!);
    } else {
      _snack(context, res.error!, error: true);
    }
  }

  Future<void> _close(ChatPoll poll) async {
    final res = await _service.closePoll(poll.id);
    if (!mounted) return;
    if (res.ok && res.data != null) {
      _replace(res.data!);
    } else {
      _snack(context, res.error!, error: true);
    }
  }

  Future<void> _delete(ChatPoll poll) async {
    if (!await _confirm(context, 'Xóa bình chọn này?', 'Xóa') || !mounted) return;
    final res = await _service.deletePoll(poll.id);
    if (!mounted) return;
    if (!res.ok) return _snack(context, res.error!, error: true);
    await _load();
  }

  Future<void> _create() async {
    final created = await Navigator.of(
      context,
    ).push<bool>(MaterialPageRoute(builder: (_) => GroupPollCreateScreen(conversationId: widget.conversationId, api: _service)));
    if (created == true) await _load();
  }

  void _showVoters(ChatPoll poll, ChatPollOption option) {
    if (poll.anonymous || option.voterIds.isEmpty) return;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(option.label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final id in option.voterIds)
                Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(_personName(ctx, id, widget.nameOf))),
            ],
          ),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Đóng'))],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral100Xf4f6fa,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0.5,
        title: const Text('Bình chọn', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
        actions: [
          if (widget.canCreate)
            IconButton(key: const Key('groupPollAdd'), icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupPollCreate, LucideIcons.plus), tooltip: 'Tạo bình chọn', onPressed: _create),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator(strokeWidth: 2))
          : _error != null && _polls.isEmpty
          ? Center(
              child: Text(_error!, style: const TextStyle(color: WebPalette.neutral500)),
            )
          : _polls.isEmpty
          ? const Center(
              child: Text('Chưa có bình chọn nào', style: TextStyle(color: WebPalette.neutral400)),
            )
          : RefreshIndicator(
              onRefresh: _load,
              child: ListView.separated(
                padding: const EdgeInsets.all(14),
                itemCount: _polls.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, i) => _pollCard(_polls[i]),
              ),
            ),
    );
  }

  Widget _pollCard(ChatPoll poll) {
    final mine = poll.myVotes;
    final owner = poll.createdBy.toLowerCase() == widget.myUserId.toLowerCase();
    final canAdd = !poll.closed && (poll.allowAddOptions || owner || widget.isAdmin);
    final total = poll.options.fold<int>(0, (sum, o) => sum + o.voteCount);
    return Container(
      key: Key('groupPoll-${poll.id}'),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  poll.question,
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                ),
              ),
              if ((owner || widget.isAdmin) && (!poll.closed || _service.canDeletePoll))
                PopupMenuButton<String>(
                  icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupPollMenu, LucideIcons.ellipsis, color: WebPalette.neutral500),
                  onSelected: (v) {
                    if (v == 'close') _close(poll);
                    if (v == 'delete') _delete(poll);
                  },
                  itemBuilder: (_) => [
                    if (!poll.closed) const PopupMenuItem(value: 'close', child: Text('Khóa bình chọn')),
                    if (_service.canDeletePoll)
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Xóa', style: TextStyle(color: Colors.redAccent)),
                      ),
                  ],
                ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8, bottom: 8),
            child: Text(
              [
                '${_personName(context, poll.createdBy, widget.nameOf)} · ${_dateTime(poll.createdAt)}',
                if (poll.closed) 'Đã khóa' else if (poll.endsAt != null) 'Hạn ${_dateTime(poll.endsAt!)}',
                if (poll.multiple) 'Chọn nhiều',
                if (poll.anonymous) 'Ẩn danh',
              ].join(' · '),
              style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
            ),
          ),
          for (final option in poll.options)
            Padding(
              padding: const EdgeInsets.only(right: 8, bottom: 6),
              child: InkWell(
                key: Key('pollOption-${option.id}'),
                borderRadius: BorderRadius.circular(10),
                onTap: poll.closed ? null : () => _vote(poll, option),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
                  decoration: BoxDecoration(
                    color: mine.contains(option.id) ? WebPalette.neutral100Xeff6ff : WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: mine.contains(option.id) ? WebPalette.info300X93c5fd : WebPalette.neutral200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            poll.multiple
                                ? (mine.contains(option.id) ? LucideIcons.squareCheckBig : LucideIcons.square)
                                : (mine.contains(option.id) ? LucideIcons.circleDot : LucideIcons.circle),
                            size: 19,
                            color: mine.contains(option.id) ? WebPalette.info500 : WebPalette.neutral400,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(option.label, style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral900)),
                          ),
                          GestureDetector(
                            onTap: () => _showVoters(poll, option),
                            child: Padding(
                              padding: const EdgeInsets.all(4),
                              child: Text(
                                '${option.voteCount}',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral600),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          minHeight: 4,
                          value: total == 0 ? 0 : option.voteCount / total,
                          backgroundColor: WebPalette.neutral200,
                          color: WebPalette.info500,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          // Màn hẹp / chữ to: "Thêm lựa chọn" xuống dòng thay vì tràn.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            children: [
              Text('${poll.voterCount} người đã bình chọn', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
              if (canAdd)
                TextButton(
                  onPressed: () => _addOption(poll),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: Size(0, scaledExtent(context, 32)),
                  ),
                  child: const Text('Thêm lựa chọn', style: TextStyle(fontSize: 12.5)),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

Future<String?> _askText(BuildContext context, String title, String hint) {
  final ctrl = TextEditingController();
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
      content: TextField(
        controller: ctrl,
        autofocus: true,
        maxLength: 200,
        decoration: InputDecoration(hintText: hint, isDense: true, counterText: ''),
        onSubmitted: (v) => Navigator.pop(ctx, v.trim()),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
        ElevatedButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: const Text('Thêm')),
      ],
    ),
  );
}

/// Màn "Tạo bình chọn": câu hỏi, các lựa chọn (tối thiểu 2), chọn nhiều, cho thêm lựa chọn, ẩn danh, hạn.
class GroupPollCreateScreen extends StatefulWidget {
  final String conversationId;

  /// Nguồn dữ liệu (mặc định chat nội bộ).
  final GroupBoardApi? api;
  const GroupPollCreateScreen({super.key, required this.conversationId, this.api});

  @override
  State<GroupPollCreateScreen> createState() => _GroupPollCreateScreenState();
}

class _GroupPollCreateScreenState extends State<GroupPollCreateScreen> {
  final _question = TextEditingController();
  final List<TextEditingController> _options = [TextEditingController(), TextEditingController()];
  bool _multiple = false;
  bool _allowAdd = false;
  bool _anonymous = false;
  DateTime? _endsAt;
  bool _saving = false;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _pickEnd() async {
    final now = DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: _endsAt ?? now.add(const Duration(days: 1)),
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(context: context, initialTime: const TimeOfDay(hour: 17, minute: 0));
    if (time == null || !mounted) return;
    setState(() => _endsAt = DateTime(date.year, date.month, date.day, time.hour, time.minute));
  }

  Future<void> _save() async {
    final options = [
      for (final c in _options)
        if (c.text.trim().isNotEmpty) c.text.trim(),
    ];
    if (_question.text.trim().isEmpty) return _snack(context, 'Nhập câu hỏi bình chọn.', error: true);
    if (options.length < 2) return _snack(context, 'Cần ít nhất 2 lựa chọn.', error: true);
    setState(() => _saving = true);
    final res = await (widget.api ?? InternalGroupBoardApi(widget.conversationId)).createPoll(
      question: _question.text.trim(),
      options: options,
      multiple: _multiple,
      allowAddOptions: _allowAdd,
      anonymous: _anonymous,
      endsAt: _endsAt,
    );
    if (!mounted) return;
    setState(() => _saving = false);
    if (!res.ok) return _snack(context, res.error!, error: true);
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        foregroundColor: WebPalette.neutral900,
        elevation: 0.5,
        title: const Text('Tạo bình chọn', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900)),
        actions: [
          TextButton(
            key: const Key('groupPollSave'),
            onPressed: _saving ? null : _save,
            child: const Text('Tạo', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            key: const Key('groupPollQuestion'),
            controller: _question,
            maxLength: 200,
            decoration: const InputDecoration(labelText: 'Câu hỏi', border: OutlineInputBorder(), counterText: ''),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < _options.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: Key('groupPollOption$i'),
                      controller: _options[i],
                      maxLength: 200,
                      decoration: InputDecoration(
                        labelText: 'Lựa chọn ${i + 1}',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        counterText: '',
                      ),
                    ),
                  ),
                  if (_options.length > 2)
                    IconButton(
                      icon: const Icon(LucideIcons.x, size: 20),
                      onPressed: () => setState(() => _options.removeAt(i).dispose()),
                    ),
                ],
              ),
            ),
          if (_options.length < 20)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(() => _options.add(TextEditingController())),
                icon: BrandSlotIcon.lucide(MobileIconSlots.chatGroupPollAddOption, LucideIcons.plus, size: 18),
                label: const Text('Thêm lựa chọn'),
              ),
            ),
          const Divider(),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Chọn nhiều phương án'),
            value: _multiple,
            onChanged: (v) => setState(() => _multiple = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Cho phép thêm lựa chọn'),
            value: _allowAdd,
            onChanged: (v) => setState(() => _allowAdd = v),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: const Text('Bình chọn ẩn danh'),
            value: _anonymous,
            onChanged: (v) => setState(() => _anonymous = v),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hạn bình chọn'),
            subtitle: Text(_endsAt == null ? 'Không có hạn' : _dateTime(_endsAt!.toIso8601String())),
            trailing: _endsAt == null
                ? const Icon(LucideIcons.chevronRight)
                : IconButton(icon: const Icon(LucideIcons.x), onPressed: () => setState(() => _endsAt = null)),
            onTap: _pickEnd,
          ),
        ],
      ),
    );
  }
}
