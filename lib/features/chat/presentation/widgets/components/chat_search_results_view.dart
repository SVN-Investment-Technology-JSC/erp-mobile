import 'dart:async';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../../core/theme/colors.dart';
import '../../../../../shared/utils/search_highlight.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_search_api.dart' show kChatSearchMinChars;
import 'chat_attachment_widgets.dart';

/// Kiểu tô chữ khớp trong kết quả tìm.
const TextStyle kChatSearchHighlight = TextStyle(fontWeight: FontWeight.w800, color: WebPalette.neutral900, backgroundColor: WebPalette.primary100Xfef3c7);

/// Giờ của một kết quả tìm: hôm nay HH:mm, trong năm dd/MM, năm khác dd/MM/yyyy.
String chatSearchTime(String raw, {DateTime? now}) => chatSearchTimeOf(DateTime.tryParse(raw), now: now);

/// Như [chatSearchTime] với mốc đã đọc sẵn; null = rỗng.
String chatSearchTimeOf(DateTime? at, {DateTime? now}) {
  if (at == null) return '';
  final t = at.toLocal();
  final n = now ?? DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  if (t.year == n.year && t.month == n.month && t.day == n.day) return '${two(t.hour)}:${two(t.minute)}';
  if (t.year == n.year) return '${two(t.day)}/${two(t.month)}';
  return '${two(t.day)}/${two(t.month)}/${t.year}';
}

/* ------------------------------------------ Dữ liệu chung ------------------------------------------ */

/// Hội thoại của một kết quả tìm. [title] là tên máy chủ gửi kèm (Connect), null = bên dựng tự tra (chat nội bộ).
/// [source] = nguồn của kết quả khi tìm nhiều nguồn một lúc (doanh nghiệp trong ví khách); null = một nguồn.
class ChatSearchConversationRef {
  const ChatSearchConversationRef({required this.id, this.title, this.isGroup = false, this.source});
  final String id;
  final String? title;
  final bool isGroup;
  final String? source;
}

/// Một tin khớp chữ tìm (chat nội bộ và ERP Connect quy về cùng dạng này).
class ChatSearchMessageItem {
  const ChatSearchMessageItem({
    required this.id,
    required this.conversation,
    required this.senderId,
    this.senderName,
    required this.text,
    this.createdAt,
  });

  final String id;
  final ChatSearchConversationRef conversation;
  final String senderId;

  /// Tên người gửi máy chủ gửi kèm; null = bên dựng tự tra danh bạ.
  final String? senderName;

  /// Chữ của tin (đoạn trích lấy quanh chỗ khớp).
  final String text;
  final DateTime? createdAt;
}

/// Một tệp khớp tên.
class ChatSearchFileItem {
  const ChatSearchFileItem({
    required this.conversation,
    required this.messageId,
    required this.senderId,
    this.senderName,
    this.createdAt,
    required this.attachment,
  });

  final ChatSearchConversationRef conversation;
  final String messageId;
  final String senderId;
  final String? senderName;
  final DateTime? createdAt;
  final ChatAttachment attachment;
}

class ChatSearchMessageResults {
  const ChatSearchMessageResults({this.hits = const [], this.hasMore = false, this.nextBefore});
  final List<ChatSearchMessageItem> hits;
  final bool hasMore;

  /// Gửi vào `before` để lấy trang cũ hơn; null = hết.
  final String? nextBefore;
}

class ChatSearchFileResults {
  const ChatSearchFileResults({this.hits = const [], this.hasMore = false});
  final List<ChatSearchFileItem> hits;
  final bool hasMore;
}

/// Nơi hỏi tin / tệp khớp trên mọi hội thoại của mình (máy chủ chat nội bộ, hoặc kênh khách của một / nhiều doanh nghiệp).
abstract class ChatSearchSource {
  /// Trang tin mới → cũ; [before] = `nextBefore` của trang trước.
  Future<ChatSearchMessageResults> messages(String query, {String? before, int? limit, CancelToken? cancelToken});

  /// Tệp khớp tên (không có trang sau).
  Future<ChatSearchFileResults> files(String query, {int? limit, CancelToken? cancelToken});

  /// Câu lỗi ngắn của [error]; không có câu riêng thì [fallback].
  String errorText(Object error, String fallback);
}

/// Một dòng của phần Liên hệ (lọc tại máy, bên dựng tự dựng): tên được tô chữ khớp.
class ChatSearchContact {
  const ChatSearchContact({required this.key, required this.title, required this.leading, required this.onTap, this.subtitle});
  final Key key;
  final String title;
  final String? subtitle;
  final Widget leading;
  final VoidCallback onTap;
}

/// Một kết quả của mục tìm thêm (vd. "Đơn hàng" của phía khách).
class ChatSearchExtraItem {
  const ChatSearchExtraItem({required this.key, required this.title, this.subtitle, this.meta, required this.onTap});
  final Key key;
  final String title;
  final String? subtitle;
  final String? meta;
  final VoidCallback onTap;
}

/// Mục tìm thêm (hiện ở tab Tất cả, sau Liên hệ); tìm cùng lúc với Tin nhắn / File, lỗi thì bỏ qua.
class ChatSearchExtraSection {
  const ChatSearchExtraSection({required this.id, required this.title, required this.search});
  final String id;
  final String title;
  final Future<List<ChatSearchExtraItem>> Function(String query) search;
}

/// Chữ của màn kết quả (mặc định: chat nội bộ, tiếng Việt).
class ChatSearchStrings {
  const ChatSearchStrings({
    this.all = 'Tất cả',
    this.contacts = 'Liên hệ',
    this.messages = 'Tin nhắn',
    this.files = 'File',
    this.seeAllContacts = 'Xem tất cả liên hệ',
    this.seeAllMessages = 'Xem tất cả tin nhắn',
    this.seeAllFiles = 'Xem tất cả file',
    this.searching = 'Đang tìm…',
    this.empty = 'Không tìm thấy kết quả',
    this.retry = 'Thử lại',
    this.messagesFailed = 'Không tìm được tin nhắn.',
    this.filesFailed = 'Không tìm được tệp.',
    this.moreFailed = 'Không tải thêm được.',
  });

  final String all;
  final String contacts;
  final String messages;
  final String files;
  final String seeAllContacts;
  final String seeAllMessages;
  final String seeAllFiles;
  final String searching;
  final String empty;
  final String retry;
  final String messagesFailed;
  final String filesFailed;
  final String moreFailed;
}

/// Màu của màn kết quả (mặc định: chat nội bộ; phía khách theo màu doanh nghiệp).
class ChatSearchLook {
  const ChatSearchLook({
    this.surface = Colors.white,
    this.ink = WebPalette.neutral900,
    this.body = WebPalette.neutral700,
    this.muted = WebPalette.neutral500,
    this.faint = WebPalette.neutral400,
    this.tile = WebPalette.neutral100,
    this.tileIcon = WebPalette.neutral600,
    this.divider = WebPalette.neutral100,
    this.accent = AppColors.emerald,
    this.link = AppColors.emerald,
    this.highlight = kChatSearchHighlight,
  });

  final Color surface;
  final Color ink;
  final Color body;
  final Color muted;
  final Color faint;

  /// Nền ô icon tệp / ảnh chung.
  final Color tile;
  final Color tileIcon;
  final Color divider;

  /// Gạch dưới tab đang chọn, vòng xoay.
  final Color accent;

  /// Chữ "Xem tất cả …", "Thử lại".
  final Color link;
  final TextStyle highlight;
}

/// Ảnh chung của hội thoại chưa biết (chưa có trong danh sách).
Widget chatSearchFallbackAvatar(ChatSearchLook look, {double size = 40}) => Container(
  width: size,
  height: size,
  decoration: BoxDecoration(color: look.tile, shape: BoxShape.circle),
  child: Icon(LucideIcons.messageCircle, size: size / 2, color: look.muted),
);

/* ------------------------------------------ Màn kết quả ------------------------------------------ */

/// Kết quả tìm kiểu Zalo dùng chung cho chat nội bộ và ERP Connect (hai phía): tab Tất cả · Liên hệ · Tin nhắn · File.
/// Liên hệ do bên dựng lọc tại máy ([contacts]); Tin nhắn và File hỏi [source] (chờ [debounce] sau phím cuối, yêu cầu cũ bị huỷ khi gõ
/// tiếp), Tin nhắn cuộn cuối thì tải trang cũ hơn bằng `before = nextBefore`. Tab Tất cả mỗi phần tối đa 3 dòng + "Xem tất cả …".
class ChatSearchResultsView extends StatefulWidget {
  const ChatSearchResultsView({
    super.key,
    required this.query,
    required this.source,
    required this.contacts,
    required this.conversationTitle,
    required this.conversationAvatar,
    required this.senderLabel,
    required this.onOpenMessage,
    this.onResults,
    this.extras = const [],
    this.strings = const ChatSearchStrings(),
    this.look = const ChatSearchLook(),
    this.debounce = const Duration(milliseconds: 300),
  });

  final String query;
  final ChatSearchSource source;
  final List<ChatSearchContact> contacts;

  /// Tên hội thoại của một kết quả tin / tệp.
  final String Function(ChatSearchConversationRef conversation) conversationTitle;
  final Widget Function(ChatSearchConversationRef conversation, String title) conversationAvatar;

  /// "Bạn" khi là mình, không thì tên người gửi; rỗng = không ghi người gửi.
  final String Function(String senderId, String? senderName, String? source) senderLabel;

  /// Bấm một tin / tệp: mở hội thoại, cuộn tới tin [messageId].
  final void Function(ChatSearchConversationRef conversation, String messageId) onOpenMessage;

  /// Sau mỗi trang tải xong: hội thoại của mọi kết quả đang có (bên dựng hỏi riêng hội thoại chưa biết để có tên, ảnh).
  final void Function(List<ChatSearchConversationRef> conversations)? onResults;
  final List<ChatSearchExtraSection> extras;
  final ChatSearchStrings strings;
  final ChatSearchLook look;
  final Duration debounce;

  @override
  State<ChatSearchResultsView> createState() => _ChatSearchResultsViewState();
}

class _ChatSearchResultsViewState extends State<ChatSearchResultsView> with SingleTickerProviderStateMixin {
  static const int _messagePage = 20;
  static const int _fileLimit = 50;
  static const int _preview = 3;

  late final TabController _tabs = TabController(length: 4, vsync: this);

  Timer? _timer;
  CancelToken? _cancel;
  int _seq = 0;
  String _active = '';

  List<ChatSearchMessageItem> _messages = const [];
  bool _msgHasMore = false;
  String? _msgNext;
  bool _msgLoading = false;
  bool _msgLoadingMore = false;
  String? _msgError;
  String? _msgMoreError;

  List<ChatSearchFileItem> _files = const [];
  bool _fileHasMore = false;
  bool _fileLoading = false;
  String? _fileError;

  Map<String, List<ChatSearchExtraItem>> _extras = const {};

  ChatSearchStrings get _s => widget.strings;
  ChatSearchLook get _look => widget.look;

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    _schedule(widget.query, rebuild: false);
  }

  @override
  void didUpdateWidget(covariant ChatSearchResultsView oldWidget) {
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

  /// Gõ tiếp: huỷ lần tìm đang chờ / đang chạy, chờ [ChatSearchResultsView.debounce] (hoặc tìm ngay khi [now]) rồi tìm lại.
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
        _extras = const {};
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
    for (final section in widget.extras) {
      unawaited(section.search(q).then((items) {
        if (mounted && seq == _seq) setState(() => _extras = {..._extras, section.id: items});
      }).catchError((Object _) {}));
    }
    await Future.wait([
      () async {
        try {
          final page = await widget.source.messages(q, limit: _messagePage, cancelToken: token);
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
            _msgError = widget.source.errorText(e, _s.messagesFailed);
          });
        }
      }(),
      () async {
        try {
          final page = await widget.source.files(q, limit: _fileLimit, cancelToken: token);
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
            _fileError = widget.source.errorText(e, _s.filesFailed);
          });
        }
      }(),
    ]);
    if (mounted && seq == _seq) _reportResults();
  }

  void _reportResults() {
    final report = widget.onResults;
    if (report == null) return;
    report([for (final h in _messages) h.conversation, for (final f in _files) f.conversation]);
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
      final page = await widget.source.messages(_active, before: next, limit: _messagePage, cancelToken: _cancel);
      if (!mounted || seq != _seq) return;
      final seen = {for (final h in _messages) h.id};
      final fresh = page.hits.where((h) => !seen.contains(h.id)).toList();
      setState(() {
        _messages = [..._messages, ...fresh];
        // Trang không có gì mới / mốc không đổi: dừng (tránh tải lặp mãi).
        _msgHasMore = page.hasMore && page.nextBefore != null && page.nextBefore != next && fresh.isNotEmpty;
        _msgNext = page.nextBefore;
        _msgLoadingMore = false;
      });
      _reportResults();
    } catch (e) {
      if (!mounted || seq != _seq) return;
      setState(() {
        _msgLoadingMore = false;
        _msgMoreError = widget.source.errorText(e, _s.moreFailed);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = widget.query.trim();
    final contacts = widget.contacts;
    final loading = _msgLoading || _fileLoading;

    final Widget body;
    switch (_tabs.index) {
      case 1:
        body = _contactsTab(contacts, q);
      case 2:
        body = _messagesTab(q);
      case 3:
        body = _filesTab(q);
      default:
        body = _allTab(contacts, q);
    }

    return Material(
      key: const Key('chatGlobalSearch'),
      color: _look.surface,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TabBar(
            key: const Key('chatSearchTabs'),
            controller: _tabs,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelColor: _look.ink,
            unselectedLabelColor: _look.muted,
            labelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
            unselectedLabelStyle: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
            indicatorColor: _look.accent,
            indicatorSize: TabBarIndicatorSize.label,
            dividerColor: _look.divider,
            labelPadding: const EdgeInsets.symmetric(horizontal: 12),
            padding: const EdgeInsets.symmetric(horizontal: 4),
            tabs: [
              Tab(key: const Key('chatSearchTab_all'), text: _s.all),
              Tab(key: const Key('chatSearchTab_contacts'), text: _s.contacts),
              Tab(key: const Key('chatSearchTab_messages'), text: _s.messages),
              Tab(key: const Key('chatSearchTab_files'), text: _s.files),
            ],
          ),
          SizedBox(height: 2, child: loading ? LinearProgressIndicator(minHeight: 2, color: _look.accent, backgroundColor: Colors.transparent) : null),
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

  Widget _allTab(List<ChatSearchContact> contacts, String q) {
    final extras = [
      for (final s in widget.extras)
        if ((_extras[s.id] ?? const []).isNotEmpty) (section: s, items: _extras[s.id]!),
    ];
    final nothing = contacts.isEmpty &&
        extras.isEmpty &&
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
        _header('${_s.contacts} (${contacts.length})'),
        for (final c in contacts.take(_preview)) _contactRow(c, q),
        if (contacts.length > _preview) _seeAll(_s.seeAllContacts, 1),
      ],
      for (final e in extras) ...[
        _header(e.section.title),
        for (final item in e.items) _extraRow(item, q),
      ],
      if (_messages.isNotEmpty || _msgLoading || _msgError != null) ...[
        _header(_messages.isEmpty ? _s.messages : '${_s.messages} ($msgCount)', slot: MobileIconSlots.chatSearchMessages, icon: LucideIcons.messageSquareText),
        if (_messages.isEmpty && _msgLoading) _loadingRow(),
        if (_messages.isEmpty && !_msgLoading && _msgError != null) _errorRow(_msgError!),
        for (final h in _messages.take(_preview)) _messageRow(h, q),
        if (_messages.length > _preview || (_messages.isNotEmpty && _msgHasMore)) _seeAll(_s.seeAllMessages, 2),
      ],
      if (_files.isNotEmpty || _fileLoading || _fileError != null) ...[
        _header(_files.isEmpty ? _s.files : '${_s.files} ($fileCount)', slot: MobileIconSlots.chatSearchFiles, icon: LucideIcons.fileText),
        if (_files.isEmpty && _fileLoading) _loadingRow(),
        if (_files.isEmpty && !_fileLoading && _fileError != null) _errorRow(_fileError!),
        for (final f in _files.take(_preview)) _fileRow(f, q),
        if (_files.length > _preview || (_files.isNotEmpty && _fileHasMore)) _seeAll(_s.seeAllFiles, 3),
      ],
    ]);
  }

  Widget _contactsTab(List<ChatSearchContact> contacts, String q) {
    if (contacts.isEmpty) return _list([_emptyState()], key: const Key('chatSearchContacts'));
    return ListView.builder(
      key: const Key('chatSearchContacts'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(vertical: 4),
      itemCount: contacts.length,
      itemBuilder: (_, i) => _contactRow(contacts[i], q),
    );
  }

  Widget _messagesTab(String q) {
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
        if (i < _messages.length) return _messageRow(_messages[i], q);
        if (_msgMoreError != null) return _errorRow(_msgMoreError!, retry: _loadMoreMessages);
        // Dòng cuối hiện ra (cuộn tới cuối, hoặc trang đầu chưa đầy màn): tải trang cũ hơn.
        if (!_msgLoadingMore) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _loadMoreMessages() : null);
        return _loadingRow(key: const Key('chatSearchMoreLoading'));
      },
    );
  }

  Widget _filesTab(String q) {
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
      itemBuilder: (_, i) => _fileRow(_files[i], q),
    );
  }

  // ---- Phần, trạng thái ----

  Widget _header(String text, {String? slot, IconData? icon}) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
    child: Row(
      children: [
        if (slot != null && icon != null) ...[BrandSlotIcon.lucide(slot, icon, size: 15, color: _look.muted), const SizedBox(width: 6)],
        Flexible(child: Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: _look.muted))),
      ],
    ),
  );

  Widget _seeAll(String label, int tab) => Align(
    alignment: Alignment.centerLeft,
    child: TextButton(
      key: Key('chatSearchSeeAll_$tab'),
      onPressed: () => _tabs.animateTo(tab),
      style: TextButton.styleFrom(foregroundColor: _look.link, padding: const EdgeInsets.symmetric(horizontal: 16)),
      child: Text(label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600)),
    ),
  );

  Widget _loadingRow({Key? key}) => Padding(
    key: key,
    padding: const EdgeInsets.symmetric(vertical: 16),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _look.accent)),
        const SizedBox(width: 10),
        Flexible(child: Text(_s.searching, style: TextStyle(fontSize: 13, color: _look.muted))),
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
        Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, color: _look.muted)),
        TextButton(
          key: const Key('chatSearchRetry'),
          onPressed: retry ?? () => _schedule(widget.query, now: true),
          style: TextButton.styleFrom(foregroundColor: _look.link),
          child: Text(_s.retry, style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );

  Widget _emptyState() => Padding(
    key: const Key('chatSearchEmpty'),
    padding: const EdgeInsets.fromLTRB(32, 48, 32, 24),
    child: Column(
      children: [
        Icon(LucideIcons.searchX, size: 30, color: _look.faint),
        const SizedBox(height: 10),
        Text(_s.empty, textAlign: TextAlign.center, style: TextStyle(fontSize: 13.5, color: _look.muted)),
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
    TextSpan(children: highlightSearchSpans(text, q, highlight: _look.highlight)),
    key: key,
    maxLines: maxLines,
    overflow: TextOverflow.ellipsis,
    style: style,
  );

  TextStyle get _titleStyle => TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600, color: _look.ink);
  TextStyle get _subStyle => TextStyle(fontSize: 12.5, color: _look.muted);

  Widget _contactRow(ChatSearchContact c, String q) => _row(
    key: c.key,
    onTap: c.onTap,
    leading: c.leading,
    lines: [
      _highlighted(c.title, q, style: _titleStyle),
      if ((c.subtitle ?? '').isNotEmpty) Text(c.subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: _subStyle),
    ],
  );

  Widget _extraRow(ChatSearchExtraItem item, String q) => _row(
    key: item.key,
    onTap: item.onTap,
    leading: Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(color: _look.tile, borderRadius: BorderRadius.circular(10)),
      child: Icon(LucideIcons.fileText, size: 20, color: _look.tileIcon),
    ),
    lines: [
      _highlighted(item.title, q, style: _titleStyle),
      if ((item.subtitle ?? '').isNotEmpty) Text(item.subtitle!, maxLines: 2, overflow: TextOverflow.ellipsis, style: _subStyle),
    ],
    trailing: (item.meta ?? '').isEmpty ? null : Text(item.meta!, style: TextStyle(fontSize: 11.5, color: _look.faint)),
  );

  Widget _messageRow(ChatSearchMessageItem h, String q) {
    final title = widget.conversationTitle(h.conversation);
    final sender = widget.senderLabel(h.senderId, h.senderName, h.conversation.source);
    return _row(
      key: Key('chatSearchMessage_${h.id}'),
      onTap: () => widget.onOpenMessage(h.conversation, h.id),
      leading: widget.conversationAvatar(h.conversation, title),
      lines: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: _titleStyle),
        const SizedBox(height: 2),
        Text.rich(
          TextSpan(
            children: [
              if (sender.isNotEmpty) TextSpan(text: '$sender: ', style: TextStyle(color: _look.muted)),
              ...highlightSearchSpans(searchSnippet(h.text, q), q, highlight: _look.highlight),
            ],
          ),
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(fontSize: 13, color: _look.body, height: 1.3),
        ),
      ],
      trailing: Text(chatSearchTimeOf(h.createdAt), style: TextStyle(fontSize: 11.5, color: _look.faint)),
    );
  }

  Widget _fileRow(ChatSearchFileItem f, String q) {
    final a = f.attachment;
    // Tên hội thoại máy chủ gửi kèm (Connect) thì ghi luôn: tệp ở cuộc nào.
    final where = (f.conversation.title ?? '').isEmpty ? '' : widget.conversationTitle(f.conversation);
    final meta = [
      formatChatFileSize(a.sizeBytes),
      widget.senderLabel(f.senderId, f.senderName, f.conversation.source),
      where,
      chatSearchTimeOf(f.createdAt),
    ].where((s) => s.isNotEmpty).join(' · ');
    return _row(
      key: Key('chatSearchFile_${a.id}'),
      onTap: () => widget.onOpenMessage(f.conversation, f.messageId),
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(color: _look.tile, borderRadius: BorderRadius.circular(10)),
        child: Icon(chatAttachmentIcon(a), size: 20, color: _look.tileIcon),
      ),
      lines: [
        _highlighted(a.fileName, q, style: _titleStyle.copyWith(fontSize: 14), maxLines: 2),
        const SizedBox(height: 2),
        Text(meta, maxLines: 1, overflow: TextOverflow.ellipsis, style: _subStyle),
      ],
    );
  }
}
