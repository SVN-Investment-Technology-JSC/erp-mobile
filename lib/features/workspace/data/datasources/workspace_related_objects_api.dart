import '../../domain/models/related_object_models.dart';
import 'workspace_api_base.dart';

/// Đối tượng liên quan của dự án / công việc (web `listProjectRelatedObjects`, `listWorkItemRelatedObjects`,
/// `listRelatedObjectKinds`, `searchRelatedObjects`, `add*RelatedObject`, `removeRelatedObject`;
/// máy chủ `related-objects.controller.ts`).
class WorkspaceRelatedObjectsApi extends WorkspaceApiBase {
  static const String _root = WorkspaceApiBase.root;

  /// Loại hồ sơ người xem gắn được (gom từ các module công ty đang dùng). Bộ nhớ đệm theo phiên app,
  /// vì loại hồ sơ hầu như không đổi trong một lần mở app.
  static List<RelatedObjectKind>? _kindsCache;
  static DateTime? _kindsAt;

  /// Loại hồ sơ đã tải trong phiên (null là chưa tải) — để ẩn tab "Liên quan" khi công ty không có loại nào.
  static List<RelatedObjectKind>? get cachedKinds => _kindsCache;

  Future<List<RelatedObjectKind>> kinds({bool refresh = false}) async {
    final cached = _kindsCache;
    if (!refresh && cached != null && _kindsAt != null && DateTime.now().difference(_kindsAt!).inMinutes < 10) {
      return cached;
    }
    final res = await send(
      'GET',
      '$_root/related-objects/kinds',
      parse: (data) {
        final raw = data is Map ? data['kinds'] : data;
        return raw is List
            ? raw.whereType<Map>().map((e) => RelatedObjectKind.fromJson(Map<String, dynamic>.from(e))).toList()
            : <RelatedObjectKind>[];
      },
    );
    if (!res.ok) return cached ?? const [];
    _kindsCache = res.data ?? const [];
    _kindsAt = DateTime.now();
    return _kindsCache!;
  }

  Future<WorkspaceApiResult<RelatedObjectList>> listForProject(String projectId) => send(
        'GET',
        '$_root/projects/$projectId/related-objects',
        parse: RelatedObjectList.fromJson,
      );

  Future<WorkspaceApiResult<RelatedObjectList>> listForWorkItem(String workItemId) => send(
        'GET',
        '$_root/work-items/$workItemId/related-objects',
        parse: RelatedObjectList.fromJson,
      );

  /// Tìm hồ sơ của một loại; `q` rỗng thì module gốc trả các hồ sơ gần đây.
  Future<WorkspaceApiResult<List<RelatedObjectCandidate>>> search(String kind, String q) => send(
        'GET',
        '$_root/related-objects/search',
        query: {'kind': kind, 'q': q.trim()},
        parse: (data) => WorkspaceApiBase.itemsOf(data).map(RelatedObjectCandidate.fromJson).toList(),
      );

  /// Gắn một hồ sơ vào dự án (`projectId`) hoặc công việc (`workItemId`).
  Future<WorkspaceApiResult<void>> add({
    String? projectId,
    String? workItemId,
    required String kind,
    required String objectId,
  }) =>
      send(
        'POST',
        workItemId != null ? '$_root/work-items/$workItemId/related-objects' : '$_root/projects/$projectId/related-objects',
        body: {'kind': kind, 'objectId': objectId},
        parse: (_) {},
      );

  /// Gỡ liên kết; hồ sơ gốc ở module kia không đổi.
  Future<WorkspaceApiResult<void>> remove(String id) => send(
        'DELETE',
        '$_root/related-objects/${Uri.encodeComponent(id)}',
        parse: (_) {},
      );
}
