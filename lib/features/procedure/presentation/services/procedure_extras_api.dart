import 'package:dio/dio.dart';
import '../../data/models/procedure_models.dart';
import '../../utils/procedure_wbs_logic.dart';
import 'procedure_runtime_api.dart';

/// Kết quả xin vật tư: các hồ sơ vừa mở (`kind` là `issue` hay `purchase`).
class ProcedureMaterialRequestOutcome {
  final List<String> openedCodes;
  final ProcedureInstance? instance;
  final String? errorMessage;

  const ProcedureMaterialRequestOutcome({this.openedCodes = const [], this.instance, this.errorMessage});
  bool get isSuccess => errorMessage == null;
}

/// Một khoá cấu hình module đọc từ `GET /settings`: giá trị và phiên bản (để lưu `expectedVersion`).
class ProcedureSettingEntry {
  final Map<String, dynamic> value;
  final int version;

  const ProcedureSettingEntry({this.value = const {}, this.version = 0});

  factory ProcedureSettingEntry.fromJson(dynamic json) {
    final map = json is Map ? Map<String, dynamic>.from(json) : <String, dynamic>{};
    return ProcedureSettingEntry(
      value: map['value'] is Map ? Map<String, dynamic>.from(map['value'] as Map) : <String, dynamic>{},
      version: (map['version'] as num?)?.toInt() ?? 0,
    );
  }
}

/// API bổ sung của Quy trình trên điện thoại: WBS (tạo / sửa đầu việc), chọn thiết bị, xin vật tư,
/// xuất danh sách, cài đặt. Đường dẫn và thân yêu cầu khớp `procedure-api.ts` của web.
class ProcedureExtrasApi {
  static const String _root = '/api/procedure/v1';

  static String _msg(Object error) {
    if (error is DioException) {
      final data = error.response?.data;
      if (data is Map) {
        final msg = data['message'];
        if (msg is List) return msg.map((e) => e.toString()).join(', ');
        if (msg != null && msg.toString().trim().isNotEmpty) return msg.toString().trim();
      }
      final status = error.response?.statusCode;
      if (status != null) return 'HTTP $status';
    }
    return error.toString();
  }

  static ProcedureActionResult _instanceResult(Response<dynamic> res, String fallback) {
    final code = res.statusCode ?? 0;
    if (code >= 200 && code < 300 && res.data is Map) {
      final raw = Map<String, dynamic>.from(res.data as Map);
      final inner = raw['data'] is Map && raw['id'] == null ? Map<String, dynamic>.from(raw['data'] as Map) : raw;
      return ProcedureActionResult(instance: ProcedureInstance.fromJson(inner));
    }
    final message = res.data is Map ? (res.data as Map)['message'] : null;
    return ProcedureActionResult(errorMessage: message is List ? message.join(', ') : (message?.toString() ?? fallback));
  }

  static final Options _lenient = Options(validateStatus: (s) => s != null && s < 500);

  /// Thiết bị trong danh mục Kho; rỗng khi Kho không đọc được (không chặn màn hình).
  static Future<List<ProcedureAssetOption>> loadAssetCatalog(Dio dio) async {
    try {
      final res = await dio.get('$_root/asset-catalog');
      if (res.statusCode == 200 && res.data is List) {
        return (res.data as List)
            .whereType<Map>()
            .map((e) => ProcedureAssetOption.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.code.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Danh mục vật tư kèm tồn khả dụng; rỗng khi Kho chưa chạy.
  static Future<List<ProcedureMaterialOption>> loadMaterialCatalog(Dio dio) async {
    try {
      final res = await dio.get('$_root/material-catalog');
      if (res.statusCode == 200 && res.data is List) {
        return (res.data as List)
            .whereType<Map>()
            .map((e) => ProcedureMaterialOption.fromJson(Map<String, dynamic>.from(e)))
            .where((e) => e.code.isNotEmpty)
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  /// Vai E chọn thiết bị cho hồ sơ (`POST /instances/:id/asset`); máy chủ nạp luôn đầu việc của thiết bị.
  static Future<ProcedureActionResult> setAsset(Dio dio, {required String instanceId, required String assetCode}) async {
    try {
      final res = await dio.post(
        '$_root/instances/${Uri.encodeComponent(instanceId)}/asset',
        data: {'assetCode': assetCode},
        options: _lenient,
      );
      return _instanceResult(res, 'Không chọn được thiết bị.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _msg(e));
    }
  }

  /// Lưu phân rã (`POST /instances/:id/subtasks`). [items] null là nạp đầu việc từ mẫu thiết bị.
  static Future<ProcedureActionResult> setSubtasks(
    Dio dio, {
    required String instanceId,
    List<Map<String, dynamic>>? items,
    String? executionMode,
  }) async {
    try {
      final res = await dio.post(
        '$_root/instances/${Uri.encodeComponent(instanceId)}/subtasks',
        data: {
          'items': ?items,
          'executionMode': ?executionMode,
        },
        options: _lenient,
      );
      return _instanceResult(res, 'Không lưu được phân rã công việc.');
    } catch (e) {
      return ProcedureActionResult(errorMessage: _msg(e));
    }
  }

  /// Xin vật tư (`POST /instances/:id/material-requests`): máy chủ đọc tồn tươi rồi tự mở đơn mượn/xuất
  /// hay mua sắm. Hoặc theo [subtaskId] (vai E), hoặc theo [materials] của bước (vai khác).
  static Future<ProcedureMaterialRequestOutcome> requestMaterials(
    Dio dio, {
    required String instanceId,
    String? subtaskId,
    List<({String materialCode, double quantity})> materials = const [],
    String? issueDefinitionId,
    String? purchaseDefinitionId,
  }) async {
    try {
      final res = await dio.post(
        '$_root/instances/${Uri.encodeComponent(instanceId)}/material-requests',
        data: {
          if (subtaskId != null && subtaskId.isNotEmpty) 'subtaskId': subtaskId,
          if (materials.isNotEmpty) 'materials': materials.map((m) => {'materialCode': m.materialCode, 'quantity': m.quantity}).toList(),
          if (issueDefinitionId != null && issueDefinitionId.isNotEmpty) 'issueDefinitionId': issueDefinitionId,
          if (purchaseDefinitionId != null && purchaseDefinitionId.isNotEmpty) 'purchaseDefinitionId': purchaseDefinitionId,
        },
        options: _lenient,
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) {
        final data = res.data is Map ? Map<String, dynamic>.from(res.data as Map) : <String, dynamic>{};
        final opened = (data['opened'] is List ? data['opened'] as List : const [])
            .whereType<Map>()
            .map((e) => (e['code'] ?? '').toString())
            .where((c) => c.isNotEmpty)
            .toList();
        final inst = data['instance'] is Map ? ProcedureInstance.fromJson(Map<String, dynamic>.from(data['instance'] as Map)) : null;
        return ProcedureMaterialRequestOutcome(openedCodes: opened, instance: inst);
      }
      final message = res.data is Map ? (res.data as Map)['message'] : null;
      return ProcedureMaterialRequestOutcome(
        errorMessage: message is List ? message.join(', ') : (message?.toString() ?? 'Không tạo được đơn vật tư.'),
      );
    } catch (e) {
      return ProcedureMaterialRequestOutcome(errorMessage: _msg(e));
    }
  }

  /// Dữ liệu xuất danh sách hồ sơ (`POST /instances/export`); máy chủ lọc theo quyền xuất.
  static Future<({List<ProcedureExportRow> rows, String? error})> exportInstances(Dio dio, List<String> instanceIds) async {
    try {
      final res = await dio.post('$_root/instances/export', data: {'instanceIds': instanceIds}, options: _lenient);
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300 && res.data is Map) {
        final data = (res.data as Map)['data'];
        final rows = data is List
            ? data.whereType<Map>().map((e) => ProcedureExportRow.fromJson(Map<String, dynamic>.from(e))).toList()
            : <ProcedureExportRow>[];
        return (rows: rows, error: null);
      }
      final message = res.data is Map ? (res.data as Map)['message'] : null;
      return (rows: const <ProcedureExportRow>[], error: message is List ? message.join(', ') : (message?.toString() ?? 'Không xuất được danh sách hồ sơ.'));
    } catch (e) {
      return (rows: const <ProcedureExportRow>[], error: _msg(e));
    }
  }

  /// Đọc cấu hình module (`GET /settings`): `catalog.group`, `approval.exceptions`.
  static Future<({Map<String, ProcedureSettingEntry> entries, String? error})> loadSettings(Dio dio) async {
    try {
      final res = await dio.get('$_root/settings', options: _lenient);
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300 && res.data is Map) {
        final map = Map<String, dynamic>.from(res.data as Map);
        return (entries: {for (final e in map.entries) e.key: ProcedureSettingEntry.fromJson(e.value)}, error: null);
      }
      final message = res.data is Map ? (res.data as Map)['message'] : null;
      return (entries: const <String, ProcedureSettingEntry>{}, error: message?.toString() ?? 'Không đọc được cài đặt.');
    } catch (e) {
      return (entries: const <String, ProcedureSettingEntry>{}, error: _msg(e));
    }
  }

  /// Lưu một khoá cấu hình (`PUT /settings/:key`) kèm phiên bản đã đọc; lệch phiên bản thì máy chủ trả 409.
  static Future<({ProcedureSettingEntry? entry, String? error})> saveSetting(
    Dio dio, {
    required String key,
    required Map<String, dynamic> value,
    required int expectedVersion,
  }) async {
    try {
      final res = await dio.put(
        '$_root/settings/${Uri.encodeComponent(key)}',
        data: {'value': value, 'expectedVersion': expectedVersion},
        options: _lenient,
      );
      final code = res.statusCode ?? 0;
      if (code >= 200 && code < 300) return (entry: ProcedureSettingEntry.fromJson(res.data), error: null);
      final message = res.data is Map ? (res.data as Map)['message'] : null;
      return (entry: null, error: message is List ? message.join(', ') : (message?.toString() ?? 'Không lưu được cài đặt.'));
    } catch (e) {
      return (entry: null, error: _msg(e));
    }
  }
}
