import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../models/social_directory_models.dart';
import '../models/social_extra_models.dart';
import '../models/social_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';

/// Đường gửi thay cho Dio ERP: nhận đường SAU tiền tố (`feed`, `posts/<id>`…), trả thân JSON; lỗi ném [DioException] có `response`
/// (mã + thân `{ code, message }`) để mọi hàm của [SocialService] xử lý như nhau.
typedef SocialSend = Future<dynamic> Function(String method, String path, {Object? data, Map<String, dynamic>? query});

/// PUT nội dung tệp lên URL ký sẵn của kho (không kèm thẻ).
typedef SocialPutSigned = Future<void> Function(String url, List<int> bytes, String contentType);

/// Mạng nội bộ: mặc định Dio ERP (`/api/social/v1`, thẻ ERP). [SocialService.via] dùng đường gửi khác với CÙNG đường và thân request —
/// vùng Cá nhân ERP Connect (`/api/connect/v1/personal/social/*`, thẻ cá nhân của khách, docs/connect-mang-xa-hoi.md).
class SocialService {
  static final SocialService _instance = SocialService._internal();
  factory SocialService() => _instance;

  SocialService._internal()
    : _dio = Dio(BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 15),
      )),
      _send = null,
      _putSigned = null,
      personal = false,
      origin = null {
    ApiClientHelper.configureDio(_dio!);
    _http = _SocialHttp(this);
  }

  /// Gửi qua [send] (đường sau tiền tố). [personal]: vùng Cá nhân (ẩn chuyên mục, nhóm, ghim, báo cáo…; quyền xem "Bạn bè" / "Chỉ mình tôi").
  /// [origin]: gốc của đường tương đối (ảnh đại diện `/api/connect/v1/personal/social/avatars/...`).
  SocialService.via(SocialSend send, {this.personal = true, this.origin, SocialPutSigned? putSigned})
    : _dio = null,
      _send = send,
      _putSigned = putSigned {
    _http = _SocialHttp(this);
  }

  final Dio? _dio;
  final SocialSend? _send;
  final SocialPutSigned? _putSigned;
  late final _SocialHttp _http;

  /// Vùng Cá nhân ERP Connect (Nhật ký của khách).
  final bool personal;

  /// Gốc ghép đường tương đối (ảnh đại diện); null = máy chủ ERP.
  final String? origin;

  static const String _base = '/api/social/v1';

  /// Bảng tin và báo lỗi (Nhật ký của vùng Cá nhân): `feed` (bài của tôi + bài "Bạn bè" của bạn bè), [authorId] = trang của một người,
  /// [bookmarked] = bài đã lưu. Lỗi ném [DioException] (xem [socialErrorCode]).
  Future<SocialFeedPage> getFeedOrThrow({String? cursor, int limit = 15, String? authorId, bool bookmarked = false}) async {
    final res = await _http.get(bookmarked ? '$_base/bookmarks' : '$_base/feed', queryParameters: {
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
      'limit': limit,
      if (!bookmarked && authorId != null && authorId.isNotEmpty) 'authorId': authorId,
    });
    final data = res.data;
    return data is Map ? SocialFeedPage.fromJson(Map<String, dynamic>.from(data)) : const SocialFeedPage(items: []);
  }

  /// Mã lỗi của máy chủ (`social_disabled`, `social_unavailable`, `POST_NOT_FOUND`…); null khi không có (mất mạng…).
  static String? socialErrorCode(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map && data['code'] != null) return data['code'].toString();
    }
    return null;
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
        path = '$_base/search/posts';
        queryParams['q'] = q;
      } else if (status != null && status.isNotEmpty) {
        path = '$_base/me/posts?status=$status';
      } else if (bookmarked == true) {
        path = '$_base/bookmarks';
      } else {
        path = '$_base/feed';
      }

      final res = await _http.get(path, queryParameters: queryParams);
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
      final res = await _http.get('$_base/groups', queryParameters: queryParams);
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
      final res = await _http.post('$_base/groups/$groupId/join');
      return res.statusCode == 200 || res.statusCode == 201;
    } catch (e) {
      debugPrint('[SocialService] joinGroup error: $e');
      return false;
    }
  }

  /// Rời nhóm
  Future<bool> leaveGroup(String groupId) async {
    try {
      final res = await _http.post('$_base/groups/$groupId/leave');
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] leaveGroup error: $e');
      return false;
    }
  }

  /// Lấy danh sách chuyên mục
  Future<List<SocialTopic>> getTopics() async {
    try {
      final res = await _http.get('$_base/topics');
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
      final res = await _http.put(
        '$_base/posts/$postId/reaction',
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
      final res = await _http.put(
        '$_base/posts/$postId/bookmark',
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

      final res = await _http.get('$_base/posts/$postId/comments', queryParameters: queryParams);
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
      final res = await _http.get('$_base/people', queryParameters: queryParams);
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
      final res = await _http.post(
        '$_base/posts/$postId/comments',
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
      final res = await _http.put(
        '$_base/comments/$commentId/reaction',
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
      final res = await _http.delete('$_base/comments/$commentId');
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
    String? visibility,
    List<String> attachmentIds = const [],
    List<String> mentionUserIds = const [],
  }) async {
    final data = <String, dynamic>{
      'bodyHtml': bodyHtml.trim(),
      'kind': kind ?? 'post',
      'visibility': ?visibility,
      if (attachmentIds.isNotEmpty) 'attachmentIds': attachmentIds,
      if (mentionUserIds.isNotEmpty) 'mentionUserIds': mentionUserIds,
    };
    // Bài trong nhóm không có chuyên mục (hợp đồng `CreateSocialPostRequest.groupId`).
    if (groupId != null && groupId.isNotEmpty) data['groupId'] = groupId;
    if (title != null && title.trim().isNotEmpty) {
      data['title'] = title.trim();
    }
    if (topicId != null && topicId.trim().isNotEmpty && (groupId == null || groupId.isEmpty)) {
      data['topicIds'] = [topicId.trim()];
    }
    final res = await _http.post('$_base/posts', data: data);
    final body = Map<String, dynamic>.from(res.data as Map);
    return SocialPost.fromJson(body['post'] is Map ? Map<String, dynamic>.from(body['post'] as Map) : body);
  }

  /// Lấy thông tin trang cá nhân
  Future<SocialPersonProfile?> getProfile(String userId) async {
    try {
      final res = await _http.get('$_base/people/$userId/profile');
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
      final res = await _http.put(
        '$_base/posts/$postId/pin',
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
      final res = await _http.patch(
        '$_base/posts/$postId',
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
      final res = await _http.delete('$_base/posts/$postId');
      return res.statusCode == 200 || res.statusCode == 204;
    } catch (e) {
      debugPrint('[SocialService] deletePost error: $e');
      return false;
    }
  }

  /// Một bài viết (web `loadPost`: GET /posts/:id) — mở từ thông báo.
  Future<SocialPost?> getPost(String postId) async {
    try {
      final res = await _http.get('$_base/posts/${Uri.encodeComponent(postId)}');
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
      final res = await _http.get('$_base/groups/${Uri.encodeComponent(groupId)}');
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

  // ---------------------------------------------------------------- Tệp của bài / bình luận (web attachment-upload.ts)

  /// Tệp lớn hơn mức này máy chủ cấp URL tải nhiều phần (S3 multipart, `SOCIAL_MULTIPART_THRESHOLD_BYTES`).
  static const int multipartThresholdBytes = 10 * 1024 * 1024;

  /// Bước 1: xin URL ký sẵn (`attachments/uploads`). Trả `{ attachmentId, uploadUrl, multipart? }`.
  Future<Map<String, dynamic>> initiateUpload({required String fileName, required String contentType, required int sizeBytes, String purpose = 'post'}) async {
    final res = await _http.post('$_base/attachments/uploads', data: {'fileName': fileName, 'contentType': contentType, 'sizeBytes': sizeBytes, 'purpose': purpose});
    return Map<String, dynamic>.from(res.data as Map);
  }

  /// Xin lại URL cho vài phần của lần tải nhiều phần (URL phần sống ngắn).
  Future<List<Map<String, dynamic>>> refreshUploadParts(String attachmentId, String uploadId, List<int> partNumbers) async {
    final res = await _http.post('$_base/attachments/${Uri.encodeComponent(attachmentId)}/parts', data: {'uploadId': uploadId, 'partNumbers': partNumbers});
    final raw = res.data is Map ? (res.data as Map)['parts'] : null;
    return raw is List ? [for (final p in raw.whereType<Map>()) Map<String, dynamic>.from(p)] : const [];
  }

  /// Bước 3: báo đã tải xong (`attachments/:id/complete`); ảnh kèm kích thước điểm ảnh nếu biết.
  Future<SocialAttachment> completeUpload(String attachmentId, {String? uploadId, int? width, int? height}) async {
    final res = await _http.post('$_base/attachments/${Uri.encodeComponent(attachmentId)}/complete', data: {
      'uploadId': ?uploadId,
      'width': ?width,
      'height': ?height,
    });
    return SocialAttachment.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Bỏ tệp chưa gắn vào bài (đóng ô soạn / bấm xoá); lỗi bỏ qua.
  Future<void> discardAttachment(String attachmentId, {String? uploadId}) async {
    try {
      await _http.post('$_base/attachments/${Uri.encodeComponent(attachmentId)}/discard', data: {'uploadId': ?uploadId});
    } catch (e) {
      debugPrint('[SocialService] discardAttachment error: $e');
    }
  }

  /// Trạng thái chuyển mã của tối đa 10 tệp của chính mình (`attachments/status`).
  Future<List<SocialAttachment>> attachmentStatus(List<String> ids) async {
    final res = await _http.post('$_base/attachments/status', data: {'ids': ids.take(10).toList()});
    final raw = res.data is Map ? (res.data as Map)['items'] : null;
    return raw is List ? [for (final a in raw.whereType<Map>()) SocialAttachment.fromJson(Map<String, dynamic>.from(a))] : const [];
  }

  /// PUT một khối lên URL ký sẵn (không kèm thẻ ERP / thẻ khách).
  Future<void> putSigned(String url, List<int> bytes, String contentType) async {
    final put = _putSigned;
    if (put != null) return put(url, bytes, contentType);
    final d = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), sendTimeout: const Duration(minutes: 2)));
    await d.put<dynamic>(url, data: Stream.fromIterable([bytes]), options: Options(headers: {'content-type': contentType, 'content-length': '${bytes.length}'}));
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
    final res = await _http.get('$_base/me');
    final data = res.data;
    final raw = data is Map ? data['permissions'] : null;
    return raw is List ? raw.map((e) => e.toString()).toList() : const [];
  }

  /// Số đếm Chờ duyệt (web `loadInbox`: GET /me/inbox); lỗi trả null.
  Future<SocialInboxCounts?> getInboxCounts() async {
    try {
      final res = await _http.get('$_base/me/inbox');
      if (res.data is Map) return SocialInboxCounts.fromJson(Map<String, dynamic>.from(res.data as Map));
    } catch (e) {
      debugPrint('[SocialService] getInboxCounts error: $e');
    }
    return null;
  }

  /// Hàng chờ duyệt của kiểm duyệt viên (web `loadModerationPosts`: GET /moderation/posts).
  Future<SocialFeedPage> getModerationPosts({String? cursor, int limit = 20}) async {
    final res = await _http.get('$_base/moderation/posts', queryParameters: {
      'limit': limit,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialFeedPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Bài của tôi theo trạng thái `pending` | `rejected` (web `loadMyPosts`: GET /me/posts).
  Future<SocialFeedPage> getMyPostsByStatus(String status, {String? cursor, int limit = 20}) async {
    final res = await _http.get('$_base/me/posts', queryParameters: {
      'status': status,
      'limit': limit,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialFeedPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Duyệt bài (web `approvePost`: POST /posts/:id/approve). Lỗi ném ra để màn báo.
  Future<void> approvePost(String postId) async {
    await _http.post('$_base/posts/${Uri.encodeComponent(postId)}/approve');
  }

  /// Từ chối bài kèm lý do (web `rejectPost`: POST /posts/:id/reject).
  Future<void> rejectPost(String postId, String reason) async {
    await _http.post('$_base/posts/${Uri.encodeComponent(postId)}/reject', data: {'reason': reason});
  }

  /// Hàng đợi báo cáo vi phạm của kiểm duyệt viên (web `listModerationReports`: GET /moderation/reports).
  Future<SocialReportPage> getModerationReports({String status = 'open', String? cursor}) async {
    final res = await _http.get('$_base/moderation/reports', queryParameters: {
      'status': status,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialReportPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Xử lý báo cáo: `resolved` (Đã xử lý) hoặc `dismissed` (Bỏ qua), kèm ghi chú (web `resolveModerationReport`).
  Future<void> resolveModerationReport(String reportId, String status, {String? note}) async {
    await _http.post(
      '$_base/moderation/reports/${Uri.encodeComponent(reportId)}/resolve',
      data: {'status': status, if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
  }

  /// Sửa bài và trả về bài sau khi sửa (web `updatePost`: PATCH /posts/:id). Lỗi ném ra để màn báo đúng lời máy chủ.
  /// Tác giả sửa bài bị từ chối là gửi lại: máy chủ đưa bài về `pending` (hoặc đăng luôn nếu không còn cần duyệt).
  Future<SocialPost> patchPost(String postId, Map<String, dynamic> data) async {
    final res = await _http.patch('$_base/posts/${Uri.encodeComponent(postId)}', data: data);
    final body = Map<String, dynamic>.from(res.data as Map);
    return SocialPost.fromJson(body['post'] is Map ? Map<String, dynamic>.from(body['post'] as Map) : body);
  }

  /// Đăng ngay bài hẹn giờ (web `publishPostNow`: POST /posts/:id/publish-now).
  Future<SocialPost> publishPostNow(String postId) async {
    final res = await _http.post('$_base/posts/${Uri.encodeComponent(postId)}/publish-now');
    return SocialPost.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  // ------------------------------------------------------------------------- Cài đặt, báo cáo vi phạm

  /// Cài đặt Mạng nội bộ (web `loadSettings`: GET /settings).
  Future<SocialSettings> getSettings() async {
    final res = await _http.get('$_base/settings');
    return SocialSettings.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Bật/tắt "Bài trên Tường công ty cần duyệt" (web `updateSettings`: PATCH /settings; cần `social.manage`).
  Future<SocialSettings> setWallRequireApproval(bool value) async {
    final res = await _http.patch('$_base/settings', data: {'wallRequireApproval': value});
    return SocialSettings.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Gửi báo cáo vi phạm (web `createReport`: POST /reports). [targetType] `group` | `post` | `comment`.
  Future<void> createReport({required String targetType, required String targetId, required String reason}) async {
    await _http.post('$_base/reports', data: {
      'targetType': targetType,
      'targetId': targetId,
      'reason': reason.trim(),
    });
  }

  /// Hàng đợi báo cáo của nhóm, cho quản trị nhóm (web `listGroupReports`: GET /groups/:id/reports).
  Future<SocialReportPage> getGroupReports(String groupId, {String status = 'open', String? cursor}) async {
    final res = await _http.get('$_base/groups/${Uri.encodeComponent(groupId)}/reports', queryParameters: {
      'status': status,
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialReportPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Xử lý báo cáo của nhóm (web `resolveGroupReport`: POST /groups/:id/reports/:reportId/resolve).
  Future<void> resolveGroupReport(String groupId, String reportId, String status, {String? note}) async {
    await _http.post(
      '$_base/groups/${Uri.encodeComponent(groupId)}/reports/${Uri.encodeComponent(reportId)}/resolve',
      data: {'status': status, if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
  }

  // ------------------------------------------------------------------------------------------ Nhóm

  String _group(String id) => '$_base/groups/${Uri.encodeComponent(id)}';

  /// Chi tiết nhóm (web `loadGroup`: GET /groups/:id).
  Future<SocialGroupDetail> getGroupDetail(String groupId) async {
    final res = await _http.get(_group(groupId));
    return SocialGroupDetail.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Tham gia nhóm; nhóm riêng tư gửi yêu cầu kèm [message] (web `joinGroup`: POST /groups/:id/join).
  Future<SocialJoinResult> requestJoinGroup(String groupId, {String? message}) async {
    final text = message?.trim() ?? '';
    final res = await _http.post('${_group(groupId)}/join', data: text.isEmpty ? <String, dynamic>{} : {'message': text});
    return SocialJoinResult.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Rời nhóm, ném lỗi để báo lời máy chủ (ví dụ quản trị viên cuối cùng).
  Future<void> leaveGroupOrThrow(String groupId) async {
    await _http.post('${_group(groupId)}/leave');
  }

  /// Huỷ yêu cầu tham gia của mình (web `cancelJoinRequest`: DELETE /groups/:id/join-request).
  Future<void> cancelJoinRequest(String groupId) async {
    await _http.delete('${_group(groupId)}/join-request');
  }

  /// Thành viên nhóm (web `listGroupMembers`: GET /groups/:id/members).
  Future<SocialGroupMemberPage> getGroupMembers(String groupId, {String? query, String? cursor, int limit = 30}) async {
    final res = await _http.get('${_group(groupId)}/members', queryParameters: {
      'limit': limit,
      if (query != null && query.trim().isNotEmpty) 'query': query.trim(),
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialGroupMemberPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  /// Đổi vai trò thành viên `admin` | `member` (web `setGroupMemberRole`: PATCH /groups/:id/members/:userId).
  Future<void> setGroupMemberRole(String groupId, String userId, String role) async {
    await _http.patch('${_group(groupId)}/members/${Uri.encodeComponent(userId)}', data: {'role': role});
  }

  /// Mời ra khỏi nhóm (web `removeGroupMember`: DELETE /groups/:id/members/:userId).
  Future<void> removeGroupMember(String groupId, String userId) async {
    await _http.delete('${_group(groupId)}/members/${Uri.encodeComponent(userId)}');
  }

  /// Thêm thành viên (web `addGroupMembers`: POST /groups/:id/members); trả số người mới vào.
  Future<int> addGroupMembers(String groupId, List<String> userIds) async {
    final res = await _http.post('${_group(groupId)}/members', data: {'userIds': userIds});
    final added = res.data is Map ? (res.data as Map)['added'] : null;
    return added is List ? added.length : 0;
  }

  /// Yêu cầu tham gia đang chờ (web `listJoinRequests`: GET /groups/:id/join-requests).
  Future<SocialJoinRequestPage> getJoinRequests(String groupId, {String? cursor}) async {
    final res = await _http.get('${_group(groupId)}/join-requests', queryParameters: {
      if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    });
    return SocialJoinRequestPage.fromJson(Map<String, dynamic>.from(res.data as Map));
  }

  Future<void> approveJoinRequest(String groupId, String requestId) async {
    await _http.post('${_group(groupId)}/join-requests/${Uri.encodeComponent(requestId)}/approve');
  }

  Future<void> rejectJoinRequest(String groupId, String requestId) async {
    await _http.post('${_group(groupId)}/join-requests/${Uri.encodeComponent(requestId)}/reject');
  }

  // ----------------------------------------------------------------------------- Sinh nhật, tìm kiếm

  /// Sinh nhật sắp tới theo tháng (web `loadBirthdaysUpcoming`: GET /birthdays/upcoming).
  Future<SocialBirthdaysUpcoming> getBirthdaysUpcoming({int months = 3, String? query}) async {
    final res = await _http.get('$_base/birthdays/upcoming', queryParameters: {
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
    final res = await _http.get('$_base/directory');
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
    final res = await _http.get('$_base/search', queryParameters: {'q': q});
    return SocialSearchOverview.fromJson(Map<String, dynamic>.from(res.data as Map));
  }
}

/// Lời gọi HTTP của [SocialService]: Dio ERP, hoặc [SocialService.via] (bỏ tiền tố `/api/social/v1/`, bọc kết quả thành [Response] mã 200).
class _SocialHttp {
  _SocialHttp(this._svc);
  final SocialService _svc;

  Future<Response<dynamic>> _req(String method, String path, {Object? data, Map<String, dynamic>? query}) async {
    final send = _svc._send;
    if (send == null) return _svc._dio!.request<dynamic>(path, data: data, queryParameters: query, options: Options(method: method));
    final uri = Uri.parse(path);
    var rel = uri.path.startsWith('${SocialService._base}/') ? uri.path.substring(SocialService._base.length + 1) : uri.path;
    if (rel.startsWith('/')) rel = rel.substring(1);
    final q = {...uri.queryParameters, ...?query};
    final body = await send(method, rel, data: data, query: q.isEmpty ? null : q);
    return Response<dynamic>(data: body, statusCode: 200, requestOptions: RequestOptions(path: path, method: method));
  }

  Future<Response<dynamic>> get(String path, {Map<String, dynamic>? queryParameters}) => _req('GET', path, query: queryParameters);
  Future<Response<dynamic>> post(String path, {Object? data, Map<String, dynamic>? queryParameters}) => _req('POST', path, data: data, query: queryParameters);
  Future<Response<dynamic>> put(String path, {Object? data}) => _req('PUT', path, data: data);
  Future<Response<dynamic>> patch(String path, {Object? data}) => _req('PATCH', path, data: data);
  Future<Response<dynamic>> delete(String path, {Object? data}) => _req('DELETE', path, data: data);
}
