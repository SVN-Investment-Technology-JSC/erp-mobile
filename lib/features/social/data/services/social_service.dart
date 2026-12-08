import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/social_directory_models.dart';
import '../models/social_extra_models.dart';
import '../models/social_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';

class SocialService {
  static final SocialService _instance = SocialService._internal();
  factory SocialService() => _instance;

  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 15),
  ));

  SocialService._internal() {
    ApiClientHelper.configureDio(_dio);
  }

  /// Lấy danh sách bảng tin (hỗ trợ scope, search, status, bookmarked)
  Future<SocialFeedPage> getFeed({
    String? cursor,
    int? limit,
    String? topicId,
    String? kind,
    String? authorId,
    String? scope,
    String? groupId,
    String? status,
    bool? bookmarked,
    String? search,
  }) async {
    try {
      final queryParams = <String, dynamic>{};
      if (cursor != null && cursor.isNotEmpty) queryParams['cursor'] = cursor;
      if (limit != null && limit > 0) queryParams['limit'] = limit;
      if (topicId != null && topicId.isNotEmpty) queryParams['topicId'] = topicId;
      if (kind != null && kind.isNotEmpty) queryParams['kind'] = kind;
      if (authorId != null && authorId.isNotEmpty) queryParams['authorId'] = authorId;
      if (scope != null && scope.isNotEmpty) queryParams['scope'] = scope;
      if (groupId != null && groupId.isNotEmpty) queryParams['groupId'] = groupId;

      String path;
      if (search != null && search.trim().isNotEmpty) {
        // Web `searchPosts`: GET /search/posts?q= trả một trang bài (GET /search là tổng hợp bài, người, nhóm).
        final q = socialNormalizeSearchQuery(search);
        if (q.isEmpty) return const SocialFeedPage(items: []);
        path = '/api/social/v1/search/posts';
        queryParams['q'] = q;
      } else if (status != null && status.isNotEmpty) {
        path = '/api/social/v1/me/posts?status=$status';
      } else if (bookmarked == true) {
        path = '/api/social/v1/bookmarks';
      } else {
        path = '/api/social/v1/feed';
      }

      final res = await _dio.get(path, queryParameters: queryParams);
      if (res.statusCode == 200 && res.data != null) {
        if (res.data is Map<String, dynamic>) {
          return SocialFeedPage.fromJson(res.data as Map<String, dynamic>);
        }
      }
    } catch (e) {
      debugPrint('[SocialService] getFeed error: $e');
    }
    return const SocialFeedPage(items: []);
  }

  /// Lấy danh sách nhóm
  Future<List<SocialGroupSummary>> getGroups({String scope = 'all', String? query}) async {
    try {
      final queryParams = <String, dynamic>{
        'scope': scope,
        if (query != null && query.isNotEmpty) 'query': query,
      };
      final res = await _dio.get('/api/social/v1/groups', queryParameters: queryParams);
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['items'] ?? res.data['data'] ?? res.data;
        if (raw is List) {
          return raw
              .whereType<Map<String, dynamic>>()
              .map((g) => SocialGroupSummary.fromJson(g))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[SocialService] getGroups error: $e');
    }
    return [];
  }

  /// Tham gia nhóm
  Future<bool> joinGroup(String groupId) async {
    try {
      final res = await _dio.post('/api/social/v1/groups/$groupId/join');
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[SocialService] joinGroup error: $e');
      return false;
    }
  }

  /// Rời nhóm
  Future<bool> leaveGroup(String groupId) async {
    try {
      final res = await _dio.post('/api/social/v1/groups/$groupId/leave');
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] leaveGroup error: $e');
      return false;
    }
  }

  /// Lấy danh sách chuyên mục
  Future<List<SocialTopic>> getTopics() async {
    try {
      final res = await _dio.get('/api/social/v1/topics');
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['items'] ?? res.data['data'] ?? res.data;
        if (raw is List) {
          return raw
              .whereType<Map<String, dynamic>>()
              .map((t) => SocialTopic.fromJson(t))
              .where((t) => t.isActive)
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[SocialService] getTopics error: $e');
    }
    return [];
  }

  /// Thả phản ứng (like, love, haha...) hoặc gỡ phản ứng (type = null)
  Future<bool> setReaction(String postId, String? type) async {
    try {
      final res = await _dio.put(
        '/api/social/v1/posts/$postId/reaction',
        data: {'type': type},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] setReaction error: $e');
      return false;
    }
  }

  /// Lưu bài viết (Bookmark)
  Future<bool> setBookmark(String postId, bool bookmarked) async {
    try {
      final res = await _dio.put(
        '/api/social/v1/posts/$postId/bookmark',
        data: {'bookmarked': bookmarked},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] setBookmark error: $e');
      return false;
    }
  }

  /// Lấy bình luận của một bài viết
  Future<List<SocialComment>> getComments(String postId, {String? cursor, int? limit, String? parentId}) async {
    try {
      final queryParams = <String, dynamic>{};
      if (cursor != null && cursor.isNotEmpty) queryParams['cursor'] = cursor;
      if (limit != null && limit > 0) queryParams['limit'] = limit;
      if (parentId != null && parentId.isNotEmpty) queryParams['parentId'] = parentId;

      final res = await _dio.get('/api/social/v1/posts/$postId/comments', queryParameters: queryParams);
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data['items'] ?? res.data['data'] ?? res.data;
        if (raw is List) {
          return raw
              .whereType<Map<String, dynamic>>()
              .map((c) => SocialComment.fromJson(c))
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[SocialService] getComments error: $e');
    }
    return [];
  }

  /// Tìm danh sách nhân sự để nhắc tên (`@mention`) — đồng bộ web `searchPeople`: GET /api/social/v1/people.
  Future<List<SocialUserRef>> searchPeople({String query = '', int limit = 15}) async {
    try {
      final queryParams = <String, dynamic>{
        if (query.trim().isNotEmpty) 'query': query.trim(),
        if (limit > 0) 'limit': limit,
      };
      final res = await _dio.get('/api/social/v1/people', queryParameters: queryParams);
      if (res.statusCode == 200 && res.data != null) {
        final raw = res.data is List ? res.data : (res.data['items'] ?? res.data['data']);
        if (raw is List) {
          return raw
              .whereType<Map>()
              .map((u) => SocialUserRef.fromJson(Map<String, dynamic>.from(u)))
              .where((u) => u.id.isNotEmpty)
              .toList();
        }
      }
    } catch (e) {
      debugPrint('[SocialService] searchPeople error: $e');
    }
    return [];
  }

  /// Gửi bình luận (hỗ trợ `mentionUserIds` đồng bộ web `createComment`).
  Future<SocialComment?> createComment(
    String postId,
    String content, {
    String? parentId,
    List<String>? mentionUserIds,
  }) async {
    try {
      final res = await _dio.post(
        '/api/social/v1/posts/$postId/comments',
        data: {
          'body': content.trim(),
          'content': content.trim(),
          if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
          if (mentionUserIds != null && mentionUserIds.isNotEmpty) 'mentionUserIds': mentionUserIds,
        },
      );
      if ((res.statusCode == 200 || res.statusCode == 201) && res.data != null) {
        if (res.data is Map<String, dynamic>) {
          return SocialComment.fromJson(res.data as Map<String, dynamic>);
        }
      }
    } catch (e) {
      debugPrint('[SocialService] createComment error: $e');
    }
    return null;
  }

  /// Thả cảm xúc / react cho bình luận
  Future<bool> setCommentReaction(String commentId, String? reactionType) async {
    try {
      final res = await _dio.put(
        '/api/social/v1/comments/$commentId/reaction',
        data: {'type': reactionType},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] setCommentReaction error: $e');
      return false;
    }
  }

  /// Xoá bình luận
  Future<bool> deleteComment(String commentId) async {
    try {
      final res = await _dio.delete('/api/social/v1/comments/$commentId');
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] deleteComment error: $e');
      return false;
    }
  }

  /// Đăng bài viết mới; lỗi trả null (xem [createPostOrThrow] để biết lời máy chủ).
  Future<SocialPost?> createPost({
    required String bodyHtml,
    String? title,
    String? topicId,
    String? kind,
    String? groupId,
  }) async {
    try {
      return await createPostOrThrow(bodyHtml: bodyHtml, title: title, topicId: topicId, kind: kind, groupId: groupId);
    } catch (e) {
      debugPrint('[SocialService] createPost error: $e');
      return null;
    }
  }

  /// Đăng bài mới và ném lỗi để báo đúng lời máy chủ. Trả bài vừa tạo: `status` `pending` khi bài Tường công ty cần
  /// duyệt, `scheduled` khi hẹn giờ.
  Future<SocialPost> createPostOrThrow({
    required String bodyHtml,
    String? title,
    String? topicId,
    String? kind,
    String? groupId,
  }) async {
    final data = <String, dynamic>{
      'bodyHtml': bodyHtml.trim(),
      'kind': kind ?? 'post',
    };
    // Bài trong nhóm không có chuyên mục (hợp đồng `CreateSocialPostRequest.groupId`).
    if (groupId != null && groupId.isNotEmpty) data['groupId'] = groupId;
    if (title != null && title.trim().isNotEmpty) {
      data['title'] = title.trim();
    }
    if (topicId != null && topicId.trim().isNotEmpty && (groupId == null || groupId.isEmpty)) {
      data['topicIds'] = [topicId.trim()];
    }
    final res = await _dio.post('/api/social/v1/posts', data: data);
    final body = Map<String, dynamic>.from(res.data as Map);
    return SocialPost.fromJson(body['post'] is Map ? Map<String, dynamic>.from(body['post'] as Map) : body);
  }

  /// Lấy thông tin trang cá nhân
  Future<SocialPersonProfile?> getProfile(String userId) async {
    try {
      final res = await _dio.get('/api/social/v1/people/$userId/profile');
      if (res.statusCode == 200 && res.data != null && res.data is Map<String, dynamic>) {
        return SocialPersonProfile.fromJson(res.data as Map<String, dynamic>);
      }
    } catch (e) {
      debugPrint('[SocialService] getProfile error: $e');
    }
    return null;
  }

  /// Ghim / Bỏ ghim bài viết
  Future<bool> pinPost(String postId, bool pinned) async {
    try {
      final res = await _dio.put(
        '/api/social/v1/posts/$postId/pin',
        data: {'pinned': pinned},
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] pinPost error: $e');
      return false;
    }
  }

  /// Cập nhật bài viết (sửa nội dung, bật/tắt bình luận...)
  Future<bool> updatePost(String postId, Map<String, dynamic> data) async {
    try {
      final res = await _dio.patch(
        '/api/social/v1/posts/$postId',
        data: data,
      );
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] updatePost error: $e');
      return false;
    }
  }

  /// Xoá bài viết
  Future<bool> deletePost(String postId) async {
    try {
      final res = await _dio.delete('/api/social/v1/posts/$postId');
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] deletePost error: $e');
      return false;
    }
  }

  /// Một bài viết (web `loadPost`: GET /posts/:id) — mở từ thông báo.
  Future<SocialPost?> getPost(String postId) async {
    try {
      final res = await _dio.get('/api/social/v1/posts/${Uri.encodeComponent(postId)}');
      if (res.statusCode == 200 && res.data is Map) {
        final data = Map<String, dynamic>.from(res.data as Map);
        return SocialPost.fromJson(data['post'] is Map ? Map<String, dynamic>.from(data['post'] as Map) : data);
      }
    } catch (e) {
      debugPrint('[SocialService] getPost error: $e');
    }
    return null;
  }

  /// Tên một nhóm (web `loadGroup`: GET /groups/:id) — mở bảng tin của nhóm từ thông báo.
  Future<String?> getGroupName(String groupId) async {
    try {
      final res = await _dio.get('/api/social/v1/groups/${Uri.encodeComponent(groupId)}');
      if (res.statusCode == 200 && res.data is Map) {
        final data = res.data as Map;
        final group = data['group'] is Map ? data['group'] as Map : data;
        final name = group['name']?.toString();
        return name == null || name.isEmpty ? null : name;
      }
    } catch (e) {
      debugPrint('[SocialService] getGroupName error: $e');
    }
    return null;
  }

  // ---------------------------------------------------------------- Chờ duyệt, báo cáo vi phạm (web pending-view)

  /// Lỗi máy chủ thành câu đọc được (message của NestJS hoặc câu mặc định).
  static String errorText(Object error, String fallback) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final message = data['message'];
        if (message is String && message.trim().isNotEmpty) return message.trim();
        if (message is List && message.isNotEmpty) return message.join(', ');
      }
    }
    return fallback;
  }

  /// Quyền của người xem (web `loadMe`: GET /me), ví dụ `social.post.moderate`, `social.manage`.
  Future<List<String>> getMyPermissions() async {
    final res = await _dio.get('/api/social/v1/me');
    final data = res.data;
    final raw = data is Map ? data['permissions'] : null;
    return raw is List ? raw.map((e) => e.toString()).toList() : const [];
  }

  /// Số đếm Chờ duyệt (web `loadInbox`: GET /me/inbox); lỗi trả null.
  Future<SocialInboxCounts?> getInboxCounts() async {
    try {
      final res = await _dio.get('/api/social/v1/me/inbox');
      if (res.data is Map) return SocialInboxCounts.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      debugPrint('[SocialService] getInboxCounts error: $e');
    }
    return null;
  }

  /// Hàng chờ duyệt của kiểm duyệt viên (web `loadModerationPosts`: GET /moderation/posts).
  Future<SocialFeedPage> getModerationPosts({String? cursor, int limit = 20}) async {
    final res = await _dio.get('/api/social/v1/moderation/posts', queryParameters: {
      'limit': limit,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialFeedPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Bài của tôi theo trạng thái `pending` | `rejected` (web `loadMyPosts`: GET /me/posts).
  Future<SocialFeedPage> getMyPostsByStatus(String status, {String? cursor, int limit = 20}) async {
    final res = await _dio.get('/api/social/v1/me/posts', queryParameters: {
      'status': status,
      'limit': limit,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialFeedPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Duyệt bài (web `approvePost`: POST /posts/:id/approve). Lỗi ném ra để màn báo.
  Future<void> approvePost(String postId) async {
    await _dio.post('/api/social/v1/posts/${Uri.encodeComponent(postId)}/approve');
  }

  /// Từ chối bài kèm lý do (web `rejectPost`: POST /posts/:id/reject).
  Future<void> rejectPost(String postId, String reason) async {
    await _dio.post('/api/social/v1/posts/${Uri.encodeComponent(postId)}/reject', data: {'reason': reason});
  }

  /// Hàng đợi báo cáo vi phạm của kiểm duyệt viên (web `listModerationReports`: GET /moderation/reports).
  Future<SocialReportPage> getModerationReports({String status = 'open', String? cursor}) async {
    final res = await _dio.get('/api/social/v1/moderation/reports', queryParameters: {
      'status': status,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialReportPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Xử lý báo cáo: `resolved` (Đã xử lý) hoặc `dismissed` (Bỏ qua), kèm ghi chú (web `resolveModerationReport`).
  Future<void> resolveModerationReport(String reportId, String status, {String? note}) async {
    await _dio.post(
      '/api/social/v1/moderation/reports/${Uri.encodeComponent(reportId)}/resolve',
      data: {'status': status, if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
  }

  /// Sửa bài và trả về bài sau khi sửa (web `updatePost`: PATCH /posts/:id). Lỗi ném ra để màn báo đúng lời máy chủ.
  /// Tác giả sửa bài bị từ chối là gửi lại: máy chủ đưa bài về `pending` (hoặc đăng luôn nếu không còn cần duyệt).
  Future<SocialPost> patchPost(String postId, Map<String, dynamic> data) async {
    final res = await _dio.patch('/api/social/v1/posts/${Uri.encodeComponent(postId)}', data: data);
    final body = Map<String, dynamic>.from(res.data as Map);
    return SocialPost.fromJson(body['post'] is Map ? Map<String, dynamic>.from(body['post'] as Map) : body);
  }

  /// Đăng ngay bài hẹn giờ (web `publishPostNow`: POST /posts/:id/publish-now).
  Future<SocialPost> publishPostNow(String postId) async {
    final res = await _dio.post('/api/social/v1/posts/${Uri.encodeComponent(postId)}/publish-now');
    return SocialPost.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  // ------------------------------------------------------------------------- Cài đặt, báo cáo vi phạm

  /// Cài đặt Mạng nội bộ (web `loadSettings`: GET /settings).
  Future<SocialSettings> getSettings() async {
    final res = await _dio.get('/api/social/v1/settings');
    return SocialSettings.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Bật/tắt "Bài trên Tường công ty cần duyệt" (web `updateSettings`: PATCH /settings; cần `social.manage`).
  Future<SocialSettings> setWallRequireApproval(bool value) async {
    final res = await _dio.patch('/api/social/v1/settings', data: {'wallRequireApproval': value});
    return SocialSettings.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Gửi báo cáo vi phạm (web `createReport`: POST /reports). [targetType] `group` | `post` | `comment`.
  Future<void> createReport({required String targetType, required String targetId, required String reason}) async {
    await _dio.post('/api/social/v1/reports', data: {
      'targetType': targetType,
      'targetId': targetId,
      'reason': reason.trim(),
    });
  }

  /// Hàng đợi báo cáo của nhóm, cho quản trị nhóm (web `listGroupReports`: GET /groups/:id/reports).
  Future<SocialReportPage> getGroupReports(String groupId, {String status = 'open', String? cursor}) async {
    final res = await _dio.get('/api/social/v1/groups/${Uri.encodeComponent(groupId)}/reports', queryParameters: {
      'status': status,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialReportPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Xử lý báo cáo của nhóm (web `resolveGroupReport`: POST /groups/:id/reports/:reportId/resolve).
  Future<void> resolveGroupReport(String groupId, String reportId, String status, {String? note}) async {
    await _dio.post(
      '/api/social/v1/groups/${Uri.encodeComponent(groupId)}/reports/${Uri.encodeComponent(reportId)}/resolve',
      data: {'status': status, if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
  }

  // ------------------------------------------------------------------------------------------ Nhóm

  String _group(String id) => '/api/social/v1/groups/${Uri.encodeComponent(id)}';

  /// Chi tiết nhóm (web `loadGroup`: GET /groups/:id).
  Future<SocialGroupDetail> getGroupDetail(String groupId) async {
    final res = await _dio.get(_group(groupId));
    return SocialGroupDetail.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Tham gia nhóm; nhóm riêng tư gửi yêu cầu kèm [message] (web `joinGroup`: POST /groups/:id/join).
  Future<SocialJoinResult> requestJoinGroup(String groupId, {String? message}) async {
    final text = message?.trim() ?? '';
    final res = await _dio.post('${_group(groupId)}/join', data: text.isEmpty ? <String, dynamic>{} : {'message': text});
    return SocialJoinResult.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Rời nhóm, ném lỗi để báo lời máy chủ (ví dụ quản trị viên cuối cùng).
  Future<void> leaveGroupOrThrow(String groupId) async {
    await _dio.post('${_group(groupId)}/leave');
  }

  /// Huỷ yêu cầu tham gia của mình (web `cancelJoinRequest`: DELETE /groups/:id/join-request).
  Future<void> cancelJoinRequest(String groupId) async {
    await _dio.delete('${_group(groupId)}/join-request');
  }

  /// Thành viên nhóm (web `listGroupMembers`: GET /groups/:id/members).
  Future<SocialGroupMemberPage> getGroupMembers(String groupId, {String? query, String? cursor, int limit = 30}) async {
    final res = await _dio.get('${_group(groupId)}/members', queryParameters: {
      'limit': limit,
      if (query != null && query.trim().isNotEmpty) 'query': query.trim(),
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialGroupMemberPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Đổi vai trò thành viên `admin` | `member` (web `setGroupMemberRole`: PATCH /groups/:id/members/:userId).
  Future<void> setGroupMemberRole(String groupId, String userId, String role) async {
    await _dio.patch('${_group(groupId)}/members/${Uri.encodeComponent(userId)}', data: {'role': role});
  }

  /// Mời ra khỏi nhóm (web `removeGroupMember`: DELETE /groups/:id/members/:userId).
  Future<void> removeGroupMember(String groupId, String userId) async {
    await _dio.delete('${_group(groupId)}/members/${Uri.encodeComponent(userId)}');
  }

  /// Thêm thành viên (web `addGroupMembers`: POST /groups/:id/members); trả số người mới vào.
  Future<int> addGroupMembers(String groupId, List<String> userIds) async {
    final res = await _dio.post('${_group(groupId)}/members', data: {'userIds': userIds});
    final added = res.data is Map ? (res.data as Map)['added'] : null;
    return added is List ? added.length : 0;
  }

  /// Yêu cầu tham gia đang chờ (web `listJoinRequests`: GET /groups/:id/join-requests).
  Future<SocialJoinRequestPage> getJoinRequests(String groupId, {String? cursor}) async {
    final res = await _dio.get('${_group(groupId)}/join-requests', queryParameters: {
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialJoinRequestPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> approveJoinRequest(String groupId, String requestId) async {
    await _dio.post('${_group(groupId)}/join-requests/${Uri.encodeComponent(requestId)}/approve');
  }

  Future<void> rejectJoinRequest(String groupId, String requestId) async {
    await _dio.post('${_group(groupId)}/join-requests/${Uri.encodeComponent(requestId)}/reject');
  }

  // ----------------------------------------------------------------------------- Sinh nhật, tìm kiếm

  /// Sinh nhật sắp tới theo tháng (web `loadBirthdaysUpcoming`: GET /birthdays/upcoming).
  Future<SocialBirthdaysUpcoming> getBirthdaysUpcoming({int months = 3, String? query}) async {
    final res = await _dio.get('/api/social/v1/birthdays/upcoming', queryParameters: {
      'months': months,
      if (query != null && query.trim().isNotEmpty) 'q': query.trim(),
    });
    return SocialBirthdaysUpcoming.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  SocialDirectory? _directoryCache;
  DateTime? _directoryAt;

  /// Thời gian giữ danh bạ trong bộ nhớ: mở lại màn trong khoảng này thì hiện ngay, không gọi lại máy chủ.
  static const Duration directoryTtl = Duration(minutes: 5);

  /// Danh bạ nhân viên (GET /directory): cả danh sách một lần, tìm/lọc ở máy. `force` bỏ qua bộ nhớ (kéo để làm mới).
  Future<SocialDirectory> getDirectory({bool force = false}) async {
    final cached = _directoryCache;
    final at = _directoryAt;
    if (!force && cached != null && at != null && DateTime.now().difference(at) < directoryTtl) return cached;
    final res = await _dio.get('/api/social/v1/directory');
    final directory = SocialDirectory.fromJson(res.data);
    _directoryCache = directory;
    _directoryAt = DateTime.now();
    return directory;
  }

  /// Danh bạ đã có trong bộ nhớ (kể cả hết hạn) để hiện tức thì rồi làm mới nền; null nếu chưa tải lần nào.
  SocialDirectory? get cachedDirectory => _directoryCache;

  /// Xoá bộ nhớ danh bạ (đăng xuất / đổi tài khoản).
  void clearDirectoryCache() {
    _directoryCache = null;
    _directoryAt = null;
  }

  /// Tìm kiếm tổng hợp bài, người, nhóm (web `searchOverview`: GET /search?q=).
  Future<SocialSearchOverview> searchOverview(String query) async {
    final q = socialNormalizeSearchQuery(query);
    if (q.isEmpty) return const SocialSearchOverview();
    final res = await _dio.get('/api/social/v1/search', queryParameters: {'q': q});
    return SocialSearchOverview.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}
