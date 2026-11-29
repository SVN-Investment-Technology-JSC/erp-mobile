import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../../models/procedure_models.dart';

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
    try {
      final createRes = await dio.post(
        '/api/procedure/v1/instances/$instanceId/attachments',
        data: {
          'fileName': fileName,
          'contentType': contentType.isNotEmpty ? contentType : 'application/octet-stream',
          'sizeBytes': bytes.length,
          if (subtaskId != null && subtaskId.isNotEmpty) 'subtaskId': subtaskId,
          if (supplement) 'supplement': true,
        },
      );
      if (createRes.statusCode != 200 && createRes.statusCode != 201 || createRes.data is! Map) {
        return (attachment: null, error: 'Không tạo được phiên tải tệp.');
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
            Headers.contentTypeHeader: contentType.isNotEmpty ? contentType : 'application/octet-stream',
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
}
