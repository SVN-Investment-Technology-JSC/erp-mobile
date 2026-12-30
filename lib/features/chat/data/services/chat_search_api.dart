import 'package:dio/dio.dart';

import '../models/chat_models.dart';
import 'chat_message_actions_api.dart';

/// Chữ tìm ngắn nhất máy chủ chịu tìm (sau trim); ngắn hơn thì trả trang rỗng, app khỏi gọi.
const int kChatSearchMinChars = 2;

/// Một tin khớp khi tìm trên mọi hội thoại (`GET chat/search/messages`).
class ChatMessageSearchHit {
  const ChatMessageSearchHit({required this.conversationId, required this.message});

  final String conversationId;
  final ChatMessage message;

  factory ChatMessageSearchHit.fromJson(Map<String, dynamic> j) {
    final raw = j['message'];
    final message = ChatMessage.fromJson(raw is Map ? Map<String, dynamic>.from(raw) : const {});
    final conv = (j['conversationId'] ?? '').toString();
    return ChatMessageSearchHit(conversationId: conv.isEmpty ? message.conversationId : conv, message: message);
  }
}

class ChatMessageSearchPage {
  const ChatMessageSearchPage({this.hits = const [], this.hasMore = false, this.nextBefore});

  final List<ChatMessageSearchHit> hits;
  final bool hasMore;

  /// Gửi vào `before` để lấy trang cũ hơn; null = hết.
  final String? nextBefore;
}

/// Một tệp khớp tên khi tìm trên mọi hội thoại (`GET chat/search/files`).
class ChatFileSearchHit {
  const ChatFileSearchHit({
    required this.conversationId,
    required this.messageId,
    required this.senderId,
    required this.createdAt,
    required this.attachment,
  });

  final String conversationId;
  final String messageId;
  final String senderId;
  final String createdAt;
  final ChatAttachment attachment;

  factory ChatFileSearchHit.fromJson(Map<String, dynamic> j) {
    final raw = j['attachment'];
    return ChatFileSearchHit(
      conversationId: (j['conversationId'] ?? '').toString(),
      messageId: (j['messageId'] ?? '').toString(),
      senderId: (j['senderId'] ?? '').toString(),
      createdAt: (j['createdAt'] ?? '').toString(),
      attachment: ChatAttachment.fromJson(raw is Map ? Map<String, dynamic>.from(raw) : const {}),
    );
  }
}

class ChatFileSearchPage {
  const ChatFileSearchPage({this.hits = const [], this.hasMore = false});

  final List<ChatFileSearchHit> hits;
  final bool hasMore;
}

/// Nhóm mình đang là thành viên (`GET chat/groups`), kể cả nhóm đang "Ẩn trò chuyện" ([hiddenIds]).
class ChatMyGroups {
  const ChatMyGroups({this.groups = const [], this.hiddenIds = const {}});

  final List<ChatConversation> groups;
  final Set<String> hiddenIds;
}

/// Tìm kiếm của chat nội bộ (`/api/platform/v1/chat`), cùng Dio với `ChatService`: tìm tin và tệp trên mọi hội thoại của mình,
/// danh sách nhóm của tôi. Lỗi ném [ChatActionException] (câu tiếng Việt ngắn).
class ChatSearchApi {
  ChatSearchApi(this._dio);

  final Dio _dio;

  static const String _root = '/api/platform/v1/chat';

  Future<T> _run<T>(Future<T> Function() call, String fallback) async {
    try {
      return await call();
    } catch (e) {
      throw ChatMessageActionsApi.errorOf(e, fallback);
    }
  }

  /// `GET search/messages?q=&before=&limit=` (mới → cũ). [q] dưới [kChatSearchMinChars] ký tự: trang rỗng, không gọi máy chủ.
  Future<ChatMessageSearchPage> messages(String q, {String? before, int? limit, CancelToken? cancelToken}) async {
    final query = q.trim();
    if (query.length < kChatSearchMinChars) return const ChatMessageSearchPage();
    return _run(() async {
      final res = await _dio.get<dynamic>(
        '$_root/search/messages',
        queryParameters: {'q': query, if ((before ?? '').isNotEmpty) 'before': before, 'limit': ?limit},
        cancelToken: cancelToken,
      );
      final data = res.data;
      if (data is! Map) return const ChatMessageSearchPage();
      final raw = data['hits'];
      final hits = [
        if (raw is List)
          for (final it in raw)
            if (it is Map) ChatMessageSearchHit.fromJson(Map<String, dynamic>.from(it)),
      ];
      final next = data['nextBefore']?.toString();
      return ChatMessageSearchPage(hits: hits, hasMore: data['hasMore'] == true, nextBefore: (next ?? '').isEmpty ? null : next);
    }, 'Không tìm được tin nhắn.');
  }

  /// `GET search/files?q=&limit=` (tên tệp, mới → cũ). [q] dưới [kChatSearchMinChars] ký tự: trang rỗng, không gọi máy chủ.
  Future<ChatFileSearchPage> files(String q, {int? limit, CancelToken? cancelToken}) async {
    final query = q.trim();
    if (query.length < kChatSearchMinChars) return const ChatFileSearchPage();
    return _run(() async {
      final res = await _dio.get<dynamic>(
        '$_root/search/files',
        queryParameters: {'q': query, 'limit': ?limit},
        cancelToken: cancelToken,
      );
      final data = res.data;
      if (data is! Map) return const ChatFileSearchPage();
      final raw = data['hits'];
      final hits = [
        if (raw is List)
          for (final it in raw)
            if (it is Map) ChatFileSearchHit.fromJson(Map<String, dynamic>.from(it)),
      ];
      return ChatFileSearchPage(hits: hits, hasMore: data['hasMore'] == true);
    }, 'Không tìm được tệp.');
  }

  /// Một hội thoại theo id (`GET conversations/:id`), để mở kết quả thuộc cuộc không có trong danh sách (vd. đã ẩn); lỗi → null.
  Future<ChatConversation?> conversation(String id) async {
    try {
      final res = await _dio.get<dynamic>('$_root/conversations/${Uri.encodeComponent(id)}');
      final data = res.data;
      if (data is! Map) return null;
      final raw = data['conversation'] is Map ? data['conversation'] as Map : data;
      final conv = ChatConversation.fromJson(Map<String, dynamic>.from(raw));
      return conv.id.isEmpty ? null : conv;
    } catch (_) {
      return null;
    }
  }

  /// `GET groups` → `{ groups, hiddenIds }`: mọi nhóm mình đang ở (kể cả đã ẩn), máy chủ sắp theo tên.
  Future<ChatMyGroups> groups() => _run(() async {
    final res = await _dio.get<dynamic>('$_root/groups');
    final data = res.data;
    if (data is! Map) return const ChatMyGroups();
    final raw = data['groups'];
    final hidden = data['hiddenIds'];
    return ChatMyGroups(
      groups: [
        if (raw is List)
          for (final it in raw)
            if (it is Map) ChatConversation.fromJson(Map<String, dynamic>.from(it)),
      ],
      hiddenIds: {if (hidden is List) for (final id in hidden) id.toString()},
    );
  }, 'Không tải được danh sách nhóm.');
}
