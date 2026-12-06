// Mô hình serial toàn kho (web `SerialHub`, `SerialLifecycleDrawer`; hợp đồng contracts-inventory).

String? _str(dynamic v) {
  final s = v?.toString();
  return s == null || s.isEmpty ? null : s;
}

/// Một cá thể serial (`GET /serials`).
class SerialItem {
  final String id;
  final String materialId;
  final String? materialCode;
  final String serialNumber;
  final String? internalCode;
  final String currentStatus;
  final String locationType;
  final String? currentWarehouseId;
  final String? currentAssetId;
  final String qualityStatus;

  /// `IN_STOCK`, `ISSUED`, `IN_TRANSIT`, `SCRAPPED`; null là serial mới khai, chưa vào sổ kho.
  final String? stockState;

  const SerialItem({
    required this.id,
    required this.materialId,
    required this.serialNumber,
    required this.currentStatus,
    required this.locationType,
    required this.qualityStatus,
    this.materialCode,
    this.internalCode,
    this.currentWarehouseId,
    this.currentAssetId,
    this.stockState,
  });

  /// Serial đã phát sinh (vào kho hoặc gắn tài sản): không đổi số, không xoá được (web `locked`).
  bool get locked => stockState != null || currentAssetId != null;

  factory SerialItem.fromJson(Map<String, dynamic> j) => SerialItem(
        id: j['id']?.toString() ?? '',
        materialId: j['materialId']?.toString() ?? '',
        materialCode: _str(j['materialCode']),
        serialNumber: j['serialNumber']?.toString() ?? '',
        internalCode: _str(j['internalCode']),
        currentStatus: j['currentStatus']?.toString() ?? '',
        locationType: j['locationType']?.toString() ?? '',
        currentWarehouseId: _str(j['currentWarehouseId']),
        currentAssetId: _str(j['currentAssetId']),
        qualityStatus: _str(j['qualityStatus']) ?? 'PASSED',
        stockState: _str(j['stockState']),
      );
}

/// Một dòng vòng đời của serial.
class SerialMovementRow {
  final String id;
  final String movementType;
  final String? fromWarehouseCode;
  final String? toWarehouseCode;
  final String? documentCode;
  final String qualityStatus;
  final String? previousQualityStatus;
  final String? reason;
  final DateTime? occurredAt;

  const SerialMovementRow({
    required this.id,
    required this.movementType,
    required this.qualityStatus,
    this.fromWarehouseCode,
    this.toWarehouseCode,
    this.documentCode,
    this.previousQualityStatus,
    this.reason,
    this.occurredAt,
  });

  factory SerialMovementRow.fromJson(Map<String, dynamic> j) => SerialMovementRow(
        id: j['id']?.toString() ?? '',
        movementType: j['movementType']?.toString() ?? '',
        fromWarehouseCode: _str(j['fromWarehouseCode']),
        toWarehouseCode: _str(j['toWarehouseCode']),
        documentCode: _str(j['documentCode']),
        qualityStatus: _str(j['qualityStatus']) ?? 'PASSED',
        previousQualityStatus: _str(j['previousQualityStatus']),
        reason: _str(j['reason']),
        occurredAt: DateTime.tryParse(j['occurredAt']?.toString() ?? '')?.toLocal(),
      );
}

/// `GET /serials/:serial/history`.
class SerialHistoryData {
  final String serialNumber;
  final String materialCode;
  final String materialName;
  final String? warehouseCode;
  final String? stockState;
  final String qualityStatus;
  final String? lastIssueCode;
  final DateTime? lastIssueAt;
  final List<SerialMovementRow> movements;

  const SerialHistoryData({
    required this.serialNumber,
    required this.materialCode,
    required this.materialName,
    required this.qualityStatus,
    required this.movements,
    this.warehouseCode,
    this.stockState,
    this.lastIssueCode,
    this.lastIssueAt,
  });

  factory SerialHistoryData.fromJson(Map<String, dynamic> j) {
    final issue = j['lastIssue'] is Map ? Map<String, dynamic>.from(j['lastIssue'] as Map) : null;
    return SerialHistoryData(
      serialNumber: j['serialNumber']?.toString() ?? '',
      materialCode: j['materialCode']?.toString() ?? '',
      materialName: j['materialName']?.toString() ?? '',
      warehouseCode: _str(j['warehouseCode']),
      stockState: _str(j['stockState']),
      qualityStatus: _str(j['qualityStatus']) ?? 'PASSED',
      lastIssueCode: issue == null ? null : _str(issue['documentCode']),
      lastIssueAt: issue == null ? null : DateTime.tryParse(issue['issuedAt']?.toString() ?? '')?.toLocal(),
      movements: [
        for (final m in (j['movements'] as List? ?? const []))
          if (m is Map) SerialMovementRow.fromJson(Map<String, dynamic>.from(m)),
      ],
    );
  }
}

/// Giá trị lọc "Chưa vào kho" (web `NOT_IN_LEDGER`).
const String kSerialNotInLedger = 'NONE';

/// Bỏ dấu và chữ hoa để tìm không phân biệt dấu (web `fold`).
String foldVietnamese(String input) {
  const from = 'àáảãạăằắẳẵặâầấẩẫậèéẻẽẹêềếểễệìíỉĩịòóỏõọôồốổỗộơờớởỡợùúủũụưừứửữựỳýỷỹỵđ';
  const to = 'aaaaaaaaaaaaaaaaaeeeeeeeeeeeiiiiiooooooooooooooooouuuuuuuuuuuyyyyyd';
  final b = StringBuffer();
  for (final r in input.toLowerCase().runes) {
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}

/// Lọc serial theo ô tìm, vật tư và vị trí sổ kho (web `SerialHub.filtered`).
List<SerialItem> filterSerials(
  List<SerialItem> rows, {
  String query = '',
  String materialCode = '',
  String stockState = '',
  Map<String, String> materialNameByCode = const {},
}) {
  final needle = foldVietnamese(query.trim());
  return rows.where((row) {
    if (materialCode.isNotEmpty && row.materialCode != materialCode) return false;
    if (stockState == kSerialNotInLedger) {
      if (row.stockState != null) return false;
    } else if (stockState.isNotEmpty && row.stockState != stockState) {
      return false;
    }
    if (needle.isEmpty) return true;
    final name = materialNameByCode[row.materialCode ?? ''] ?? '';
    return [row.serialNumber, row.materialCode ?? '', name].any((v) => foldVietnamese(v).contains(needle));
  }).toList();
}

/// Tách ô dán serial: xuống dòng, dấu phẩy, chấm phẩy; bỏ trống và trùng (web `parseSerialInput`).
List<String> parseSerialInput(String text) {
  final seen = <String>{};
  final out = <String>[];
  for (final part in text.split(RegExp(r'[\n,;]+'))) {
    final v = part.trim();
    if (v.isNotEmpty && seen.add(v)) out.add(v);
  }
  return out;
}
