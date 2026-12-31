import 'dart:convert';

import 'package:dio/dio.dart' show CancelToken;
import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../chat/presentation/widgets/components/chat_search_results_view.dart';
import '../../data/api/connect_http.dart' show ConnectApiException;
import '../../data/connect_chat_mapper.dart' show connectAttachmentToChat;
import '../../domain/connect_message_actions.dart';

export '../../../chat/presentation/widgets/components/chat_search_results_view.dart' show ChatSearchContact, ChatSearchLook;

/// Một nguồn tìm tin: thao tác tin của MỘT doanh nghiệp (phía khách: mỗi doanh nghiệp trong ví một nguồn; phía nhân viên: kênh khách
/// của công ty mình). [meId] = mã của mình ở nguồn đó (dòng của mình ghi "Bạn"); [label] = tên doanh nghiệp (ghi sau tên hội thoại khi
/// tìm nhiều nguồn).
class ConnectSearchSource {
  const ConnectSearchSource({required this.key, required this.actions, required this.meId, this.label});
  final String key;
  final ConnectMessageActions actions;
  final String meId;
  final String? label;
}

/// Một kết quả của mục tìm thêm (vd. "Đơn hàng" của phần M4).
class ConnectSearchItem {
  const ConnectSearchItem({required this.id, required this.title, this.subtitle, this.meta, required this.onOpen});
  final String id;
  final String title;
  final String? subtitle;
  final String? meta;
  final VoidCallback onOpen;
}

/// Mục tìm thêm ở ô "Tìm kiếm hội thoại, đơn hàng..." của khách: tiêu đề nhóm + hàm tìm.
class ConnectSearchSection {
  const ConnectSearchSection({required this.key, required this.title, required this.search});
  final String key;
  final String title;
  final Future<List<ConnectSearchItem>> Function(BuildContext context, String query) search;
}

/// CHỖ CẮM của ô tìm danh sách phía khách (web `registerConnectSearchSection`): phần khác (M4 "Đơn hàng") đăng ký thêm một mục kết quả
/// (hiện ở tab Tất cả). Trả hàm gỡ.
class ConnectSearchSections {
  ConnectSearchSections._();

  static final ValueNotifier<List<ConnectSearchSection>> sections = ValueNotifier(const []);

  static VoidCallback register(ConnectSearchSection section) {
    sections.value = [...sections.value.where((s) => s.key != section.key), section];
    return () => sections.value = [...sections.value.where((s) => !identical(s, section))];
  }
}

/// Chữ của màn kết quả tìm ở hai phía ERP Connect (bản dịch `connect.shell.search_*`).
ChatSearchStrings connectChatSearchStrings() => ChatSearchStrings(
  all: 'connect.shell.search_all'.tr(),
  contacts: 'connect.shell.search_contacts'.tr(),
  messages: 'connect.shell.search_messages'.tr(),
  files: 'connect.shell.search_files'.tr(),
  seeAllContacts: 'connect.shell.search_see_contacts'.tr(),
  seeAllMessages: 'connect.shell.search_see_messages'.tr(),
  seeAllFiles: 'connect.shell.search_see_files'.tr(),
  searching: 'connect.shell.search_loading'.tr(),
  empty: 'connect.shell.search_empty'.tr(),
  retry: 'connect.common.retry'.tr(),
  messagesFailed: 'connect.shell.search_failed_messages'.tr(),
  filesFailed: 'connect.shell.search_failed_files'.tr(),
  moreFailed: 'connect.shell.search_failed_more'.tr(),
);

/// "{n} thành viên" (dòng phụ của nhóm trong phần Liên hệ).
String connectSearchMembers(int n) => 'connect.shell.search_members'.tr(args: {'n': n});

/// Tìm tin (`GET chat/search`) và tệp (`GET chat/search/files`) của một hoặc nhiều nguồn ERP Connect, quy về dạng chung của
/// [ChatSearchResultsView]. Nhiều nguồn: hỏi cùng lúc, gộp mới → cũ; mốc trang sau gói mốc riêng của từng nguồn (JSON) để "tải thêm" chỉ hỏi
/// các nguồn còn trang. Một nguồn lỗi thì bỏ qua nguồn đó; mọi nguồn lỗi mới báo lỗi.
class ConnectChatSearchSource implements ChatSearchSource {
  ConnectChatSearchSource(this._sources);
  final List<ConnectSearchSource> Function() _sources;

  static final DateTime _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  static ChatSearchConversationRef _ref(ConnectSearchSource s, ConnectMessageConversationRef c, {String fallbackId = ''}) =>
      ChatSearchConversationRef(id: c.id.isEmpty ? fallbackId : c.id, title: c.title, isGroup: c.isGroup, source: s.key);

  static ChatSearchMessageItem _message(ConnectSearchSource s, ConnectMessageSearchHit h) => ChatSearchMessageItem(
    id: h.message.id,
    conversation: _ref(s, h.conversation, fallbackId: h.message.conversationId),
    senderId: h.message.senderId,
    senderName: h.message.senderName,
    text: connectMessageExcerpt(h.message),
    createdAt: h.message.createdAt,
  );

  static ChatSearchFileItem _file(ConnectSearchSource s, ConnectFileSearchHit f) => ChatSearchFileItem(
    conversation: _ref(s, f.conversation),
    messageId: f.messageId,
    senderId: f.senderId,
    senderName: f.senderName,
    createdAt: f.createdAt,
    attachment: connectAttachmentToChat(f.attachment),
  );

  /// Hỏi [call] ở mọi nguồn trong [targets]; mọi nguồn đều lỗi thì ném lỗi đầu tiên.
  static Future<List<(ConnectSearchSource, T)>> _all<T>(List<ConnectSearchSource> targets, Future<T> Function(ConnectSearchSource s) call) async {
    final results = await Future.wait(targets.map<Future<(ConnectSearchSource, T?, Object?)>>((s) async {
      try {
        return (s, await call(s), null);
      } catch (e) {
        return (s, null, e);
      }
    }));
    final ok = [for (final (s, page, _) in results) if (page != null) (s, page as T)];
    final errors = [for (final (_, _, e) in results) ?e];
    if (ok.isEmpty && errors.isNotEmpty) throw errors.first;
    return ok;
  }

  static Map<String, String>? _decode(String cursor) {
    try {
      final raw = jsonDecode(cursor);
      if (raw is! Map) return null;
      return {for (final e in raw.entries) e.key.toString(): e.value.toString()};
    } catch (_) {
      return null;
    }
  }

  @override
  Future<ChatSearchMessageResults> messages(String query, {String? before, int? limit, CancelToken? cancelToken}) async {
    final all = _sources();
    if (all.isEmpty || query.trim().length < kConnectSearchMinLength) return const ChatSearchMessageResults();
    if (all.length == 1) {
      final s = all.single;
      final page = await s.actions.searchAllMessages(query.trim(), before: before, limit: limit);
      return ChatSearchMessageResults(hits: [for (final h in page.hits) _message(s, h)], hasMore: page.hasMore, nextBefore: page.nextBefore);
    }
    final cursors = before == null ? null : _decode(before);
    if (before != null && cursors == null) return const ChatSearchMessageResults();
    final targets = cursors == null ? all : [for (final s in all) if (cursors.containsKey(s.key)) s];
    final pages = await _all(targets, (s) => s.actions.searchAllMessages(query.trim(), before: cursors?[s.key], limit: limit));
    final hits = [
      for (final (s, page) in pages)
        for (final h in page.hits) _message(s, h),
    ]..sort((a, b) => (b.createdAt ?? _epoch).compareTo(a.createdAt ?? _epoch));
    final next = <String, String>{
      for (final (s, page) in pages)
        if (page.hasMore && (page.nextBefore ?? '').isNotEmpty) s.key: page.nextBefore!,
    };
    return ChatSearchMessageResults(hits: hits, hasMore: next.isNotEmpty, nextBefore: next.isEmpty ? null : jsonEncode(next));
  }

  @override
  Future<ChatSearchFileResults> files(String query, {int? limit, CancelToken? cancelToken}) async {
    final all = _sources();
    if (all.isEmpty || query.trim().length < kConnectSearchMinLength) return const ChatSearchFileResults();
    final pages = await _all(all, (s) => s.actions.searchAllFiles(query.trim(), limit: limit));
    final hits = [
      for (final (s, page) in pages)
        for (final f in page.hits) _file(s, f),
    ]..sort((a, b) => (b.createdAt ?? _epoch).compareTo(a.createdAt ?? _epoch));
    return ChatSearchFileResults(hits: hits, hasMore: pages.any((p) => p.$2.hasMore));
  }

  @override
  String errorText(Object error, String fallback) {
    if (error is! ConnectApiException) return fallback;
    if (error.network) return 'connect.shell.search_offline'.tr();
    final status = error.status;
    if (status == 404 || status == 405 || status == 501 || status == 503) return 'connect.shell.search_unsupported'.tr();
    final text = (error.message ?? '').trim();
    return status != null && status < 500 && text.isNotEmpty ? text : fallback;
  }
}

/// Hội thoại đã có trong danh sách của màn đang mở: tên như danh sách ghi, ảnh như dòng danh sách.
typedef ConnectSearchKnownConversation = ({String title, Widget avatar});

/// Kết quả tìm kiểu Zalo của ERP Connect, CÙNG màn với chat nội bộ ([ChatSearchResultsView]): tab Tất cả · Liên hệ · Tin nhắn · File.
/// Dùng ở cả hai phía: danh sách khách của nhân viên (tab Khách hàng của khung Chat) và tab Chat của khách. Liên hệ = hội thoại khớp mà
/// màn gọi đã lọc tại máy ([contacts]); Tin nhắn / File hỏi máy chủ của [sources]; bấm tin / tệp gọi [onOpen] (mở hội thoại, cuộn tới tin).
class ConnectChatSearchView extends StatefulWidget {
  const ConnectChatSearchView({
    super.key,
    required this.query,
    required this.sources,
    required this.contacts,
    required this.onOpen,
    this.known,
    this.look = const ChatSearchLook(),
    this.debounce = const Duration(milliseconds: 300),
  });

  final String query;
  final List<ConnectSearchSource> sources;
  final List<ChatSearchContact> contacts;
  final void Function(ConnectSearchSource source, String conversationId, String messageId) onOpen;

  /// Hội thoại [conversationId] của [source] nếu đang có trong danh sách (tên + ảnh như danh sách); null = tên máy chủ gửi + ảnh chung.
  final ConnectSearchKnownConversation? Function(ConnectSearchSource source, String conversationId)? known;
  final ChatSearchLook look;
  final Duration debounce;

  @override
  State<ConnectChatSearchView> createState() => _ConnectChatSearchViewState();
}

class _ConnectChatSearchViewState extends State<ConnectChatSearchView> {
  late final ConnectChatSearchSource _source = ConnectChatSearchSource(() => widget.sources);

  @override
  void initState() {
    super.initState();
    ConnectSearchSections.sections.addListener(_onSections);
  }

  @override
  void dispose() {
    ConnectSearchSections.sections.removeListener(_onSections);
    super.dispose();
  }

  void _onSections() {
    if (mounted) setState(() {});
  }

  ConnectSearchSource? _sourceOf(String? key) {
    for (final s in widget.sources) {
      if (s.key == key) return s;
    }
    return widget.sources.length == 1 ? widget.sources.single : null;
  }

  ConnectSearchKnownConversation? _known(ChatSearchConversationRef ref) {
    final s = _sourceOf(ref.source);
    return s == null ? null : widget.known?.call(s, ref.id);
  }

  @override
  Widget build(BuildContext context) {
    final multi = widget.sources.length > 1;
    return ChatSearchResultsView(
      query: widget.query,
      source: _source,
      contacts: widget.contacts,
      strings: connectChatSearchStrings(),
      look: widget.look,
      debounce: widget.debounce,
      extras: [
        for (final section in ConnectSearchSections.sections.value)
          ChatSearchExtraSection(
            id: section.key,
            title: section.title,
            search: (q) async => [
              for (final it in await section.search(context, q))
                ChatSearchExtraItem(key: Key('searchItem-${section.key}-${it.id}'), title: it.title, subtitle: it.subtitle, meta: it.meta, onTap: it.onOpen),
            ],
          ),
      ],
      conversationTitle: (ref) {
        final known = _known(ref)?.title.trim() ?? '';
        final title = known.isNotEmpty ? known : (ref.title ?? '').trim();
        final label = multi ? (_sourceOf(ref.source)?.label ?? '').trim() : '';
        if (label.isEmpty) return title;
        return title.isEmpty ? label : '$title · $label';
      },
      conversationAvatar: (ref, _) => _known(ref)?.avatar ?? chatSearchFallbackAvatar(widget.look),
      senderLabel: (senderId, senderName, sourceKey) {
        final s = _sourceOf(sourceKey);
        if (s != null && senderId.isNotEmpty && senderId.toLowerCase() == s.meId.toLowerCase()) return 'connect.shell.search_you'.tr();
        return (senderName ?? '').trim();
      },
      onOpenMessage: (ref, messageId) {
        final s = _sourceOf(ref.source);
        if (s != null && ref.id.isNotEmpty) widget.onOpen(s, ref.id, messageId);
      },
    );
  }
}
