import 'dart:async';

import 'package:flutter/material.dart';

import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/thread/chat_thread_message_hooks.dart';
import '../../../maintenance/presentation/screens/maintenance_occurrence_detail_screen.dart';
import '../../../notifications/data/services/notification_router.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_work_api.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_work.dart';
import '../connect_icon_names.dart';
import '../chat/connect_chat_thread_backend.dart';
import 'connect_work_flow.dart';
import 'connect_work_style.dart';

/// Mở một bản ghi tạo từ chat (chip dưới tin, mục Hồ sơ ERP): có chat phiếu khác hội thoại đang mở → mở chat phiếu; sự cố → chi tiết phiếu
/// Bảo trì; loại khác → đường dẫn ERP của bản ghi (`/modules/...`, cùng bộ định tuyến với thông báo).
Future<void> openConnectWorkLink(
  BuildContext context,
  ConnectWorkLinkView link, {
  String? currentConversationId,
  Future<void> Function(String conversationId)? onOpenConversation,
}) async {
  final ticket = link.ticketConversationId;
  if (ticket != null && ticket != currentConversationId && onOpenConversation != null) return onOpenConversation(ticket);
  if (link.kind == ConnectWorkKind.maintenance && link.recordId.isNotEmpty) {
    return MaintenanceOccurrenceDetailScreen.open(context, link.recordId);
  }
  final path = link.staffPath;
  if (path != null && path.isNotEmpty) await NotificationRouter.navigateFromPayload(context, {'link': path, 'webLink': path});
}

/// Khung chat với khách phía NHÂN VIÊN + "⚡ Biến thành…" (web `useThreadWork`, mẫu màn 15): mục "Biến thành…" trong menu của tin (chỉ loại được
/// phép theo `work/capabilities`), viền vàng + chip "⚡ Biến thành 🛠 Maint.?" ở tin chữ của KHÁCH có từ khoá, chip bản ghi đã tạo dưới tin gốc.
/// Không có quyền `connect.work.create` → không thêm gì (như khung chat cũ). Mở từ Hub: [loadAround] tải lùi tới đúng tin gốc.
class ConnectStaffWorkThreadBackend extends ConnectChatThreadBackend with ChatThreadMessageHooks {
  ConnectStaffWorkThreadBackend({
    required super.repository,
    required super.conversationId,
    required super.title,
    required super.selfId,
    super.participants,
    super.isGroup,
    super.onLeftGroup,
    super.onRead,
    super.onSent,
    super.onDirectInfo,
    super.onOpenMessage,
    super.initialConversation,
    super.erp,
    super.onOpenMemberDirect,
    super.subtitleOf,
    this.onOpenConversation,
  }) : _initialParticipants = List.of(participants) {
    ConnectWork.linksVersion.addListener(_reloadLinks);
    unawaited(_init());
  }

  /// Mở một hội thoại khác (chat phiếu vừa tạo / chip phiếu).
  final Future<void> Function(String conversationId)? onOpenConversation;

  final List<ConnectParticipant> _initialParticipants;
  final ValueNotifier<int> _work = ValueNotifier<int>(0);
  bool _disposed = false;
  ConnectWorkCapabilities? _caps;
  Map<String, List<ConnectWorkLinkView>> _byMessage = const {};
  int _lastCount = -1;
  Listenable? _merged;

  ConnectWorkCapabilities? get workCapabilities => _caps;

  /// Số tầng tải lùi tối đa khi nhảy tới tin cũ chưa tải (như web).
  static const int maxJumpPages = 12;

  Future<void> _init() async {
    final caps = await ConnectWork.capabilities();
    if (_disposed) return;
    _caps = caps;
    _bump();
    await _reloadLinksNow();
  }

  void _bump() {
    if (!_disposed) _work.value++;
  }

  void _reloadLinks() => unawaited(_reloadLinksNow());

  Future<void> _reloadLinksNow() async {
    if (_caps == null || _disposed) return;
    try {
      final links = await ConnectWork.repository.conversationLinks(conversationId);
      if (_disposed) return;
      final map = <String, List<ConnectWorkLinkView>>{};
      for (final l in links) {
        final m = l.messageId;
        if (m != null && l.conversationId == conversationId) (map[m] ??= []).add(l);
      }
      _byMessage = map;
      _bump();
    } catch (_) {}
  }

  @override
  Listenable? get uiChanges => _merged ??= Listenable.merge([super.uiChanges, _work]);

  @override
  Future<ChatMessagePageData?> loadLatest() async {
    final page = await super.loadLatest();
    // Trang tin đổi (tin mới): chip bản ghi cập nhật theo (web `refreshKey`).
    if (page != null && page.messages.length != _lastCount) {
      final first = _lastCount < 0;
      _lastCount = page.messages.length;
      if (!first) _reloadLinks();
    }
    return page;
  }

  /// Nhảy tới tin chưa tải (mở từ Hub): tải lùi từng trang tới khi gặp tin đó, trả luồng "từ tin đó tới mới nhất".
  @override
  Future<ChatMessagePageData?> loadAround(String messageId) async {
    try {
      var page = await repository.loadMessages(conversationId);
      final all = <ConnectMessage>[...page.messages];
      var pages = 0;
      while (!all.any((m) => m.id == messageId) && page.hasMore && all.isNotEmpty && pages < maxJumpPages) {
        page = await repository.loadMessages(conversationId, beforeId: all.first.id);
        all.insertAll(0, page.messages);
        pages++;
      }
      if (!all.any((m) => m.id == messageId)) return null;
      return connectPageToChat(
        ConnectMessagePage(messages: all, participants: page.participants, readMarkers: page.readMarkers, hasMore: page.hasMore, conversation: page.conversation),
        conversation,
      );
    } catch (_) {
      return null;
    }
  }

  bool _fromCustomer(ChatMessage m) {
    if (m.senderId == selfId) return false;
    for (final p in state?.participants ?? _initialParticipants) {
      if (p.id == m.senderId) return !p.isStaff;
    }
    return false;
  }

  bool _isText(ChatMessage m) => m.kind == 'text' && m.sticker == null && m.location == null;

  List<ConnectWorkLinkView> linksOf(String messageId) => _byMessage[messageId] ?? const [];

  ConnectWorkKind? suggestionFor(ChatMessage m) => connectMessageSuggestion(
    body: m.body,
    fromCustomer: _fromCustomer(m),
    isText: _isText(m),
    isDeleted: m.isDeleted,
    caps: _caps,
    linked: linksOf(m.id).isNotEmpty,
  );

  Future<void> openWork(BuildContext context, {String? messageId, ConnectWorkKind? suggested}) async {
    final caps = _caps;
    if (caps == null) return;
    await showConnectWorkFlow(context, caps: caps, conversationId: conversationId, messageId: messageId, suggested: suggested, onOpenConversation: onOpenConversation);
  }

  @override
  List<ChatMessageExtraAction> extraMessageActions(BuildContext context, ChatMessage message) {
    final caps = _caps;
    if (caps == null || !caps.anyAllowed || !_isText(message) || message.isDeleted) return const [];
    return [
      ChatMessageExtraAction(
        key: const Key('workMenuItem'),
        leading: '⚡',
        title: 'Biến thành…',
        onTap: () => openWork(context, messageId: message.id, suggested: suggestionFor(message)),
      ),
    ];
  }

  @override
  bool highlightMessage(ChatMessage message) => suggestionFor(message) != null;

  @override
  Widget? buildMessageFooter(BuildContext context, ChatMessage message, {required bool isMe}) {
    if (_caps == null) return null;
    final own = linksOf(message.id);
    final suggested = suggestionFor(message);
    if (suggested == null && own.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Column(
        crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (suggested != null)
            ConnectWorkSuggestChip(key: Key('workSuggest-${message.id}'), kind: suggested, onTap: () => openWork(context, messageId: message.id, suggested: suggested)),
          if (own.isNotEmpty)
            ConnectWorkLinkChips(
              links: own,
              alignEnd: isMe,
              onOpen: (link) => openConnectWorkLink(context, link, currentConversationId: conversationId, onOpenConversation: onOpenConversation),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    ConnectWork.linksVersion.removeListener(_reloadLinks);
    _work.dispose();
    super.dispose();
  }
}

/// Chip "⚡ Biến thành 🛠 Maint.?" dưới tin khách có từ khoá (mẫu màn 15).
class ConnectWorkSuggestChip extends StatelessWidget {
  const ConnectWorkSuggestChip({super.key, required this.kind, required this.onTap});
  final ConnectWorkKind kind;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final info = workKindInfo(kind);
    return Semantics(
      button: true,
      label: 'Biến thành ${info.label}?',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          constraints: const BoxConstraints(minHeight: 32),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: ConnectWorkStyle.suggestBg,
            borderRadius: BorderRadius.circular(999),
            border: Border.all(color: ConnectWorkStyle.suggestBorder),
          ),
          child: Text.rich(
            TextSpan(children: [
              const TextSpan(text: '⚡ Biến thành '),
              ...connectIconPrefixSpans(info.icon, size: 13, color: ConnectWorkStyle.suggestInk),
              TextSpan(text: '${info.chip}?'),
            ]),
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ConnectWorkStyle.suggestInk),
          ),
        ),
      ),
    );
  }
}

/// Chip bản ghi đã tạo (mã · trạng thái · người): bấm mở chat phiếu hoặc bản ghi trong ERP (web `WorkLinkChips`).
class ConnectWorkLinkChips extends StatelessWidget {
  const ConnectWorkLinkChips({super.key, required this.links, required this.onOpen, this.alignEnd = false});
  final List<ConnectWorkLinkView> links;
  final void Function(ConnectWorkLinkView link) onOpen;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final maxWidth = MediaQuery.sizeOf(context).width * 0.74;
    return Padding(
      padding: const EdgeInsets.only(top: 4),
      child: Wrap(
        alignment: alignEnd ? WrapAlignment.end : WrapAlignment.start,
        spacing: 4,
        runSpacing: 4,
        children: [
          for (final link in links)
            InkWell(
              key: Key('workLink-${link.id}'),
              onTap: () => onOpen(link),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                constraints: BoxConstraints(maxWidth: maxWidth, minHeight: 32),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                decoration: BoxDecoration(
                  color: ConnectWorkStyle.chipBackground(link.kind),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: ConnectWorkStyle.chipOutline(link.kind)),
                ),
                child: Text.rich(
                  TextSpan(children: [
                    ...connectIconPrefixSpans(link.icon, size: 13, color: ConnectWorkStyle.chipText(link.kind)),
                    TextSpan(text: link.code ?? workKindInfo(link.kind).chip, style: const TextStyle(fontWeight: FontWeight.w700)),
                    if (workLinkSubtitle(link).isNotEmpty) TextSpan(text: ' ${workLinkSubtitle(link)}'),
                  ]),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: ConnectWorkStyle.chipText(link.kind)),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
