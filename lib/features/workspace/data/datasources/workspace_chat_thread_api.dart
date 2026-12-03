import '../../../../models/workspace_models.dart';
import 'workspace_api_base.dart';

/// Kết quả gửi tin chat công việc: tin đã lưu và danh sách người được nhắc nhưng không phải thành viên dự án.
class WorkChatSendResult {
  final ProjectChatMessage message;
  final List<String> droppedMentions;

  const WorkChatSendResult({required this.message, this.droppedMentions = const []});
}

/// Một trang kết quả tìm tin trong luồng (mới → cũ).
class WorkChatSearchPage {
  final List<ProjectChatMessage> messages;
  final bool hasMore;

  const WorkChatSearchPage({this.messages = const [], this.hasMore = false});
}

/// API luồng chat công việc / Trao đổi chung của dự án, đồng bộ 1:1 với web `work-chat-api.ts`.
/// `entityType` là `work_item` hoặc `project` (id công việc hoặc id dự án).
class WorkspaceChatThreadApi extends WorkspaceApiBase {
  static String _msg(String id) => '${WorkspaceApiBase.root}/chat/messages/${Uri.encodeComponent(id)}';

  static Map<String, dynamic> _map(dynamic data) {
    final inner = data is Map && data['data'] is Map ? data['data'] : data;
    return inner is Map ? Map<String, dynamic>.from(inner) : const {};
  }

  /// GET /chat/:entityType/:entityId — trang mới nhất là đã đọc (server ghi mốc đọc).
  /// [before] = id tin đầu danh sách (tin cũ hơn); [until] = nhảy tới đúng tin đó (có `focusFound`).
  Future<WorkspaceApiResult<ProjectChatThread>> loadThread(
    String entityType,
    String entityId, {
    String? before,
    String? until,
  }) =>
      send(
        'GET',
        '${WorkspaceApiBase.root}/chat/${Uri.encodeComponent(entityType)}/${Uri.encodeComponent(entityId)}',
        query: {
          if (before != null && before.isNotEmpty) 'before': before else if (until != null && until.isNotEmpty) 'until': until,
        },
        parse: (data) => ProjectChatThread.fromJson(_map(data)),
      );

  /// POST /chat/messages — chấp nhận tin chỉ có tệp; `replyToId` trích dẫn một tin.
  Future<WorkspaceApiResult<WorkChatSendResult>> sendMessage({
    required String entityType,
    required String entityId,
    required String body,
    List<String> mentions = const [],
    List<String> attachmentDocumentIds = const [],
    String? replyToId,
  }) =>
      send(
        'POST',
        '${WorkspaceApiBase.root}/chat/messages',
        body: {
          'entityType': entityType,
          'entityId': entityId,
          'body': body,
          'mentions': mentions,
          if (attachmentDocumentIds.isNotEmpty) 'attachmentDocumentIds': attachmentDocumentIds,
          if (replyToId != null && replyToId.isNotEmpty) 'replyToId': replyToId,
        },
        parse: (data) {
          final m = _map(data);
          final dropped = m['droppedMentions'];
          return WorkChatSendResult(
            message: ProjectChatMessage.fromJson(
              m['message'] is Map ? Map<String, dynamic>.from(m['message'] as Map) : m,
            ),
            droppedMentions: dropped is List ? dropped.map((e) => e.toString()).toList() : const [],
          );
        },
      );

  /// PATCH /chat/messages/:id — sửa tin trong 15 phút.
  Future<WorkspaceApiResult<ProjectChatMessage>> editMessage(String id, String body, List<String> mentions) => send(
        'PATCH',
        _msg(id),
        body: {'body': body, 'mentions': mentions},
        parse: (data) => ProjectChatMessage.fromJson(_map(data)),
      );

  /// DELETE /chat/messages/:id — xoá hẳn (không còn dòng "đã thu hồi").
  Future<WorkspaceApiResult<bool>> removeMessage(String id) => send('DELETE', _msg(id), parse: (_) => true);

  /// PUT /chat/messages/:id/reaction — `null` là bỏ cảm xúc; trả tin đã cập nhật.
  Future<WorkspaceApiResult<ProjectChatMessage>> react(String id, String? reaction) => send(
        'PUT',
        '${_msg(id)}/reaction',
        body: {'reaction': reaction},
        parse: (data) => ProjectChatMessage.fromJson(_map(data)),
      );

  /// PUT / DELETE /chat/messages/:id/pin — trả danh sách tin ghim mới (tối đa 5).
  Future<WorkspaceApiResult<List<ProjectChatPin>>> setPinned(String id, {required bool pinned}) => send(
        pinned ? 'PUT' : 'DELETE',
        '${_msg(id)}/pin',
        parse: (data) => ProjectChatPin.listFrom(_map(data)['pins']),
      );

  /// GET /chat/:entityType/:entityId/search?q=&before=
  Future<WorkspaceApiResult<WorkChatSearchPage>> search(
    String entityType,
    String entityId,
    String q, {
    String? before,
  }) =>
      send(
        'GET',
        '${WorkspaceApiBase.root}/chat/${Uri.encodeComponent(entityType)}/${Uri.encodeComponent(entityId)}/search',
        query: {'q': q.trim(), if (before != null && before.isNotEmpty) 'before': before},
        parse: (data) {
          final m = _map(data);
          final raw = m['messages'] ?? m['items'];
          return WorkChatSearchPage(
            messages: raw is List
                ? raw.whereType<Map>().map((e) => ProjectChatMessage.fromJson(Map<String, dynamic>.from(e))).toList()
                : const [],
            hasMore: m['hasMore'] == true,
          );
        },
      );
}
