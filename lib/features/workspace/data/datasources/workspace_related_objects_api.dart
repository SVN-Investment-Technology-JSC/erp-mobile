import 'package:dio/dio.dart';

import '../../domain/models/related_object_create_models.dart';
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

  /// Dự án, công việc đang gắn một hồ sơ của phân hệ khác (`kind` như `crm.customer`, `finance.receipt`). Máy chủ lọc theo
  /// quyền người xem; 401/403/404 (không dùng được Dự án hoặc máy chủ cũ) thì nơi gọi ẩn khung.
  Future<WorkspaceApiResult<List<RelatedPlacement>>> listByObject(String kind, String objectId) => send(
        'GET',
        '$_root/related-objects/by-object',
        query: {'kind': kind, 'objectId': objectId},
        parse: (data) => WorkspaceApiBase.itemsOf(data).map(RelatedPlacement.fromJson).toList(),
      );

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

  /// Tìm hồ sơ của một loại; `q` rỗng thì module gốc trả các hồ sơ gần đây. [filters] gửi kèm dạng `f.<tham số>`
  /// (ô tham chiếu của form tạo nhanh, ví dụ báo giá theo khách đang chọn).
  Future<WorkspaceApiResult<List<RelatedObjectCandidate>>> search(String kind, String q,
          {Map<String, String> filters = const {}}) =>
      send(
        'GET',
        '$_root/related-objects/search',
        query: {'kind': kind, 'q': q.trim(), for (final e in filters.entries) 'f.${e.key}': e.value},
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

  /// GET /related-objects/create-form?kind= — form tạo nhanh do module gốc mô tả (loại có `create`).
  Future<WorkspaceApiResult<RelatedCreateForm>> createForm(String kind) => send(
        'GET',
        '$_root/related-objects/create-form',
        query: {'kind': kind},
        parse: RelatedCreateForm.fromJson,
      );

  /// GET /related-objects/create-preview?kind=&field=&value= — bản xem trước theo giá trị một ô có `preview`.
  Future<WorkspaceApiResult<RelatedCreatePreview>> createPreview(String kind, String field, String value) => send(
        'GET',
        '$_root/related-objects/create-preview',
        query: {'kind': kind, 'field': field, 'value': value},
        parse: RelatedCreatePreview.fromJson,
      );

  /// POST /related-objects/create?kind= — tạo hồ sơ ở module gốc dưới phiên người dùng; hồ sơ chưa gắn vào đâu.
  /// Module gốc cần xác nhận (409 `LINKABLE_CONFIRM_REQUIRED`) thì trả [RelatedCreateOutcome.confirm] kèm cảnh báo.
  Future<RelatedCreateOutcome> createRecord(String kind, Map<String, dynamic> body) async {
    try {
      final res = await dio.post<dynamic>(
        '$_root/related-objects/create',
        queryParameters: {'kind': kind},
        data: body,
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      final code = res.statusCode ?? 0;
      final data = res.data;
      if (code >= 200 && code < 300) {
        final map = data is Map ? (data['data'] is Map ? data['data'] as Map : data) : const {};
        return RelatedCreateOutcome(
          created: RelatedObjectCandidate(
            kind: map['kind']?.toString() ?? kind,
            id: map['id']?.toString() ?? '',
            code: (map['code']?.toString() ?? '').isEmpty ? null : map['code'].toString(),
            label: map['label']?.toString() ?? '',
            status: (map['status']?.toString() ?? '').isEmpty ? null : map['status'].toString(),
          ),
        );
      }
      final confirm = RelatedCreateLogic.confirmationOf(data);
      if (confirm != null) {
        return RelatedCreateOutcome(confirmMessage: confirm.message, warnings: confirm.warnings, error: confirm.message);
      }
      return RelatedCreateOutcome(error: WorkspaceApiBase.messageOf(data) ?? 'Không tạo được hồ sơ.');
    } on DioException catch (e) {
      return RelatedCreateOutcome(error: WorkspaceApiBase.messageOf(e.response?.data) ?? 'Không tạo được hồ sơ.');
    } catch (_) {
      return const RelatedCreateOutcome(error: 'Không tạo được hồ sơ.');
    }
  }
}

/// Kết quả tạo nhanh: hồ sơ vừa tạo, hoặc lỗi; [confirmMessage] khác null nghĩa là cần người dùng xác nhận rồi gửi lại.
class RelatedCreateOutcome {
  final RelatedObjectCandidate? created;
  final String? error;
  final String? confirmMessage;
  final List<String> warnings;

  const RelatedCreateOutcome({this.created, this.error, this.confirmMessage, this.warnings = const []});
}
