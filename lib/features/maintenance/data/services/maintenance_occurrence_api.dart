import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../domain/maintenance_occurrence.dart';

/// Lỗi máy chủ Bảo trì trả về: lời nhắn (tiếng Việt của máy chủ), mã HTTP và mã nghiệp vụ (vd `PROCEDURE_NOT_COMPLETED`).
class MaintApiException implements Exception {
  final String? message;
  final int? status;
  final String? code;

  const MaintApiException({this.message, this.status, this.code});

  /// Mã lỗi máy chủ trả khi phiếu gắn quy trình mà hồ sơ chưa hoàn thành (409).
  bool get isProcedureNotCompleted =>
      code == 'PROCEDURE_NOT_COMPLETED' || (status == 409 && (message ?? '').contains('PROCEDURE_NOT_COMPLETED'));

  @override
  String toString() => message ?? 'MaintApiException($status, $code)';
}

/// Lời gọi xử lý một phiếu bảo trì theo web `maintenance-api.ts` (`/api/maintenance/v1`): xem phiếu, nhật ký, tệp
/// đính kèm, hoàn thành, gửi lại quy trình, thử lại tạo phiếu, giao người.
class MaintenanceOccurrenceApi {
  static const String _root = '/api/maintenance/v1';

  MaintenanceOccurrenceApi._();
  static final MaintenanceOccurrenceApi instance = MaintenanceOccurrenceApi._();

  late final Dio _dio = () {
    final dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 8),
      receiveTimeout: const Duration(seconds: 20),
    ));
    ApiClientHelper.configureDio(dio);
    return dio;
  }();

  static String _enc(String v) => Uri.encodeComponent(v);

  Future<dynamic> _send(String method, String path, {Object? data}) async {
    try {
      final res = await _dio.request<dynamic>(
        '$_root$path',
        data: data,
        options: Options(method: method, validateStatus: (s) => s != null),
      );
      final status = res.statusCode ?? 0;
      if (status >= 200 && status < 300) return res.data;
      final body = res.data;
      String? message;
      String? code;
      if (body is Map) {
        message = body['message']?.toString();
        code = body['code']?.toString() ?? (body['error'] is Map ? (body['error'] as Map)['code']?.toString() : null);
      }
      throw MaintApiException(message: (message ?? '').isEmpty ? null : message, status: status, code: code);
    } on DioException catch (_) {
      throw const MaintApiException();
    }
  }

  static Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
  static List<Map<String, dynamic>> _list(dynamic v) =>
      v is List ? v.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];

  MaintOccurrence _occurrence(dynamic v) => MaintOccurrence.fromJson(_map(v));

  /// Web `loadMaintenanceWorkspace`: dùng lấy quyền khi màn chi tiết mở riêng.
  Future<Map<String, dynamic>> workspace() async => _map(await _send('GET', '/workspace'));

  Future<MaintOccurrence> load(String id) async => _occurrence(await _send('GET', '/occurrences/${_enc(id)}'));

  Future<List<MaintOccurrenceEvent>> events(String id) async =>
      _list(await _send('GET', '/occurrences/${_enc(id)}/events')).map(MaintOccurrenceEvent.fromJson).toList();

  Future<List<MaintAttachment>> attachments(String id) async =>
      _list(await _send('GET', '/occurrences/${_enc(id)}/attachments')).map(MaintAttachment.fromJson).toList();

  /// URL ký sẵn để xem/tải tệp (web `occurrenceAttachmentDownloadUrl`).
  Future<String> attachmentUrl(String id, String attachmentId) async =>
      _map(await _send('GET', '/occurrences/${_enc(id)}/attachments/${_enc(attachmentId)}/download'))['url']
          ?.toString() ??
      '';

  Future<void> removeAttachment(String id, String attachmentId) =>
      _send('DELETE', '/occurrences/${_enc(id)}/attachments/${_enc(attachmentId)}');

  /// Xin URL ký trước rồi PUT thẳng tệp lên kho lưu trữ (web `uploadOccurrenceAttachment`).
  Future<MaintAttachment> uploadAttachment(String id, {
    required String fileName,
    required Uint8List bytes,
    String? note,
  }) async {
    final contentType = maintenanceAttachmentContentType(fileName);
    final created = _map(await _send('POST', '/occurrences/${_enc(id)}/attachments', data: {
      'fileName': fileName,
      'contentType': contentType,
      'sizeBytes': bytes.length,
      'note': ?note,
    }));
    final uploadUrl = created['uploadUrl']?.toString() ?? '';
    if (uploadUrl.isEmpty) throw const MaintApiException();
    // URL ký sẵn của kho lưu trữ: không gắn header xác thực của ERP.
    final res = await Dio().put<dynamic>(
      uploadUrl,
      data: Stream.fromIterable([bytes]),
      options: Options(
        headers: {'content-type': contentType, Headers.contentLengthHeader: bytes.length},
        validateStatus: (s) => s != null,
      ),
    );
    final code = res.statusCode ?? 0;
    if (code < 200 || code >= 300) throw MaintApiException(status: code, code: 'UPLOAD_FAILED');
    return MaintAttachment.fromJson(_map(created['attachment']));
  }

  /// Hoàn thành phiếu; `override` là quản trị đóng tay khi hồ sơ Quy trình chưa xong (bắt buộc lý do ở [note]).
  Future<MaintOccurrence> complete(String id, String note, {bool override = false}) async => _occurrence(await _send(
        'POST',
        '/occurrences/${_enc(id)}/complete',
        data: {'note': note, if (override) 'override': true},
      ));

  Future<MaintOccurrence> resubmit(String id, String note) async =>
      _occurrence(await _send('POST', '/occurrences/${_enc(id)}/resubmit', data: {'note': note}));

  Future<MaintOccurrence> redispatch(String id) async =>
      _occurrence(await _send('POST', '/occurrences/${_enc(id)}/redispatch'));

  /// Giao hoặc đổi người phụ trách; `assigneeId` null là bỏ người (web `assignMaintenanceOccurrence`).
  Future<MaintOccurrence> assign(String id, {String? assigneeId, String? assigneeName}) async =>
      _occurrence(await _send('PATCH', '/occurrences/${_enc(id)}/assignee', data: {
        'assigneeId': assigneeId,
        'assigneeName': ?assigneeName,
      }));
}
