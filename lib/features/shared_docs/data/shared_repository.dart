import 'package:flutter/foundation.dart';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import '../../../core/network/api_client_helper.dart';
import '../../../core/utils/error_handler.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/shared_models.dart';
import '../domain/shared_nas_link.dart';
import '../domain/shared_nas_models.dart';

/// Lỗi gọi API Tài liệu công ty, kèm lời nhắn tiếng Việt của máy chủ.
class SharedApiException implements Exception {
  final String message;
  final String? code;
  final int? status;
  const SharedApiException(this.message, {this.code, this.status});
  @override
  String toString() => message;
}

/// Gọi `/api/shared/v1` — cùng đường dẫn và tham số như web `shared-api.ts`.
class SharedRepository {
  SharedRepository._() : _dio = Dio(BaseOptions(
    baseUrl: AuthProvider.authBaseUrl,
    connectTimeout: const Duration(seconds: 10),
    receiveTimeout: const Duration(seconds: 30),
  )) {
    ApiClientHelper.configureDio(_dio);
  }

  /// Chỉ cho thử nghiệm: dùng Dio có sẵn (máy chủ giả), không cấu hình phiên.
  @visibleForTesting
  SharedRepository.forTest(Dio dio) : _dio = dio;
  static final SharedRepository instance = SharedRepository._();

  static const _root = '/api/shared/v1';

  final Dio _dio;

  /// Dio trần để PUT tệp tới URL đã ký (không kèm cookie hay Authorization của phiên).
  final Dio _plain = Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), sendTimeout: const Duration(minutes: 10), receiveTimeout: const Duration(minutes: 2)));

  Future<dynamic> _send(String method, String path, {Object? body, Map<String, dynamic>? query, String fallback = 'Không thể thực hiện thao tác.'}) async {
    try {
      final res = await _dio.request<dynamic>('$_root$path', data: body, queryParameters: query, options: Options(method: method));
      return res.statusCode == 204 ? null : res.data;
    } on DioException catch (e) {
      final data = e.response?.data;
      final msg = data is Map && data['message'] is String && (data['message'] as String).isNotEmpty
          ? data['message'] as String
          : ApiErrorHandler.parse(e, defaultMessage: fallback);
      throw SharedApiException(msg, code: data is Map ? data['code']?.toString() : null, status: e.response?.statusCode);
    }
  }

  Map<String, dynamic> _map(dynamic d) => d is Map ? Map<String, dynamic>.from(d) : <String, dynamic>{};
  List<Map<String, dynamic>> _items(dynamic d) {
    final list = d is Map ? d['items'] : d;
    return list is List ? [for (final e in list) if (e is Map) Map<String, dynamic>.from(e)] : const [];
  }

  String _enc(String v) => Uri.encodeComponent(v);

  Future<SharedCapabilities> capabilities() async {
    final j = _map(await _send('GET', '/status'));
    return SharedCapabilities.fromJson(_map(j['capabilities']));
  }

  /// Kho NAS đã bật cho công ty (`GET /status` → `nasEnabled`), như web: tab Kho NAS chỉ hiện khi bật. Quyền vào từng thư mục
  /// vẫn do máy chủ quyết định trong màn Kho NAS. Lỗi (kể cả không có quyền vào phân hệ) coi như chưa bật.
  Future<bool> nasEnabled() async {
    try {
      return _map(await _send('GET', '/status'))['nasEnabled'] == true;
    } catch (_) {
      return false;
    }
  }

  Future<SharedStorageUsage?> storage() async {
    try {
      return SharedStorageUsage.fromJson(_map(await _send('GET', '/storage')));
    } catch (_) {
      return null;
    }
  }

  // ------------------------------------------------------------ thư mục

  Future<List<SharedFolder>> folders() async => _items(await _send('GET', '/folders', fallback: 'Không đọc được danh sách thư mục.')).map(SharedFolder.fromJson).toList();

  Future<SharedFolder> createFolder({required String name, String? parentId, String? note}) async => SharedFolder.fromJson(_map(await _send(
        'POST',
        '/folders',
        body: {'name': name, 'parentId': ?parentId, if (note != null && note.isNotEmpty) 'note': note},
        fallback: 'Không tạo được thư mục.',
      )));

  Future<SharedFolder> updateFolder(String id, Map<String, dynamic> patch) async =>
      SharedFolder.fromJson(_map(await _send('PATCH', '/folders/${_enc(id)}', body: patch, fallback: 'Không sửa được thư mục.')));

  /// Chuyển cả nhánh vào Thùng rác; trả số thư mục con và tài liệu đã chuyển theo.
  Future<({int folders, int documents})> deleteFolder(String id) async {
    final j = _map(await _send('DELETE', '/folders/${_enc(id)}', fallback: 'Không xoá được thư mục.'));
    return (folders: (j['folders'] as num?)?.toInt() ?? 0, documents: (j['documents'] as num?)?.toInt() ?? 0);
  }

  /// Chia sẻ của một thư mục: `{owner, shares, inherited}` thô (hiển thị chỉ đọc trên điện thoại).
  Future<Map<String, dynamic>> folderSharing(String id) async => _map(await _send('GET', '/folders/${_enc(id)}/shares', fallback: 'Không đọc được chia sẻ.'));

  // ------------------------------------------------------------ tài liệu

  Future<List<SharedDocument>> documents({String? folderId, String? search, String? kind, String? status, int? expiringWithinDays}) async {
    final q = <String, dynamic>{
      if (folderId != null && folderId.isNotEmpty) 'folderId': folderId,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      if (kind != null && kind.isNotEmpty) 'kind': kind,
      if (status != null && status.isNotEmpty) 'status': status,
      'expiringWithinDays': ?expiringWithinDays,
    };
    return _items(await _send('GET', '/documents', query: q, fallback: 'Không đọc được danh sách tài liệu.')).map(SharedDocument.fromJson).toList();
  }

  Future<SharedDocument> document(String id) async => SharedDocument.fromJson(_map(await _send('GET', '/documents/${_enc(id)}', fallback: 'Không đọc được tài liệu.')));

  Future<SharedDocument> updateDocument(String id, Map<String, dynamic> patch) async =>
      SharedDocument.fromJson(_map(await _send('PATCH', '/documents/${_enc(id)}', body: patch, fallback: 'Không lưu được tài liệu.')));

  Future<SharedDownloadTicket> downloadTicket(String id, {String? versionId, bool preview = false}) async => SharedDownloadTicket.fromJson(_map(await _send(
        'GET',
        '/documents/${_enc(id)}/download',
        query: {if (versionId != null && versionId.isNotEmpty) 'versionId': versionId, if (preview) 'mode': 'preview'},
        fallback: 'Không mở được tệp.',
      )));

  Future<void> lock(String id) => _send('POST', '/documents/${_enc(id)}/lock', fallback: 'Không khoá được tài liệu.');
  Future<void> unlock(String id) => _send('DELETE', '/documents/${_enc(id)}/lock', fallback: 'Không mở khoá được tài liệu.');
  Future<void> archive(String id) => _send('POST', '/documents/${_enc(id)}/archive', fallback: 'Không lưu trữ được tài liệu.');
  Future<void> restore(String id) => _send('POST', '/documents/${_enc(id)}/restore', fallback: 'Không khôi phục được tài liệu.');
  Future<void> duplicate(String id) => _send('POST', '/documents/${_enc(id)}/duplicate', fallback: 'Không nhân bản được tài liệu.');

  /// Chuyển tài liệu vào Thùng rác.
  Future<void> deleteDocument(String id) => _send('DELETE', '/documents/${_enc(id)}', fallback: 'Không xoá được tài liệu.');

  // ------------------------------------------------------------ tải lên

  /// Tải lên trọn ba chặng: tạo tài liệu và xin URL, PUT tệp, báo xong. Lỗi giữa chừng ném [SharedApiException] kèm mã tài liệu đã tạo.
  Future<String> uploadDocument({
    required Map<String, dynamic> meta,
    required String fileName,
    required Uint8List bytes,
    String? contentType,
  }) async {
    final type = sharedContentTypeOf(fileName, contentType);
    final created = _map(await _send(
      'POST',
      '/documents',
      body: {...meta, 'fileName': fileName, 'contentType': type, 'sizeBytes': bytes.length},
      fallback: 'Không tạo được tài liệu.',
    ));
    final doc = _map(created['document']);
    final version = _map(created['version']);
    await _putAndComplete(doc['id']?.toString() ?? '', version['id']?.toString() ?? '', created['uploadUrl']?.toString() ?? '', bytes, type);
    return doc['id']?.toString() ?? '';
  }

  /// Phiên bản mới của một tài liệu.
  Future<void> uploadVersion(String documentId, {required String fileName, required Uint8List bytes, required String changeNote, String? contentType}) async {
    final type = sharedContentTypeOf(fileName, contentType);
    final ticket = _map(await _send(
      'POST',
      '/documents/${_enc(documentId)}/versions',
      body: {'fileName': fileName, 'contentType': type, 'sizeBytes': bytes.length, 'changeNote': changeNote},
      fallback: 'Không tạo được phiên bản mới.',
    ));
    await _putAndComplete(documentId, _map(ticket['version'])['id']?.toString() ?? '', ticket['uploadUrl']?.toString() ?? '', bytes, type);
  }

  Future<void> _putAndComplete(String documentId, String versionId, String uploadUrl, Uint8List bytes, String type) async {
    if (uploadUrl.isEmpty || versionId.isEmpty) throw const SharedApiException('Máy chủ không trả liên kết tải lên.');
    final url = uploadUrl.startsWith('http') ? uploadUrl : '${AuthProvider.authBaseUrl}$uploadUrl';
    try {
      final res = await _plain.put<dynamic>(
        url,
        data: Stream.fromIterable([bytes]),
        options: Options(headers: {'content-type': type, Headers.contentLengthHeader: bytes.length}, validateStatus: (_) => true),
      );
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        final d = res.data;
        throw SharedApiException(d is Map && d['message'] is String ? d['message'] as String : 'Tải tệp lên thất bại ($code).', code: 'UPLOAD_FAILED');
      }
    } on DioException {
      throw const SharedApiException('Tải tệp lên thất bại. Kiểm tra kết nối rồi thử lại.', code: 'UPLOAD_FAILED');
    }
    // Chỉ báo xong sau khi PUT thành công; hỏng giữa chừng thì phiên bản ở lại trạng thái "chưa tải lên xong".
    await _send('POST', '/documents/${_enc(documentId)}/versions/${_enc(versionId)}/complete', body: {'sizeBytes': bytes.length}, fallback: 'Không hoàn tất được tải lên.');
  }

  // ------------------------------------------------------------ Thùng rác

  Future<List<SharedTrashItem>> trash() async => _items(await _send('GET', '/trash', fallback: 'Không đọc được Thùng rác.')).map(SharedTrashItem.fromJson).toList();

  Future<void> restoreFromTrash(SharedTrashItem item, {String? targetFolderId}) =>
      _send('POST', '/trash/${item.path}/${_enc(item.id)}/restore', body: {'targetFolderId': ?targetFolderId}, fallback: 'Không khôi phục được.');

  Future<void> purgeFromTrash(SharedTrashItem item) => _send('DELETE', '/trash/${item.path}/${_enc(item.id)}', fallback: 'Không xoá vĩnh viễn được.');

  Future<({int purged, int failed})> emptyTrash() async {
    final j = _map(await _send('DELETE', '/trash', fallback: 'Không dọn được Thùng rác.'));
    return (purged: (j['purged'] as num?)?.toInt() ?? 0, failed: (j['failed'] as num?)?.toInt() ?? 0);
  }

  // ------------------------------------------------------------ Kho NAS

  String _nasShare(String share) => '/nas/shares/${_enc(share)}';

  Future<NasOverview> nasOverview() async => NasOverview.fromJson(_map(await _send('GET', '/nas', fallback: 'Không đọc được Kho NAS.')));

  /// Hỏi nhanh một liên kết Kho NAS (máy chủ kiểm quyền người xem): luôn trả kết quả, `no_access` không kèm tên, loại.
  Future<NasLinkPreview> nasLinkPreview(String share, String path) async => NasLinkPreview.fromJson(_map(await _send(
        'GET',
        '/nas/link-preview',
        query: {'share': share, 'path': path},
        fallback: 'Không mở được liên kết Kho NAS.',
      )));

  Future<NasListing> nasEntries(String share, String path, {int offset = 0}) async => NasListing.fromJson(_map(await _send(
        'GET',
        '${_nasShare(share)}/entries',
        query: {'path': path, 'offset': '$offset'},
        fallback: 'Không đọc được thư mục trên NAS.',
      )));

  Future<NasSearchResult> nasSearch(String share, String path, String query) async => NasSearchResult.fromJson(_map(await _send(
        'GET',
        '${_nasShare(share)}/search',
        query: {'path': path, 'q': query},
        fallback: 'Không tìm được trên NAS.',
      )));

  Future<SharedDownloadTicket> nasDownloadTicket(String share, String path, {bool preview = false}) async => SharedDownloadTicket.fromJson(_map(await _send(
        'GET',
        '${_nasShare(share)}/download',
        query: {'path': path, 'mode': preview ? 'preview' : 'download'},
        fallback: 'Không mở được tệp.',
      )));

  Future<void> nasCreateFolder(String share, String path, String name) =>
      _send('POST', '${_nasShare(share)}/folders', body: {'path': path, 'name': name}, fallback: 'Không tạo được thư mục.');

  Future<void> nasRename(String share, String path, String name) =>
      _send('POST', '${_nasShare(share)}/rename', body: {'path': path, 'name': name}, fallback: 'Không đổi được tên.');

  Future<void> nasMove(String share, List<String> paths, String to) =>
      _send('POST', '${_nasShare(share)}/move', body: {'paths': paths, 'to': to}, fallback: 'Không chuyển được.');

  Future<void> nasDelete(String share, String path) =>
      _send('POST', '${_nasShare(share)}/delete', body: {'path': path}, fallback: 'Không xoá được.');

  /// Tải một tệp lên thư mục `path` của Kho NAS: xin phiếu rồi PUT thân tệp qua đường chuyển tiếp của máy chủ (như web `uploadToNas`).
  Future<void> nasUpload(String share, String path, String fileName, Uint8List bytes) async {
    final ticket = _map(await _send(
      'POST',
      '${_nasShare(share)}/uploads',
      body: {'path': path, 'fileName': fileName, 'sizeBytes': bytes.length},
      fallback: 'Không tạo được phiếu tải lên NAS.',
    ));
    final uploadUrl = ticket['uploadUrl']?.toString() ?? '';
    if (uploadUrl.isEmpty) throw const SharedApiException('Máy chủ không trả liên kết tải lên.');
    final url = uploadUrl.startsWith('http') ? uploadUrl : '${AuthProvider.authBaseUrl}$uploadUrl';
    try {
      final res = await _plain.put<dynamic>(
        url,
        data: Stream.fromIterable([bytes]),
        options: Options(headers: {'content-type': 'application/octet-stream', Headers.contentLengthHeader: bytes.length}, validateStatus: (_) => true),
      );
      final code = res.statusCode ?? 0;
      if (code < 200 || code >= 300) {
        final d = res.data;
        throw SharedApiException(
          d is Map && d['message'] is String ? d['message'] as String : 'Tải tệp lên NAS thất bại ($code).',
          code: d is Map ? d['code']?.toString() : 'UPLOAD_FAILED',
          status: code,
        );
      }
    } on DioException {
      throw const SharedApiException('Tải tệp lên thất bại. Kiểm tra kết nối rồi thử lại.', code: 'UPLOAD_FAILED');
    }
  }
}
