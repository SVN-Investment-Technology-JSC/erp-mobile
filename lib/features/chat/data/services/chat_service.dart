import '../../../../core/security/tls_policy.dart';
import 'dart:io' as io;
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import '../models/chat_location.dart';
import '../models/chat_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/utils/user_resolver.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../../core/network/paced_upload.dart';
import '../../../call/presentation/call_activity.dart';
import 'chat_message_actions_api.dart';
import 'chat_search_api.dart';
import 'chat_upload_source.dart';

export 'chat_message_actions_api.dart';
export 'chat_search_api.dart';

/// Tin chia sẻ vị trí không còn (đã thu hồi) hoặc người gọi không còn quyền: dừng chia sẻ hẳn.
class LocationGone implements Exception {
  const LocationGone();
}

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

  /// Lưu / bỏ lưu tin, xoá chỉ ở phía tôi, đánh dấu chưa đọc từ một tin, tin đã lưu: cùng Dio (cùng gốc API, phiên, làm mới phiên).
  late final ChatMessageActionsApi messageActions = ChatMessageActionsApi(_dio);

  /// Tìm tin / tệp trên mọi hội thoại của mình, "Nhóm của tôi": cùng Dio.
  late final ChatSearchApi search = ChatSearchApi(_dio);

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
  Future<int> getUnreadCount() async => await getUnreadCountOrNull() ?? 0;

  /// Như [getUnreadCount] nhưng lỗi / máy chủ không trả số thì `null` (không coi là 0: số trên icon app không bị đè thành 0 khi mất mạng).
  Future<int?> getUnreadCountOrNull() async {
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
    return null;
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

        final pinsRaw = res.data['pins'];
        final pins = <ChatPinnedMessage>[];
        if (pinsRaw is List) {
          pins.addAll(
            pinsRaw
                .whereType<Map>()
                .map((p) => ChatPinnedMessage.fromJson(Map<String, dynamic>.from(p))),
          );
        }

        final convRaw = res.data['conversation'];
        return ChatMessagePageData(
          conversation: convRaw is Map ? ChatConversation.fromJson(Map<String, dynamic>.from(convRaw)) : null,
          messages: messages,
          members: members,
          pins: pins,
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

  /// Gửi tin nhắn mới (trả kèm trạng thái 429 & thông báo lỗi để UI không mất tin và retry cùng `clientId`).
  /// [replyToAttachmentId]: trả lời đúng một ảnh/tệp của tin [replyToId] (một ảnh trong album); chỉ gửi kèm khi có [replyToId].
  Future<ChatSendResult> sendMessageWithStatus(
    String conversationId,
    String body, {
    List<String> mentions = const [],
    String? replyToId,
    String? replyToAttachmentId,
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
          if (replyToId != null && replyToAttachmentId != null) 'replyToAttachmentId': replyToAttachmentId,
          if (attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
          if (clientId != null && clientId.isNotEmpty) 'clientId': clientId,
        },
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        final raw = res.data['message'] ?? res.data;
        if (raw is Map<String, dynamic>) {
          return ChatSendResult(message: ChatMessage.fromJson(raw));
        }
      }
      return const ChatSendResult(errorMessage: 'Không thể gửi tin nhắn.');
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final serverMsg = (e.response?.data is Map && e.response!.data['message'] != null)
          ? e.response!.data['message'].toString().trim()
          : '';
      if (status == 429) {
        return ChatSendResult(
          rateLimited: true,
          errorMessage: serverMsg.isNotEmpty ? serverMsg : 'Gửi quá nhanh, vui lòng thử lại sau giây lát.',
        );
      }
      debugPrint('[ChatService] sendMessage error ($status): $e');
      return ChatSendResult(
        errorMessage: serverMsg.isNotEmpty ? serverMsg : 'Không thể gửi tin nhắn, vui lòng thử lại.',
      );
    } catch (e) {
      debugPrint('[ChatService] sendMessage error: $e');
      return const ChatSendResult(errorMessage: 'Không thể gửi tin nhắn, vui lòng thử lại.');
    }
  }

  static String? _mapProvider;

  /// Bản đồ dùng cho thẻ vị trí: `google` (ảnh kiểu Google Maps lấy qua máy chủ) hoặc `osm`. Hỏi một lần; lỗi / máy chủ cũ thì `osm`.
  Future<String> getMapProvider() async {
    final cached = _mapProvider;
    if (cached != null) return cached;
    try {
      final res = await _dio.get('/api/platform/v1/chat/map-config');
      final provider = res.data is Map && res.data['provider'] == 'google' ? 'google' : 'osm';
      return _mapProvider = provider;
    } catch (e) {
      debugPrint('[ChatService] getMapProvider error: $e');
      return 'osm';
    }
  }

  /// Gửi vị trí (tĩnh hoặc chia sẻ trực tiếp [liveMinutes] phút kèm hành trình). `body` để trống: máy chủ tự dựng chữ dự phòng.
  Future<ChatSendResult> sendLocation(
    String conversationId, {
    required double lat,
    required double lng,
    double? accuracy,
    String? label,
    int? liveMinutes,
    String? clientId,
  }) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages',
        data: {
          'body': '',
          'location': {
            'lat': lat,
            'lng': lng,
            'accuracy': ?accuracy,
            if (label != null && label.trim().isNotEmpty) 'label': label.trim(),
            'liveMinutes': ?liveMinutes,
          },
          if (clientId != null && clientId.isNotEmpty) 'clientId': clientId,
        },
      );
      final raw = res.data['message'] ?? res.data;
      if ((res.statusCode == 200 || res.statusCode == 201) && raw is Map<String, dynamic>) {
        return ChatSendResult(message: ChatMessage.fromJson(raw));
      }
      return const ChatSendResult(errorMessage: 'Không thể gửi vị trí.');
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final serverMsg = (e.response?.data is Map && e.response!.data['message'] != null) ? e.response!.data['message'].toString().trim() : '';
      return ChatSendResult(
        rateLimited: status == 429,
        errorMessage: serverMsg.isNotEmpty ? serverMsg : 'Không thể gửi vị trí, vui lòng thử lại.',
      );
    } catch (e) {
      debugPrint('[ChatService] sendLocation error: $e');
      return const ChatSendResult(errorMessage: 'Không thể gửi vị trí, vui lòng thử lại.');
    }
  }

  /// Cài đặt chat của mình; null khi lỗi mạng hoặc máy chủ chưa có (giữ nguyên giá trị đang có).
  Future<ChatSettings?> getSettings() async {
    try {
      final res = await _dio.get('/api/platform/v1/chat/settings');
      if (res.statusCode == 200) return ChatSettings.tryParse(res.data);
    } catch (e) {
      debugPrint('[ChatService] getSettings error: $e');
    }
    return null;
  }

  /// Lưu cài đặt chat (chỉ gửi trường được truyền: máy chủ giữ nguyên trường còn lại); trả cài đặt máy chủ đã lưu, null khi lỗi.
  Future<ChatSettings?> updateSettings({bool? hideReadReceipts, bool? hidePresence}) async {
    final data = <String, Object>{
      'hideReadReceipts': ?hideReadReceipts,
      'hidePresence': ?hidePresence,
    };
    if (data.isEmpty) return null;
    try {
      final res = await _dio.put('/api/platform/v1/chat/settings', data: data);
      if (res.statusCode == 200 || res.statusCode == 201 || res.statusCode == 204) {
        return ChatSettings.tryParse(res.data);
      }
    } catch (e) {
      debugPrint('[ChatService] updateSettings error: $e');
    }
    return null;
  }

  /// Gửi nhãn dán [sticker] (`noto-1f600`). `body` là chữ dự phòng cho bản cũ; máy chủ trả tin có `sticker`.
  Future<ChatSendResult> sendSticker(
    String conversationId,
    String sticker, {
    String? replyToId,
    String? replyToAttachmentId,
    String? clientId,
  }) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages',
        data: {
          'body': '[Nhãn dán]',
          'sticker': sticker,
          'replyToId': ?replyToId,
          if (replyToId != null && replyToAttachmentId != null) 'replyToAttachmentId': replyToAttachmentId,
          if (clientId != null && clientId.isNotEmpty) 'clientId': clientId,
        },
      );
      final raw = res.data['message'] ?? res.data;
      if ((res.statusCode == 200 || res.statusCode == 201) && raw is Map<String, dynamic>) {
        return ChatSendResult(message: ChatMessage.fromJson(raw));
      }
      return const ChatSendResult(errorMessage: 'Không thể gửi nhãn dán.');
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final serverMsg = (e.response?.data is Map && e.response!.data['message'] != null) ? e.response!.data['message'].toString().trim() : '';
      return ChatSendResult(
        rateLimited: status == 429,
        errorMessage: serverMsg.isNotEmpty ? serverMsg : 'Không thể gửi nhãn dán, vui lòng thử lại.',
      );
    } catch (e) {
      debugPrint('[ChatService] sendSticker error: $e');
      return const ChatSendResult(errorMessage: 'Không thể gửi nhãn dán, vui lòng thử lại.');
    }
  }

  /// Người chia sẻ báo vị trí mới. Trả `true` nếu còn chia sẻ, `false` nếu đã hết hạn/dừng, `null` khi lỗi mạng (thử lại sau);
  /// [LocationGone] khi tin không còn / không còn quyền (404, 403).
  Future<bool?> updateLiveLocation(String conversationId, String messageId, {required double lat, required double lng, double? accuracy}) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/location',
        data: {'lat': lat, 'lng': lng, 'accuracy': ?accuracy},
      );
      return res.data is Map ? res.data['live'] == true : true;
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 404 || status == 403) throw const LocationGone();
      debugPrint('[ChatService] updateLiveLocation error ($status): $e');
      return null;
    } catch (e) {
      debugPrint('[ChatService] updateLiveLocation error: $e');
      return null;
    }
  }

  Future<ChatMessage?> stopLiveLocation(String conversationId, String messageId) async {
    try {
      final res = await _dio.post('/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/location/stop');
      final raw = res.data is Map ? (res.data['message'] ?? res.data) : null;
      return raw is Map<String, dynamic> ? ChatMessage.fromJson(raw) : null;
    } catch (e) {
      debugPrint('[ChatService] stopLiveLocation error: $e');
      return null;
    }
  }

  /// Hành trình của một lần chia sẻ trực tiếp.
  Future<ChatLocationTrail?> getLocationTrail(String conversationId, String messageId) async {
    try {
      final res = await _dio.get('/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages/${Uri.encodeComponent(messageId)}/location/trail');
      final data = res.data;
      if (data is! Map) return null;
      final location = ChatLocation.tryParse(data['location']);
      if (location == null) return null;
      final raw = data['points'];
      final points = <ChatLocationPoint>[
        if (raw is List)
          for (final p in raw)
            if (p is Map && p['lat'] is num && p['lng'] is num && DateTime.tryParse('${p['at']}') != null)
              ChatLocationPoint(lat: (p['lat'] as num).toDouble(), lng: (p['lng'] as num).toDouble(), at: DateTime.parse('${p['at']}').toLocal()),
      ];
      return ChatLocationTrail(points: points, location: location);
    } catch (e) {
      debugPrint('[ChatService] getLocationTrail error: $e');
      return null;
    }
  }

  /// Gửi tin nhắn mới (giữ signature tương thích ngược)
  Future<ChatMessage?> sendMessage(
    String conversationId,
    String body, {
    List<String> mentions = const [],
    String? replyToId,
    List<String> attachmentIds = const [],
    String? clientId,
  }) async {
    final result = await sendMessageWithStatus(
      conversationId,
      body,
      mentions: mentions,
      replyToId: replyToId,
      attachmentIds: attachmentIds,
      clientId: clientId,
    );
    return result.message;
  }

  /// Đánh dấu đã đọc tất cả cuộc hội thoại (`POST /conversations/read-all` → `{ count }`).
  Future<int?> markAllRead() async {
    try {
      final res = await _dio.post('/api/platform/v1/chat/conversations/read-all');
      if (res.statusCode == 200 || res.statusCode == 204) {
        if (res.data is Map && res.data['count'] is num) {
          return (res.data['count'] as num).toInt();
        }
        return 0;
      }
    } catch (e) {
      debugPrint('[ChatService] markAllRead error: $e');
    }
    return null;
  }

  /// Lấy danh sách phòng ban/đơn vị & thành viên để chọn nhanh khi tạo/thêm thành viên nhóm.
  Future<List<ChatOrgUnit>> getPeopleOrganization() async {
    try {
      final res = await _dio.get('/api/platform/v1/people/organization');
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data;
        final list = raw is List
            ? raw
            : (raw is Map
                ? (raw['units'] ?? raw['departments'] ?? raw['organization'] ?? raw['items'] ?? const [])
                : const []);
        if (list is List) {
          return list
              .whereType<Map>()
              .map((m) => ChatOrgUnit.fromJson(Map<String, dynamic>.from(m)))
              .where((u) => u.name.isNotEmpty)
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[ChatService] getPeopleOrganization error: $e');
    }
    return const [];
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

  /// Tự rời khỏi nhóm chat. [silent] = rời trong im lặng: chỉ trưởng/phó nhóm thấy tin "đã rời nhóm" (web `chatApi.leave`).
  Future<bool> leaveGroup(String conversationId, {bool silent = false}) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/leave',
        data: silent ? const {'silent': true} : null,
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

  /// Cập nhật tuỳ chọn hội thoại (khớp Web PATCH /conversations/:id: pinned, muted, mutedUntil, markedUnread, hidden, title)
  Future<bool> updateConversationPrefs(
    String conversationId, {
    bool? pinned,
    bool? muted,
    String? mutedUntil,
    bool clearMutedUntil = false,
    bool? markedUnread,
    bool? hidden,
    String? title,
  }) async {
    final body = <String, dynamic>{};
    if (pinned != null) body['pinned'] = pinned;
    if (muted != null) body['muted'] = muted;
    if (clearMutedUntil) {
      body['mutedUntil'] = null;
    } else if (mutedUntil != null) {
      body['mutedUntil'] = mutedUntil;
    }
    if (markedUnread != null) body['markedUnread'] = markedUnread;
    if (hidden != null) body['hidden'] = hidden;
    if (title != null) body['title'] = title.trim();
    if (body.isEmpty) return true;
    try {
      final res = await _dio.patch(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}',
        data: body,
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] updateConversationPrefs error: $e');
      return false;
    }
  }

  /// Tắt/bật thông báo cho cuộc trò chuyện (khớp Web PATCH /conversations/:id { muted, mutedUntil })
  Future<bool> setMuted(String conversationId, bool muted, {String? mutedUntil}) =>
      updateConversationPrefs(
        conversationId,
        muted: muted,
        mutedUntil: muted ? mutedUntil : null,
        clearMutedUntil: !muted,
      );

  /// Xoá hội thoại phía mình (ẩn lịch sử, người khác vẫn thấy — POST /conversations/:id/delete, 204)
  Future<bool> deleteConversation(String conversationId) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/delete',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] deleteConversation error: $e');
      return false;
    }
  }

  /// Lấy toàn bộ tên gợi nhớ của chính mình (GET /api/platform/v1/chat/aliases)
  /// Trả null khi LỖI (mất mạng, 401…) để nơi gọi giữ bảng cũ, không xoá nhầm hết biệt danh; bảng rỗng thật thì trả `{}`.
  Future<Map<String, String>?> getAliases() async {
    try {
      final res = await _dio.get('/api/platform/v1/chat/aliases');
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is Map ? (res.data['aliases'] ?? res.data['data'] ?? res.data) : res.data;
        if (raw is List) {
          final map = <String, String>{};
          for (final item in raw) {
            if (item is Map) {
              final uid = (item['userId'] ?? item['user_id'])?.toString() ?? '';
              final alias = item['alias']?.toString().trim() ?? '';
              if (uid.isNotEmpty && alias.isNotEmpty) {
                map[uid.toLowerCase()] = alias;
              }
            }
          }
          return map;
        }
      }
    } catch (e) {
      debugPrint('[ChatService] getAliases error: $e');
    }
    return null;
  }

  /// Đặt/xoá tên gợi nhớ cho một người (PUT /api/platform/v1/chat/aliases/:userId, tối đa 60 ký tự)
  Future<bool> setAlias(String userId, String? alias) async {
    final trimmed = alias?.trim();
    try {
      final res = await _dio.put(
        '/api/platform/v1/chat/aliases/${Uri.encodeComponent(userId)}',
        data: {'alias': (trimmed == null || trimmed.isEmpty) ? null : trimmed},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] setAlias error: $e');
      return false;
    }
  }

  /// Tìm tin nhắn trong một hội thoại (GET /conversations/:id/messages/search?q=&before=)
  Future<({List<ChatMessage> messages, bool hasMore})> searchMessages(
    String conversationId,
    String query, {
    String? before,
  }) async {
    final q = query.trim();
    if (q.isEmpty) return (messages: <ChatMessage>[], hasMore: false);
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/messages/search',
        queryParameters: {
          'q': q,
          if (before != null && before.isNotEmpty) 'before': before,
        },
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['messages'] ?? res.data['data'];
        final list = raw is List
            ? raw.whereType<Map>().map((m) => ChatMessage.fromJson(Map<String, dynamic>.from(m))).toList()
            : <ChatMessage>[];
        return (messages: list, hasMore: res.data['hasMore'] == true);
      }
    } catch (e) {
      debugPrint('[ChatService] searchMessages error: $e');
    }
    return (messages: <ChatMessage>[], hasMore: false);
  }

  /// Ghim tin nhắn (tối đa 5 tin/hội thoại — PUT /messages/:id/pin)
  Future<({List<ChatPinnedMessage>? pins, String? error})> pinMessage(String messageId) async {
    try {
      final res = await _dio.put(
        '/api/platform/v1/chat/messages/${Uri.encodeComponent(messageId)}/pin',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['pins'];
        final pins = raw is List
            ? raw.whereType<Map>().map((p) => ChatPinnedMessage.fromJson(Map<String, dynamic>.from(p))).toList()
            : <ChatPinnedMessage>[];
        return (pins: pins, error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (pins: null, error: msg ?? 'Không thể ghim tin nhắn (tối đa 5 tin/hội thoại).');
    } catch (e) {
      debugPrint('[ChatService] pinMessage error: $e');
      return (pins: null, error: 'Lỗi kết nối khi ghim tin nhắn.');
    }
  }

  /// Bỏ ghim tin nhắn (DELETE /messages/:id/pin)
  Future<({List<ChatPinnedMessage>? pins, String? error})> unpinMessage(String messageId) async {
    try {
      final res = await _dio.delete(
        '/api/platform/v1/chat/messages/${Uri.encodeComponent(messageId)}/pin',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['pins'];
        final pins = raw is List
            ? raw.whereType<Map>().map((p) => ChatPinnedMessage.fromJson(Map<String, dynamic>.from(p))).toList()
            : <ChatPinnedMessage>[];
        return (pins: pins, error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (pins: null, error: msg ?? 'Không thể bỏ ghim tin nhắn.');
    } catch (e) {
      debugPrint('[ChatService] unpinMessage error: $e');
      return (pins: null, error: 'Lỗi kết nối khi bỏ ghim tin nhắn.');
    }
  }

  /// Chuyển tiếp tin nhắn sang tối đa 5 hội thoại khác (POST /messages/:id/forward)
  Future<({bool ok, String? error})> forwardMessage(String messageId, List<String> conversationIds) async {
    if (conversationIds.isEmpty) return (ok: false, error: 'Chọn ít nhất 1 hội thoại đích.');
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/messages/${Uri.encodeComponent(messageId)}/forward',
        data: {'conversationIds': conversationIds.take(5).toList()},
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 || res.statusCode == 201) {
        return (ok: true, error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (ok: false, error: msg ?? 'Không thể chuyển tiếp tin nhắn.');
    } catch (e) {
      debugPrint('[ChatService] forwardMessage error: $e');
      return (ok: false, error: 'Lỗi kết nối khi chuyển tiếp tin nhắn.');
    }
  }

  /// Danh sách nhắc hẹn của hội thoại (GET /reminders/conversations/:conversationId)
  Future<List<ChatReminder>> getReminders(String conversationId) async {
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/reminders/conversations/${Uri.encodeComponent(conversationId)}',
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['reminders'] ?? res.data['data'];
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((r) => ChatReminder.fromJson(Map<String, dynamic>.from(r)))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[ChatService] getReminders error: $e');
    }
    return [];
  }

  /// Tạo nhắc hẹn mới cho hội thoại (POST /reminders/conversations/:conversationId)
  Future<({ChatReminder? reminder, String? error})> createReminder(
    String conversationId, {
    required String title,
    required String remindAt,
    String repeat = 'NONE',
    String audience = 'SELF',
    String? messageId,
  }) async {
    try {
      final res = await _dio.post(
        '/api/platform/v1/chat/reminders/conversations/${Uri.encodeComponent(conversationId)}',
        data: {
          'title': title.trim(),
          'remindAt': remindAt,
          'repeat': repeat,
          'audience': audience,
          if (messageId != null && messageId.isNotEmpty) 'messageId': messageId,
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if ((res.statusCode == 200 || res.statusCode == 201) && res.data is Map) {
        final raw = res.data['reminder'] is Map ? res.data['reminder'] : res.data;
        return (reminder: ChatReminder.fromJson(Map<String, dynamic>.from(raw as Map)), error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (reminder: null, error: msg ?? 'Không thể tạo nhắc hẹn.');
    } catch (e) {
      debugPrint('[ChatService] createReminder error: $e');
      return (reminder: null, error: 'Lỗi kết nối khi tạo nhắc hẹn.');
    }
  }

  /// Sửa hoặc đánh dấu hoàn thành nhắc hẹn (PATCH /reminders/:reminderId)
  Future<({ChatReminder? reminder, String? error})> updateReminder(
    String reminderId, {
    String? title,
    String? remindAt,
    String? repeat,
    String? audience,
    bool? done,
  }) async {
    final body = <String, dynamic>{};
    if (title != null) body['title'] = title.trim();
    if (remindAt != null) body['remindAt'] = remindAt;
    if (repeat != null) body['repeat'] = repeat;
    if (audience != null) body['audience'] = audience;
    if (done != null) body['done'] = done;
    try {
      final res = await _dio.patch(
        '/api/platform/v1/chat/reminders/${Uri.encodeComponent(reminderId)}',
        data: body,
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['reminder'] is Map ? res.data['reminder'] : res.data;
        return (reminder: ChatReminder.fromJson(Map<String, dynamic>.from(raw as Map)), error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (reminder: null, error: msg ?? 'Không thể cập nhật nhắc hẹn.');
    } catch (e) {
      debugPrint('[ChatService] updateReminder error: $e');
      return (reminder: null, error: 'Lỗi kết nối khi cập nhật nhắc hẹn.');
    }
  }

  /// Xoá nhắc hẹn (DELETE /reminders/:reminderId)
  Future<bool> deleteReminder(String reminderId) async {
    try {
      final res = await _dio.delete(
        '/api/platform/v1/chat/reminders/${Uri.encodeComponent(reminderId)}',
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[ChatService] deleteReminder error: $e');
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

  /// Lấy kho ảnh/video, tệp, liên kết đã chia sẻ trong cuộc trò chuyện (mới đến cũ; `after` thì cũ đến mới)
  Future<ChatSharedPage> getShared(
    String conversationId,
    String kind, {
    String? before,
    String? after,
    int limit = 24,
  }) async {
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}/shared',
        queryParameters: {
          'kind': kind,
          'limit': limit,
          if (before != null && before.isNotEmpty) 'before': before,
          // `after` (chỉ ảnh/video và tệp): các mục MỚI hơn mốc, cũ đến mới; màn xem ảnh dùng để đi về phía ảnh mới.
          if (after != null && after.isNotEmpty) 'after': after,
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

  /// Lấy URL ký sẵn (inline cho xem trước, hoặc `?download=1` cho tải về — không lưu URL tải về).
  Future<String?> getAttachmentUrl(String attachmentId, {bool download = false}) async {
    if (!download) {
      final cached = _attachmentUrlCache[attachmentId];
      if (cached != null && DateTime.now().isBefore(cached.expiresAt.subtract(const Duration(seconds: 30)))) {
        return cached.url;
      }
    }
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/attachments/${Uri.encodeComponent(attachmentId)}/url',
        queryParameters: download ? const {'download': '1'} : null,
      );
      if (res.statusCode == 200 && res.data is Map<String, dynamic>) {
        final parsed = ChatAttachmentUrl.fromJson(res.data as Map<String, dynamic>);
        if (parsed.url.isNotEmpty) {
          if (!download) {
            final exp = DateTime.tryParse(parsed.expiresAt)?.toLocal() ??
                DateTime.now().add(const Duration(minutes: 2));
            _attachmentUrlCache[attachmentId] = (url: parsed.url, expiresAt: exp);
          }
          return parsed.url;
        }
      }
    } catch (e) {
      debugPrint('[ChatService] getAttachmentUrl error: $e');
    }
    return null;
  }

  /// Bản PDF xem trước của tệp Office đời cũ (`.doc .xls .ppt .pptx .odt .ods .odp .rtf`): máy chủ chuyển bằng Gotenberg
  /// (`GET /attachments/:id/preview` → `{ url, expiresAt, contentType, fileName }`). Lỗi (chưa bật, quá 20 MB, bận...) trả
  /// đúng câu tiếng Việt của máy chủ để hiện kèm nút Tải về; không bao giờ tự tải xuống.
  Future<({String? url, String? error})> getAttachmentPdfPreview(String attachmentId) async {
    try {
      final res = await _dio.get(
        '/api/platform/v1/chat/attachments/${Uri.encodeComponent(attachmentId)}/preview',
        options: Options(
          validateStatus: (s) => s != null && s < 600,
          // Chuyển đổi có thể mất tới ~65 giây ở máy chủ.
          receiveTimeout: const Duration(seconds: 75),
        ),
      );
      final data = res.data;
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300 && data is Map) {
        final url = data['url']?.toString() ?? '';
        if (url.isNotEmpty) return (url: url, error: null);
      }
      return (url: null, error: chatServerMessage(data) ?? 'Không chuyển được tệp để xem trước, hãy tải về.');
    } catch (e) {
      debugPrint('[ChatService] getAttachmentPdfPreview error: $e');
      return (url: null, error: 'Không kết nối được máy chủ để xem trước, hãy tải về.');
    }
  }

  /// Một cuộc trò chuyện của mình (`GET /conversations/:id`): dùng khi mở từ thông báo mà cuộc chưa có trong danh sách
  /// (vd. đã ẩn) để có đủ loại cuộc, người còn lại và tên nhóm.
  Future<ChatConversation?> getConversation(String conversationId) async {
    try {
      final res = await _dio.get('/api/platform/v1/chat/conversations/${Uri.encodeComponent(conversationId)}');
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data['conversation'] is Map ? res.data['conversation'] : res.data;
        final conv = ChatConversation.fromJson(Map<String, dynamic>.from(raw as Map));
        if (conv.id.isNotEmpty) return conv;
      }
    } catch (e) {
      debugPrint('[ChatService] getConversation error: $e');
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
    final result = await uploadAttachmentFrom(
      conversationId: conversationId,
      source: ChatUploadSource.bytes(bytes, fileName: fileName, contentType: contentType),
    );
    return result.attachment;
  }

  /// Tải một tệp lên chat THEO LUỒNG (không đọc cả tệp vào RAM) và ƯU TIÊN CUỘC GỌI: khi máy đang có cuộc gọi ([throttleWhen],
  /// mặc định [isCallBusy]) thì tải chậm lại ([paceUpload]) để cuộc gọi không giật. Trả lời báo lỗi tiếng Việt theo từng tệp
  /// (quá dung lượng, loại không cho phép, mất mạng) thay vì chỉ `null`.
  Future<({ChatAttachment? attachment, String? error})> uploadAttachmentFrom({
    required String conversationId,
    required ChatUploadSource source,
    void Function(int sent, int total)? onProgress,
    bool Function()? throttleWhen,
  }) async {
    final name = source.fileName.isNotEmpty ? source.fileName : 'tep-dinh-kem';
    final contentType = source.contentType.isNotEmpty ? source.contentType : 'application/octet-stream';
    if (source.sizeBytes <= 0) return (attachment: null, error: '$name: tệp rỗng hoặc không đọc được.');
    if (source.tooLarge) return (attachment: null, error: chatFileTooLargeMessage(name));
    try {
      final initRes = await _dio.post(
        '/api/platform/v1/chat/attachments/uploads',
        data: {
          'conversationId': conversationId,
          'fileName': name,
          'contentType': contentType,
          'sizeBytes': source.sizeBytes,
        },
      );
      final initData = initRes.data;
      if ((initRes.statusCode != 200 && initRes.statusCode != 201) || initData is! Map<String, dynamic>) {
        return (attachment: null, error: '$name: ${chatServerMessage(initData) ?? 'không tải lên được.'}');
      }

      final attRaw = initData['attachment'];
      final uploadUrl = initData['uploadUrl']?.toString() ?? '';
      if (attRaw is! Map<String, dynamic> || uploadUrl.isEmpty) return (attachment: null, error: '$name: không tải lên được.');

      final attachment = ChatAttachment.fromJson(attRaw);
      final rawHeaders = initData['uploadHeaders'];
      final headers = <String, dynamic>{};
      if (rawHeaders is Map) {
        for (final entry in rawHeaders.entries) {
          headers[entry.key.toString()] = entry.value.toString();
        }
      }
      headers.putIfAbsent('Content-Type', () => contentType);

      // Dùng Dio độc lập cho presigned URL (không gắn cookie auth lên S3/MinIO). Hạn gửi tính theo dung lượng: tệp lớn lúc đang
      // gọi tải chậm có chủ ý nên không được cắt ngang sau 2 phút.
      final uploadDio = Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 20),
        sendTimeout: uploadSendTimeout(source.sizeBytes),
        receiveTimeout: const Duration(seconds: 30),
      ));
      if (!kIsWeb) {
        uploadDio.httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => TlsPolicy.apply(io.HttpClient()),
        );
      }

      final putRes = await uploadDio.put(
        uploadUrl,
        data: paceUpload(source.open(), limited: throttleWhen ?? isCallBusy),
        onSendProgress: onProgress,
        options: Options(
          headers: {
            ...headers,
            Headers.contentLengthHeader: source.sizeBytes,
          },
          contentType: contentType,
        ),
      );
      if (putRes.statusCode == null || putRes.statusCode! < 200 || putRes.statusCode! >= 300) {
        return (attachment: null, error: '$name: tải lên bị gián đoạn, thử lại.');
      }

      final completeRes = await _dio.post(
        '/api/platform/v1/chat/attachments/${Uri.encodeComponent(attachment.id)}/complete',
      );
      if (completeRes.statusCode == 200 || completeRes.statusCode == 201 || completeRes.statusCode == 204) {
        return (attachment: attachment, error: null);
      }
      return (attachment: null, error: '$name: ${chatServerMessage(completeRes.data) ?? 'không xác nhận được tệp.'}');
    } on DioException catch (e) {
      debugPrint('[ChatService] uploadAttachmentFrom error: $e');
      final server = chatServerMessage(e.response?.data);
      return (attachment: null, error: '$name: ${server ?? 'mất kết nối khi tải lên, thử lại.'}');
    } catch (e) {
      debugPrint('[ChatService] uploadAttachmentFrom error: $e');
      return (attachment: null, error: '$name: không tải lên được.');
    }
  }
}

/// Lời nhắn lỗi tiếng Việt của máy chủ (`{ message }` hoặc `{ message: [..] }`).
String? chatServerMessage(dynamic data) {
  if (data is! Map) return null;
  final raw = data['message'];
  final text = raw is List ? (raw.isEmpty ? '' : raw.first.toString()) : (raw?.toString() ?? '');
  return text.trim().isEmpty ? null : text.trim();
}
