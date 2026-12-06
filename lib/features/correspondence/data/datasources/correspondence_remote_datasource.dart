import 'dart:io';
import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../domain/errors/correspondence_exception.dart';
import 'correspondence_error_mapper.dart';
import '../../utils/correspondence_letter_logic.dart';

/// Remote DataSource giao tiếp trực tiếp với Correspondence API: /api/correspondence/v1
class CorrespondenceRemoteDataSource {
  final Dio _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 25),
  ));

  CorrespondenceRemoteDataSource() {
    ApiClientHelper.configureDio(_dio);
  }

  /// GET /api/correspondence/v1/overview
  Future<dynamic> getOverviewRaw() async {
    final res = await _dio.get(
      '/api/correspondence/v1/overview',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/status
  Future<dynamic> getStatusRaw() async {
    final res = await _dio.get(
      '/api/correspondence/v1/status',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/letters?box=mine|incoming|outgoing
  Future<dynamic> getLettersRaw({
    String? box,
    String? search,
    String? stage,
    String? kind,
    String? month,
    String? bookId,
  }) async {
    final q = <String, dynamic>{};
    if (box != null && box.isNotEmpty) q['box'] = box;
    if (search != null && search.trim().isNotEmpty) q['search'] = search.trim();
    if (stage != null && stage.isNotEmpty) q['stage'] = stage;
    if (kind != null && kind.isNotEmpty) q['kind'] = kind;
    if (month != null && month.isNotEmpty) q['month'] = month;
    if (bookId != null && bookId.isNotEmpty) q['bookId'] = bookId;

    final res = await _dio.get(
      '/api/correspondence/v1/letters',
      queryParameters: q.isNotEmpty ? q : null,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/config
  Future<dynamic> getConfigRaw() async {
    final res = await _dio.get(
      '/api/correspondence/v1/config',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/directory
  Future<dynamic> getDirectoryRaw() async {
    final res = await _dio.get(
      '/api/correspondence/v1/directory',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return res.data;
  }

  /// POST /api/correspondence/v1/outgoing
  Future<dynamic> createOutgoingRaw(Map<String, dynamic> data) async {
    final res = await _dio.post(
      '/api/correspondence/v1/outgoing',
      data: data,
    );
    return res.data;
  }

  /// POST /api/correspondence/v1/letters
  Future<dynamic> createLetterRaw(Map<String, dynamic> data) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters',
      data: data,
    );
    return res.data;
  }

  /// Đọc tên, dung lượng và nội dung tệp người dùng chọn.
  Future<({String fileName, int sizeBytes, List<int> bytes})> _readPickedFile(dynamic file) async {
    String fileName = '';
    int sizeBytes = 0;
    List<int>? bytes;

    if (file is PlatformFile) {
      fileName = file.name;
      sizeBytes = await file.length() ?? 0;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {}
      if ((bytes == null || bytes.isEmpty) && file.path != null) {
        final f = File(file.path!);
        if (await f.exists()) {
          bytes = await f.readAsBytes();
          if (sizeBytes == 0) sizeBytes = bytes.length;
        }
      }
    }

    if (fileName.isEmpty || bytes == null || bytes.isEmpty) {
      throw const CorrespondenceException();
    }
    if (sizeBytes == 0) sizeBytes = bytes.length;
    return (fileName: fileName, sizeBytes: sizeBytes, bytes: bytes);
  }

  /// Chặng 2 và 3 của luồng tải lên: `PUT` thẳng lên kho theo URL ký sẵn rồi báo xong.
  Future<void> _putAndComplete(
    String letterId,
    dynamic ticketData,
    ({String fileName, int sizeBytes, List<int> bytes}) picked,
    String contentType,
  ) async {
    final uploadUrl = ticketData is Map ? ticketData['uploadUrl']?.toString() : null;
    final attId = (ticketData is Map && ticketData['attachment'] is Map
            ? ticketData['attachment']['id']
            : null)
        ?.toString();
    if (uploadUrl == null || uploadUrl.isEmpty || attId == null || attId.isEmpty) {
      throw const CorrespondenceException();
    }

    await Dio().put(
      uploadUrl,
      data: Stream.fromIterable([picked.bytes]),
      options: Options(
        headers: {
          'Content-Type': contentType,
          'Content-Length': picked.bytes.length,
        },
      ),
    );

    await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(letterId)}/attachments/${Uri.encodeComponent(attId)}/complete',
      data: {'sizeBytes': picked.sizeBytes},
    );
  }

  /// Tải tệp đính kèm theo luồng ký trước (Signed upload ticket)
  Future<void> uploadAttachmentRaw(
    String letterId,
    dynamic file,
    String kind, {
    String? assignmentId,
  }) async {
    if (file == null) return;
    final picked = await _readPickedFile(file);
    final contentType = CorrespondenceLetterLogic.contentTypeOf(picked.fileName);

    // 1. Lấy vé tải lên (ticket)
    final ticketRes = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(letterId)}/attachments',
      data: {
        'kind': kind,
        if (assignmentId != null && assignmentId.isNotEmpty) 'assignmentId': assignmentId,
        'fileName': picked.fileName,
        'contentType': contentType,
        'sizeBytes': picked.sizeBytes,
      },
    );

    // 2-3. Gửi tệp lên uploadUrl rồi hoàn tất
    await _putAndComplete(letterId, ticketRes.data, picked, contentType);
  }

  /// Phiên bản mới của một tệp (`POST /letters/:id/attachments/:attId/versions`); bản cũ vẫn giữ trong kho.
  Future<void> uploadAttachmentVersionRaw(
    String letterId,
    String attachmentId,
    dynamic file, {
    String? note,
  }) async {
    if (file == null) return;
    final picked = await _readPickedFile(file);
    final contentType = CorrespondenceLetterLogic.contentTypeOf(picked.fileName);
    final ticketRes = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(letterId)}/attachments/${Uri.encodeComponent(attachmentId)}/versions',
      data: {
        'fileName': picked.fileName,
        'contentType': contentType,
        'sizeBytes': picked.sizeBytes,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    await _putAndComplete(letterId, ticketRes.data, picked, contentType);
  }

  /// DELETE /api/correspondence/v1/letters/:id/attachments/:attId (tệp vào Thùng rác của Hệ dùng chung)
  Future<dynamic> deleteAttachmentRaw(String letterId, String attachmentId) async {
    final res = await _dio.delete(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(letterId)}/attachments/${Uri.encodeComponent(attachmentId)}',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// PATCH /api/correspondence/v1/letters/:id (sửa thông tin công văn còn mở)
  Future<dynamic> updateLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.patch(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// GET /api/correspondence/v1/letters/:id/step-choice (`kind`: loại văn bản đang chọn khi giao)
  Future<dynamic> getStepChoiceRaw(String id, {String? kind}) async {
    final res = await _dio.get(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/step-choice',
      queryParameters: {if (kind != null && kind.isNotEmpty) 'kind': kind},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/catalog/quick
  Future<dynamic> quickAddCatalogItemRaw(String kind, String name) async {
    final res = await _dio.post(
      '/api/correspondence/v1/catalog/quick',
      data: {'kind': kind, 'name': name},
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/letters/:id
  Future<dynamic> getLetterRaw(String id) async {
    final res = await _dio.get(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/dispatch
  Future<dynamic> dispatchLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/dispatch',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/approve
  Future<dynamic> approveLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/approve',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/return
  Future<dynamic> returnLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/return',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/send-to-clerk
  Future<dynamic> sendToClerkRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/send-to-clerk',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/submit
  Future<dynamic> submitLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/submit',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/publish
  Future<dynamic> publishLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/publish',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/complete
  Future<dynamic> completeLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/complete',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/delivery
  Future<dynamic> updateDeliveryRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/delivery',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/assignments/:assignmentId/handler
  Future<dynamic> assignAssignmentHandlerRaw(String id, String assignmentId, String handlerUserId) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/assignments/${Uri.encodeComponent(assignmentId)}/handler',
      data: {'handlerUserId': handlerUserId},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/assignments/:assignmentId/respond
  Future<dynamic> respondAssignmentRaw(String id, String assignmentId, String note) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/assignments/${Uri.encodeComponent(assignmentId)}/respond',
      data: {'note': note},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/revoke
  Future<dynamic> requestRevokeRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/revoke',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/revoke/decision
  Future<dynamic> decideRevokeRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/revoke/decision',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/revoke/withdraw
  Future<dynamic> withdrawRevokeRaw(String id) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/revoke/withdraw',
      data: {},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// DELETE /api/correspondence/v1/letters/:id
  Future<dynamic> removeLetterRaw(String id) async {
    final res = await _dio.delete(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}',
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/cancel
  Future<dynamic> cancelLetterRaw(String id, String reason) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/cancel',
      data: {'reason': reason},
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/comments
  Future<dynamic> commentLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/comments',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// POST /api/correspondence/v1/letters/:id/remind
  Future<dynamic> remindLetterRaw(String id, Map<String, dynamic> body) async {
    final res = await _dio.post(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(id)}/remind',
      data: body,
      options: Options(validateStatus: (s) => s != null && s < 500),
    );
    return ensureCorrespondenceOk(res);
  }

  /// GET /api/correspondence/v1/archive-tree
  Future<dynamic> getArchiveTreeRaw() async {
    final res = await _dio.get('/api/correspondence/v1/archive-tree');
    return res.data;
  }

  /// GET /api/correspondence/v1/letters/:letterId/attachments/:attId/download
  Future<dynamic> getAttachmentTicketRaw(String letterId, String attachmentId, {String mode = 'download'}) async {
    final res = await _dio.get(
      '/api/correspondence/v1/letters/${Uri.encodeComponent(letterId)}/attachments/${Uri.encodeComponent(attachmentId)}/download',
      queryParameters: {'mode': mode},
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/reports?year=:year
  Future<dynamic> getReportRaw(int year) async {
    final res = await _dio.get(
      '/api/correspondence/v1/reports',
      queryParameters: {'year': year},
    );
    return res.data;
  }

  /// GET /api/correspondence/v1/ledger?direction=:direction&year=:year
  Future<dynamic> getLedgerRaw(String direction, int year) async {
    final res = await _dio.get(
      '/api/correspondence/v1/ledger',
      queryParameters: {'direction': direction, 'year': year},
    );
    return res.data;
  }

  // ---------------------------------------------------------------- cấu hình (quản trị)

  static final Options _lenient = Options(validateStatus: (s) => s != null && s < 500);

  /// GET /api/correspondence/v1/config (ném lỗi khi máy chủ từ chối, khác [getConfigRaw] nuốt lỗi)
  Future<dynamic> getConfigStrictRaw() async {
    final res = await _dio.get('/api/correspondence/v1/config', options: _lenient);
    return ensureCorrespondenceOk(res);
  }

  /// PUT /api/correspondence/v1/settings
  Future<dynamic> saveSettingsRaw(Map<String, dynamic> body) async {
    final res = await _dio.put('/api/correspondence/v1/settings', data: body, options: _lenient);
    return ensureCorrespondenceOk(res);
  }

  /// POST /catalog (mới) hoặc PUT /catalog/:id (sửa)
  Future<dynamic> saveCatalogItemRaw(String? id, Map<String, dynamic> body) async {
    final res = id == null
        ? await _dio.post('/api/correspondence/v1/catalog', data: body, options: _lenient)
        : await _dio.put('/api/correspondence/v1/catalog/${Uri.encodeComponent(id)}', data: body, options: _lenient);
    return ensureCorrespondenceOk(res);
  }

  /// DELETE /catalog/:id
  Future<void> deleteCatalogItemRaw(String id) async {
    final res = await _dio.delete('/api/correspondence/v1/catalog/${Uri.encodeComponent(id)}', options: _lenient);
    ensureCorrespondenceOk(res);
  }

  /// POST /workflows (mới) hoặc PUT /workflows/:id (sửa)
  Future<dynamic> saveWorkflowRaw(String? id, Map<String, dynamic> body) async {
    final res = id == null
        ? await _dio.post('/api/correspondence/v1/workflows', data: body, options: _lenient)
        : await _dio.put('/api/correspondence/v1/workflows/${Uri.encodeComponent(id)}', data: body, options: _lenient);
    return ensureCorrespondenceOk(res);
  }

  /// DELETE /workflows/:id
  Future<void> deleteWorkflowRaw(String id) async {
    final res = await _dio.delete('/api/correspondence/v1/workflows/${Uri.encodeComponent(id)}', options: _lenient);
    ensureCorrespondenceOk(res);
  }

  /// POST /registers (mới) hoặc PUT /registers/:id (sửa)
  Future<dynamic> saveRegisterRaw(String? id, Map<String, dynamic> body) async {
    final res = id == null
        ? await _dio.post('/api/correspondence/v1/registers', data: body, options: _lenient)
        : await _dio.put('/api/correspondence/v1/registers/${Uri.encodeComponent(id)}', data: body, options: _lenient);
    return ensureCorrespondenceOk(res);
  }

  /// DELETE /registers/:id
  Future<void> deleteRegisterRaw(String id) async {
    final res = await _dio.delete('/api/correspondence/v1/registers/${Uri.encodeComponent(id)}', options: _lenient);
    ensureCorrespondenceOk(res);
  }
}
