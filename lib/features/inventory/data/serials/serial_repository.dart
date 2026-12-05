import '../../domain/serials/serial_models.dart';
import '../inventory_api_client.dart';

/// Gọi API serial của Kho — cùng đường dẫn như web `inventory-api.ts`.
class SerialRepository {
  SerialRepository._();
  static final SerialRepository instance = SerialRepository._();

  final InventoryApiClient _api = InventoryApiClient.instance;

  String _enc(String v) => Uri.encodeComponent(v);

  List<Map<String, dynamic>> _list(dynamic data) => data is List
      ? [for (final e in data) if (e is Map) Map<String, dynamic>.from(e)]
      : const [];

  /// `GET /serials`: mọi serial của tenant.
  Future<List<SerialItem>> loadAll() async => _list(await _api.get('/serials')).map(SerialItem.fromJson).toList();

  /// `GET /serials/:serial/history?materialCode=`.
  Future<SerialHistoryData> history(String serial, String materialCode) async {
    final res = await _api.get('/serials/${_enc(serial)}/history', query: {'materialCode': materialCode});
    return SerialHistoryData.fromJson(Map<String, dynamic>.from(res as Map));
  }

  /// `POST /serials`: khai serial (chưa vào sổ kho). Trả `{added,total}`.
  Future<({int added, int total})> register({
    required String materialCode,
    required List<String> serialNumbers,
    String? currentStatus,
    String? locationType,
  }) async {
    final res = await _api.post('/serials', {
      'materialCode': materialCode,
      'serialNumbers': serialNumbers,
      if (currentStatus != null && currentStatus.isNotEmpty) 'currentStatus': currentStatus,
      if (locationType != null && locationType.isNotEmpty) 'locationType': locationType,
    });
    final m = res is Map ? res : const {};
    return (added: (m['added'] as num?)?.toInt() ?? 0, total: (m['total'] as num?)?.toInt() ?? 0);
  }

  /// `PATCH /serials/:materialCode/:serial`.
  Future<void> update(String materialCode, String serialNumber, Map<String, dynamic> patch) =>
      _api.patch('/serials/${_enc(materialCode)}/${_enc(serialNumber)}', patch);

  /// `DELETE /serials/:materialCode/:serial` (chỉ serial chưa phát sinh).
  Future<void> delete(String materialCode, String serialNumber) =>
      _api.delete('/serials/${_enc(materialCode)}/${_enc(serialNumber)}');

  /// `POST /serials/:serial/quality`: đổi chất lượng, bắt buộc có lý do.
  Future<void> changeQuality(String serial, String materialCode, String qualityStatus, String reason) =>
      _api.post('/serials/${_enc(serial)}/quality', {
        'qualityStatus': qualityStatus,
        'reason': reason,
        'materialCode': materialCode,
      });

  /// Tình trạng và vị trí sử dụng cấu hình ở Cài đặt (`catalog.asset`).
  Future<({List<String> statuses, List<String> usageStates})> loadAssetCatalog() async {
    final res = await _api.get('/settings');
    List<String> strings(dynamic v) => v is List ? [for (final e in v) e.toString()] : const [];
    if (res is Map) {
      final entry = res['catalog.asset'];
      final value = entry is Map && entry['value'] is Map ? entry['value'] as Map : const {};
      return (statuses: strings(value['enabledStatuses']), usageStates: strings(value['usageStates']));
    }
    return (statuses: const <String>[], usageStates: const <String>[]);
  }
}
