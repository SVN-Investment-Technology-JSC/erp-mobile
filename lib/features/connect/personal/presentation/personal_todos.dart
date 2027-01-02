import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../chat/presentation/widgets/components/chat_info_kit.dart';
import '../../domain/connect_models.dart';
import '../../presentation/connect_style.dart';
import '../../presentation/customer/cx_theme.dart' show CxAvatar, CxChips;
import '../data/personal_space_controller.dart';
import '../data/personal_todo_store.dart';
import '../domain/personal_todo_models.dart';

/// "VIỆC CẦN LÀM" (To do) của vùng Cá nhân (02/01/2027, thay Nhật ký): tab To do, khối "Việc cần làm" trong màn thông tin hội thoại, bảng sửa
/// việc, "Tạo việc" từ tin nhắn. Chữ ngắn, không câu giải thích.

String _two(int v) => v.toString().padLeft(2, '0');

/// Nhãn hạn ngắn: "Hôm nay", "Hôm nay 14:30", "Mai 08:00", "05/01", "05/01/2028".
String personalTodoDueLabel(ConnectPersonalTodo t, DateTime now) {
  final day = t.dueDay;
  if (day == null) return '';
  final today = DateTime(now.year, now.month, now.day);
  final diff = day.difference(today).inDays;
  final base = switch (diff) {
    0 => 'Hôm nay',
    1 => 'Mai',
    -1 => 'Hôm qua',
    _ => day.year == now.year ? '${_two(day.day)}/${_two(day.month)}' : '${_two(day.day)}/${_two(day.month)}/${day.year}',
  };
  if (t.allDay) return base;
  final l = t.dueAt!.toLocal();
  return '$base ${_two(l.hour)}:${_two(l.minute)}';
}

/// Thành viên của một cuộc trò chuyện cá nhân (chọn người được giao): nhóm đọc `getGroup`, không được thì danh sách hội thoại.
Future<List<ConnectParticipant>> personalConversationMembers(PersonalSpaceController c, String conversationId) async {
  final repo = c.personalChatRepository;
  try {
    final g = await repo.getGroup(conversationId);
    if (g.members.isNotEmpty) return g.members;
  } catch (_) {}
  try {
    for (final x in await repo.listConversations()) {
      if (x.id == conversationId) return x.participants;
    }
  } catch (_) {}
  return const [];
}

/// Một dòng việc: ô chọn (xong), tên (gạch khi xong), hạn (đỏ khi quá hạn), chip cuộc trò chuyện, ảnh người được giao.
class PersonalTodoTile extends StatelessWidget {
  const PersonalTodoTile({super.key, required this.todo, required this.onToggle, this.onTap, this.onOpenChat, this.showChat = true, this.now});
  final ConnectPersonalTodo todo;
  final ValueChanged<bool> onToggle;
  final VoidCallback? onTap;

  /// Bấm chip cuộc trò chuyện (null = chip không bấm được).
  final VoidCallback? onOpenChat;

  /// Hiện chip cuộc trò chuyện (ẩn trong màn thông tin của chính cuộc đó).
  final bool showChat;
  final DateTime? now;

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final t = todo;
    final at = now ?? DateTime.now();
    final due = personalTodoDueLabel(t, at);
    final overdue = t.isOverdue(at);
    final chat = showChat && t.shared && (t.conversationTitle ?? '').trim().isNotEmpty ? t.conversationTitle!.trim() : null;
    final assignee = t.assignee;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: Key('todo_${t.id}'),
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 4, 12, 4),
            child: Row(
              children: [
                SizedBox(
                  width: 44,
                  height: 44,
                  child: Checkbox(
                    key: Key('todoCheck_${t.id}'),
                    value: t.done,
                    shape: const CircleBorder(),
                    side: BorderSide(color: p.muted, width: 1.5),
                    onChanged: (v) => onToggle(v ?? false),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        t.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: t.done ? p.muted : p.ink,
                          decoration: t.done ? TextDecoration.lineThrough : null,
                          decorationColor: p.muted,
                        ),
                      ),
                      if (due.isNotEmpty || chat != null)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Wrap(
                            spacing: 10,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              if (due.isNotEmpty)
                                Row(
                                  key: Key('todoDue_${t.id}'),
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(LucideIcons.calendarClock, size: 13, color: overdue ? p.danger : p.muted),
                                    const SizedBox(width: 4),
                                    Text(due, style: TextStyle(fontSize: 12.5, color: overdue ? p.danger : p.muted, fontWeight: overdue ? FontWeight.w600 : FontWeight.w500)),
                                  ],
                                ),
                              if (chat != null)
                                InkWell(
                                  key: Key('todoChat_${t.id}'),
                                  borderRadius: BorderRadius.circular(8),
                                  onTap: onOpenChat,
                                  child: Container(
                                    constraints: const BoxConstraints(maxWidth: 200),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                    decoration: BoxDecoration(color: p.field, borderRadius: BorderRadius.circular(8)),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(LucideIcons.messageCircle, size: 12, color: p.muted),
                                        const SizedBox(width: 4),
                                        Flexible(child: Text(chat, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: p.ink))),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
                if (assignee != null && t.shared) ...[
                  const SizedBox(width: 8),
                  Tooltip(
                    message: assignee.displayName,
                    child: CxAvatar(key: Key('todoAssigneeAvatar_${t.id}'), seed: assignee.id, name: assignee.displayName, imageUrl: assignee.avatarUrl, size: 26),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Bộ lọc của tab To do.
enum PersonalTodoFilter { all, today, group, done }

const List<String> kPersonalTodoFilterLabels = ['Tất cả', 'Hôm nay', 'Nhóm', 'Đã xong'];

/// Việc theo bộ lọc: Tất cả = đang mở; Hôm nay = quá hạn + hạn hôm nay; Nhóm = việc chung của nhóm ([isGroup] không biết thì tính); Đã xong.
List<ConnectPersonalTodo> personalTodosFor(PersonalTodoStore store, PersonalTodoFilter f, {bool? Function(String conversationId)? isGroup}) {
  final now = store.clock();
  final open = store.open ?? const <ConnectPersonalTodo>[];
  return switch (f) {
    PersonalTodoFilter.all => open,
    PersonalTodoFilter.today => [for (final t in open) if (t.isOverdue(now) || t.isDueToday(now)) t],
    PersonalTodoFilter.group => [for (final t in open) if (t.shared && (isGroup?.call(t.conversationId!) ?? true)) t],
    PersonalTodoFilter.done => store.done ?? const <ConnectPersonalTodo>[],
  };
}

/// Nội dung tab To do: chip lọc, ô thêm nhanh, danh sách việc (bấm để sửa, ô chọn để xong).
class PersonalTodoView extends StatefulWidget {
  const PersonalTodoView({super.key, required this.controller, this.isGroup, this.onOpenChat, this.membersOf});
  final PersonalSpaceController controller;

  /// Cuộc trò chuyện có phải nhóm không (lọc "Nhóm", hiện "Giao cho"); null = không biết.
  final bool? Function(String conversationId)? isGroup;
  final Future<void> Function(String conversationId, String? title)? onOpenChat;
  final Future<List<ConnectParticipant>> Function(String conversationId)? membersOf;

  @override
  State<PersonalTodoView> createState() => _PersonalTodoViewState();
}

class _PersonalTodoViewState extends State<PersonalTodoView> {
  final _add = TextEditingController();
  PersonalTodoFilter _filter = PersonalTodoFilter.all;
  bool _adding = false;

  PersonalTodoStore get _store => widget.controller.todos;

  @override
  void initState() {
    super.initState();
    _store.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _store.open == null) unawaited(_store.load());
    });
  }

  @override
  void dispose() {
    _store.removeListener(_onChange);
    _add.dispose();
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  void _setFilter(int i) {
    setState(() => _filter = PersonalTodoFilter.values[i]);
    if (_filter == PersonalTodoFilter.done) unawaited(_store.load(done: true));
  }

  void _toast(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _quickAdd() async {
    final title = _add.text.trim();
    if (title.isEmpty || _adding) return;
    setState(() => _adding = true);
    try {
      final now = _store.clock();
      await _store.create(title: title, dueAt: _filter == PersonalTodoFilter.today ? DateTime(now.year, now.month, now.day) : null, allDay: _filter == PersonalTodoFilter.today);
      _add.clear();
    } catch (e) {
      _toast(personalTodoErrorText(e));
    } finally {
      if (mounted) setState(() => _adding = false);
    }
  }

  Future<void> _toggle(ConnectPersonalTodo t, bool v) async {
    try {
      await _store.setDone(t, v);
    } catch (e) {
      _toast(personalTodoErrorText(e));
    }
  }

  Future<void> _edit(ConnectPersonalTodo t) => PersonalTodoSheet.show(
    context,
    widget.controller,
    todo: t,
    group: t.shared && (widget.isGroup?.call(t.conversationId!) ?? false),
    membersOf: widget.membersOf,
  );

  Future<void> _refresh() async {
    await _store.load();
    if (_filter == PersonalTodoFilter.done) await _store.load(done: true);
  }

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final list = personalTodosFor(_store, _filter, isGroup: widget.isGroup);
    final loaded = _filter == PersonalTodoFilter.done ? _store.done != null : _store.open != null;
    final dueToday = personalTodosFor(_store, PersonalTodoFilter.today).length;
    return Column(
      children: [
        CxChips(key: const Key('todoFilters'), keyPrefix: 'todoFilter_', labels: kPersonalTodoFilterLabels, index: _filter.index, onChanged: _setFilter, badges: [0, dueToday, 0, 0]),
        if (_filter != PersonalTodoFilter.done)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 8, 6),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const Key('todoQuickAdd'),
                    controller: _add,
                    textInputAction: TextInputAction.done,
                    maxLength: 200,
                    onSubmitted: (_) => unawaited(_quickAdd()),
                    style: TextStyle(fontSize: 15, color: p.ink),
                    decoration: InputDecoration(
                      hintText: 'Thêm việc',
                      counterText: '',
                      isDense: true,
                      filled: true,
                      fillColor: p.field,
                      prefixIcon: Icon(LucideIcons.plus, size: 18, color: p.muted),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ),
                IconButton(
                  key: const Key('todoQuickAddButton'),
                  tooltip: 'Thêm',
                  constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                  onPressed: _adding ? null : () => unawaited(_quickAdd()),
                  icon: _adding
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(LucideIcons.send, size: 20, color: p.ink),
                ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: !loaded
                ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: const [Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))])
                : list.isEmpty
                ? ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        key: const Key('todoEmpty'),
                        padding: const EdgeInsets.fromLTRB(24, 48, 24, 24),
                        child: Column(
                          children: [
                            BrandSlotIcon.lucide(MobileIconSlots.connectPortalTabTodo, LucideIcons.listTodo, size: 40, color: p.muted),
                            const SizedBox(height: 10),
                            Text(_filter == PersonalTodoFilter.done ? 'Chưa có việc xong' : 'Chưa có việc', style: TextStyle(color: p.muted, fontSize: 15)),
                          ],
                        ),
                      ),
                    ],
                  )
                : ListView.separated(
                    key: const Key('todoList'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: list.length,
                    separatorBuilder: (_, _) => Divider(height: 1, indent: 52, color: p.line),
                    itemBuilder: (context, i) {
                      final t = list[i];
                      final open = widget.onOpenChat;
                      return PersonalTodoTile(
                        todo: t,
                        now: _store.clock(),
                        onToggle: (v) => unawaited(_toggle(t, v)),
                        onTap: () => unawaited(_edit(t)),
                        onOpenChat: open == null || !t.shared ? null : () => unawaited(open(t.conversationId!, t.conversationTitle)),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }
}

/// Bảng thêm / sửa một việc: tên, ghi chú, hạn (ngày, giờ, cả ngày), giao cho (chỉ việc của nhóm), xoá (người tạo).
class PersonalTodoSheet extends StatefulWidget {
  const PersonalTodoSheet({
    super.key,
    required this.controller,
    this.todo,
    this.conversationId,
    this.group = false,
    this.initialTitle,
    this.sourceMessageId,
    this.membersOf,
  });

  final PersonalSpaceController controller;

  /// Việc đang sửa (null = thêm mới).
  final ConnectPersonalTodo? todo;

  /// Thêm mới vào cuộc trò chuyện này (việc chung).
  final String? conversationId;

  /// Cuộc trò chuyện là nhóm: có "Giao cho".
  final bool group;
  final String? initialTitle;
  final String? sourceMessageId;
  final Future<List<ConnectParticipant>> Function(String conversationId)? membersOf;

  /// Mở bảng; trả việc vừa thêm / sửa (null = đóng, đã xoá).
  static Future<ConnectPersonalTodo?> show(
    BuildContext context,
    PersonalSpaceController controller, {
    ConnectPersonalTodo? todo,
    String? conversationId,
    bool group = false,
    String? initialTitle,
    String? sourceMessageId,
    Future<List<ConnectParticipant>> Function(String conversationId)? membersOf,
  }) => showModalBottomSheet<ConnectPersonalTodo>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (_) => PersonalTodoSheet(
      controller: controller,
      todo: todo,
      conversationId: conversationId,
      group: group,
      initialTitle: initialTitle,
      sourceMessageId: sourceMessageId,
      membersOf: membersOf,
    ),
  );

  @override
  State<PersonalTodoSheet> createState() => _PersonalTodoSheetState();
}

class _PersonalTodoSheetState extends State<PersonalTodoSheet> {
  late final ConnectPersonalTodo? _t = widget.todo;
  late final TextEditingController _title = TextEditingController(text: _t?.title ?? _clip(widget.initialTitle ?? ''));
  late final TextEditingController _note = TextEditingController(text: _t?.note ?? '');
  late DateTime? _day = _t?.dueDay;
  late TimeOfDay? _time = _t == null || _t.allDay || _t.dueAt == null ? null : TimeOfDay.fromDateTime(_t.dueAt!.toLocal());
  late bool _allDay = _t?.allDay ?? true;
  late PersonalTodoPerson? _assignee = _t?.assignee;
  List<ConnectParticipant>? _members;
  bool _busy = false;
  String? _error;

  static String _clip(String s) {
    final t = s.trim().replaceAll(RegExp(r'\s+'), ' ');
    return t.length > 200 ? t.substring(0, 200) : t;
  }

  bool get _editing => _t != null;
  bool get _canEdit => _t?.canEdit ?? true;
  String? get _conversationId => _t?.conversationId ?? widget.conversationId;
  bool get _showAssignee => widget.group && (_conversationId ?? '').isNotEmpty;
  PersonalTodoStore get _store => widget.controller.todos;
  String? get _meId => widget.controller.session?.accountId;

  @override
  void initState() {
    super.initState();
    if (_showAssignee) unawaited(_loadMembers());
  }

  @override
  void dispose() {
    _title.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _loadMembers() async {
    final id = _conversationId!;
    final load = widget.membersOf ?? (cid) => personalConversationMembers(widget.controller, cid);
    final list = await load(id);
    if (mounted) setState(() => _members = list);
  }

  DateTime? get _dueAt {
    final d = _day;
    if (d == null) return null;
    final t = _time;
    if (_allDay || t == null) return DateTime(d.year, d.month, d.day);
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  Future<void> _pickDay() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
    );
    if (picked != null && mounted) setState(() => _day = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0));
    if (picked != null && mounted) {
      setState(() {
        _time = picked;
        _allDay = false;
      });
    }
  }

  Future<void> _pickAssignee() async {
    final p = ConnectPalette.of(context);
    final members = _members ?? const <ConnectParticipant>[];
    final me = _meId;
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      backgroundColor: p.bg,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            ListTile(
              key: const Key('todoAssigneeNone'),
              minTileHeight: 52,
              leading: Icon(LucideIcons.userX, color: p.muted),
              title: const Text('Không giao'),
              onTap: () => Navigator.pop(ctx, false),
            ),
            for (final m in members)
              ListTile(
                key: Key('todoAssignee_${m.id}'),
                minTileHeight: 52,
                leading: CxAvatar(seed: m.id, name: m.displayName, size: 34),
                title: Text(m.id == me ? '${m.displayName} (Tôi)' : m.displayName, maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: _assignee?.id == m.id ? Icon(LucideIcons.check, color: p.ink) : null,
                onTap: () => Navigator.pop(ctx, m),
              ),
          ],
        ),
      ),
    );
    if (!mounted || picked == null) return;
    setState(() => _assignee = picked is ConnectParticipant ? PersonalTodoPerson(id: picked.id, displayName: picked.displayName) : null);
  }

  Future<void> _save() async {
    final title = _title.text.trim();
    if (title.isEmpty) {
      setState(() => _error = 'Nhập tên việc');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final t = _t;
      ConnectPersonalTodo saved;
      if (t == null) {
        saved = await _store.create(
          title: title,
          note: _note.text,
          dueAt: _dueAt,
          allDay: _allDay || _time == null,
          conversationId: widget.conversationId,
          assigneeId: _showAssignee ? _assignee?.id : null,
          sourceMessageId: widget.sourceMessageId,
        );
      } else {
        final due = _dueAt;
        final allDay = _allDay || _time == null;
        final dueChanged = due != (t.allDay ? t.dueDay : t.dueAt?.toLocal()) || (due != null && allDay != t.allDay);
        final noteText = _note.text.trim();
        saved = await _store.update(
          t,
          title: title != t.title ? title : null,
          note: noteText != (t.note ?? '').trim() ? noteText : null,
          dueAt: dueChanged ? due : null,
          allDay: dueChanged && due != null ? allDay : null,
          clearDue: dueChanged && due == null,
          assigneeId: _showAssignee && _assignee != null && _assignee!.id != t.assignee?.id ? _assignee!.id : null,
          clearAssignee: _showAssignee && _assignee == null && t.assignee != null,
        );
      }
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      if (mounted) setState(() => _error = personalTodoErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleDone() async {
    final t = _t;
    if (t == null) return;
    setState(() => _busy = true);
    try {
      await _store.setDone(t, !t.done);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = personalTodoErrorText(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final t = _t;
    if (t == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xoá việc này?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Huỷ')),
          TextButton(key: const Key('todoDeleteConfirm'), onPressed: () => Navigator.pop(ctx, true), child: const Text('Xoá')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _store.remove(t);
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = personalTodoErrorText(e, fallback: 'Không xoá được'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pill(ConnectPalette p, {required Key key, required IconData icon, required String text, VoidCallback? onTap, bool active = false}) => Material(
    color: active ? p.brandSoft : p.field,
    borderRadius: BorderRadius.circular(12),
    child: InkWell(
      key: key,
      borderRadius: BorderRadius.circular(12),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 40),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: p.ink),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(fontSize: 14, color: p.ink, fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = ConnectPalette.of(context);
    final canEdit = _canEdit && !_busy;
    final day = _day;
    final preview = day == null
        ? null
        : personalTodoDueLabel(ConnectPersonalTodo(id: '', title: '', dueAt: _allDay || _time == null ? DateTime.utc(day.year, day.month, day.day).subtract(const Duration(hours: 7)) : _dueAt, allDay: _allDay || _time == null), DateTime.now());
    // Nền là Material (không phải DecoratedBox có màu): dòng ListTile / SwitchListTile vẽ được hiệu ứng chạm.
    return Material(
      color: p.bg,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
      child: Padding(
      padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.of(context).viewInsets.bottom + 12),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          child: Column(
            key: const Key('todoSheet'),
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: Container(width: 40, height: 4, decoration: BoxDecoration(color: p.line, borderRadius: BorderRadius.circular(2)))),
              const SizedBox(height: 12),
              Text(_editing ? 'Việc cần làm' : 'Tạo việc', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: p.ink)),
              const SizedBox(height: 12),
              TextField(
                key: const Key('todoTitle'),
                controller: _title,
                enabled: canEdit,
                autofocus: !_editing && (widget.initialTitle ?? '').isEmpty,
                maxLength: 200,
                textInputAction: TextInputAction.next,
                style: TextStyle(fontSize: 16, color: p.ink),
                decoration: p.input('Tên việc').copyWith(counterText: ''),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const Key('todoNote'),
                controller: _note,
                enabled: canEdit,
                minLines: 1,
                maxLines: 4,
                maxLength: 2000,
                style: TextStyle(fontSize: 15, color: p.ink),
                decoration: p.input('Ghi chú').copyWith(counterText: ''),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _pill(p, key: const Key('todoDueDate'), icon: LucideIcons.calendar, text: preview ?? 'Hạn', active: day != null, onTap: canEdit ? _pickDay : null),
                  if (day != null && !_allDay)
                    _pill(p, key: const Key('todoDueTime'), icon: LucideIcons.clock, text: _time == null ? 'Giờ' : '${_two(_time!.hour)}:${_two(_time!.minute)}', onTap: canEdit ? _pickTime : null),
                  if (day != null && canEdit)
                    IconButton(
                      key: const Key('todoDueClear'),
                      tooltip: 'Bỏ hạn',
                      constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                      onPressed: () => setState(() {
                        _day = null;
                        _time = null;
                        _allDay = true;
                      }),
                      icon: Icon(LucideIcons.x, size: 18, color: p.muted),
                    ),
                ],
              ),
              if (day != null)
                SwitchListTile(
                  key: const Key('todoAllDay'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text('Cả ngày', style: TextStyle(fontSize: 14.5, color: p.ink)),
                  value: _allDay,
                  onChanged: canEdit
                      ? (v) => setState(() {
                          _allDay = v;
                          if (!v) _time ??= const TimeOfDay(hour: 9, minute: 0);
                        })
                      : null,
                ),
              if (_showAssignee)
                ListTile(
                  key: const Key('todoAssignee'),
                  contentPadding: EdgeInsets.zero,
                  minTileHeight: 48,
                  leading: _assignee == null
                      ? Icon(LucideIcons.userRound, color: p.muted)
                      : CxAvatar(seed: _assignee!.id, name: _assignee!.displayName, imageUrl: _assignee!.avatarUrl, size: 30),
                  title: Text('Giao cho', style: TextStyle(fontSize: 14.5, color: p.muted)),
                  trailing: Text(
                    _assignee == null ? 'Chưa giao' : (_assignee!.id == _meId ? 'Tôi' : _assignee!.displayName),
                    style: TextStyle(fontSize: 14.5, color: p.ink, fontWeight: FontWeight.w600),
                  ),
                  onTap: canEdit && _members != null ? _pickAssignee : null,
                ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(_error!, key: const Key('todoError'), style: TextStyle(color: p.danger, fontSize: 13)),
                ),
              const SizedBox(height: 12),
              Row(
                children: [
                  if (_editing && (_t?.canDelete ?? false))
                    TextButton.icon(
                      key: const Key('todoDelete'),
                      style: TextButton.styleFrom(foregroundColor: p.danger, minimumSize: const Size(48, 48)),
                      onPressed: _busy ? null : _delete,
                      icon: const Icon(LucideIcons.trash2, size: 18),
                      label: const Text('Xoá'),
                    ),
                  const Spacer(),
                  if (_editing && !_canEdit)
                    SizedBox(
                      width: 140,
                      child: FilledButton(
                        key: const Key('todoToggleDone'),
                        style: p.primary(height: 48),
                        onPressed: _busy ? null : _toggleDone,
                        child: Text(_t!.done ? 'Mở lại' : 'Xong'),
                      ),
                    )
                  else
                    SizedBox(
                      width: 140,
                      child: FilledButton(
                        key: const Key('todoSave'),
                        style: p.primary(height: 48),
                        onPressed: canEdit ? _save : null,
                        child: _busy ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.2, color: p.onBrand)) : const Text('Lưu'),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
      ),
    );
  }
}

/// "Tạo việc" từ một tin nhắn (menu nhấn giữ của tin trong chat cá nhân): tên = chữ của tin, gắn tin nguồn, việc chung của cuộc đó.
Future<void> showPersonalTodoFromMessage(
  BuildContext context,
  PersonalSpaceController controller, {
  required String conversationId,
  required String messageId,
  required String text,
  bool group = false,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final saved = await PersonalTodoSheet.show(context, controller, conversationId: conversationId, group: group, initialTitle: text, sourceMessageId: messageId);
  if (saved != null) messenger?.showSnackBar(const SnackBar(content: Text('Đã tạo việc'), behavior: SnackBarBehavior.floating));
}

/// Khối "Việc cần làm" trong màn thông tin hội thoại cá nhân: việc đang mở của cuộc này (ô chọn để xong, bấm để sửa), đã xong (thu gọn),
/// "Thêm việc". Máy chủ chưa có "Việc cần làm": ẩn cả khối.
class PersonalChatTodosCard extends StatefulWidget {
  const PersonalChatTodosCard({super.key, required this.controller, required this.conversationId, this.group = false, this.membersOf});
  final PersonalSpaceController controller;
  final String conversationId;
  final bool group;
  final Future<List<ConnectParticipant>> Function(String conversationId)? membersOf;

  @override
  State<PersonalChatTodosCard> createState() => _PersonalChatTodosCardState();
}

class _PersonalChatTodosCardState extends State<PersonalChatTodosCard> {
  List<ConnectPersonalTodo>? _items;
  bool _showDone = false;

  PersonalTodoStore get _store => widget.controller.todos;

  @override
  void initState() {
    super.initState();
    _store.revision.addListener(_load);
    unawaited(_load());
  }

  @override
  void dispose() {
    _store.revision.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    final list = await _store.forConversation(widget.conversationId, status: PersonalTodoStatus.all);
    if (mounted) setState(() => _items = list);
  }

  Future<void> _toggle(ConnectPersonalTodo t, bool v) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    setState(() => _items = [for (final x in _items ?? const <ConnectPersonalTodo>[]) x.id == t.id ? x.copyWith(done: v) : x]);
    try {
      await _store.setDone(t, v);
    } catch (e) {
      messenger?.showSnackBar(SnackBar(content: Text(personalTodoErrorText(e)), behavior: SnackBarBehavior.floating));
      unawaited(_load());
    }
  }

  Future<void> _open([ConnectPersonalTodo? t]) =>
      PersonalTodoSheet.show(context, widget.controller, todo: t, conversationId: widget.conversationId, group: widget.group, membersOf: widget.membersOf);

  @override
  Widget build(BuildContext context) {
    if (_store.unavailable) return const SizedBox.shrink();
    final items = _items ?? const <ConnectPersonalTodo>[];
    final open = [for (final t in items) if (!t.done) t];
    final done = [for (final t in items) if (t.done) t];
    final now = _store.clock();
    Widget tile(ConnectPersonalTodo t) =>
        PersonalTodoTile(todo: t, now: now, showChat: false, onToggle: (v) => unawaited(_toggle(t, v)), onTap: () => unawaited(_open(t)));
    return Padding(
      key: const Key('chatTodos'),
      padding: const EdgeInsets.only(top: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ChatInfoSectionLabel(open.isEmpty ? 'Việc cần làm' : 'Việc cần làm (${open.length})'),
          ChatInfoCard(
            dividerIndent: 52,
            children: [
              for (final t in open) tile(t),
              if (done.isNotEmpty)
                ChatInfoTile(
                  key: const Key('chatTodosDone'),
                  icon: LucideIcons.circleCheck,
                  title: 'Đã xong (${done.length})',
                  showChevron: false,
                  trailing: Icon(_showDone ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 18),
                  onTap: () => setState(() => _showDone = !_showDone),
                ),
              if (_showDone) for (final t in done) tile(t),
              ChatInfoTile(
                key: const Key('chatTodoAdd'),
                slot: MobileIconSlots.connectPortalTabTodo,
                icon: LucideIcons.listPlus,
                title: 'Thêm việc',
                onTap: () => unawaited(_open()),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
