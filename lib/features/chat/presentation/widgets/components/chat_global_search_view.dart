import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:provider/provider.dart';

import '../../../../../shared/widgets/user_avatar.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/models/chat_models.dart';
import '../../../data/services/chat_service.dart';
import '../../providers/chat_provider.dart';
import '../../thread/chat_names.dart';
import '../../thread/chat_saved_internal.dart' show internalConversationTitle;
import '../../thread/chat_search_rank.dart';
import 'chat_attachment_widgets.dart';
import 'chat_search_results_view.dart';

export 'chat_search_results_view.dart' show kChatSearchHighlight, chatSearchTime, chatSearchTimeOf;

/// Mở khung chat của [conversation] (tên [title]); [messageId] có thì cuộn tới tin đó.
typedef ChatSearchThreadOpener = void Function(ChatConversation conversation, String title, String? messageId);

/// Nguồn tìm của chat nội bộ: `GET chat/search/messages`, `search/files` ([ChatSearchApi]) quy về dạng chung.
class InternalChatSearchSource implements ChatSearchSource {
  InternalChatSearchSource(this._api);
  final ChatSearchApi Function() _api;

  static ChatSearchConversationRef _ref(String id) => ChatSearchConversationRef(id: id);

  @override
  Future<ChatSearchMessageResults> messages(String query, {String? before, int? limit, CancelToken? cancelToken}) async {
    final page = await _api().messages(query, before: before, limit: limit, cancelToken: cancelToken);
    return ChatSearchMessageResults(
      hits: [
        for (final h in page.hits)
          ChatSearchMessageItem(
            id: h.message.id,
            conversation: _ref(h.conversationId),
            senderId: h.message.senderId,
            text: h.message.body,
            createdAt: DateTime.tryParse(h.message.createdAt),
          ),
      ],
      hasMore: page.hasMore,
      nextBefore: page.nextBefore,
    );
  }

  @override
  Future<ChatSearchFileResults> files(String query, {int? limit, CancelToken? cancelToken}) async {
    final page = await _api().files(query, limit: limit, cancelToken: cancelToken);
    return ChatSearchFileResults(
      hits: [
        for (final f in page.hits)
          ChatSearchFileItem(
            conversation: _ref(f.conversationId),
            messageId: f.messageId,
            senderId: f.senderId,
            createdAt: DateTime.tryParse(f.createdAt),
            attachment: f.attachment,
          ),
      ],
      hasMore: page.hasMore,
    );
  }

  @override
  String errorText(Object error, String fallback) => error is ChatActionException ? error.message : fallback;
}

/// Kết quả tìm kiểu Zalo của danh sách chat nội bộ (khi ô tìm có từ [kChatSearchMinChars] ký tự): tab Tất cả · Liên hệ · Tin nhắn · File
/// ([ChatSearchResultsView] dùng chung với ERP Connect). Liên hệ lọc tại máy (người trong danh bạ + nhóm, không phân biệt dấu); Tin nhắn và
/// File hỏi máy chủ (chờ 300 ms sau phím cuối, yêu cầu cũ bị huỷ khi gõ tiếp), Tin nhắn cuộn cuối thì tải trang cũ hơn.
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

class _ChatGlobalSearchViewState extends State<ChatGlobalSearchView> {
  ChatSearchApi get _api => widget.api ?? ChatService().search;
  late final InternalChatSearchSource _source = InternalChatSearchSource(() => _api);

  /// Hội thoại không có trong danh sách (hỏi riêng máy chủ); null = không mở được.
  final Map<String, ChatConversation?> _fetched = {};

  Map<String, ChatConversation> _known(ChatProvider chat) => {
    for (final c in widget.groups) c.id: c,
    for (final c in chat.conversations) c.id: c,
    for (final e in _fetched.entries)
      if (e.value != null) e.key: e.value!,
  };

  /// Kết quả thuộc hội thoại chưa có trong danh sách (vd. đã ẩn): hỏi riêng để có tên, ảnh.
  Future<void> _resolveUnknown(List<ChatSearchConversationRef> refs) async {
    final known = _known(context.read<ChatProvider>());
    final ids = <String>{
      for (final r in refs) r.id,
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

  ChatSearchContact _contactRow(_Contact c) {
    final person = c.person;
    if (person != null) {
      return ChatSearchContact(
        key: Key('chatSearchPerson_${person.id}'),
        onTap: () => widget.onOpenPerson(person),
        leading: UserAvatar(userId: person.id, name: person.fullName, size: 40, background: WebPalette.primary500, foreground: const Color(0xFF18181B), fontSize: 14),
        title: c.title,
        subtitle: person.email,
      );
    }
    final g = c.group!;
    final hidden = widget.hiddenGroupIds.contains(g.id);
    return ChatSearchContact(
      key: Key('chatSearchGroup_${g.id}'),
      onTap: () => widget.onOpenThread(g, c.title, null),
      leading: ChatConversationAvatar(conversation: g, displayName: c.title, size: 40),
      title: c.title,
      subtitle: g.kind == 'direct' ? null : (hidden ? '${g.memberCount} thành viên · Đã ẩn' : '${g.memberCount} thành viên'),
    );
  }

  String _senderName(String id, ChatProvider chat, String me) =>
      id.toLowerCase() == me.toLowerCase() ? 'Bạn' : ChatNames.name(id, personName: chat.personById(id)?.fullName, fallback: 'Người dùng');

  @override
  Widget build(BuildContext context) {
    final chat = context.watch<ChatProvider>();
    final me = context.read<AuthProvider>().userId ?? '';
    final q = widget.query.trim();
    final known = _known(chat);
    const look = ChatSearchLook();
    return ChatSearchResultsView(
      query: widget.query,
      source: _source,
      debounce: widget.debounce,
      contacts: [for (final c in _contacts(chat, me, q)) _contactRow(c)],
      conversationTitle: (ref) {
        final conv = known[ref.id];
        return conv == null ? 'Trò chuyện' : internalConversationTitle(conv, chat);
      },
      conversationAvatar: (ref, title) {
        final conv = known[ref.id];
        return conv == null ? chatSearchFallbackAvatar(look) : ChatConversationAvatar(conversation: conv, displayName: title, size: 40);
      },
      senderLabel: (id, _, _) => _senderName(id, chat, me),
      onOpenMessage: (ref, messageId) => unawaited(_openAt(ref.id, messageId)),
      onResults: (refs) => unawaited(_resolveUnknown(refs)),
    );
  }
}
