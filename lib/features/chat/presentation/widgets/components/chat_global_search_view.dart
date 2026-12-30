import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:provider/provider.dart';

import '../../../../../core/theme/colors.dart';
import '../../../../../shared/utils/search_highlight.dart';
import '../../../../../shared/widgets/user_avatar.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';
import '../../providers/chat_provider.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_saved_internal.dart' show internalConversationTitle;
import '../../thread/chat_search_rank.dart';
import 'chat_attachment_widgets.dart';

/// Mở khung chat của [conversation] (tên [title]); [messageId] có thì cuộn tới tin đó.
typedef ChatSearchThreadOpener = void Function(ChatConversation conversation, String title, String? messageId);

/// Kiểu tô chữ khớp trong kết quả tìm.
const TextStyle kChatSearchHighlight = TextStyle(fontWeight: FontWeight.w800, color: WebPalette.neutral900, backgroundColor: WebPalette.primary100Xfef3c7);

/// Giờ của một kết quả tìm: hôm nay HH:mm, trong năm dd/MM, năm khác dd/MM/yyyy.
String chatSearchTime(String raw, {DateTime? now}) {
  final parsed = DateTime.tryParse(raw);
  if (parsed == null) return '';
  final t = parsed.toLocal();
  final n = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  if (t.year == n.year && t.month == n.month && t.day == n.day) return '${two(t.hour)}:${two(t.minute)}';
  if (t.year == n.year) return '${two(t.day)}/${two(t.month)}';
  return '${two(t.day)}/${two(t.month)}/${t.year}';
}

/// Kết quả tìm kiểu Zalo của danh sách chat nội bộ (khi ô tìm có từ [kChatSearchMinChars] ký tự): tab Tất cả · Liên hệ · Tin nhắn · File.
/// Liên hệ lọc tại máy (người trong danh bạ + nhóm, không phân biệt dấu); Tin nhắn và File hỏi máy chủ (chờ 300 ms sau phím cuối, yêu
/// cầu cũ bị huỷ khi gõ tiếp), Tin nhắn cuộn cuối thì tải trang cũ hơn.
class ChatGlobalSearchView extends StatefulWidget {
  const ChatGlobalSearchView({
    super.key,
    required this.query,
    required this.onOpenPerson,
    required this.onOpenThread,
    this.groups = const [],
    this.hiddenGroupIds = const {},
    this.api,
    this.fetchConversation,
    this.debounce = const Duration(milliseconds: 300),
  });

  final String query;

  /// Bấm một người: mở (hoặc tạo) chat 1-1.
  final ValueChanged<ChatPerson> onOpenPerson;
  final ChatSearchThreadOpener onOpenThread;

  /// Nhóm của tôi đã tải (`GET groups`, kể cả nhóm đã ẩn) để tìm cùng nhóm trong danh sách hội thoại.
  final List<ChatConversation> groups;
  final Set<String> hiddenGroupIds;

  /// Vắng: `ChatService().search`.
  final ChatSearchApi? api;

  /// Hỏi riêng một hội thoại không có trong danh sách (vd. đã ẩn). Vắng: `api.conversation`.
  final Future<ChatConversation?> Function(String id)? fetchConversation;
  final Duration debounce;

  @override
  State<ChatGlobalSearchView> createState() => _ChatGlobalSearchViewState();
}

class _Contact {
  const _Contact({this.person, this.group, required this.title, required this.rank});
  final ChatPerson? person;

  /// Nhóm, hoặc cuộc 1-1 với người không còn trong danh bạ.
  final ChatConversation? group;
  final String title;
  final int rank;
}

class _ChatGlobalSearchViewState extends State<ChatGlobalSearchView> with SingleTickerProviderStateMixin {
  static const int _messagePage = 20;
  static const int _fileLimit = 50;
  static const int _preview = 3;

  late final TabController _tabs = TabController(length: 4, vsync: this);
  ChatSearchApi get _api => widget.api ?? ChatService().search;

  Timer? _timer;
  CancelToken? _cancel;
  int _seq = 0;
  String _active = '';

  List<ChatMessageSearchHit> _messages = const [];
  bool _msgHasMore = false;
  String? _msgNext;
  bool _msgLoading = false;
  bool _msgLoadingMore = false;
  String? _msgError;
  String? _msgMoreError;

  List<ChatFileSearchHit> _files = const [];
  bool _fileHasMore = false;
  bool _fileLoading = false;
  String? _fileError;

  /// Hội thoại không có trong danh sách (hỏi riêng máy chủ); null = không mở được.
  final Map<String, ChatConversation?> _fetched = {};

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    _schedule(widget.query, rebuild: false);
  }

  @override
  void didUpdateWidget(covariant ChatGlobalSearchView oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Đang dựng lại sẵn: đổi trạng thái tại chỗ, không cần setState.
    if (oldWidget.query.trim() != widget.query.trim()) _schedule(widget.query, rebuild: false);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _cancel?.cancel();
    _tabs.removeListener(_onTab);
    _tabs.dispose();
    super.dispose();
  }

  void _onTab() {
    if (!_tabs.indexIsChanging && mounted) setState(() {});
  }

  /// Gõ tiếp: huỷ lần tìm đang chờ / đang chạy, chờ [ChatGlobalSearchView.debounce] (hoặc tìm ngay khi [now]) rồi tìm lại.
  void _schedule(String raw, {bool now = false, bool rebuild = true}) {
    _timer?.cancel();
    _cancel?.cancel();
    final q = raw.trim();
    final seq = ++_seq;
    final searchable = q.length >= kChatSearchMinChars;
    void mark() {
      _msgLoading = searchable;
      _fileLoading = searchable;
      _msgError = null;
      _fileError = null;
      _msgMoreError = null;
      _msgLoadingMore = false;
      if (!searchable) {
        _messages = const [];
        _files = const [];
        _msgHasMore = false;
        _fileHasMore = false;
        _msgNext = null;
      }
    }

    if (rebuild) {
      setState(mark);
    } else {
      mark();
    }
    if (!searchable) return;
    if (now) {
      unawaited(_run(q, seq));
    } else {
      _timer = Timer(widget.debounce, () => unawaited(_run(q, seq)));
    }
  }

  Future<void> _run(String q, int seq) async {
    final token = CancelToken();
    _cancel = token;
    await Future.wait([
      () async {
        try {
          final page = await _api.messages(q, limit: _messagePage, cancelToken: token);
          if (!mounted || seq != _seq) return;
          setState(() {
            _active = q;
            _messages = page.hits;
            _msgHasMore = page.hasMore && page.nextBefore != null;
            _msgNext = page.nextBefore;
            _msgLoading = false;
          });
        } catch (e) {
          if (!mounted || seq != _seq) return;
          setState(() {
            _active = q;
            _messages = const [];
            _msgHasMore = false;
            _msgNext = null;
            _msgLoading = false;
            _msgError = _errorText(e, 'Không tìm được tin nhắn.');
          });
        }
      }(),
      () async {
        try {
          final page = await _api.files(q, limit: _fileLimit, cancelToken: token);
          if (!mounted || seq != _seq) return;
          setState(() {
            _files = page.hits;
            _fileHasMore = page.hasMore;
            _fileLoading = false;
          });
        } catch (e) {
          if (!mounted || seq != _seq) return;
          setState(() {
            _files = const [];
            _fileHasMore = false;
            _fileLoading = false;
            _fileError = _errorText(e, 'Không tìm được tệp.');
          });
        }
      }(),
    ]);
    if (mounted && seq == _seq) unawaited(_resolveUnknown());
  }

  Future<void> _loadMoreMessages() async {
    final next = _msgNext;
    if (!_msgHasMore || _msgLoadingMore || next == null || _msgLoading) return;
    final seq = _seq;
    setState(() {
      _msgLoadingMore = true;
      _msgMoreError = null;
    });
    try {
      final page = await _api.messages(_active, before: next, limit: _messagePage, cancelToken: _cancel);
      if (!mounted || seq != _seq) return;
      final seen = {for (final h in _messages) h.message.id};
      final fresh = page.hits.where((h) => !seen.contains(h.message.id)).toList();
      setState(() {
        _messages = [..._messages, ...fresh];
        // Trang không có gì mới / mốc không đổi: dừng (tránh tải lặp mãi).
        _msgHasMore = page.hasMore && page.nextBefore != null && page.nextBefore != next && fresh.isNotEmpty;
        _msgNext = page.nextBefore;
        _msgLoadingMore = false;
      });
      unawaited(_resolveUnknown());
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _msgLoadingMore = false;
        _msgMoreError = _errorText(e, 'Không tải thêm được.');
      });
    }
  }

  String _errorText(Object e, String fallback) => e is ChatActionException ? e.message : fallback;

  Map<String, ChatConversation> _known(ChatProvider chat) => {
    for (final c in widget.groups) c.id: c,
    for (final c in chat.conversations) c.id: c,
    for (final e in _fetched.entries)
      if (e.value != null) e.key: e.value!,
  };

  /// Kết quả thuộc hội thoại chưa có trong danh sách (vd. đã ẩn): hỏi riêng để có tên, ảnh.
  Future<void> _resolveUnknown() async {
    final known = _known(context.read<ChatProvider>());
    final ids = <String>{
      for (final h in _messages) h.conversationId,
      for (final f in _files) f.conversationId,
    }.where((id) => id.isNotEmpty && !known.containsKey(id) && !_fetched.containsKey(id)).toList();
    if (ids.isEmpty) return;
    final fetch = widget.fetchConversation ?? _api.conversation;
    for (final id in ids) {
      _fetched[id] = null;
    }
    final results = await Future.wait(ids.map((id) async => (id, await fetch(id))));
    if (!mounted) return;
    setState(() {
      for (final (id, conv) in results) {
        _fetched[id] = conv;
      }
    });
  }

  Future<void> _openAt(String conversationId, String messageId) async {
    final chat = context.read<ChatProvider>();
    var conv = _known(chat)[conversationId];
    conv ??= await (widget.fetchConversation ?? _api.conversation)(conversationId);
    if (!mounted) return;
    if (conv == null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        const SnackBar(content: Text('Không mở được cuộc trò chuyện.'), backgroundColor: Colors.redAccent, behavior: SnackBarBehavior.floating),
      );
      return;
    }
    widget.onOpenThread(conv, internalConversationTitle(conv, chat), messageId);
  }

  List<_Contact> _contacts(ChatProvider chat, String me, String q) {
    final out = <_Contact>[];
    for (final p in chat.people) {
      if (p.id.toLowerCase() == me.toLowerCase()) continue;
      final rank = searchRank([ChatNames.searchText(p.id, p.fullName)], q);
      if (rank != null) out.add(_Contact(person: p, title: ChatNames.name(p.id, personName: p.fullName, fallback: p.email), rank: rank));
    }
    final groups = <String, ChatConversation>{
      for (final c in widget.groups) c.id: c,
      for (final c in chat.conversations)
        if (c.kind == 'group' || c.isCompanyWide) c.id: c,
    };
    // Cuộc 1-1 với người không có trong danh bạ (đã nghỉ, danh bạ chưa tải): vẫn tìm được theo tên cuộc.
    final peopleIds = {for (final p in chat.people) p.id.toLowerCase()};
    final directs = [
      for (final c in chat.conversations)
        if (c.kind == 'direct' && !peopleIds.contains((c.peerUserId ?? '').toLowerCase())) c,
    ];
    // Người kia không có trong danh bạ: tên gợi nhớ, rồi tên cuộc máy chủ gửi (nếu có), rồi cách gọi chung.
    String directTitle(ChatConversation c) {
      final title = (c.title ?? '').trim();
      return ChatNames.aliasOf(c.peerUserId) ?? (title.isNotEmpty ? title : internalConversationTitle(c, chat));
    }

    for (final g in [...groups.values, ...directs]) {
      final title = g.kind == 'direct' ? directTitle(g) : internalConversationTitle(g, chat);
      final rank = searchRank([title], q);
      if (rank != null) out.add(_Contact(group: g, title: title, rank: rank));
    }
    // Cùng hạng: người trước nhóm, giữ thứ tự danh bạ / danh sách.
    final indexed = out.asMap().entries.toList()
      ..sort((a, b) => a.value.rank != b.value.rank ? a.value.rank - b.value.rank : a.key - b.key);
    return [for (final e in indexed) e.value];
  }

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final me = context.read<AuthProvider>().userId ?? '';
    final q = widget.query.trim();
    final contacts = _contacts(chat, me, q);
    final known = _known(chat);
    final loading = _msgLoading || _fileLoading;

    final Widget body;
    switch (_tabs.index) {
      case 1:
        body = _contactsTab(contacts, chat, q);
      case 2:
        body = _messagesTab(chat, known, me, q);
      case 3:
        body = _filesTab(chat, known, me, q);
      default:
        body = _allTab(contacts, chat, known, me, q);
    }

    return Material(
      key: const Key('chatGlobalSearch'),
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            key: const Key('chatSearchTabs'),
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: WebPalette.neutral900,
            unselectedLabelColor: WebPalette.neutral500,
            labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            indicatorColor: AppColors.emerald,
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: WebPalette.neutral100,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            tabs: const [
              Tab(key: Key('chatSearchTab_all'), text: 'Tất cả'),
              Tab(key: Key('chatSearchTab_contacts'), text: 'Liên hệ'),
              Tab(key: Key('chatSearchTab_messages'), text: 'Tin nhắn'),
              Tab(key: Key('chatSearchTab_files'), text: 'File'),
            ],
          ),
          SizedBox(height: 2, child: loading ? const LinearProgressIndicator(minHeight: 2, color: AppColors.emerald, backgroundColor: Colors.transparent) : null),
          Expanded(child: body),
        ],
      ),
    );
  }

  // ---- Tab ----

  Widget _list(List<Widget> children, {Key? key}) => ListView(
    key: key,
    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
    padding: const EdgeInsets.only(bottom: 24),
    children: children,
  );

  Widget _allTab(List<_Contact> contacts, ChatProvider chat, Map<String, ChatConversation> known, String me, String q) {
    final nothing = contacts.isEmpty &&
        _messages.isEmpty &&
        _files.isEmpty &&
        !_msgLoading &&
        !_fileLoading &&
        _msgError == null &&
        _fileError == null;
    if (nothing) return _list([_emptyState()], key: const Key('chatSearchAll'));
    final msgCount = '${_messages.length}${_msgHasMore ? '+' : ''}';
    final fileCount = '${_files.length}${_fileHasMore ? '+' : ''}';
    return _list(key: const Key('chatSearchAll'), [
      if (contacts.isNotEmpty) ...[
        _header('Liên hệ (${contacts.length})'),
        for (final c in contacts.take(_preview)) _contactRow(c, chat, q),
        if (contacts.length > _preview) _seeAll('Xem tất cả liên hệ', 1),
      ],
      if (_messages.isNotEmpty || _msgLoading || _msgError != null) ...[
        _header(_messages.isEmpty ? 'Tin nhắn' : 'Tin nhắn ($msgCount)', slot: MobileIconSlots.chatSearchMessages, icon: LucideIcons.messageSquareText),
        if (_messages.isEmpty && _msgLoading) _loadingRow(),
        if (_messages.isEmpty && !_msgLoading && _msgError != null) _errorRow(_msgError!),
        for (final h in _messages.take(_preview)) _messageRow(h, chat, known, me, q),
        if (_messages.length > _preview || (_messages.isNotEmpty && _msgHasMore)) _seeAll('Xem tất cả tin nhắn', 2),
      ],
      if (_files.isNotEmpty || _fileLoading || _fileError != null) ...[
        _header(_files.isEmpty ? 'File' : 'File ($fileCount)', slot: MobileIconSlots.chatSearchFiles, icon: LucideIcons.fileText),
        if (_files.isEmpty && _fileLoading) _loadingRow(),
        if (_files.isEmpty && !_fileLoading && _fileError != null) _errorRow(_fileError!),
        for (final f in _files.take(_preview)) _fileRow(f, chat, me, q),
        if (_files.length > _preview || (_files.isNotEmpty && _fileHasMore)) _seeAll('Xem tất cả file', 3),
      ],
    ]);
  }

  Widget _contactsTab(List<_Contact> contacts, ChatProvider chat, String q) {
    if (contacts.isEmpty) return _list([_emptyState()], key: const Key('chatSearchContacts'));
    return ListView.builder(
      key: const Key('chatSearchContacts'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: contacts.length,
      itemBuilder: (_, i) => _contactRow(contacts[i], chat, q),
    );
  }

  Widget _messagesTab(ChatProvider chat, Map<String, ChatConversation> known, String me, String q) {
    if (_messages.isEmpty) {
      if (_msgLoading) return _list([_loadingRow()], key: const Key('chatSearchMessages'));
      if (_msgError != null) return _list([_errorRow(_msgError!)], key: const Key('chatSearchMessages'));
      return _list([_emptyState()], key: const Key('chatSearchMessages'));
    }
    final footer = _msgHasMore || _msgLoadingMore || _msgMoreError != null;
    return ListView.builder(
      key: const Key('chatSearchMessages'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: _messages.length + (footer ? 1 : 0),
      itemBuilder: (_, i) {
        if (i < _messages.length) return _messageRow(_messages[i], chat, known, me, q);
        if (_msgMoreError != null) return _errorRow(_msgMoreError!, retry: _loadMoreMessages);
        // Dòng cuối hiện ra (cuộn tới cuối, hoặc trang đầu chưa đầy màn): tải trang cũ hơn.
        if (!_msgLoadingMore) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _loadMoreMessages() : null);
        return _loadingRow(key: const Key('chatSearchMoreLoading'));
      },
    );
  }

  Widget _filesTab(ChatProvider chat, Map<String, ChatConversation> known, String me, String q) {
    if (_files.isEmpty) {
      if (_fileLoading) return _list([_loadingRow()], key: const Key('chatSearchFiles'));
      if (_fileError != null) return _list([_errorRow(_fileError!)], key: const Key('chatSearchFiles'));
      return _list([_emptyState()], key: const Key('chatSearchFiles'));
    }
    return ListView.builder(
      key: const Key('chatSearchFiles'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: _files.length,
      itemBuilder: (_, i) => _fileRow(_files[i], chat, me, q),
    );
  }

  // ---- Phần, trạng thái ----

  Widget _header(String text, {String? slot, IconData? icon}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Row(
      children: [
        if (slot != null && icon != null) ...[BrandSlotIcon.lucide(slot, icon, size: 15, color: WebPalette.neutral500), const SizedBox(width: 6)],
        Flexible(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral500))),
      ],
    ),
  );

  Widget _seeAll(String label, int tab) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      key: Key('chatSearchSeeAll_$tab'),
      onPressed: () => _tabs.animateTo(tab),
      style: TextButton.styleFrom(foregroundColor: AppColors.emerald, padding: const EdgeInsets.symmetric(horizontal: 16)),
      child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
    ),
  );

  Widget _loadingRow({Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: const Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.emerald)),
        SizedBox(width: 10),
        Flexible(child: Text('Đang tìm…', style: TextStyle(fontSize: 13, color: WebPalette.neutral500))),
      ],
    ),
  );

  Widget _errorRow(String text, {VoidCallback? retry}) => Padding(
    key: const Key('chatSearchError'),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
    child: Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 8,
      children: [
        Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
        TextButton(
          key: const Key('chatSearchRetry'),
          onPressed: retry ?? () => _schedule(widget.query, now: true),
          style: TextButton.styleFrom(foregroundColor: AppColors.emerald),
          child: const Text('Thử lại', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );

  Widget _emptyState() => const Padding(
    key: Key('chatSearchEmpty'),
    padding: EdgeInsets.fromLTRB(32, 48, 32, 24),
    child: Column(
      children: [
        Icon(LucideIcons.searchX, size: 30, color: WebPalette.neutral400),
        SizedBox(height: 10),
        Text('Không tìm thấy kết quả', textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: WebPalette.neutral500)),
      ],
    ),
  );

  // ---- Dòng ----

  Widget _row({required Key key, required Widget leading, required List<Widget> lines, Widget? trailing, required VoidCallback onTap}) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          leading,
          const SizedBox(width: 12),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: lines)),
          if (trailing != null) ...[const SizedBox(width: 8), trailing],
        ],
      ),
    ),
  );

  Widget _highlighted(String text, String q, {required TextStyle style, int maxLines = 1, Key? key}) => Text.rich(
    TextSpan(children: highlightSearchSpans(text, q, highlight: kChatSearchHighlight)),
    key: key,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: style,
  );

  static const TextStyle _titleStyle = TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900);
  static const TextStyle _subStyle = TextStyle(fontSize: 12.5, color: WebPalette.neutral500);

  Widget _contactRow(_Contact c, ChatProvider chat, String q) {
    final person = c.person;
    if (person != null) {
      return _row(
        key: Key('chatSearchPerson_${person.id}'),
        onTap: () => widget.onOpenPerson(person),
        leading: UserAvatar(userId: person.id, name: person.fullName, size: 40, background: WebPalette.primary500, foreground: const Color(0xFF18181B), fontSize: 14),
        lines: [
          _highlighted(c.title, q, style: _titleStyle),
          if (person.email.isNotEmpty) Text(person.email, maxLines: 1, overflow: TextOverflow.ellipsis, style: _subStyle),
        ],
      );
    }
    final g = c.group!;
    final hidden = widget.hiddenGroupIds.contains(g.id);
    return _row(
      key: Key('chatSearchGroup_${g.id}'),
      onTap: () => widget.onOpenThread(g, c.title, null),
      leading: ChatConversationAvatar(conversation: g, displayName: c.title, size: 40),
      lines: [
        _highlighted(c.title, q, style: _titleStyle),
        if (g.kind != 'direct')
          Text(hidden ? '${g.memberCount} thành viên · Đã ẩn' : '${g.memberCount} thành viên', maxLines: 1, overflow: TextOverflow.ellipsis, style: _subStyle),
      ],
    );
  }

  String _senderName(String id, ChatProvider chat, String me) =>
      id.toLowerCase() == me.toLowerCase() ? 'Bạn' : ChatNames.name(id, personName: chat.personById(id)?.fullName, fallback: 'Người dùng');

  Widget _convAvatar(ChatConversation? conv, String title) => conv == null
      ? Container(
          width: 40,
          height: 40,
          decoration: const BoxDecoration(color: WebPalette.neutral100, shape: BoxShape.circle),
          child: const Icon(LucideIcons.messageCircle, size: 20, color: WebPalette.neutral500),
        )
      : ChatConversationAvatar(conversation: conv, displayName: title, size: 40);

  Widget _messageRow(ChatMessageSearchHit h, ChatProvider chat, Map<String, ChatConversation> known, String me, String q) {
    final conv = known[h.conversationId];
    final title = conv == null ? 'Trò chuyện' : internalConversationTitle(conv, chat);
    final m = h.message;
    return _row(
      key: Key('chatSearchMessage_${m.id}'),
      onTap: () => unawaited(_openAt(h.conversationId, m.id)),
      leading: _convAvatar(conv, title),
      lines: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _titleStyle),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            children: [
              TextSpan(text: '${_senderName(m.senderId, chat, me)}: ', style: const TextStyle(color: WebPalette.neutral500)),
              ...highlightSearchSpans(searchSnippet(m.body, q), q, highlight: kChatSearchHighlight),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 13, color: WebPalette.neutral700, height: 1.3),
        ),
      ],
      trailing: Text(chatSearchTime(m.createdAt), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400)),
    );
  }

  Widget _fileRow(ChatFileSearchHit f, ChatProvider chat, String me, String q) {
    final a = f.attachment;
    final meta = [
      formatChatFileSize(a.sizeBytes),
      _senderName(f.senderId, chat, me),
      chatSearchTime(f.createdAt),
    ].where((s) => s.isNotEmpty).join(' · ');
    return _row(
      key: Key('chatSearchFile_${a.id}'),
      onTap: () => unawaited(_openAt(f.conversationId, f.messageId)),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
        child: Icon(chatAttachmentIcon(a), size: 20, color: WebPalette.neutral600),
      ),
      lines: [
        _highlighted(a.fileName, q, style: _titleStyle.copyWith(fontSize: 14), maxLines: 2),
        const SizedBox(height: 2),
        Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: _subStyle),
      ],
    );
  }
}
