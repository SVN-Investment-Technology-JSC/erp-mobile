import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import '../../../../shared/widgets/in_app_file_viewer_screen.dart';
import '../../data/models/procedure_models.dart';

class ProcedureActionResult {
  final ProcedureInstance? instance;
  final String? errorMessage;

  const ProcedureActionResult({this.instance, this.errorMessage});
  bool get isSuccess => instance != null;
}

class ProcedureBulkActionResult {
  final List<String> succeededIds;
  final List<Map<String, String>> skipped;
  final String? errorMessage;

  const ProcedureBulkActionResult({
    this.succeededIds = const [],
    this.skipped = const [],
    this.errorMessage,
  });
}

class ProcedureHistoryCounts {
  final int running;
  final int completed;
  final int cancelled;
  final int total;

  const ProcedureHistoryCounts({
    this.running = 0,
    this.completed = 0,
    this.cancelled = 0,
    this.total = 0,
  });

  factory ProcedureHistoryCounts.fromJson(Map<String, dynamic>? json) {
    if (json == null) return const ProcedureHistoryCounts();
    return ProcedureHistoryCounts(
      running: int.tryParse(json['running']?.toString() ?? '') ?? 0,
      completed: int.tryParse(json['completed']?.toString() ?? '') ?? 0,
      cancelled: int.tryParse(json['cancelled']?.toString() ?? '') ?? 0,
      total: int.tryParse(json['total']?.toString() ?? '') ?? 0,
    );
  }
}

class ProcedureHistoryPage {
  final List<ProcedureInstance> items;
  final int total;
  final int offset;
  final int limit;
  final ProcedureHistoryCounts counts;
  final String? errorMessage;

  const ProcedureHistoryPage({
    this.items = const [],
    this.total = 0,
    this.offset = 0,
    this.limit = 15,
    this.counts = const ProcedureHistoryCounts(),
    this.errorMessage,
  });
}

/// API chuyên biệt cho các thao tác vận hành Procedure Engine (đồng bộ 1:1 với Web `procedure-api.ts`).
class ProcedureRuntimeApi {
  static String _extractErrorMessage(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final msg = data['message'];
        if (msg is List) return msg.map((e) => e.toString()).join(', ');
        if (msg != null && msg.toString().trim().isNotEmpty) return msg.toString().trim();
      }
      final status = error.response?.statusCode;
      if (status != null) return 'HTTP $status';
    }
    return error.toString();
  }

  /// Thực hiện thao tác trên bước kèm trích xuất lỗi chi tiết từ server.
  static Future<ProcedureActionResult> applyAction(
    Dio dio, {
    required String instanceId,
    required String action,
    String? comment,
    String? returnToStepId,
    Map<String, dynamic>? attributeValues,
  }) async {
    final payload = <String, dynamic>{
      'action': action,
      if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
      if (returnToStepId != null && returnToStepId.isNotEmpty) 'returnToStepId': returnToStepId,
      if (attributeValues != null && attributeValues.isNotEmpty) 'attributeValues': attributeValues,
      'idempotencyKey': generateProcedureUuidV4(),
    };
    try {
      final res = await dio.post('/api/procedure/v1/instances/$instanceId/actions', data: payload);
      if (res.statusCode == 200 && res.data is Map) {
        return ProcedureActionResult(
          instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(res.data as Map)),
        );
      }
      return const ProcedureActionResult(errorMessage: 'Không thể xử lý thao tác.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Lưu nháp giá trị thuộc tính (`PUT /api/procedure/v1/instances/:id/attribute-values`).
  static Future<ProcedureActionResult> saveAttributeValues(
    Dio dio, {
    required String instanceId,
    required Map<String, dynamic> values,
  }) async {
    try {
      final res = await dio.put(
        '/api/procedure/v1/instances/$instanceId/attribute-values',
        data: {
          'values': values,
          'idempotencyKey': generateProcedureUuidV4(),
        },
      );
      if (res.statusCode == 200 && res.data is Map) {
        return ProcedureActionResult(
          instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(res.data as Map)),
        );
      }
      return const ProcedureActionResult(errorMessage: 'Lưu nháp thất bại.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Upload tệp đính kèm theo đúng 3 bước của Web:
  /// Ánh xạ đuôi tệp sang MIME type chuẩn khớp 1:1 `PROCEDURE_ATTACHMENT_TYPES` của backend.
  static String resolveContentType(String fileName, [String? fallback]) {
    final lower = fileName.toLowerCase().trim();
    final dot = lower.lastIndexOf('.');
    final ext = dot >= 0 && dot < lower.length - 1 ? lower.substring(dot + 1) : '';
    switch (ext) {
      case 'jpg':
      case 'jpeg':
        return 'image/jpeg';
      case 'png':
        return 'image/png';
      case 'pdf':
        return 'application/pdf';
      case 'docx':
        return 'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
      case 'xlsx':
        return 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
      case 'txt':
        return 'text/plain';
      case 'csv':
        return 'text/csv';
      default:
        return (fallback != null && fallback.isNotEmpty) ? fallback : 'application/octet-stream';
    }
  }

  /// 1) POST `/attachments` xin signed `uploadUrl`
  /// 2) PUT raw bytes thẳng lên `uploadUrl`
  /// 3) POST `/attachments/:id/complete` xác nhận hoàn tất
  static Future<({ProcedureAttachment? attachment, String? error})> uploadAttachment(
    Dio dio, {
    required String instanceId,
    required String fileName,
    required String contentType,
    required Uint8List bytes,
    String? subtaskId,
    bool supplement = false,
  }) async {
    final effectiveContentType = (contentType.isEmpty || contentType == 'application/octet-stream')
        ? resolveContentType(fileName, contentType)
        : contentType;
    try {
      final createRes = await dio.post(
        '/api/procedure/v1/instances/$instanceId/attachments',
        data: {
          'fileName': fileName,
          'contentType': effectiveContentType,
          'sizeBytes': bytes.length,
          if (subtaskId != null && subtaskId.isNotEmpty) 'subtaskId': subtaskId,
          if (supplement) 'supplement': true,
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (createRes.statusCode != 200 && createRes.statusCode != 201 || createRes.data is! Map) {
        final msg = createRes.data is Map ? createRes.data['message']?.toString() : null;
        return (attachment: null, error: msg ?? 'Không tạo được phiên tải tệp.');
      }
      final created = Map<String, dynamic>.from(createRes.data as Map);
      final uploadUrl = created['uploadUrl']?.toString() ?? '';
      final attMap = created['attachment'] is Map
          ? Map<String, dynamic>.from(created['attachment'] as Map)
          : <String, dynamic>{};
      final attachmentId = attMap['id']?.toString() ?? '';
      if (uploadUrl.isEmpty || attachmentId.isEmpty) {
        return (attachment: null, error: 'Thiếu đường dẫn tải lên từ máy chủ.');
      }

      // PUT thẳng lên object storage (không đính kèm auth header của API gốc để tránh lỗi signed URL)
      final rawDio = Dio();
      final putRes = await rawDio.put(
        uploadUrl,
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {
            Headers.contentTypeHeader: effectiveContentType,
            Headers.contentLengthHeader: bytes.length,
          },
        ),
      );
      if (putRes.statusCode == null || putRes.statusCode! < 200 || putRes.statusCode! >= 300) {
        return (attachment: null, error: 'Tải tệp lên kho lưu trữ thất bại (HTTP ${putRes.statusCode}).');
      }

      final completeRes = await dio.post(
        '/api/procedure/v1/instances/$instanceId/attachments/$attachmentId/complete',
      );
      if ((completeRes.statusCode == 200 || completeRes.statusCode == 201) && completeRes.data is Map) {
        return (
          attachment: ProcedureAttachment.fromJson(Map<String, dynamic>.from(completeRes.data as Map)),
          error: null,
        );
      }
      return (attachment: ProcedureAttachment.fromJson(attMap), error: null);
    } catch (e) {
      return (attachment: null, error: _extractErrorMessage(e));
    }
  }

  /// Sửa trao đổi của chính mình (`PATCH /api/procedure/v1/instances/:instanceId/comments/:commentId`).
  static Future<({ProcedureInstance? instance, String? error})> editComment(
    Dio dio, {
    required String instanceId,
    required String commentId,
    required String body,
    List<String> mentions = const [],
  }) async {
    try {
      final res = await dio.patch(
        '/api/procedure/v1/instances/$instanceId/comments/$commentId',
        data: {
          'body': body.trim(),
          'mentions': mentions,
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if ((res.statusCode == 200 || res.statusCode == 201) && res.data is Map) {
        final raw = Map<String, dynamic>.from(res.data as Map);
        final inner = raw['data'] is Map ? Map<String, dynamic>.from(raw['data'] as Map) : raw;
        return (instance: ProcedureInstance.fromJson(inner), error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (instance: null, error: msg ?? 'Không sửa được trao đổi.');
    } catch (e) {
      return (instance: null, error: _extractErrorMessage(e));
    }
  }

  /// Xoá trao đổi (`POST /api/procedure/v1/instances/:instanceId/comments/:commentId/delete`).
  static Future<({ProcedureInstance? instance, String? error})> deleteComment(
    Dio dio, {
    required String instanceId,
    required String commentId,
    String? reason,
  }) async {
    try {
      final trimmed = reason?.trim();
      final res = await dio.post(
        '/api/procedure/v1/instances/$instanceId/comments/$commentId/delete',
        data: {
          if (trimmed != null && trimmed.isNotEmpty) 'reason': trimmed,
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if ((res.statusCode == 200 || res.statusCode == 201) && res.data is Map) {
        final raw = Map<String, dynamic>.from(res.data as Map);
        final inner = raw['data'] is Map ? Map<String, dynamic>.from(raw['data'] as Map) : raw;
        return (instance: ProcedureInstance.fromJson(inner), error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (instance: null, error: msg ?? 'Không xoá được trao đổi.');
    } catch (e) {
      return (instance: null, error: _extractErrorMessage(e));
    }
  }

  /// Xoá tài liệu của hồ sơ (`POST /api/procedure/v1/instances/:instanceId/attachments/:attachmentId/delete`).
  static Future<({bool ok, bool alreadyDeleted, String? error})> deleteAttachment(
    Dio dio, {
    required String instanceId,
    required String attachmentId,
    String? reason,
  }) async {
    try {
      final trimmed = reason?.trim();
      final res = await dio.post(
        '/api/procedure/v1/instances/$instanceId/attachments/$attachmentId/delete',
        data: {
          if (trimmed != null && trimmed.isNotEmpty) 'reason': trimmed,
        },
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 || res.statusCode == 201 || res.statusCode == 204) {
        final raw = res.data is Map ? res.data as Map : const {};
        final inner = raw['data'] is Map ? raw['data'] as Map : raw;
        return (ok: true, alreadyDeleted: inner['alreadyDeleted'] == true, error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (ok: false, alreadyDeleted: false, error: msg ?? 'Không xoá được tài liệu.');
    } catch (e) {
      return (ok: false, alreadyDeleted: false, error: _extractErrorMessage(e));
    }
  }

  /// Mục 5: Lấy URL xem trước tệp ký mới (hạn 300 giây, `Content-Disposition: inline`).
  static Future<({String? url, String? error})> getAttachmentPreviewUrl(
    Dio dio, {
    required String instanceId,
    required String attachmentId,
  }) async {
    try {
      final res = await dio.get(
        '/api/procedure/v1/instances/$instanceId/attachments/$attachmentId/preview',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      if (res.statusCode == 200 && res.data is Map) {
        final raw = res.data as Map;
        final inner = raw['data'] is Map ? raw['data'] as Map : raw;
        final url = (inner['previewUrl'] ?? inner['url'] ?? inner['downloadUrl'])?.toString();
        if (url != null && url.isNotEmpty) return (url: url, error: null);
      }
      final msg = res.data is Map ? res.data['message']?.toString() : null;
      return (url: null, error: msg ?? 'Loại tệp này chưa hỗ trợ xem trước.');
    } catch (e) {
      return (url: null, error: _extractErrorMessage(e));
    }
  }

  /// Kiểm tra tệp có phải ảnh hỗ trợ xem trực tiếp trong app (không bao gồm SVG).
  static bool isPreviewableImage({required String contentType, required String fileName}) {
    final ct = contentType.toLowerCase().trim();
    if (ct.contains('svg')) return false;
    if (ct.startsWith('image/')) return true;
    final lower = fileName.toLowerCase().trim();
    return lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.gif');
  }

  /// Mở xem trước tệp đính kèm trực tiếp ngay trong app (ảnh, PDF, Excel, văn bản, tải về & xoá).
  static Future<void> openAttachmentPreview(
    BuildContext context,
    Dio dio, {
    required String instanceId,
    required ProcedureAttachment attachment,
    Future<bool> Function()? onDelete,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await getAttachmentPreviewUrl(dio, instanceId: instanceId, attachmentId: attachment.id);
    if (!context.mounted) return;
    final targetUrl = (res.url != null && res.url!.isNotEmpty) ? res.url! : (attachment.downloadUrl ?? '');
    if (targetUrl.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(res.error ?? 'Không có đường dẫn xem tệp'), behavior: SnackBarBehavior.floating));
      return;
    }
    await InAppFileViewerScreen.open(
      context,
      fileName: attachment.fileName,
      url: targetUrl,
      contentType: attachment.contentType,
      canDelete: attachment.canDelete && onDelete != null,
      onDelete: onDelete,
    );
  }

  /// Tải tệp đính kèm về máy / chia sẻ ngay (ưu tiên `attachment.downloadUrl` theo Mục 1.2, fallback `/preview`).
  static Future<void> downloadAttachment(
    BuildContext context,
    Dio dio, {
    required String instanceId,
    required ProcedureAttachment attachment,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    var targetUrl = (attachment.downloadUrl ?? '').trim();
    String? error;
    if (targetUrl.isEmpty) {
      final res = await getAttachmentPreviewUrl(dio, instanceId: instanceId, attachmentId: attachment.id);
      targetUrl = (res.url ?? '').trim();
      error = res.error;
    }
    if (!context.mounted) return;
    if (targetUrl.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(error ?? 'Không có đường dẫn tải tệp'), behavior: SnackBarBehavior.floating));
      return;
    }
    await InAppFileViewerScreen.downloadAndShare(
      context,
      fileName: attachment.fileName,
      url: targetUrl,
    );
  }

  /// Đổi dự án / công việc liên kết (`POST /api/procedure/v1/instances/:id/workspace-relink`).
  static Future<ProcedureActionResult> relinkWorkspace(
    Dio dio, {
    required String instanceId,
    required String projectId,
    required String projectCode,
    String? parentId,
  }) async {
    try {
      final res = await dio.post(
        '/api/procedure/v1/instances/$instanceId/workspace-relink',
        data: {
          'projectId': projectId,
          'projectCode': projectCode,
          if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
        },
      );
      if (res.statusCode == 200 && res.data is Map) {
        return ProcedureActionResult(
          instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(res.data as Map)),
        );
      }
      return const ProcedureActionResult(errorMessage: 'Không thể đổi dự án / công việc.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Huỷ hiệu lực hồ sơ đã hoàn thành (`POST /api/procedure/v1/instances/:id/reverse`).
  static Future<ProcedureActionResult> reverseInstance(
    Dio dio, {
    required String instanceId,
    required String reason,
    bool createAdjustment = false,
  }) async {
    try {
      final res = await dio.post(
        '/api/procedure/v1/instances/$instanceId/reverse',
        data: {
          'reason': reason.trim(),
          'createAdjustment': createAdjustment,
        },
      );
      if (res.statusCode == 200 && res.data is Map) {
        return ProcedureActionResult(
          instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(res.data as Map)),
        );
      }
      return const ProcedureActionResult(errorMessage: 'Không thể huỷ hiệu lực hồ sơ.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Thao tác hàng loạt (`POST /api/procedure/v1/instances/bulk-action`).
  static Future<ProcedureBulkActionResult> bulkAction(
    Dio dio, {
    required String action, // 'approve' | 'reject'
    required List<String> instanceIds,
    String? comment,
  }) async {
    try {
      final res = await dio.post(
        '/api/procedure/v1/instances/bulk-action',
        data: {
          'action': action,
          'instanceIds': instanceIds,
          if (comment != null && comment.trim().isNotEmpty) 'comment': comment.trim(),
          'idempotencyKey': generateProcedureUuidV4(),
        },
      );
      if (res.statusCode == 200 && res.data is Map) {
        final data = Map<String, dynamic>.from(res.data as Map);
        final succeeded = (data['succeeded'] as List<dynamic>? ?? [])
            .map((e) => e is Map ? (e['id']?.toString() ?? '') : e.toString())
            .where((id) => id.isNotEmpty)
            .toList();
        final skipped = (data['skipped'] as List<dynamic>? ?? [])
            .whereType<Map>()
            .map((e) => {
                  'instanceId': (e['instanceId'] ?? e['id'] ?? '').toString(),
                  'reason': (e['reason'] ?? '').toString(),
                })
            .toList();
        return ProcedureBulkActionResult(succeededIds: succeeded, skipped: skipped);
      }
      return const ProcedureBulkActionResult(errorMessage: 'Thao tác hàng loạt thất bại.');
    } catch (e) {
      return ProcedureBulkActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Hoàn tất đầu việc WBS (`POST /api/procedure/v1/instances/:id/subtasks/:subtaskId/complete`).
  static Future<ProcedureActionResult> completeSubtask(
    Dio dio, {
    required String instanceId,
    required String subtaskId,
  }) async {
    try {
      final res = await dio.post('/api/procedure/v1/instances/$instanceId/subtasks/$subtaskId/complete');
      if (res.statusCode == 200 && res.data is Map) {
        return ProcedureActionResult(
          instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(res.data as Map)),
        );
      }
      return const ProcedureActionResult(errorMessage: 'Không thể hoàn tất đầu việc.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Huỷ đầu việc WBS (`POST /api/procedure/v1/instances/:id/subtasks/:subtaskId/cancel`).
  static Future<ProcedureActionResult> cancelSubtask(
    Dio dio, {
    required String instanceId,
    required String subtaskId,
  }) async {
    try {
      final res = await dio.post('/api/procedure/v1/instances/$instanceId/subtasks/$subtaskId/cancel');
      if (res.statusCode == 200 && res.data is Map) {
        return ProcedureActionResult(
          instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(res.data as Map)),
        );
      }
      return const ProcedureActionResult(errorMessage: 'Không thể huỷ đầu việc.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Nút "Kiểm lại tồn kho" (`POST /api/procedure/v1/instances/:id/material-check`): chạy lại phép kiểm
  /// vật tư cho bước hiện tại, trả hồ sơ mới.
  static Future<ProcedureActionResult> recheckMaterials(
    Dio dio, {
    required String instanceId,
  }) async {
    try {
      final res = await dio.post(
        '/api/procedure/v1/instances/${Uri.encodeComponent(instanceId)}/material-check',
        data: const <String, dynamic>{},
      );
      if ((res.statusCode == 200 || res.statusCode == 201) && res.data is Map) {
        final raw = res.data as Map;
        final inner = raw['data'] is Map && raw['id'] == null ? raw['data'] as Map : raw;
        return ProcedureActionResult(instance: ProcedureInstance.fromJson(Map<String, dynamic>.from(inner)));
      }
      return const ProcedureActionResult(errorMessage: 'Không kiểm lại được tồn kho.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _extractErrorMessage(e));
    }
  }

  /// Tải trang hồ sơ lịch sử 1Office (`GET /api/procedure/v1/history`) — server lọc và cắt trang (1:1 Web).
  static Future<ProcedureHistoryPage> loadHistory(
    Dio dio, {
    String status = 'all',
    String? q,
    int offset = 0,
    int limit = 15,
    String sort = 'newest',
  }) async {
    try {
      final params = <String, dynamic>{
        'status': status,
        'offset': offset,
        'limit': limit,
        'sort': sort,
        if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
      };
      final res = await dio.get('/api/procedure/v1/history', queryParameters: params);
      if (res.statusCode == 200 && res.data is Map) {
        final raw = Map<String, dynamic>.from(res.data as Map);
        final map = raw['data'] is Map ? Map<String, dynamic>.from(raw['data'] as Map) : raw;
        final rawItems = (map['items'] as List<dynamic>? ?? []);
        final items = <ProcedureInstance>[];
        for (final entry in rawItems) {
          if (entry is Map) {
            try {
              items.add(ProcedureInstance.fromJson(Map<String, dynamic>.from(entry)));
            } catch (_) {}
          }
        }
        return ProcedureHistoryPage(
          items: items,
          total: int.tryParse(map['total']?.toString() ?? '') ?? items.length,
          offset: int.tryParse(map['offset']?.toString() ?? '') ?? offset,
          limit: int.tryParse(map['limit']?.toString() ?? '') ?? limit,
          counts: ProcedureHistoryCounts.fromJson(
            map['counts'] is Map ? Map<String, dynamic>.from(map['counts'] as Map) : null,
          ),
        );
      }
      return ProcedureHistoryPage(offset: offset, limit: limit, errorMessage: 'Không tải được lịch sử 1Office.');
    } catch (e) {
      return ProcedureHistoryPage(offset: offset, limit: limit, errorMessage: _extractErrorMessage(e));
    }
  }
}
