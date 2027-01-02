import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../auth/presentation/widgets/login_theme_widgets.dart' show LoginLogo;
import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart' show connectRsvps, connectRsvpLabels;
import '../../personal/data/personal_space_controller.dart';
import '../../personal/data/personal_todo_store.dart';
import '../../personal/domain/personal_models.dart';
import '../../personal/domain/personal_todo_models.dart';
import '../../personal/presentation/personal_todos.dart';
import '../chat/connect_group_avatar.dart';
import '../connect_list_tile.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import 'customer_inbox_controller.dart';

/// Phần đầu Trang chủ: logo + tên (một doanh nghiệp: logo, tên, màu của công ty; nhiều: ERP Connect) và ảnh của mình.
class CustomerHomeBrand {
  const CustomerHomeBrand({required this.title, this.logoUrl, this.accent, this.company = false, this.avatarSeed = '', this.avatarName = '', this.avatarUrl});
  final String title;
  final String? logoUrl;
  final Color? accent;

  /// Tên / logo của MỘT doanh nghiệp (false = ERP Connect).
  final bool company;
  final String avatarSeed;
  final String avatarName;
  final String? avatarUrl;
}

/// Tab Trang chủ của khách (02/01/2027, mẫu của sếp, thương hiệu ERP Connect + màu / logo công ty): thanh đầu (logo, ảnh), hàng nút nhanh
/// Chat · Gọi · To do · Lịch · Thêm, rồi "Việc hôm nay" (ô chọn để xong), "Lịch hôm nay", "Sự kiện sắp tới" (RSVP), "Gần đây" (chat mới).
/// Không có tin / bảng tin mạng xã hội.
class CustomerHomeTab extends StatefulWidget {
  const CustomerHomeTab({
    super.key,
    required this.inbox,
    required this.brand,
    required this.personal,
    required this.onChat,
    required this.onTodo,
    required this.onMore,
    required this.onCalls,
    required this.onCalendar,
    required this.onOpenThread,
    this.onOpenConversation,
  });

  final CustomerInboxController inbox;
  final CustomerHomeBrand brand;

  /// Vùng Cá nhân (null: chưa có tài khoản): không có Việc / Lịch / Sự kiện.
  final PersonalSpaceController? personal;
  final VoidCallback onChat;
  final VoidCallback onTodo;
  final VoidCallback onMore;
  final VoidCallback onCalls;
  final VoidCallback onCalendar;
  final Future<void> Function(CustomerThread thread) onOpenThread;

  /// Mở một hội thoại cá nhân theo mã (chip cuộc trò chuyện của việc, sự kiện).
  final Future<void> Function(String conversationId, String? title)? onOpenConversation;

  @override
  State<CustomerHomeTab> createState() => _CustomerHomeTabState();
}

class _CustomerHomeTabState extends State<CustomerHomeTab> {
  List<PersonalEventItem>? _events;
  final Set<String> _rsvpBusy = {};

  PersonalSpaceController? get _p => widget.personal;

  @override
  void initState() {
    super.initState();
    widget.inbox.addListener(_onChange);
    _p?.todos.addListener(_onChange);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = _p;
      if (p != null && p.todos.open == null) unawaited(p.todos.load());
      unawaited(_loadEvents());
    });
  }

  @override
  void didUpdateWidget(covariant CustomerHomeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.inbox != widget.inbox) {
      oldWidget.inbox.removeListener(_onChange);
      widget.inbox.addListener(_onChange);
    }
    if (oldWidget.personal != widget.personal) {
      oldWidget.personal?.todos.removeListener(_onChange);
      widget.personal?.todos.addListener(_onChange);
    }
  }

  @override
  void dispose() {
    widget.inbox.removeListener(_onChange);
    _p?.todos.removeListener(_onChange);
    super.dispose();
  }

  void _onChange() {
    if (mounted) setState(() {});
  }

  Future<void> _loadEvents() async {
    final p = _p;
    if (p == null) return;
    try {
      if (!await p.ensureSession()) return;
      final list = await p.api.events(upcoming: true);
      list.sort((a, b) {
        final x = a.startAt;
        final y = b.startAt;
        if (x == null && y == null) return 0;
        if (x == null) return 1;
        if (y == null) return -1;
        return x.compareTo(y);
      });
      if (mounted) setState(() => _events = list);
    } catch (_) {
      if (mounted) setState(() => _events = const []);
    }
  }

  Future<void> _refresh() async {
    await Future.wait([
      widget.inbox.reload(silent: true),
      if (_p != null) _p!.todos.load(),
      _loadEvents(),
    ]);
  }

  void _toast(String text) => ScaffoldMessenger.maybeOf(context)?.showSnackBar(SnackBar(content: Text(text), behavior: SnackBarBehavior.floating));

  Future<void> _toggle(ConnectPersonalTodo t, bool v) async {
    try {
      await _p!.todos.setDone(t, v);
    } catch (e) {
      _toast(personalTodoErrorText(e));
    }
  }

  /// "Tham gia / Có thể / Không" của một sự kiện nhóm (API sự kiện của nhóm cá nhân, thẻ cá nhân).
  Future<void> _rsvp(PersonalEventItem e, String? response) async {
    final p = _p;
    if (p == null) return;
    final api = ConnectGroupW3Api.forRepository(p.personalChatRepository);
    if (api == null) return;
    setState(() => _rsvpBusy.add(e.id));
    try {
      final v = await api.rsvp(e.conversationId, e.id, response);
      if (!mounted) return;
      setState(() {
        _events = [
          for (final x in _events ?? const <PersonalEventItem>[])
            x.id == e.id
                ? PersonalEventItem(
                    id: x.id,
                    conversationId: x.conversationId,
                    title: x.title,
                    groupTitle: x.groupTitle,
                    startAt: x.startAt,
                    timeLabel: x.timeLabel,
                    location: x.location,
                    emoji: x.emoji,
                    myRsvp: v.myRsvp,
                    goingCount: v.rsvpYes,
                  )
                : x,
        ];
      });
    } catch (_) {
      _toast('Không lưu được');
    } finally {
      if (mounted) setState(() => _rsvpBusy.remove(e.id));
    }
  }

  static DateTime _day(DateTime t) {
    final l = t.toLocal();
    return DateTime(l.year, l.month, l.day);
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _when(PersonalEventItem e, {bool withDay = true}) {
    final d = e.startAt?.toLocal();
    final parts = <String>[
      if (d != null && withDay) '${_two(d.day)}/${_two(d.month)}',
      if ((e.timeLabel ?? '').trim().isNotEmpty) e.timeLabel!.trim() else if (d != null && (d.hour != 0 || d.minute != 0)) '${_two(d.hour)}:${_two(d.minute)}',
    ];
    return parts.join(' · ');
  }

  /// Sự kiện mình đã trả lời (máy chủ cá nhân cũ ghi `going`).
  static String? _mine(PersonalEventItem e) => e.myRsvp == 'going' ? 'yes' : e.myRsvp;

  Widget _header(BuildContext context) {
    final b = widget.brand;
    final logo = b.company
        ? CxBrandTile(key: const Key('homeLogo'), name: b.title, imageUrl: b.logoUrl, size: 34, colors: CxPalette.tileFor(b.accent))
        : const SizedBox(key: Key('homeLogo'), width: 34, height: 34, child: LoginLogo(size: 34));
    return CxTopBar(
      key: const Key('cxHomeBar'),
      title: b.title,
      showBack: false,
      leading: logo,
      actions: [
        Padding(
          padding: const EdgeInsets.only(right: 6),
          child: InkWell(
            key: const Key('homeAvatar'),
            customBorder: const CircleBorder(),
            onTap: widget.onMore,
            child: Padding(padding: const EdgeInsets.all(6), child: CxAvatar(seed: b.avatarSeed, name: b.avatarName, imageUrl: b.avatarUrl, size: 34)),
          ),
        ),
      ],
    );
  }

  Widget _quick() {
    Widget item(String id, String label, IconData icon, String slot, VoidCallback onTap) => Expanded(
      child: InkWell(
        key: Key('homeQuick_$id'),
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: const BoxDecoration(color: Cx.tileBg, shape: BoxShape.circle),
                alignment: Alignment.center,
                child: BrandSlotIcon.lucide(slot, icon, size: 21, color: Cx.tileInk),
              ),
              const SizedBox(height: 6),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: Cx.text, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
    );
    return Padding(
      key: const Key('homeQuick'),
      padding: const EdgeInsets.fromLTRB(6, 8, 6, 4),
      child: Row(
        children: [
          item('chat', 'Chat', LucideIcons.messageCircle, MobileIconSlots.connectPortalTabChat, widget.onChat),
          item('call', 'Gọi', LucideIcons.phone, MobileIconSlots.connectPortalCall, widget.onCalls),
          item('todo', 'To do', LucideIcons.listTodo, MobileIconSlots.connectPortalTabTodo, widget.onTodo),
          item('calendar', 'Lịch', LucideIcons.calendar, MobileIconSlots.connectPortalPersonalCalendar, widget.onCalendar),
          item('more', 'Thêm', LucideIcons.layoutGrid, MobileIconSlots.connectPortalTabMore, widget.onMore),
        ],
      ),
    );
  }

  Widget _sectionHead(String title, {Key? key, VoidCallback? onAll, int count = 0}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 16, 8, 4),
    child: Row(
      children: [
        Expanded(
          child: Row(
            children: [
              Flexible(child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: Cx.text))),
              if (count > 0) ...[const SizedBox(width: 6), CxBadge(count)],
            ],
          ),
        ),
        if (onAll != null)
          TextButton(
            key: key,
            style: TextButton.styleFrom(foregroundColor: Cx.link, minimumSize: const Size(48, 40), padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: onAll,
            child: const Text('Xem tất cả', style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
          ),
      ],
    ),
  );

  Widget _muted(String text, {Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
    child: Text(text, style: const TextStyle(color: Cx.muted, fontSize: 13.5)),
  );

  List<Widget> _todos() {
    final p = _p;
    if (p == null) return const [];
    final store = p.todos;
    final now = store.clock();
    final today = store.today;
    final dueCount = [for (final t in today) if (t.isOverdue(now) || t.isDueToday(now)) t].length;
    final shown = today.take(5).toList();
    return [
      _sectionHead('Việc hôm nay', key: const Key('homeTodosAll'), onAll: widget.onTodo, count: dueCount),
      if (store.open == null)
        const Padding(padding: EdgeInsets.all(12), child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))))
      else if (shown.isEmpty)
        _muted('Không có việc', key: const Key('homeTodosEmpty'))
      else
        for (final t in shown)
          PersonalTodoTile(
            key: Key('homeTodo_${t.id}'),
            todo: t,
            now: now,
            onToggle: (v) => unawaited(_toggle(t, v)),
            onTap: widget.onTodo,
            onOpenChat: widget.onOpenConversation == null || !t.shared ? null : () => unawaited(widget.onOpenConversation!(t.conversationId!, t.conversationTitle)),
          ),
    ];
  }

  List<Widget> _calendar() {
    if (_p == null) return const [];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final events = _events;
    final todays = [for (final e in events ?? const <PersonalEventItem>[]) if (e.startAt != null && _day(e.startAt!) == today) e];
    return [
      _sectionHead('Lịch hôm nay', key: const Key('homeCalendarAll'), onAll: widget.onCalendar),
      if (events == null)
        const SizedBox(height: 8)
      else if (todays.isEmpty)
        _muted('Không có lịch', key: const Key('homeCalendarEmpty'))
      else
        for (final e in todays)
          ListTile(
            key: Key('homeToday_${e.id}'),
            minTileHeight: 52,
            contentPadding: const EdgeInsets.symmetric(horizontal: 16),
            leading: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: Cx.tileBg, borderRadius: BorderRadius.circular(10)),
              alignment: Alignment.center,
              child: const Icon(LucideIcons.calendarDays, size: 19, color: Cx.tileInk),
            ),
            title: Text(e.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: Cx.text, fontSize: 14.5)),
            subtitle: Text(
              [_when(e, withDay: false), e.groupTitle].where((x) => x.trim().isNotEmpty).join(' · '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Cx.muted, fontSize: 12.5),
            ),
            onTap: widget.onOpenConversation == null ? null : () => unawaited(widget.onOpenConversation!(e.conversationId, e.groupTitle)),
          ),
    ];
  }

  List<Widget> _upcoming() {
    if (_p == null) return const [];
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final later = [for (final e in _events ?? const <PersonalEventItem>[]) if (e.startAt == null || _day(e.startAt!).isAfter(today)) e].take(3).toList();
    if (later.isEmpty) return const [];
    return [
      _sectionHead('Sự kiện sắp tới'),
      for (final e in later) _eventCard(e),
    ];
  }

  Widget _eventCard(PersonalEventItem e) {
    final mine = _mine(e);
    final busy = _rsvpBusy.contains(e.id);
    final when = _when(e);
    return Padding(
      key: Key('homeEvent_${e.id}'),
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 6),
      child: Material(
        color: Cx.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14), side: const BorderSide(color: Cx.borderStrong)),
        child: Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          InkWell(
            onTap: widget.onOpenConversation == null ? null : () => unawaited(widget.onOpenConversation!(e.conversationId, e.groupTitle)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(e.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, color: Cx.text, fontSize: 15)),
                const SizedBox(height: 2),
                Text(
                  [when, if ((e.location ?? '').trim().isNotEmpty) e.location!.trim(), e.groupTitle].where((x) => x.trim().isNotEmpty).join(' · '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Cx.muted, fontSize: 12.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in connectRsvps)
                ChoiceChip(
                  key: Key('homeRsvp_${e.id}_$r'),
                  label: Text(connectRsvpLabels[r]!.label),
                  selected: mine == r,
                  showCheckmark: false,
                  selectedColor: Cx.tileBg,
                  backgroundColor: Cx.n100,
                  side: BorderSide.none,
                  labelStyle: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: mine == r ? Cx.tileInk : Cx.textSub),
                  visualDensity: VisualDensity.compact,
                  onSelected: busy ? null : (_) => unawaited(_rsvp(e, mine == r ? null : r)),
                ),
            ],
          ),
        ],
      ),
        ),
      ),
    );
  }

  Widget _threadAvatar(CustomerThread t) {
    final c = t.conversation;
    if (c.isGroup) return ConnectConversationAvatar(name: c.title, conversationId: c.id, group: true, avatarVersion: c.avatarVersion, repository: widget.inbox.repositoryOf(t), size: 44);
    return CxAvatar(seed: c.peerId ?? t.staff?.id ?? t.title, name: t.realName, size: 44);
  }

  List<Widget> _recent() {
    final items = widget.inbox.items.take(4).toList();
    return [
      _sectionHead('Gần đây', key: const Key('homeRecentAll'), onAll: widget.onChat),
      if (items.isEmpty)
        _muted(widget.inbox.loading ? '' : 'Chưa có tin nhắn', key: const Key('homeRecentEmpty'))
      else
        for (final t in items)
          ConnectThreadTile(
            key: Key('homeRecent_${t.key}'),
            avatar: _threadAvatar(t),
            title: t.title,
            preview: connectPreviewText(t.conversation, selfId: t.session.accountId, alwaysSender: !t.conversation.personalDirect && !t.isPersonal),
            time: t.conversation.lastMessageAt ?? t.conversation.lastMessage?.createdAt ?? t.conversation.createdAt,
            unread: t.conversation.unreadCount,
            markedUnread: t.conversation.markedUnread,
            pinned: t.conversation.pinned,
            muted: t.conversation.isMutedNow,
            onTap: () => unawaited(widget.onOpenThread(t)),
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: PreferredSize(preferredSize: const Size.fromHeight(56), child: _header(context)),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: RefreshIndicator(
          color: Cx.accentStrong,
          onRefresh: _refresh,
          child: ListView(
            key: const Key('cxHome'),
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.only(bottom: 24),
            children: [
              _quick(),
              ..._todos(),
              ..._calendar(),
              ..._upcoming(),
              ..._recent(),
            ],
          ),
        ),
      ),
    );
  }
}
