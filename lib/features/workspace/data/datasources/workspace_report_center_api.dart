import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../../../../core/network/api_client_helper.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/models/report_center_models.dart';
import 'workspace_api_base.dart';

/// Kết quả tải danh mục: dữ liệu, tình trạng của API (404 = chưa triển khai thì mục tự ẩn) và lời nhắn lỗi của server.
class ReportCenterCatalogResult {
  final ReportCenterCatalog? catalog;
  final ReportCenterAvailability availability;
  final String? error;

  const ReportCenterCatalogResult(this.availability, {this.catalog, this.error});
}

/// Tệp xuất: nội dung, tên theo `Content-Disposition`, loại tệp.
class ReportCenterFile {
  final Uint8List bytes;
  final String fileName;
  final String format;

  const ReportCenterFile({required this.bytes, required this.fileName, required this.format});

  String get mime => mimeOfFormat(format);
}

/// API Trung tâm báo cáo của Workspace: `/api/workspace/v1/report-center/...`.
/// Lỗi trả `{statusCode, code, message}` với `message` tiếng Việt, hiện thẳng cho người dùng (400 tham số sai,
/// 403 không được xem, 504 quá 25 giây). Dio truyền vào được để kiểm thử bằng máy chủ giả.
class WorkspaceReportCenterApi {
  static const String base = '${WorkspaceApiBase.root}/report-center';

  final Dio dio;

  WorkspaceReportCenterApi({Dio? dio}) : dio = dio ?? _defaultDio();

  static Dio _defaultDio() {
    final d = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 40),
    ));
    ApiClientHelper.configureDio(d);
    return d;
  }

  static final Options _lenient = Options(validateStatus: (s) => s != null && s < 600);

  /// Đường dẫn xem/xuất một báo cáo (dùng cho kiểm thử).
  static String reportPath(String key, {bool export = false}) =>
      '$base/reports/${Uri.encodeComponent(key)}${export ? '/export' : ''}';

  /// Lời nhắn lỗi tiếng Việt của server từ thân phản hồi (JSON, chuỗi JSON hoặc byte); không có thì [fallback].
  static String messageFromBody(dynamic data, String fallback) {
    dynamic body = data;
    if (body is List<int>) {
      try {
        body = jsonDecode(utf8.decode(body));
      } catch (_) {
        return fallback;
      }
    } else if (body is String) {
      try {
        body = jsonDecode(body);
      } catch (_) {
        return fallback;
      }
    }
    return WorkspaceApiBase.messageOf(body) ?? fallback;
  }

  /// Lời nhắn mặc định theo mã lỗi khi server không kèm `message`.
  static String fallbackForStatus(int? status, String generic) => switch (status) {
        403 => 'Bạn không có quyền xem báo cáo này.',
        504 => 'Báo cáo dựng quá lâu. Hãy thu hẹp kỳ hoặc bộ lọc rồi thử lại.',
        _ => generic,
      };

  Future<ReportCenterCatalogResult> catalog() async {
    try {
      final res = await dio.get<dynamic>('$base/catalog', options: _lenient);
      final availability = availabilityOfStatus(res.statusCode);
      if (availability == ReportCenterAvailability.available) {
        return ReportCenterCatalogResult(availability, catalog: ReportCenterCatalog.fromJson(res.data));
      }
      return ReportCenterCatalogResult(
        availability,
        error: messageFromBody(res.data, 'Không tải được danh sách báo cáo.'),
      );
    } on DioException catch (e) {
      return ReportCenterCatalogResult(
        availabilityOfStatus(e.response?.statusCode),
        error: messageFromBody(e.response?.data, 'Không tải được danh sách báo cáo.'),
      );
    } catch (_) {
      return const ReportCenterCatalogResult(ReportCenterAvailability.error, error: 'Không tải được danh sách báo cáo.');
    }
  }

  /// Xem báo cáo: [ReportDocument] hoặc lời nhắn lỗi.
  Future<WorkspaceApiResult<ReportDocument>> run(String key, Map<String, String> query) async {
    try {
      final res = await dio.get<dynamic>(reportPath(key), queryParameters: query, options: _lenient);
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) return WorkspaceApiResult.success(ReportDocument.fromJson(res.data));
      return WorkspaceApiResult.failure(messageFromBody(res.data, fallbackForStatus(code, 'Không tải được báo cáo.')));
    } on DioException catch (e) {
      return WorkspaceApiResult.failure(
        messageFromBody(e.response?.data, fallbackForStatus(e.response?.statusCode, 'Không tải được báo cáo.')),
      );
    } catch (_) {
      return const WorkspaceApiResult.failure('Không tải được báo cáo.');
    }
  }

  /// Xuất tệp (`xlsx` | `pdf` | `csv`) với cùng tham số; tên tệp lấy từ `Content-Disposition`.
  Future<WorkspaceApiResult<ReportCenterFile>> export(String key, String format, Map<String, String> query) async {
    try {
      final res = await dio.get<List<int>>(
        reportPath(key, export: true),
        queryParameters: {'format': format, ...query},
        options: Options(responseType: ResponseType.bytes, validateStatus: (s) => s != null && s < 600),
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        final bytes = Uint8List.fromList(res.data ?? const []);
        if (bytes.isEmpty) return const WorkspaceApiResult.failure('Tệp xuất bị rỗng.');
        return WorkspaceApiResult.success(ReportCenterFile(
          bytes: bytes,
          format: format,
          fileName: fileNameFromDisposition(res.headers.value('content-disposition'), 'bao-cao.$format'),
        ));
      }
      return WorkspaceApiResult.failure(messageFromBody(res.data, fallbackForStatus(code, 'Không xuất được tệp.')));
    } on DioException catch (e) {
      return WorkspaceApiResult.failure(
        messageFromBody(e.response?.data, fallbackForStatus(e.response?.statusCode, 'Không xuất được tệp.')),
      );
    } catch (_) {
      return const WorkspaceApiResult.failure('Không xuất được tệp.');
    }
  }

  Future<WorkspaceApiResult<ReportCenterSettingsView>> settings() async {
    try {
      final res = await dio.get<dynamic>('$base/settings', options: _lenient);
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) return WorkspaceApiResult.success(ReportCenterSettingsView.fromJson(res.data));
      return WorkspaceApiResult.failure(messageFromBody(res.data, fallbackForStatus(code, 'Không tải được cài đặt.')));
    } on DioException catch (e) {
      return WorkspaceApiResult.failure(messageFromBody(e.response?.data, 'Không tải được cài đặt.'));
    } catch (_) {
      return const WorkspaceApiResult.failure('Không tải được cài đặt.');
    }
  }

  Future<WorkspaceApiResult<ReportCenterSettingsView>> saveSettings(List<ReportCenterSetting> settings) async {
    try {
      final res = await dio.put<dynamic>(
        '$base/settings',
        data: {'settings': settings.map((e) => e.toJson()).toList()},
        options: _lenient,
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) return WorkspaceApiResult.success(ReportCenterSettingsView.fromJson(res.data));
      return WorkspaceApiResult.failure(messageFromBody(res.data, fallbackForStatus(code, 'Không lưu được cài đặt.')));
    } on DioException catch (e) {
      return WorkspaceApiResult.failure(messageFromBody(e.response?.data, 'Không lưu được cài đặt.'));
    } catch (_) {
      return const WorkspaceApiResult.failure('Không lưu được cài đặt.');
    }
  }
}
