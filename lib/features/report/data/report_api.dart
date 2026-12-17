import 'package:dio/dio.dart';

import '../../../core/network/api_client_helper.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/report_logic.dart';
import '../domain/report_models.dart';

/// Lỗi máy chủ trả về (câu `message` tiếng Việt của máy chủ nếu có).
class ReportApiException implements Exception {
  final String message;
  final int? status;

  const ReportApiException(this.message, {this.status});

  @override
  String toString() => message;
}

/// Lời gọi của ứng dụng Báo cáo (chỉ xem), theo web `report-api.ts`. Tách giao diện để widget test dùng API giả.
abstract class ReportApi {
  /// Năng lực người xem; `null` khi máy chủ trả 403 (không có quyền `report.access`).
  Future<ReportCapabilities?> capabilities();
  Future<List<ReportSummary>> list();
  Future<ReportDetail> detail(String id);
  Future<bool> pin(String id, bool pinned);
  Future<ReportOptions> options();

  /// Danh mục nguồn của các phân hệ người xem được dùng; phân hệ lỗi thì bỏ qua.
  Future<List<ReportSourceDescriptor>> sources(List<String> modules);

  /// Hỏi số liệu một khối: gọi thẳng phân hệ nguồn bằng phiên của người xem.
  Future<ReportResult> run(String sourceKey, Map<String, dynamic> query);
}

/// Phân hệ có nguồn dữ liệu cho báo cáo (web `REPORT_SOURCE_MODULES`).
const Map<String, String> reportSourceBases = {'hrm': '/api/hrm/v1', 'workspace': '/api/workspace/v1'};

class DioReportApi implements ReportApi {
  static const String _base = '/api/platform/v1/reports';

  DioReportApi._();
  static final DioReportApi instance = DioReportApi._();

  late final Dio _dio = () {
    final dio = Dio(
      BaseOptions(
        baseUrl: AuthProvider.authBaseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 30),
      ),
    );
    ApiClientHelper.configureDio(dio);
    return dio;
  }();

  static String _enc(String v) => Uri.encodeComponent(v);

  /// Câu lỗi máy chủ: `message` là chuỗi hoặc mảng chuỗi (web ghép bằng dấu cách).
  static String messageOf(dynamic body, int status) {
    if (body is Map) {
      final m = body['message'];
      if (m is List && m.isNotEmpty) return m.map((e) => e.toString()).join(' ');
      if (m is String && m.trim().isNotEmpty) return m;
      final err = body['error'];
      final errMessage = err is Map ? err['message'] : null;
      if (errMessage is String && errMessage.isNotEmpty) return errMessage;
    }
    return 'Không thực hiện được ($status).';
  }

  Future<dynamic> _send(String method, String path, {Object? data}) async {
    final Response<dynamic> res;
    try {
      res = await _dio.request<dynamic>(
        path,
        data: data,
        options: Options(method: method, validateStatus: (s) => s != null),
      );
    } on DioException catch (e) {
      throw ReportApiException(
        e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout
            ? 'Không kết nối được máy chủ.'
            : 'Không tải được dữ liệu.',
      );
    }
    final status = res.statusCode ?? 0;
    if (status >= 200 && status < 300) {
      final body = res.data;
      // Một số cổng bọc kết quả trong `data`.
      if (body is Map && body.length == 1 && body['data'] is Map) return body['data'];
      return body;
    }
    throw ReportApiException(messageOf(res.data, status), status: status);
  }

  Map<String, dynamic> _map(dynamic v) => v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};

  @override
  Future<ReportCapabilities?> capabilities() async {
    try {
      return ReportCapabilities.fromJson(_map(await _send('GET', '$_base/capabilities')));
    } on ReportApiException catch (e) {
      if (e.status == 403 || e.status == 401 || e.status == 404) return null;
      rethrow;
    }
  }

  @override
  Future<List<ReportSummary>> list() async {
    final body = _map(await _send('GET', _base));
    final list = body['reports'] is List ? body['reports'] as List : const [];
    return [
      for (final r in list)
        if (r is Map) ReportSummary.fromJson(Map<String, dynamic>.from(r)),
    ];
  }

  @override
  Future<ReportDetail> detail(String id) async => ReportDetail.fromJson(_map(await _send('GET', '$_base/${_enc(id)}')));

  @override
  Future<bool> pin(String id, bool pinned) async {
    final body = _map(await _send('PUT', '$_base/${_enc(id)}/pin', data: {'pinned': pinned}));
    return body['pinned'] is bool ? body['pinned'] as bool : pinned;
  }

  @override
  Future<ReportOptions> options() async => ReportOptions.fromJson(_map(await _send('GET', '$_base/options')));

  @override
  Future<List<ReportSourceDescriptor>> sources(List<String> modules) async {
    final lists = await Future.wait([
      for (final m in modules)
        if (reportSourceBases.containsKey(m))
          _send('GET', '${reportSourceBases[m]}/report-sources')
              .then((body) {
                final map = _map(body);
                final list = map['sources'] is List ? map['sources'] as List : const [];
                return [
                  for (final s in list)
                    if (s is Map) ReportSourceDescriptor.fromJson(Map<String, dynamic>.from(s)),
                ];
              })
              .catchError((_) => <ReportSourceDescriptor>[]),
    ]);
    return lists.expand((e) => e).toList();
  }

  @override
  Future<ReportResult> run(String sourceKey, Map<String, dynamic> query) async {
    final base = reportSourceBases[reportModuleOf(sourceKey)];
    if (base == null) throw const ReportApiException('Nguồn dữ liệu chưa được hỗ trợ.');
    return ReportResult.fromJson(
      _map(await _send('POST', '$base/report-sources/${_enc(sourceKey)}/query', data: query)),
    );
  }
}
