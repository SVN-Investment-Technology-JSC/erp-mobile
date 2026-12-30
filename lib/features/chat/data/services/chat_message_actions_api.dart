import 'package:dio/dio.dart';

import '../models/chat_models.dart';

/// Lỗi của thao tác tin mở rộng (lưu, xoá phía tôi, đánh dấu chưa đọc, tin đã lưu): [message] là câu tiếng Việt ngắn để hiện ngay.
class ChatActionException implements Exception {
  const ChatActionException(this.message, {this.status});

  final String message;

  /// Mã HTTP (null: mất mạng / không rõ).
  final int? status;

  @override
  String toString() => message;
}

/// Một tin đã lưu (`GET chat/saved-messages`): tin + hội thoại + lúc lưu.
class ChatSavedMessageItem {
  const ChatSavedMessageItem({required this.message, required this.conversationId, this.conversationTitle, required this.savedAt});

  final ChatMessage message;
  final String conversationId;

  /// Tên hội thoại như người xem thấy (máy chủ có thể không gửi: giao diện tự tra).
  final String? conversationTitle;
  final DateTime savedAt;

  factory ChatSavedMessageItem.fromJson(Map<String, dynamic> j) {
    final raw = j['message'];
    final message = ChatMessage.fromJson(raw is Map ? Map<String, dynamic>.from(raw) : const {});
    final conv = (j['conversationId'] ?? message.conversationId).toString();
    final title = j['conversationTitle']?.toString().trim();
    return ChatSavedMessageItem(
      message: message,
      conversationId: conv,
      conversationTitle: (title ?? '').isEmpty ? null : title,
      savedAt: DateTime.tryParse(j['savedAt']?.toString() ?? '') ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}

class ChatSavedMessagesPage {
  const ChatSavedMessagesPage({this.items = const [], this.hasMore = false, this.nextBefore});

  final List<ChatSavedMessageItem> items;
  final bool hasMore;

  /// Truyền vào `before` để lấy trang kế; null = hết.
  final String? nextBefore;
}

/// Thao tác tin mở rộng của CHAT NỘI BỘ (`/api/platform/v1/chat`), cùng Dio với `ChatService`: lưu / bỏ lưu tin, xoá chỉ ở phía tôi,
/// đánh dấu chưa đọc từ một tin, danh sách tin đã lưu. Máy chủ cũ chưa có (404/405/501/503) thì ném [ChatActionException] với câu ngắn.
class ChatMessageActionsApi {
  ChatMessageActionsApi(this._dio);

  final Dio _dio;

  static const String _root = '/api/platform/v1/chat';

  static String _msg(String id) => '$_root/messages/${Uri.encodeComponent(id)}';

  /// Câu lỗi tiếng Việt cho [e]: máy chủ chưa hỗ trợ / câu của máy chủ (4xx) / mất mạng / [fallback].
  static ChatActionException errorOf(Object e, String fallback) {
    if (e is ChatActionException) return e;
    if (e is DioException) {
      final status = e.response?.statusCode;
      if (status == null) {
        final network = e.type == DioExceptionType.connectionError ||
            e.type == DioExceptionType.connectionTimeout ||
            e.type == DioExceptionType.receiveTimeout ||
            e.type == DioExceptionType.sendTimeout;
        return ChatActionException(network ? 'Mất kết nối, thử lại sau.' : fallback);
      }
      if (status == 404 || status == 405 || status == 501 || status == 503) {
        return ChatActionException('Máy chủ chưa hỗ trợ tính năng này.', status: status);
      }
      final data = e.response?.data;
      final text = data is Map ? (data['message'] ?? data['error'])?.toString().trim() ?? '' : '';
      if (status < 500 && text.isNotEmpty) return ChatActionException(text, status: status);
      return ChatActionException(fallback, status: status);
    }
    return ChatActionException(fallback);
  }

  Future<T> _run<T>(Future<T> Function() call, String fallback) async {
    try {
      return await call();
    } catch (e) {
      throw errorOf(e, fallback);
    }
  }

  /// `POST messages/:id/hide` (204): xoá chỉ ở phía tôi.
  Future<void> hide(String messageId) => _run(() async {
    await _dio.post<dynamic>('${_msg(messageId)}/hide');
  }, 'Không xoá được tin nhắn.');

  /// `PUT|DELETE messages/:id/save` → `{ messageId, saved, savedAt }`; trả trạng thái đã lưu mới.
  Future<bool> setSaved(String messageId, bool saved) => _run(() async {
    final path = '${_msg(messageId)}/save';
    final res = saved ? await _dio.put<dynamic>(path) : await _dio.delete<dynamic>(path);
    final data = res.data;
    return data is Map && data['saved'] is bool ? data['saved'] as bool : saved;
  }, saved ? 'Không lưu được tin nhắn.' : 'Không bỏ lưu được tin nhắn.');

  /// `POST messages/:id/unread` → `{ conversationId, unreadCount }`; trả số tin chưa đọc mới (null khi máy chủ không gửi).
  Future<int?> markUnread(String messageId) => _run(() async {
    final res = await _dio.post<dynamic>('${_msg(messageId)}/unread');
    final data = res.data;
    final n = data is Map ? data['unreadCount'] : null;
    return n is num ? n.toInt() : null;
  }, 'Không đánh dấu chưa đọc được.');

  /// `GET saved-messages?conversationId=&before=&limit=` (mới lưu trước).
  Future<ChatSavedMessagesPage> savedMessages({String? conversationId, String? before, int? limit}) => _run(() async {
    final res = await _dio.get<dynamic>('$_root/saved-messages', queryParameters: {
      if ((conversationId ?? '').isNotEmpty) 'conversationId': conversationId,
      if ((before ?? '').isNotEmpty) 'before': before,
      'limit': ?limit,
    });
    final data = res.data;
    if (data is! Map) return const ChatSavedMessagesPage();
    final raw = data['items'];
    final items = raw is List ? [for (final it in raw) if (it is Map) ChatSavedMessageItem.fromJson(Map<String, dynamic>.from(it))] : <ChatSavedMessageItem>[];
    final next = data['nextBefore']?.toString();
    return ChatSavedMessagesPage(items: items, hasMore: data['hasMore'] == true, nextBefore: (next ?? '').isEmpty ? null : next);
  }, 'Không tải được tin nhắn đã lưu.');
}
