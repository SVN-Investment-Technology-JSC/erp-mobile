import '../../domain/connect_message_actions.dart';
import 'api_connect_repositories.dart' show ConnectChatTransport;
import 'connect_http.dart';
import 'connect_parsers.dart';

/// Phân tích `ConnectMessageConversationRef` (`{id, kind, title}`).
ConnectMessageConversationRef parseMessageConversationRef(Object? raw) {
  final j = asMap(raw);
  return ConnectMessageConversationRef(id: str(j['id']) ?? '', title: str(j['title']) ?? '', isGroup: j['kind'] == 'group');
}

/// `ConnectSavedMessagePage {items: [{message, conversation, savedAt}], hasMore, nextBefore}`.
ConnectSavedMessagePage parseSavedMessagePage(Object? raw) {
  final j = asMap(raw);
  return ConnectSavedMessagePage(
    items: [
      for (final it in asList(j['items']))
        ConnectSavedMessage(
          message: parseMessage(asMap(it)['message']).copyWith(saved: true),
          conversation: parseMessageConversationRef(asMap(it)['conversation']),
          savedAt: date(asMap(it)['savedAt']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
        ),
    ],
    hasMore: j['hasMore'] == true,
    nextBefore: str(j['nextBefore']),
  );
}

/// `ConnectMessageSearchPage {hits: [{message, conversation}], hasMore, nextBefore}`.
ConnectMessageSearchPage parseMessageSearchPage(Object? raw) {
  final j = asMap(raw);
  return ConnectMessageSearchPage(
    hits: [
      for (final h in asList(j['hits'])) ConnectMessageSearchHit(message: parseMessage(asMap(h)['message']), conversation: parseMessageConversationRef(asMap(h)['conversation'])),
    ],
    hasMore: j['hasMore'] == true,
    nextBefore: str(j['nextBefore']),
  );
}

/// `ConnectFileSearchPage {hits: [{conversation, messageId, senderId, senderType, senderName, createdAt, attachment}], hasMore}`.
ConnectFileSearchPage parseFileSearchPage(Object? raw) {
  final j = asMap(raw);
  return ConnectFileSearchPage(
    hits: [
      for (final h in asList(j['hits']))
        ConnectFileSearchHit(
          conversation: parseMessageConversationRef(asMap(h)['conversation']),
          messageId: str(asMap(h)['messageId']) ?? '',
          senderId: str(asMap(h)['senderId']) ?? '',
          senderType: switch (str(asMap(h)['senderType'])) {
            'staff' => ConnectSenderType.staff,
            'system' => ConnectSenderType.system,
            _ => ConnectSenderType.customer,
          },
          senderName: str(asMap(h)['senderName']),
          createdAt: date(asMap(h)['createdAt']) ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
          attachment: parseAttachment(asMap(h)['attachment']),
        ),
    ],
    hasMore: j['hasMore'] == true,
  );
}

/// Thao tác tin nhắn (mẫu màn 12) của bản API thật, CÙNG đường dẫn hai phía qua [ConnectChatTransport] (khách `/api/connect/v1/chat/...`,
/// nhân viên `/api/platform/v1/connect/chat/...`). Gắn vào `ApiConnectChatRepository`.
mixin ApiConnectMessageActions implements ConnectMessageActions {
  ConnectChatTransport get t;

  String _msg(String id) => 'chat/messages/${Uri.encodeComponent(id)}';

  @override
  bool get messageActionsStaffSide => t.staffSide;

  @override
  Future<ConnectMessageSettingsView> messageSettings() async => ConnectMessageSettingsView.fromJson(asMap(await t.call('GET', 'chat/message-settings')));

  @override
  Future<bool> setMessageSaved(String messageId, bool saved) async {
    final j = asMap(await t.call(saved ? 'PUT' : 'DELETE', '${_msg(messageId)}/save'));
    return j.containsKey('saved') ? j['saved'] == true : saved;
  }

  @override
  Future<ConnectSavedMessagePage> savedMessages({String? conversationId, String? before, int? limit}) async => parseSavedMessagePage(
    await t.call('GET', 'chat/saved-messages', query: {
      if ((conversationId ?? '').isNotEmpty) 'conversationId': conversationId,
      if ((before ?? '').isNotEmpty) 'before': before,
      'limit': '${limit ?? 30}',
    }),
  );

  @override
  Future<void> hideMessage(String messageId) => t.call('POST', '${_msg(messageId)}/hide');

  @override
  Future<int> markUnreadFrom(String messageId) async {
    final j = asMap(await t.call('POST', '${_msg(messageId)}/unread'));
    return j['unreadCount'] is num ? (j['unreadCount'] as num).toInt() : 0;
  }

  @override
  Future<ConnectMessageSearchPage> searchAllMessages(String query, {String? before, int? limit}) async =>
      parseMessageSearchPage(await t.call('GET', 'chat/search', query: {'q': query, if ((before ?? '').isNotEmpty) 'before': before, 'limit': '${limit ?? 20}'}));

  @override
  Future<ConnectFileSearchPage> searchAllFiles(String query, {int? limit}) async =>
      parseFileSearchPage(await t.call('GET', 'chat/search/files', query: {'q': query, 'limit': '${limit ?? 30}'}));

  @override
  Future<ConnectQuickReplyList> quickReplies({String? query}) async {
    _staffOnly();
    final j = asMap(await t.call('GET', 'chat/quick-replies', query: {if ((query ?? '').trim().isNotEmpty) 'q': query!.trim()}));
    return ConnectQuickReplyList(items: [for (final it in asList(j['items'])) ConnectQuickReply.fromJson(asMap(it))], canManageShared: j['canManageShared'] == true);
  }

  @override
  Future<ConnectQuickReply> createQuickReply({required String title, required String body, String? shortcut, bool shared = false}) async {
    _staffOnly();
    return ConnectQuickReply.fromJson(asMap(await t.call('POST', 'chat/quick-replies', data: {'title': title, 'body': body, 'shortcut': shortcut, 'shared': shared})));
  }

  @override
  Future<ConnectQuickReply> updateQuickReply(String id, {String? title, String? body, String? shortcut}) async {
    _staffOnly();
    return ConnectQuickReply.fromJson(
      asMap(await t.call('PATCH', 'chat/quick-replies/${Uri.encodeComponent(id)}', data: {'title': ?title, 'body': ?body, 'shortcut': shortcut})),
    );
  }

  @override
  Future<void> deleteQuickReply(String id) async {
    _staffOnly();
    await t.call('DELETE', 'chat/quick-replies/${Uri.encodeComponent(id)}');
  }

  String? _company;

  @override
  Future<String> companyName() async {
    if (!t.staffSide) return '';
    if (_company != null) return _company!;
    try {
      return _company = str(asMap(await t.call('GET', 'capabilities'))['tenantName']) ?? '';
    } catch (_) {
      return '';
    }
  }

  void _staffOnly() {
    if (!t.staffSide) throw UnsupportedError('Mẫu trả lời nhanh chỉ dành cho nhân viên.');
  }
}
