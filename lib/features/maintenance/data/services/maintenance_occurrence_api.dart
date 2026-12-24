import 'dart:typed_data';

import 'package:dio/dio.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../domain/maintenance_occurrence.dart';
import '../../domain/maintenance_plan.dart';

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

  /// Người được giao báo đã tới hiện trường (sự cố từ chat khách); [note] là nơi check-in ("Line B").
  Future<MaintOccurrence> checkIn(String id, {String? note}) async => _occurrence(await _send(
        'POST',
        '/occurrences/${_enc(id)}/check-in',
        data: {if ((note ?? '').trim().isNotEmpty) 'note': note!.trim()},
      ));

  Future<MaintOccurrence> redispatch(String id) async =>
      _occurrence(await _send('POST', '/occurrences/${_enc(id)}/redispatch'));

  /// Giao hoặc đổi người phụ trách; `assigneeId` null là bỏ người (web `assignMaintenanceOccurrence`).
  Future<MaintOccurrence> assign(String id, {String? assigneeId, String? assigneeName}) async =>
      _occurrence(await _send('PATCH', '/occurrences/${_enc(id)}/assignee', data: {
        'assigneeId': assigneeId,
        'assigneeName': ?assigneeName,
      }));

  // ---------------------------------------------------------------- Lịch, ma trận, lịch sử, tiến độ quy trình

  /// Quyền, lịch, danh mục quy trình (web `loadMaintenanceWorkspace`).
  Future<MaintWorkspace> loadWorkspace() async => MaintWorkspace.fromJson(await workspace());

  /// Ma trận bảo trì (web `loadMaintenanceMatrix`).
  Future<MaintMatrix> matrix() async => MaintMatrix.fromJson(_map(await _send('GET', '/matrix')));

  /// Cấu hình module: danh mục tần suất ở khoá `catalog.frequency` (web `loadMaintenanceSettings`).
  Future<Map<String, dynamic>> settings() async => _map(await _send('GET', '/settings'));

  /// Tạo lịch mới (web `createMaintenanceSchedule`).
  Future<MaintSchedule> createSchedule(Map<String, dynamic> body) async =>
      MaintSchedule.fromJson(_map(await _send('POST', '/schedules', data: body)));

  /// Sửa ưu tiên, quy trình, người phụ trách, hoặc đổi trạng thái `active`/`paused` (web `updateMaintenanceSchedule`).
  Future<MaintSchedule> updateSchedule(String id, Map<String, dynamic> patch) async =>
      MaintSchedule.fromJson(_map(await _send('PATCH', '/schedules/${_enc(id)}', data: patch)));

  /// Bỏ qua đúng một lần bảo trì; lịch vẫn chạy tiếp (web `skipNextOccurrence`).
  Future<MaintSchedule> skipNext(String id) async =>
      MaintSchedule.fromJson(_map(await _send('POST', '/schedules/${_enc(id)}/skip')));

  /// Xoá một lịch chưa sinh phiếu nào; đã có phiếu thì máy chủ trả 409 (web `deleteMaintenanceSchedule`).
  Future<void> deleteSchedule(String id) => _send('DELETE', '/schedules/${_enc(id)}');

  /// Lưu ma trận cho các thiết bị đã sửa (web `saveMaintenanceMatrix`); trả số lịch tạo/bật lại/tạm dừng/cập nhật.
  Future<({int created, int reactivated, int paused, int updated})> saveMatrix(List<Map<String, dynamic>> entries) async {
    final r = _map(await _send('POST', '/matrix', data: {'entries': entries}));
    int n(String k) => r[k] is num ? (r[k] as num).toInt() : 0;
    return (created: n('created'), reactivated: n('reactivated'), paused: n('paused'), updated: n('updated'));
  }

  /// Gỡ thiết bị khỏi ma trận (web `removeAssetFromMatrix`).
  Future<void> removeFromMatrix(String assetCode) => _send('DELETE', '/matrix/${_enc(assetCode)}');

  /// Bảo trì ngay: sinh phiếu ngay cho thiết bị (web `runMaintenanceNow`); trả số phiếu sinh ra.
  Future<int> runNow(String assetCode, {String? frequency}) async {
    final r = _map(await _send('POST', '/matrix/${_enc(assetCode)}/run', data: {'frequency': ?frequency}));
    return r['generated'] is num ? (r['generated'] as num).toInt() : 0;
  }

  /// Lịch sử phiếu, máy chủ lọc và phân trang theo con trỏ (web `loadMaintenanceHistory`).
  Future<MaintHistoryPage> history(MaintHistoryFilter filter, {String? cursor}) async {
    final query = filter.toQuery(cursor: cursor);
    final qs = query.entries.map((e) => '${_enc(e.key)}=${_enc(e.value)}').join('&');
    return MaintHistoryPage.fromJson(_map(await _send('GET', '/occurrences/history${qs.isEmpty ? '' : '?$qs'}')));
  }

  /// Tiến độ đầy đủ của hồ sơ Quy trình gắn với phiếu: các bước, đầu việc (web `loadOccurrenceProcedure`).
  Future<MaintProcedureProgress> procedureProgress(String id) async =>
      MaintProcedureProgress.fromJson(_map(await _send('GET', '/occurrences/${_enc(id)}/procedure')));

  /// Đầu việc bảo trì mặc định của thiết bị, đọc từ Kho (web `loadAssetTasks`): `name`/`title`/`step`/`label`,
  /// `durationMinutes`.
  Future<List<Map<String, dynamic>>> assetTasks(String assetCode) async =>
      _list(_map(await _send('GET', '/assets/${_enc(assetCode)}/tasks'))['tasks']);

  /// Tên đơn vị phụ trách theo mã đơn vị, từ `units[]` của `/organization-context` (web `loadOrganizationUnitNames`).
  /// Lỗi thì rỗng.
  Future<Map<String, String>> orgUnitNames() async {
    try {
      final units = _list(_map(await _send('GET', '/organization-context'))['units']);
      return {
        for (final u in units)
          if ((u['id']?.toString() ?? '').isNotEmpty) u['id'].toString(): u['name']?.toString() ?? u['id'].toString(),
      };
    } catch (_) {
      return const {};
    }
  }
}
