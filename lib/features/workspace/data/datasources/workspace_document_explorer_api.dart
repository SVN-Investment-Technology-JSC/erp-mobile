import 'package:dio/dio.dart';
import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/models/document_explorer_models.dart';
import '../models/workspace_models.dart';

/// Toàn bộ thư mục và tài liệu nạp một lần, chỉ dùng khi máy chủ chưa có API duyệt theo cấp.
class DocLegacySnapshot {
  final List<WorkspaceFolderItem> folders;
  final List<WorkspaceDocumentItem> documents;
  const DocLegacySnapshot({required this.folders, required this.documents});
}

/// API duyệt Tài liệu theo dự án của Workspace (web `workspace-api.ts`: `listFolderTree`, `searchFolders`, `browseDocuments`).
/// Mọi lệnh gọi là GET, quyền `workspace.document.read`. Lỗi trả về dưới dạng [DocExplorerException] kèm mã HTTP và `code`.
class WorkspaceDocumentExplorerApi {
  static const String _root = '/api/workspace/v1';

  final Dio dio;

  WorkspaceDocumentExplorerApi({Dio? dio}) : dio = dio ?? _defaultDio();

  static Dio _defaultDio() {
    final d = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 25),
    ));
    ApiClientHelper.configureDio(d);
    return d;
  }

  Future<dynamic> _get(String path, Map<String, dynamic> query) async {
    try {
      final res = await dio.get<dynamic>(
        path,
        queryParameters: query,
        options: Options(validateStatus: (_) => true),
      );
      final status = res.statusCode ?? 0;
      if (status >= 200 && status < 300) return res.data;
      throw _failure(status, res.data);
    } on DioException catch (e) {
      throw _failure(e.response?.statusCode, e.response?.data);
    }
  }

  static DocExplorerException _failure(int? status, dynamic data) {
    String? code;
    String? message;
    if (data is Map) {
      code = data['code']?.toString();
      message = data['message']?.toString();
    }
    return DocExplorerException(statusCode: status, code: code, serverMessage: message);
  }

  static Map<String, dynamic> _obj(dynamic data) {
    final inner = data is Map && data['data'] is Map ? data['data'] : data;
    return inner is Map ? Map<String, dynamic>.from(inner) : const {};
  }

  /// GET /folders/tree — một cấp của cây (gốc, con của `parentId`, hoặc thư mục cấp dự án của `projectId`).
  Future<DocFolderNodePage> folderTree({String? parentId, String? projectId, String? search, int offset = 0, int limit = 100}) async {
    final data = await _get('$_root/folders/tree', {
      if (parentId != null && parentId.isNotEmpty) 'parentId': parentId,
      if ((parentId == null || parentId.isEmpty) && projectId != null && projectId.isNotEmpty) 'projectId': projectId,
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      'offset': offset,
      'limit': limit.clamp(1, kDocumentPageSizeMax),
    });
    return DocFolderNodePage.fromJson(_obj(data));
  }

  /// GET /folders/search — tìm thư mục theo tên kèm đường dẫn (hộp chọn thư mục).
  Future<List<DocFolderHit>> searchFolders({
    String? search,
    String? projectId,
    bool sharedOnly = false,
    int? maxDepth,
    String? excludeBranchOf,
    int limit = 30,
  }) async {
    final data = await _get('$_root/folders/search', {
      if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
      if (sharedOnly) 'sharedOnly': 'true',
      'maxDepth': ?maxDepth,
      if (excludeBranchOf != null && excludeBranchOf.isNotEmpty) 'excludeBranchOf': excludeBranchOf,
      'limit': limit.clamp(1, 100),
    });
    final raw = _obj(data)['items'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => DocFolderHit.fromJson(Map<String, dynamic>.from(e))).toList();
  }

  /// GET /documents/browse — một trang của vị trí đang mở.
  Future<DocBrowsePage> browse(DocBrowseQuery query, {List<DocLocationStep> knownPath = const []}) async {
    final params = query.toQuery(path: knownPath);
    final data = await _get('$_root/documents/browse', params);
    return DocBrowsePage.fromJson(_obj(data));
  }

  /// GET /documents?projectId&limit=1 — tổng số tài liệu của dự án (huy hiệu của tab).
  Future<int?> countProjectDocuments(String projectId) async {
    try {
      final data = await _get('$_root/documents', {'projectId': projectId, 'limit': 1, 'offset': 0});
      final total = _obj(data)['total'];
      return total is num ? total.toInt() : null;
    } on DocExplorerException {
      return null;
    }
  }

  /// Đường cũ: GET /folders và GET /documents không phân trang (chỉ khi máy chủ chưa có API mới).
  Future<DocLegacySnapshot> loadLegacy({String? projectId}) async {
    final query = {if (projectId != null && projectId.isNotEmpty) 'projectId': projectId};
    final results = await Future.wait([_get('$_root/folders', query), _get('$_root/documents', query)]);
    List<Map<String, dynamic>> items(dynamic data) {
      final inner = data is Map && data['data'] != null ? data['data'] : data;
      final raw = inner is Map ? inner['items'] : inner;
      return raw is List ? raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList() : const [];
    }

    return DocLegacySnapshot(
      folders: items(results[0]).map(WorkspaceFolderItem.fromJson).toList(),
      documents: items(results[1]).map(WorkspaceDocumentItem.fromJson).toList(),
    );
  }
}
