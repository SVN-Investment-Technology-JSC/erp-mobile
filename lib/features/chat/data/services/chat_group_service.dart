import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../models/chat_group_models.dart';
import '../models/chat_models.dart';

/// Kết quả một lệnh gọi: [data] khi thành công, [error] (chữ tiếng Việt của máy chủ) khi lỗi.
class GroupResult<T> {
  final T? data;
  final String? error;
  const GroupResult.ok(this.data) : error = null;
  const GroupResult.fail(this.error) : data = null;
  bool get ok => error == null;
}

/// API quản lý nhóm kiểu Zalo, dùng chung endpoint với web (`/api/platform/v1/chat/conversations/:id/...`): thiết lập nhóm, vai trò,
/// nhường trưởng nhóm, liên kết mời, duyệt thành viên, ghi chú, bình chọn.
class ChatGroupService {
  static ChatGroupService instance = ChatGroupService._(null);

  /// Dùng trong test để thay Dio.
  @visibleForTesting
  factory ChatGroupService.withDio(Dio dio) => ChatGroupService._(dio);

  final Dio _dio;

  ChatGroupService._(Dio? dio)
    : _dio =
          dio ??
          (Dio(
            BaseOptions(
              baseUrl: AuthProvider.authBaseUrl,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          )..let(ApiClientHelper.configureDio));

  static const _root = '/api/platform/v1/chat/conversations';
  static String _c(String id) => '$_root/${Uri.encodeComponent(id)}';

  Future<GroupResult<T>> _call<T>(
    Future<Response<dynamic>> Function() request,
    T Function(dynamic data) parse, {
    String fallback = 'Không thực hiện được. Vui lòng thử lại.',
  }) async {
    try {
      final res = await request();
      return GroupResult.ok(parse(res.data));
    } on DioException catch (e) {
      final data = e.response?.data;
      var message = data is Map ? data['message'] : null;
      if (message is List && message.isNotEmpty) message = message.first;
      debugPrint('[ChatGroupService] ${e.requestOptions.method} ${e.requestOptions.path}: ${e.response?.statusCode}');
      return GroupResult.fail(message is String && message.isNotEmpty ? message : fallback);
    } catch (e) {
      debugPrint('[ChatGroupService] error: $e');
      return GroupResult.fail(fallback);
    }
  }

  ChatGroupInfo _info(dynamic d) => ChatGroupInfo.fromJson(Map<String, dynamic>.from(d as Map));

  Future<GroupResult<ChatGroupInfo>> info(String id) => _call(() => _dio.get('${_c(id)}/group-info'), _info);

  Future<GroupResult<ChatGroupInfo>> updateSettings(String id, Map<String, bool> patch) =>
      _call(() => _dio.patch('${_c(id)}/group-settings', data: patch), _info);

  /// Trưởng nhóm bổ nhiệm (`deputy`) hoặc gỡ (`member`) phó nhóm.
  Future<GroupResult<ChatGroupInfo>> setRole(String id, String userId, String role) =>
      _call(() => _dio.put('${_c(id)}/members/${Uri.encodeComponent(userId)}/role', data: {'role': role}), _info);

  Future<GroupResult<ChatGroupInfo>> transferOwner(String id, String userId) =>
      _call(() => _dio.post('${_c(id)}/transfer-owner', data: {'userId': userId}), _info);

  Future<GroupResult<void>> dissolve(String id) => _call(() => _dio.post('${_c(id)}/dissolve'), (_) {});

  Future<GroupResult<ChatGroupInfo>> createInvite(String id) => _call(() => _dio.post('${_c(id)}/invite'), _info);

  Future<GroupResult<ChatGroupInfo>> revokeInvite(String id) => _call(() => _dio.delete('${_c(id)}/invite'), _info);

  Future<GroupResult<ChatGroupInfo>> approveRequest(String id, String userId) =>
      _call(() => _dio.post('${_c(id)}/join-requests/${Uri.encodeComponent(userId)}/approve'), _info);

  Future<GroupResult<ChatGroupInfo>> rejectRequest(String id, String userId) =>
      _call(() => _dio.delete('${_c(id)}/join-requests/${Uri.encodeComponent(userId)}'), _info);

  Future<GroupResult<ChatJoinPreview>> joinPreview(String token) => _call(
    () => _dio.get('$_root/join/${Uri.encodeComponent(token)}'),
    (d) => ChatJoinPreview.fromJson(Map<String, dynamic>.from(d as Map)),
    fallback: 'Liên kết mời không còn hiệu lực.',
  );

  /// Vào nhóm bằng liên kết: `joined` (kèm cuộc trò chuyện) hoặc `pending` (chờ duyệt).
  Future<GroupResult<({String status, ChatConversation? conversation})>> join(String token) =>
      _call(() => _dio.post('$_root/join/${Uri.encodeComponent(token)}'), (d) {
        final map = Map<String, dynamic>.from(d as Map);
        final conv = map['conversation'];
        return (
          status: map['status']?.toString() ?? 'joined',
          conversation: conv is Map ? ChatConversation.fromJson(Map<String, dynamic>.from(conv)) : null,
        );
      });

  /* ------------------------------- Ghi chú ------------------------------- */

  Future<GroupResult<List<ChatNote>>> notes(String id) => _call(
    () => _dio.get('${_c(id)}/notes'),
    (d) => [
      for (final e in ((d as Map)['notes'] as List? ?? const []))
        if (e is Map) ChatNote.fromJson(Map<String, dynamic>.from(e)),
    ],
  );

  Future<GroupResult<ChatNote>> createNote(String id, {String title = '', required String body, bool pinned = false}) => _call(
    () => _dio.post('${_c(id)}/notes', data: {'title': title, 'body': body, 'pinned': pinned}),
    (d) => ChatNote.fromJson(Map<String, dynamic>.from(d as Map)),
  );

  /// Chỉ gửi khoá cần đổi.
  Future<GroupResult<ChatNote>> updateNote(String id, String noteId, {String? title, String? body, bool? pinned}) => _call(
    () => _dio.patch('${_c(id)}/notes/${Uri.encodeComponent(noteId)}', data: {'title': ?title, 'body': ?body, 'pinned': ?pinned}),
    (d) => ChatNote.fromJson(Map<String, dynamic>.from(d as Map)),
  );

  Future<GroupResult<void>> deleteNote(String id, String noteId) =>
      _call(() => _dio.delete('${_c(id)}/notes/${Uri.encodeComponent(noteId)}'), (_) {});

  /* ------------------------------ Bình chọn ------------------------------ */

  ChatPoll _poll(dynamic d) => ChatPoll.fromJson(Map<String, dynamic>.from(d as Map));

  Future<GroupResult<List<ChatPoll>>> polls(String id) => _call(
    () => _dio.get('${_c(id)}/polls'),
    (d) => [
      for (final e in ((d as Map)['polls'] as List? ?? const []))
        if (e is Map) ChatPoll.fromJson(Map<String, dynamic>.from(e)),
    ],
  );

  Future<GroupResult<ChatPoll>> createPoll(
    String id, {
    required String question,
    required List<String> options,
    bool multiple = false,
    bool allowAddOptions = false,
    bool anonymous = false,
    DateTime? endsAt,
  }) => _call(
    () => _dio.post(
      '${_c(id)}/polls',
      data: {
        'question': question,
        'options': options,
        'multiple': multiple,
        'allowAddOptions': allowAddOptions,
        'anonymous': anonymous,
        if (endsAt != null) 'endsAt': endsAt.toUtc().toIso8601String(),
      },
    ),
    _poll,
  );

  /// Thay toàn bộ lựa chọn của mình; danh sách rỗng là bỏ phiếu.
  Future<GroupResult<ChatPoll>> vote(String id, String pollId, List<String> optionIds) =>
      _call(() => _dio.put('${_c(id)}/polls/${Uri.encodeComponent(pollId)}/votes', data: {'optionIds': optionIds}), _poll);

  Future<GroupResult<ChatPoll>> addOption(String id, String pollId, String label) =>
      _call(() => _dio.post('${_c(id)}/polls/${Uri.encodeComponent(pollId)}/options', data: {'label': label}), _poll);

  Future<GroupResult<ChatPoll>> closePoll(String id, String pollId) =>
      _call(() => _dio.post('${_c(id)}/polls/${Uri.encodeComponent(pollId)}/close'), _poll);

  Future<GroupResult<void>> deletePoll(String id, String pollId) =>
      _call(() => _dio.delete('${_c(id)}/polls/${Uri.encodeComponent(pollId)}'), (_) {});
}

extension _Let<T> on T {
  void let(void Function(T) block) => block(this);
}
