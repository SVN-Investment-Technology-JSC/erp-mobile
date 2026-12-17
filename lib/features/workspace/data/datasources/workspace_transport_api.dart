import 'workspace_api_base.dart';

/// Phương tiện của một công việc hoặc lịch họp (web `getSourceTransport`, `SourceTransport`).
/// Chỉ còn "Tự sắp xếp" (`EXTERNAL`); xe công ty do Lịch biểu (tab Điều xe) điều.
class SourceTransport {
  /// `COMPANY_VEHICLE` | `EXTERNAL`.
  final String mode;
  final String? detail;
  final String status;

  const SourceTransport({required this.mode, this.detail, this.status = 'NONE'});

  bool get isExternal => mode == 'EXTERNAL';

  static SourceTransport? fromJson(dynamic data) {
    final raw = data is Map && data.containsKey('data') ? data['data'] : data;
    if (raw is! Map || raw['mode'] == null) return null;
    final detail = raw['detail']?.toString();
    return SourceTransport(
      mode: raw['mode'].toString(),
      detail: detail == null || detail.isEmpty ? null : detail,
      status: raw['status']?.toString() ?? 'NONE',
    );
  }
}

class WorkspaceTransportApi extends WorkspaceApiBase {
  /// [sourceType] `WORK_ITEM` | `CALENDAR_EVENT`. Không có hoặc lỗi thì null.
  Future<SourceTransport?> get(String sourceType, String sourceId) async {
    final res = await send(
      'GET',
      '${WorkspaceApiBase.root}/fleet/transports/$sourceType/${Uri.encodeComponent(sourceId)}',
      parse: SourceTransport.fromJson,
    );
    return res.ok ? res.data : null;
  }
}
