import '../../domain/models/custom_report_models.dart';
import 'workspace_api_base.dart';

/// Báo cáo riêng theo tenant (web `loadCustomReports` / `loadCustomReport`, controller `custom-reports`).
/// Máy chủ tự kẹp phạm vi theo người xem (vai trong dự án, `workspace.report.all`, quản trị) và tự bỏ cột
/// "Giá trị hợp đồng" khi người xem không được thấy tiền.
class WorkspaceCustomReportsApi extends WorkspaceApiBase {
  /// Danh sách báo cáo riêng người gọi được xem (đã bật và đủ quyền). Lỗi hoặc máy chủ cũ thì coi như không có.
  Future<List<CustomReportListItem>> list() async {
    final res = await send(
      'GET',
      '${WorkspaceApiBase.root}/custom-reports',
      parse: (data) => WorkspaceApiBase.itemsOf(data)
          .map(CustomReportListItem.fromJson)
          .where((item) => item.key.isNotEmpty)
          .toList(),
    );
    return res.ok ? (res.data ?? const []) : const [];
  }

  /// Chạy một báo cáo riêng.
  Future<WorkspaceApiResult<CustomReportDocument>> run(String key, CustomReportParams params) => send(
        'GET',
        '${WorkspaceApiBase.root}/custom-reports/${Uri.encodeComponent(key)}',
        query: params.toQuery(),
        parse: (data) => CustomReportDocument.fromJson(
          data is Map ? Map<String, dynamic>.from(data['data'] is Map ? data['data'] as Map : data) : const {},
        ),
      );
}
