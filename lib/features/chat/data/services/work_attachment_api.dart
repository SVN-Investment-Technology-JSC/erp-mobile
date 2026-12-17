import '../../../../core/security/tls_policy.dart';
import 'dart:io' as io;

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';

import '../../../workspace/data/datasources/workspace_api_base.dart';
import '../models/chat_models.dart';
import 'chat_service.dart' show chatServerMessage;

/// Tệp đính kèm của trao đổi công việc / dự án là TÀI LIỆU Workspace (`/api/workspace/v1/documents/:id`), giống web
/// `work-chat-attachments.ts`: tra tên/loại theo id, xin URL xem trước (`mode=preview`), tải về, và bản PDF của tệp Office đời cũ
/// (`mode=pdf`).
class WorkAttachmentApi extends WorkspaceApiBase {
  static final WorkAttachmentApi _instance = WorkAttachmentApi._();
  factory WorkAttachmentApi() => _instance;
  WorkAttachmentApi._();

  final Map<String, ChatAttachment?> _infoCache = {};

  /// URL ký sẵn (`GET /documents/:id/download?mode=`): `preview` mở xem, `download` tải về (không có `mode`), `pdf` bản PDF chuyển đổi.
  Future<({String? url, String? error})> ticket(String documentId, {required String mode, String? versionId}) async {
    try {
      final res = await dio.get<dynamic>(
        '${WorkspaceApiBase.root}/documents/${Uri.encodeComponent(documentId)}/download',
        queryParameters: {
          if (versionId != null && versionId.isNotEmpty) 'versionId': versionId,
          if (mode == 'preview' || mode == 'pdf') 'mode': mode,
        },
        options: Options(
          validateStatus: (s) => s != null && s < 600,
          // Chuyển Office sang PDF có thể mất tới ~65 giây ở máy chủ.
          receiveTimeout: mode == 'pdf' ? const Duration(seconds: 75) : null,
        ),
      );
      final code = res.statusCode ?? 0;
      final data = res.data;
      if (code >= 200 && code < 300 && data is Map) {
        final inner = data['data'] is Map ? data['data'] as Map : data;
        final url = inner['downloadUrl']?.toString() ?? inner['url']?.toString() ?? '';
        if (url.isNotEmpty) return (url: url, error: null);
      }
      return (
        url: null,
        error: chatServerMessage(data) ??
            (mode == 'pdf' ? 'Không chuyển được tệp để xem trước, hãy tải về.' : 'Không lấy được đường dẫn tệp.'),
      );
    } catch (e) {
      debugPrint('[WorkAttachmentApi] ticket($mode) error: $e');
      return (url: null, error: 'Không kết nối được máy chủ, hãy thử lại.');
    }
  }

  /// Tên/loại của một tài liệu (`GET /documents/:id`) khi tin nhắc tới tài liệu chưa có trong danh sách của dự án
  /// (vd. tài liệu ở dự án khác, đã lưu trữ). Nhớ cả kết quả hụt (403/404) để không hỏi lại mỗi lần tải luồng.
  Future<ChatAttachment?> info(String documentId) async {
    if (_infoCache.containsKey(documentId)) return _infoCache[documentId];
    ChatAttachment? result;
    try {
      final res = await dio.get<dynamic>(
        '${WorkspaceApiBase.root}/documents/${Uri.encodeComponent(documentId)}',
        options: Options(validateStatus: (s) => s != null && s < 500),
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300 && res.data is Map) {
        result = workAttachmentFromDetail(Map<String, dynamic>.from(res.data as Map));
      }
      if (result != null || code == 403 || code == 404) _infoCache[documentId] = result;
    } catch (e) {
      debugPrint('[WorkAttachmentApi] info error: $e');
    }
    return result;
  }
}

/// Loại tệp trao đổi công việc nhận khi dán ảnh (web `ALLOWED_TYPES` phần ảnh).
const Set<String> kWorkChatPasteImageTypes = {'image/jpeg', 'image/png', 'image/webp'};

/// Giới hạn một tệp đính kèm trao đổi công việc (web `WORK_CHAT_MAX_FILE_BYTES`).
const int kWorkChatMaxFileBytes = 50 * 1024 * 1024;

extension WorkAttachmentUpload on WorkAttachmentApi {
  /// Tải một tệp (vd. ảnh dán từ bàn phím) lên kho tài liệu của dự án y như web `uploadWorkFile`: `folders/ensure-path` →
  /// `POST /documents` (gắn công việc) → PUT thẳng lên URL ký → `.../complete`. Trả tệp đính kèm, hoặc lời nhắn lỗi.
  Future<({ChatAttachment? attachment, String? error})> uploadBytes({
    required String projectId,
    String? workItemId,
    required List<int> bytes,
    required String fileName,
    required String contentType,
  }) async {
    if (projectId.isEmpty) return (attachment: null, error: 'Không xác định được dự án để lưu tệp.');
    if (bytes.length > kWorkChatMaxFileBytes) {
      return (attachment: null, error: '$fileName: vượt quá ${kWorkChatMaxFileBytes ~/ 1024 ~/ 1024} MB.');
    }
    final lenient = Options(validateStatus: (s) => s != null && s < 500);
    try {
      final folderRes = await dio.post<dynamic>(
        '${WorkspaceApiBase.root}/folders/ensure-path',
        data: {'projectId': projectId, if ((workItemId ?? '').isNotEmpty) 'workItemId': workItemId},
        options: lenient,
      );
      final folderId = _mapOf(folderRes.data)['id']?.toString() ?? '';
      if ((folderRes.statusCode ?? 0) >= 300 || folderId.isEmpty) {
        return (attachment: null, error: _uploadError(folderRes.statusCode, folderRes.data));
      }
      final createdRes = await dio.post<dynamic>(
        '${WorkspaceApiBase.root}/documents',
        data: {
          'folderId': folderId,
          'name': fileName,
          'fileName': fileName,
          'contentType': contentType,
          'sizeBytes': bytes.length,
          if ((workItemId ?? '').isNotEmpty) 'linkTo': {'entityType': 'work_item', 'entityId': workItemId},
        },
        options: lenient,
      );
      final created = _mapOf(createdRes.data);
      final docId = _mapOf(created['document'])['id']?.toString() ?? '';
      final versionId = _mapOf(created['version'])['id']?.toString() ?? '';
      final uploadUrl = created['uploadUrl']?.toString() ?? '';
      if ((createdRes.statusCode ?? 0) >= 300 || docId.isEmpty || versionId.isEmpty || uploadUrl.isEmpty) {
        return (attachment: null, error: _uploadError(createdRes.statusCode, createdRes.data));
      }
      // URL ký sẵn trỏ thẳng vào kho lưu trữ: không gửi cookie, chỉ cần đúng loại nội dung.
      final storage = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), sendTimeout: const Duration(minutes: 2)));
      if (!kIsWeb) {
        storage.httpClientAdapter = IOHttpClientAdapter(
          createHttpClient: () => TlsPolicy.apply(io.HttpClient()),
        );
      }
      final put = await storage.put<dynamic>(
        uploadUrl,
        data: Stream.fromIterable([bytes]),
        options: Options(
          headers: {'content-type': contentType, Headers.contentLengthHeader: bytes.length},
          validateStatus: (s) => s != null && s < 600,
        ),
      );
      final putCode = put.statusCode ?? 0;
      if (putCode < 200 || putCode >= 300) {
        return (attachment: null, error: 'Tải tệp lên thất bại (HTTP $putCode).');
      }
      final done = await dio.post<dynamic>(
        '${WorkspaceApiBase.root}/documents/$docId/versions/$versionId/complete',
        data: {'sizeBytes': bytes.length},
        options: lenient,
      );
      if ((done.statusCode ?? 0) >= 300) return (attachment: null, error: _uploadError(done.statusCode, done.data));
      final attachment = ChatAttachment(
        id: docId,
        fileName: fileName,
        contentType: contentType,
        sizeBytes: bytes.length,
        isImage: contentType.startsWith('image/'),
      );
      _infoCache[docId] = attachment;
      return (attachment: attachment, error: null);
    } catch (e) {
      debugPrint('[WorkAttachmentApi] uploadBytes error: $e');
      return (attachment: null, error: 'Không tải được tệp lên. Kiểm tra mạng rồi thử lại.');
    }
  }
}

Map<String, dynamic> _mapOf(dynamic raw) {
  if (raw is! Map) return const {};
  final inner = raw['data'];
  if (inner is Map && raw.length == 1) return Map<String, dynamic>.from(inner);
  return Map<String, dynamic>.from(raw);
}

String _uploadError(int? status, dynamic data) {
  if (status == 403) return 'Bạn chỉ có quyền xem dự án này nên không đính kèm tệp được.';
  return chatServerMessage(data) ?? 'Không tải được tệp lên. Vui lòng thử lại.';
}

/// Đọc chi tiết tài liệu (web `DocumentDetailLike`): phiên bản hiện hành (`currentVersionId`) hoặc bản cuối cùng.
ChatAttachment? workAttachmentFromDetail(Map<String, dynamic> raw) {
  final json = raw['data'] is Map
      ? Map<String, dynamic>.from(raw['data'] as Map)
      : (raw['document'] is Map ? Map<String, dynamic>.from(raw['document'] as Map) : raw);
  final id = json['id']?.toString() ?? '';
  if (id.isEmpty) return null;
  Map? version;
  final versions = json['versions'];
  if (versions is List && versions.isNotEmpty) {
    final currentId = json['currentVersionId']?.toString();
    version = versions.whereType<Map>().where((v) => v['id']?.toString() == currentId).firstOrNull ??
        versions.whereType<Map>().lastOrNull;
  }
  version ??= json['currentVersion'] is Map ? json['currentVersion'] as Map : null;
  final contentType = version?['contentType']?.toString() ?? '';
  final fileName = (version?['fileName']?.toString() ?? '').trim();
  final name = (json['name']?.toString() ?? '').trim();
  return ChatAttachment(
    id: id,
    fileName: fileName.isNotEmpty ? fileName : (name.isNotEmpty ? name : 'Tài liệu đính kèm'),
    contentType: contentType,
    sizeBytes: (version?['sizeBytes'] as num?)?.toInt() ?? 0,
    isImage: contentType.toLowerCase().startsWith('image/'),
  );
}
