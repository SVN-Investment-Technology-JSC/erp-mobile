/// Vật tư của bước quy trình và kết quả kiểm tồn (khớp `ProcedureStepMaterial`,
/// `ProcedureStepMaterialCheck` của contracts procedure-engine).
class ProcedureStepMaterial {
  final String materialCode;
  final double quantity;
  final String? materialName;
  final String? unit;

  const ProcedureStepMaterial({
    required this.materialCode,
    required this.quantity,
    this.materialName,
    this.unit,
  });

  String get displayName => (materialName ?? '').trim().isNotEmpty ? materialName!.trim() : materialCode;

  factory ProcedureStepMaterial.fromJson(Map<String, dynamic> json) {
    return ProcedureStepMaterial(
      materialCode: json['materialCode']?.toString() ?? '',
      quantity: _number(json['quantity']),
      materialName: json['materialName']?.toString(),
      unit: json['unit']?.toString(),
    );
  }

  static List<ProcedureStepMaterial> listFrom(dynamic raw) {
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => ProcedureStepMaterial.fromJson(Map<String, dynamic>.from(item)))
        .where((item) => item.materialCode.isNotEmpty)
        .toList();
  }
}

class ProcedureStepMaterialCheckLine {
  final String materialCode;
  final double required;
  final double available;
  final double short;

  const ProcedureStepMaterialCheckLine({
    required this.materialCode,
    this.required = 0,
    this.available = 0,
    this.short = 0,
  });

  factory ProcedureStepMaterialCheckLine.fromJson(Map<String, dynamic> json) {
    return ProcedureStepMaterialCheckLine(
      materialCode: json['materialCode']?.toString() ?? '',
      required: _number(json['required']),
      available: _number(json['available']),
      short: _number(json['short']),
    );
  }
}

class ProcedureStepMaterialCheck {
  /// `ok` | `short`
  final String state;
  final String? checkedAt;
  final List<ProcedureStepMaterialCheckLine> lines;

  const ProcedureStepMaterialCheck({required this.state, this.checkedAt, this.lines = const []});

  bool get isShort => state == 'short';

  ProcedureStepMaterialCheckLine? lineFor(String materialCode) {
    for (final line in lines) {
      if (line.materialCode == materialCode) return line;
    }
    return null;
  }

  static ProcedureStepMaterialCheck? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final rawLines = raw['lines'] is List ? raw['lines'] as List : const [];
    return ProcedureStepMaterialCheck(
      state: raw['state']?.toString() ?? 'ok',
      checkedAt: raw['checkedAt']?.toString(),
      lines: rawLines
          .whereType<Map>()
          .map((item) => ProcedureStepMaterialCheckLine.fromJson(Map<String, dynamic>.from(item)))
          .toList(),
    );
  }
}

double _number(dynamic value) {
  if (value is num) return value.toDouble();
  return double.tryParse(value?.toString() ?? '') ?? 0;
}

/// Số lượng gọn: bỏ phần thập phân khi là số nguyên (2.0 -> "2").
String formatProcedureQuantity(double value) {
  if (value == value.roundToDouble()) return value.toInt().toString();
  return value.toString();
}

/// Đơn vật tư đã mở từ một hồ sơ (`ProcedureMaterialOrder`): `kind` là `issue` (mượn/xuất kho) hay `purchase`.
class ProcedureMaterialOrder {
  final String code;
  final String kind;
  final String createdAt;
  final List<ProcedureStepMaterial> lines;

  const ProcedureMaterialOrder({
    required this.code,
    this.kind = 'issue',
    this.createdAt = '',
    this.lines = const [],
  });

  factory ProcedureMaterialOrder.fromJson(Map<String, dynamic> json) {
    return ProcedureMaterialOrder(
      code: json['code']?.toString() ?? '',
      kind: json['kind']?.toString() == 'purchase' ? 'purchase' : 'issue',
      createdAt: json['createdAt']?.toString() ?? '',
      lines: ProcedureStepMaterial.listFrom(json['lines']),
    );
  }

  static List<ProcedureMaterialOrder> listFrom(dynamic raw) {
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => ProcedureMaterialOrder.fromJson(Map<String, dynamic>.from(e))).toList();
  }
}
