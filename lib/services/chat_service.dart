import 'dart:io' as io;
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import '../models/chat_models.dart';
import '../providers/auth_provider.dart';
import '../utils/user_resolver.dart';
import 'api_client_helper.dart';

class ChatService {
  static final ChatService _instance = ChatService._internal();
  factory ChatService() => _instance;

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
  ));

  ChatService._internal() {
    ApiClientHelper.configureDio(_dio);
  }

  /// Lấy danh sách cuộc trò chuyện nội bộ
  Future<List<ChatConversation>> getConversations() async {
    try {
      final res = await _dio.get('/api/platform/v1/chat/conversations');
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['items'] ?? res.data['data'] ?? res.data;
        if (raw is List) {
          return raw
              .whereType<Map<String, dynamic>>()
              .map((c) => ChatConversation.fromJson(c))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[ChatService] getConversations error: $e');
    }
    return [];
  }

  /// Lấy tổng số tin nhắn chưa đọc
  Future<int> getUnreadCount() async {
    try {
      final res = await _dio.get('/api/platform/v1/chat/unread');
      if (res.statusCode == 200 && res.data != null) {
        final total = res.data['unreadTotal'] ?? res.data['total'] ?? res.data['unreadCount'];
        if (total is int) return total;
        if (total is num) return total.toInt();
      }
    } catch (e) {
      debugPrint('[ChatService] getUnreadCount error: $e');
    }
    return 0;
  }

  /// Lấy danh sách tin nhắn và mốc đã đọc của thành viên trong cuộc hội thoại
  Future<ChatMessagePageData> getMessagesPage(String conversationId, {String? before}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (before != null && before.isNotEmpty) {
        queryParams['before'] = before;
      }
      final res = await _dio.get(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages',
        queryParameters: queryParams,
      );
      if (res.statusCode == 200 && res.data != null) {
        final msgsRaw = res.data['messages'] ?? res.data['data'];
        final membersRaw = res.data['members'];
        final hasMore = res.data['hasMore'] == true;

        final messages = <ChatMessage>[];
        if (msgsRaw is List) {
          messages.addAll(
            msgsRaw.whereType<Map<String, dynamic>>().map((m) => ChatMessage.fromJson(m)),
          );
        }

        final members = <ChatMember>[];
        if (membersRaw is List) {
          members.addAll(
            membersRaw.whereType<Map<String, dynamic>>().map((m) => ChatMember.fromJson(m)),
          );
        }

        return ChatMessagePageData(
          messages: messages,
          members: members,
          hasMore: hasMore,
        );
      }
    } catch (e) {
      debugPrint('[ChatService] getMessagesPage error on $conversationId: $e');
    }
    return ChatMessagePageData(messages: [], members: []);
  }

  /// Lấy danh sách tin nhắn của một cuộc hội thoại
  Future<List<ChatMessage>> getMessages(String conversationId, {String? before}) async {
    final page = await getMessagesPage(conversationId, before: before);
    return page.messages;
  }

  /// Lấy ảnh chụp trạng thái trực tuyến của toàn bộ người dùng trong công ty
  Future<PresenceSnapshot?> getPresence() async {
    try {
      final res = await _dio.get('/api/realtime/v1/presence');
      if (res.statusCode == 200 && res.data != null && res.data is Map<String, dynamic>) {
        return PresenceSnapshot.fromJson(res.data as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('[ChatService] getPresence error: $e');
    }
    return null;
  }

  final Map<String, ({String url, DateTime expiresAt})> _attachmentUrlCache = {};

  static String groupAvatarUrl(String conversationId, int avatarVersion) {
    return '${AuthProvider.authBaseUrl}/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/avatar?v=$avatarVersion';
  }

  /// Gửi tin nhắn mới
  Future<ChatMessage?> sendMessage(
    String conversationId,
    String body, {
    List<String> mentions = const [],
    String? replyToId,
    List<String> attachmentIds = const [],
    String? clientId,
  }) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages',
        data: {
          'body': body.trim(),
          if (mentions.isNotEmpty) 'mentions': mentions,
          'replyToId': ?replyToId,
          if (attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
          if (clientId != null && clientId.isNotEmpty) 'clientId': clientId,
        },
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final raw = res.data['message'] ?? res.data;
        if (raw is Map<String, dynamic>) {
          return ChatMessage.fromJson(raw);
        }
      }
    } catch (e) {
      debugPrint('[ChatService] sendMessage error: $e');
    }
    return null;
  }

  /// Đánh dấu đã đọc tin nhắn
  Future<void> markRead(String conversationId, String messageId) async {
    try {
      await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/read',
        data: {'messageId': messageId},
      );
    } catch (e) {
      debugPrint('[ChatService] markRead error: $e');
    }
  }

  /// Thu hồi tin nhắn
  Future<bool> recallMessage(String messageId) async {
    try {
      final res = await _dio.delete(
        '/api/platform/v1/chat/messages/${Uri.encodeComponent(messageId)}',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] recallMessage error: $e');
      return false;
    }
  }

  /// Chỉnh sửa nội dung tin nhắn
  Future<ChatMessage?> editMessage(
    String messageId,
    String body, {
    List<String> mentions = const [],
  }) async {
    try {
      final res = await _dio.patch(
        '/api/platform/v1/chat/messages/${Uri.encodeComponent(messageId)}',
        data: {
          'body': body.trim(),
          if (mentions.isNotEmpty) 'mentions': mentions,
        },
      );
      if (res.statusCode == 200 && res.data != null) {
        if (res.data is Map<String, dynamic>) {
          return ChatMessage.fromJson(res.data as Map<String, dynamic>);
        }
      }
    } catch (e) {
      debugPrint('[ChatService] editMessage error: $e');
    }
    return null;
  }

  /// Thả cảm xúc / reaction vào tin nhắn ('love', 'haha', 'wow', 'sad', 'angry', 'like', hoặc null để gỡ)
  Future<ChatMessage?> reactToMessage(String messageId, String? reaction) async {
    try {
      final res = await _dio.put(
        '/api/platform/v1/chat/messages/${Uri.encodeComponent(messageId)}/reaction',
        data: {'reaction': reaction},
      );
      if (res.statusCode == 200 && res.data != null) {
        if (res.data is Map<String, dynamic>) {
          return ChatMessage.fromJson(res.data as Map<String, dynamic>);
        }
      }
    } catch (e) {
      debugPrint('[ChatService] reactToMessage error: $e');
    }
    return null;
  }

  /// Lấy danh bạ người dùng toàn công ty với cơ chế fallback đa nguồn
  Future<List<ChatPerson>> getPeopleDirectory() async {
    final endpoints = [
      '/api/platform/v1/people',
      '/api/workspace/v1/directory',
      '/api/platform/v1/tenant-users',
      '/api/platform/v1/users',
    ];

    for (final ep in endpoints) {
      try {
        final res = await _dio.get(ep);
        if (res.statusCode == 200 && res.data != null) {
          final raw = res.data['people'] ?? res.data['data'] ?? res.data['items'] ?? res.data['users'] ?? res.data;
          if (raw is List && raw.isNotEmpty) {
            final list = raw
                .whereType<Map<String, dynamic>>()
                .map((p) => ChatPerson.fromJson(p))
                .where((p) => p.id.isNotEmpty && p.fullName != 'Người dùng')
                .toList();
            if (list.isNotEmpty) {
              for (final p in list) {
                UserResolver.registerUser(p.id, p.fullName, email: p.email);
              }
              return list;
            }
          }
        }
      } catch (e) {
        debugPrint('[ChatService] getPeopleDirectory error on $ep: $e');
      }
    }

    // Fallback bổ trợ từ UserResolver cache (đã nạp từ tenant-users hoặc HRM)
    await UserResolver.ensureLoaded();
    if (UserResolver.allRawNames.isNotEmpty) {
      return UserResolver.allRawNames.entries.map((entry) {
        return ChatPerson(
          id: entry.key,
          fullName: entry.value,
          email: '',
        );
      }).toList();
    }

    return [];
  }

  /// Khởi tạo hoặc lấy cuộc trò chuyện trực tiếp 1-1 với một người
  Future<ChatConversation?> createDirectChat(String userId) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/direct',
        data: {'userId': userId},
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final raw = res.data is Map<String, dynamic>
            ? (res.data['conversation'] ?? res.data['data'] ?? res.data)
            : res.data;
        if (raw is Map<String, dynamic>) {
          return ChatConversation.fromJson(raw);
        }
      }
    } catch (e) {
      debugPrint('[ChatService] createDirectChat error: $e');
    }
    return null;
  }

  /// Tạo nhóm chat mới
  Future<ChatConversation?> createGroupChat(String title, List<String> memberIds) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/group',
        data: {
          'title': title.trim(),
          'memberIds': memberIds,
        },
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final raw = res.data is Map<String, dynamic>
            ? (res.data['conversation'] ?? res.data['data'] ?? res.data)
            : res.data;
        if (raw is Map<String, dynamic>) {
          return ChatConversation.fromJson(raw);
        }
      }
    } catch (e) {
      debugPrint('[ChatService] createGroupChat error: $e');
    }
    return null;
  }

  /// Đổi tên nhóm chat
  Future<bool> renameGroup(String conversationId, String title) async {
    try {
      final res = await _dio.patch(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}',
        data: {'title': title.trim()},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] renameGroup error: $e');
      return false;
    }
  }

  /// Thêm thành viên vào nhóm chat (khớp Web AddChatMembersRequest: { userIds })
  Future<bool> addGroupMembers(String conversationId, List<String> memberIds) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/members',
        data: {'userIds': memberIds},
      );
      return res.statusCode == 200 || res.statusCode == 201 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] addGroupMembers error: $e');
      return false;
    }
  }

  /// Xóa một thành viên khỏi nhóm chat
  Future<bool> removeGroupMember(String conversationId, String userId) async {
    try {
      final res = await _dio.delete(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/members/${Uri.encodeComponent(userId)}',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] removeGroupMember error: $e');
      return false;
    }
  }

  /// Tự rời khỏi nhóm chat
  Future<bool> leaveGroup(String conversationId) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/leave',
      );
      if (res.statusCode == 200 || res.statusCode == 204) return true;
    } catch (_) {
      // Fallback sang DELETE /members/me nếu endpoint /leave không tồn tại
    }
    try {
      final res = await _dio.delete(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/members/me',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] leaveGroup error: $e');
      return false;
    }
  }

  /// Tắt/bật thông báo cho cuộc trò chuyện (khớp Web PATCH /conversations/:id { muted })
  Future<bool> setMuted(String conversationId, bool muted) async {
    try {
      final res = await _dio.patch(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}',
        data: {'muted': muted},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] setMuted error: $e');
      return false;
    }
  }

  /// Xóa lịch sử trò chuyện phía mình (khớp Web POST /conversations/:id/clear)
  Future<bool> clearHistory(String conversationId) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/clear',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] clearHistory error: $e');
      return false;
    }
  }

  /// Lấy kho ảnh/video, tệp, liên kết đã chia sẻ trong cuộc trò chuyện
  Future<ChatSharedPage> getShared(
    String conversationId,
    String kind, {
    String? before,
    int limit = 24,
  }) async {
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/shared',
        queryParameters: {
          'kind': kind,
          'limit': limit,
          if (before != null && before.isNotEmpty) 'before': before,
        },
      );
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        return ChatSharedPage.fromJson(res.data as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('[ChatService] getShared($kind) error: $e');
    }
    return ChatSharedPage(items: const [], hasMore: false);
  }

  /// Đặt ảnh đại diện nhóm từ một ảnh đã gửi trong chính nhóm đó
  Future<ChatConversation?> setGroupAvatar(String conversationId, String attachmentId) async {
    try {
      final res = await _dio.put(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/avatar',
        data: {'attachmentId': attachmentId},
      );
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final raw = res.data['conversation'] ?? res.data['data'] ?? res.data;
        if (raw is Map<String, dynamic>) return ChatConversation.fromJson(raw);
      }
    } on DioException catch (e) {
      debugPrint('[ChatService] setGroupAvatar error (${e.response?.statusCode}): ${e.response?.data}');
    } catch (e) {
      debugPrint('[ChatService] setGroupAvatar error: $e');
    }
    return null;
  }

  /// Gỡ ảnh đại diện nhóm
  Future<ChatConversation?> removeGroupAvatar(String conversationId) async {
    try {
      final res = await _dio.delete(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/avatar',
      );
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final raw = res.data['conversation'] ?? res.data['data'] ?? res.data;
        if (raw is Map<String, dynamic>) return ChatConversation.fromJson(raw);
      }
    } catch (e) {
      debugPrint('[ChatService] removeGroupAvatar error: $e');
    }
    return null;
  }

  /// Lấy URL ký sẵn (có cache tạm theo expiresAt) để xem/tải tệp đính kèm
  Future<String?> getAttachmentUrl(String attachmentId) async {
    final cached = _attachmentUrlCache[attachmentId];
    if (cached != null && DateTime.now().isBefore(cached.expiresAt.subtract(const Duration(seconds: 30)))) {
      return cached.url;
    }
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/attachments/${Uri.encodeComponent(attachmentId)}/url',
      );
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final parsed = ChatAttachmentUrl.fromJson(res.data as Map<String, dynamic>);
        if (parsed.url.isNotEmpty) {
          final exp = DateTime.tryParse(parsed.expiresAt)?.toLocal() ??
              DateTime.now().add(const Duration(minutes: 5));
          _attachmentUrlCache[attachmentId] = (url: parsed.url, expiresAt: exp);
          return parsed.url;
        }
      }
    } catch (e) {
      debugPrint('[ChatService] getAttachmentUrl error: $e');
    }
    return null;
  }

  /// Tải tệp lên theo quy trình 3 bước chuẩn Web:
  /// 1) POST /attachments/uploads -> xin uploadUrl + uploadHeaders
  /// 2) PUT thẳng bytes lên uploadUrl
  /// 3) POST /attachments/:id/complete -> xác nhận
  Future<ChatAttachment?> uploadAttachment({
    required String conversationId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) async {
    try {
      final initRes = await _dio.post(
        '/api/platform/v1/chat/attachments/uploads',
        data: {
          'conversationId': conversationId,
          'fileName': fileName.isNotEmpty ? fileName : 'tep-dinh-kem',
          'contentType': contentType.isNotEmpty ? contentType : 'application/octet-stream',
          'sizeBytes': bytes.length,
        },
      );
      if (initRes.statusCode != 200 && initRes.statusCode != 201) return null;
      final initData = initRes.data;
      if (initData is! Map<String, dynamic>) return null;

      final attRaw = initData['attachment'];
      final uploadUrl = initData['uploadUrl']?.toString() ?? '';
      if (attRaw is! Map<String, dynamic> || uploadUrl.isEmpty) return null;

      final attachment = ChatAttachment.fromJson(attRaw);
      final rawHeaders = initData['uploadHeaders'];
      final headers = <String, dynamic>{};
      if (rawHeaders is Map) {
        for (final entry in rawHeaders.entries) {
          headers[entry.key.toString()] = entry.value.toString();
        }
      }
      headers.putIfAbsent('Content-Type', () => contentType);

      // Dùng Dio độc lập cho presigned URL (không gắn cookie auth lên S3/MinIO)
      final uploadDio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        sendTimeout: const Duration(minutes: 2),
        receiveTimeout: const Duration(seconds: 30),
      ));
      if (!kIsWeb) {
        uploadDio.httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => io.HttpClient()..badCertificateCallback = (_, _, _) => true,
        );
      }

      final putRes = await uploadDio.put(
        uploadUrl,
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {
            ...headers,
            Headers.contentLengthHeader: bytes.length,
          },
          contentType: contentType,
        ),
      );
      if (putRes.statusCode == null || putRes.statusCode! < 200 || putRes.statusCode! >= 300) {
        return null;
      }

      final completeRes = await _dio.post(
        '/api/platform/v1/chat/attachments/${Uri.encodeComponent(attachment.id)}/complete',
      );
      if (completeRes.statusCode == 200 || completeRes.statusCode == 201 || completeRes.statusCode == 204) {
        return attachment;
      }
    } catch (e) {
      debugPrint('[ChatService] uploadAttachment error: $e');
    }
    return null;
  }
}

