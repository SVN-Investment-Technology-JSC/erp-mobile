import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/api_client_helper.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import 'google_drive_models.dart';

/// Lỗi Google Drive đã chuẩn hoá (`{statusCode, code, message}` của máy chủ; câu tiếng Việt).
class GoogleDriveException implements Exception {
  const GoogleDriveException(this.message, {this.status, this.code, this.network = false});
  final String message;
  final int? status;
  final String? code;
  final bool network;

  bool get notConnected => code == 'GOOGLE_DRIVE_NOT_CONNECTED';
  bool get needsGrant => code == 'GOOGLE_DRIVE_NEEDS_GRANT';
  bool get noAccess => code == 'GOOGLE_DRIVE_NO_ACCESS';
  bool get tooLarge => code == 'GOOGLE_DRIVE_TOO_LARGE';
  bool get unavailable => code == 'GOOGLE_DRIVE_UNAVAILABLE';
  bool get disabled => code == 'GOOGLE_DRIVE_DISABLED';

  @override
  String toString() => message;
}

/// Gọi `/api/shared/v1/google-drive` bằng phiên nhân viên hiện có (Dio + `ApiClientHelper`: cookie/Bearer, CSRF, làm mới phiên).
/// Mọi lời gọi gắn với CHÍNH người đăng nhập; không route nào nhận mã người dùng khác.
class GoogleDriveRepository {
  GoogleDriveRepository({Dio? dio}) : dio = dio ?? _defaultDio();
  static final GoogleDriveRepository instance = GoogleDriveRepository();

  final Dio dio;

  static const String root = '/api/shared/v1/google-drive';

  /// Tệp xem trong app tối đa chừng này (bộ nhớ máy); lớn hơn: tải về hoặc mở trên Google.
  static const int maxInAppBytes = 80 * 1024 * 1024;

  static Dio _defaultDio() {
    final d = Dio(BaseOptions(baseUrl: AuthProvider.authBaseUrl, connectTimeout: const Duration(seconds: 10), receiveTimeout: const Duration(minutes: 2)));
    ApiClientHelper.configureDio(d);
    return d;
  }

  GoogleDriveException _err(DioException e, String fallback) {
    var data = e.response?.data;
    if (data is List<int>) {
      // Tải nội dung (ResponseType.bytes): thân lỗi vẫn là JSON.
      try {
        data = jsonDecode(utf8.decode(data));
      } catch (_) {}
    }
    final msg = data is Map && data['message'] is String && (data['message'] as String).isNotEmpty ? data['message'] as String : fallback;
    final network = e.response == null && e.type != DioExceptionType.badResponse;
    return GoogleDriveException(msg, status: e.response?.statusCode, code: data is Map ? data['code']?.toString() : null, network: network);
  }

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, dynamic>? query, String fallback = 'Không thực hiện được.'}) async {
    try {
      final r = await dio.request<dynamic>('$root$path', data: body, queryParameters: query, options: Options(method: method, validateStatus: (s) => s != null && s >= 200 && s < 300));
      return r.statusCode == 204 ? null : r.data;
    } on DioException catch (e) {
      throw _err(e, fallback);
    }
  }

  String _id(String v) => Uri.encodeComponent(v);

  /// Trạng thái; lỗi bất kỳ (kể cả 404 `GOOGLE_DRIVE_DISABLED`) coi như TẮT để ẩn mục.
  Future<GoogleDriveStatus> status() async {
    try {
      return GoogleDriveStatus.fromJson(await _send('GET', '/status'));
    } on GoogleDriveException {
      return GoogleDriveStatus.off;
    }
  }

  /// `returnTo: mobile` -> máy chủ quay về deep link đã cấu hình (`?gdrive=ok|error`). [readonly] xin thêm `drive.readonly` (chế độ duyệt).
  Future<String> connect({bool readonly = false}) async {
    final j = await _send('POST', '/connect', body: {'returnTo': 'mobile', if (readonly) 'level': 'readonly'}, fallback: 'Không kết nối được Google Drive.');
    return (j is Map ? j['authUrl'] : null)?.toString() ?? '';
  }

  Future<void> disconnect() => _send('DELETE', '/connection', fallback: 'Không ngắt được kết nối.');

  Future<GoogleDriveListing> files({String view = 'mine', String? parentId, String q = '', String? pageToken}) async => GoogleDriveListing.fromJson(await _send('GET', '/files', query: {
        'view': view,
        'parentId': ?parentId,
        if (q.trim().isNotEmpty) 'q': q.trim(),
        'pageToken': ?pageToken,
      }, fallback: 'Không đọc được Google Drive.'));

  Future<GoogleDriveListing> folders({String? parentId}) async =>
      GoogleDriveListing.fromJson(await _send('GET', '/folders', query: {'parentId': ?parentId}, fallback: 'Không đọc được thư mục.'));

  Future<List<GoogleDriveShortcut>> shortcuts({String? folderId, String q = ''}) async {
    final j = await _send('GET', '/shortcuts', query: {'folderId': ?folderId, if (q.trim().isNotEmpty) 'q': q.trim()}, fallback: 'Không đọc được lối tắt.');
    final list = j is Map ? j['items'] : j;
    return [for (final s in (list is List ? list : const [])) GoogleDriveShortcut.fromJson(s)];
  }

  Future<GoogleAddResult> addShortcuts(List<String> fileIds, {String? folderId}) async =>
      GoogleAddResult.fromJson(await _send('POST', '/shortcuts', body: {'fileIds': fileIds, 'folderId': folderId}, fallback: 'Không thêm được lối tắt.'));

  Future<void> moveShortcut(String id, String? folderId) => _send('PATCH', '/shortcuts/${_id(id)}', body: {'folderId': folderId}, fallback: 'Không chuyển được lối tắt.');

  Future<void> removeShortcut(String id) => _send('DELETE', '/shortcuts/${_id(id)}', fallback: 'Không gỡ được lối tắt.');

  Future<void> refreshShortcuts({List<String>? ids}) => _send('POST', '/shortcuts/refresh', body: {'ids': ?ids}, fallback: 'Không kiểm tra lại được.');

  Future<GoogleDriveViewAccess> access(String shortcutId) async =>
      GoogleDriveViewAccess.fromJson(await _send('GET', '/shortcuts/${_id(shortcutId)}/access', fallback: 'Không kiểm tra được quyền xem.'));

  /// Nội dung tệp bằng token của CHÍNH người xem (máy chủ stream từ Google). Trả byte để đưa vào bộ xem sẵn có; quá [maxInAppBytes] thì ném.
  Future<Uint8List> content(String shortcutId, {bool download = false, String? format, void Function(int received, int total)? onProgress}) async {
    try {
      final r = await dio.get<List<int>>(
        '$root/shortcuts/${_id(shortcutId)}/content',
        queryParameters: {'mode': download ? 'download' : 'preview', 'format': ?format},
        options: Options(responseType: ResponseType.bytes, validateStatus: (s) => s != null && s >= 200 && s < 300),
        onReceiveProgress: (r, t) {
          if (r > maxInAppBytes) throw const GoogleDriveException('Tệp quá lớn để xem trong app. Hãy mở trên Google.', code: 'GOOGLE_DRIVE_TOO_LARGE');
          onProgress?.call(r, t);
        },
      );
      return Uint8List.fromList(r.data ?? const []);
    } on DioException catch (e) {
      if (e.error is GoogleDriveException) throw e.error as GoogleDriveException;
      throw _err(e, 'Không mở được tệp.');
    }
  }

  List<GoogleDriveTransfer> _transfers(Object? j) {
    final list = j is Map ? (j['items'] ?? j['transfers']) : j;
    return [for (final t in (list is List ? list : const [])) GoogleDriveTransfer.fromJson(t)];
  }

  Future<List<GoogleDriveTransfer>> importFiles(List<String> fileIds, String folderId, {String? exportFormat}) async => _transfers(
        await _send('POST', '/imports', body: {'fileIds': fileIds, 'folderId': folderId, 'exportFormat': ?exportFormat}, fallback: 'Không nhập được bản sao.'),
      );

  Future<List<GoogleDriveTransfer>> exportDocuments(List<String> documentIds, {String? destinationFolderId}) async => _transfers(
        await _send('POST', '/exports', body: {'documentIds': documentIds, 'destinationFolderId': ?destinationFolderId}, fallback: 'Không xuất được lên Drive.'),
      );

  Future<List<GoogleDriveTransfer>> transfers({String? batchId}) async =>
      _transfers(await _send('GET', '/transfers', query: {'batchId': ?batchId}, fallback: 'Không đọc được tiến độ.'));

  Future<void> retryTransfer(String id) => _send('POST', '/transfers/${_id(id)}/retry', fallback: 'Không thử lại được.');

  Future<void> dismissTransfer(String id) => _send('DELETE', '/transfers/${_id(id)}', fallback: 'Không dọn được.');
}
