import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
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

  /// Mở xem trước tệp đính kèm (ảnh hiển thị trực tiếp trong dialog, PDF/tài liệu mở bằng trình xem hệ thống).
  static Future<void> openAttachmentPreview(
    BuildContext context,
    Dio dio, {
    required String instanceId,
    required ProcedureAttachment attachment,
  }) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await getAttachmentPreviewUrl(dio, instanceId: instanceId, attachmentId: attachment.id);
    if (!context.mounted) return;
    final targetUrl = (res.url != null && res.url!.isNotEmpty) ? res.url! : (attachment.downloadUrl ?? '');
    if (targetUrl.isEmpty) {
      messenger.showSnackBar(SnackBar(content: Text(res.error ?? 'Không có đường dẫn xem tệp'), behavior: SnackBarBehavior.floating));
      return;
    }
    final isImage = isPreviewableImage(contentType: attachment.contentType, fileName: attachment.fileName);
    if (isImage) {
      await showDialog(
        context: context,
        builder: (ctx) => Dialog(
          insetPadding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 10, 6, 6),
                child: Row(
                  children: [
                    Expanded(child: Text(attachment.fileName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5))),
                    IconButton(icon: const Icon(Icons.close), onPressed: () => Navigator.pop(ctx)),
                  ],
                ),
              ),
              Flexible(
                child: InteractiveViewer(
                  child: Image.network(
                    targetUrl,
                    fit: BoxFit.contain,
                    loadingBuilder: (context, child, progress) {
                      if (progress == null) return child;
                      return const Padding(
                        padding: EdgeInsets.all(32),
                        child: CircularProgressIndicator(),
                      );
                    },
                    errorBuilder: (context, error, stackTrace) => const Padding(
                      padding: EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.broken_image_outlined, size: 40, color: Color(0xFF94A3B8)),
                          SizedBox(height: 8),
                          Text('Không tải được ảnh xem trước', style: TextStyle(color: Color(0xFF64748B))),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      return;
    }
    final uri = Uri.tryParse(targetUrl);
    if (uri != null && await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else if (context.mounted) {
      messenger.showSnackBar(const SnackBar(content: Text('Không thể mở tệp trên thiết bị này'), behavior: SnackBarBehavior.floating));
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
