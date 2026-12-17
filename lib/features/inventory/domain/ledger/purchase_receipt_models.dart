// Nhập mua theo hồ sơ mua của Quy trình (web contracts-inventory `PurchaseReceiptOrder`, `ReceivePurchaseRequest`).

import 'ledger_models.dart' show asMapList;

String _s(dynamic v) => v == null ? '' : v.toString();
double _n(dynamic v) => v is num ? v.toDouble() : (v is String ? double.tryParse(v) ?? 0 : 0);

class PurchaseReceiptLine {
  final String materialCode;
  final String? materialName;
  final String? unit;
  final double ordered;
  final double received;
  final double remaining;

  const PurchaseReceiptLine({
    required this.materialCode,
    this.materialName,
    this.unit,
    required this.ordered,
    required this.received,
    required this.remaining,
  });

  factory PurchaseReceiptLine.fromJson(Map<String, dynamic> j) => PurchaseReceiptLine(
        materialCode: _s(j['materialCode']),
        materialName: j['materialName'] == null ? null : _s(j['materialName']),
        unit: j['unit'] == null ? null : _s(j['unit']),
        ordered: _n(j['ordered']),
        received: _n(j['received']),
        remaining: _n(j['remaining']),
      );
}

/// Hồ sơ mua của Quy trình chờ Kho nhập (`GET /purchase-receipts`).
class PurchaseReceiptOrder {
  final String orderCode;
  final String instanceId;
  final String title;
  final String procedureStatus;

  /// Đã qua phê duyệt (hoàn thành, hoặc đủ người duyệt dù còn bước chi tiền): mới nhập được.
  final bool approvalsComplete;
  final String createdAt;
  final String parentCode;

  /// OPEN | PARTIAL | RECEIVED.
  final String status;
  final List<PurchaseReceiptLine> lines;
  final List<String> documentCodes;

  const PurchaseReceiptOrder({
    required this.orderCode,
    required this.instanceId,
    required this.title,
    required this.procedureStatus,
    required this.approvalsComplete,
    required this.createdAt,
    required this.parentCode,
    required this.status,
    required this.lines,
    required this.documentCodes,
  });

  factory PurchaseReceiptOrder.fromJson(Map<String, dynamic> j) => PurchaseReceiptOrder(
        orderCode: _s(j['orderCode']),
        instanceId: _s(j['instanceId']),
        title: _s(j['title']),
        procedureStatus: _s(j['procedureStatus']),
        approvalsComplete: j['approvalsComplete'] == true,
        createdAt: _s(j['createdAt']),
        parentCode: _s(j['parentCode']),
        status: _s(j['status']).isEmpty ? 'OPEN' : _s(j['status']),
        lines: asMapList(j['lines']).map(PurchaseReceiptLine.fromJson).toList(),
        documentCodes: asMapList(j['documents']).map((d) => _s(d['code'])).where((c) => c.isNotEmpty).toList(),
      );

  double get orderedTotal => lines.fold(0, (sum, l) => sum + l.ordered);
  double get receivedTotal => lines.fold(0, (sum, l) => sum + l.received);
}

/// Một dòng đang nhập trên sheet: số lượng mặc định = số còn phải nhập.
class PurchaseReceiveDraftLine {
  final String materialCode;
  final String materialName;
  final String unit;
  final double remaining;

  /// `NONE` | `SERIAL` | `LOT`.
  final String trackingMode;
  double quantity;
  double unitCost;
  String serialText;
  String lotNo;
  String expiresOn;

  PurchaseReceiveDraftLine({
    required this.materialCode,
    required this.materialName,
    required this.unit,
    required this.remaining,
    required this.trackingMode,
    required this.quantity,
    this.unitCost = 0,
    this.serialText = '',
    this.lotNo = '',
    this.expiresOn = '',
  });

  List<String> get serials =>
      serialText.split(RegExp(r'[,;\n]')).map((s) => s.trim()).where((s) => s.isNotEmpty).toList();

  bool get over => quantity > remaining + 1e-9;
  bool get serialsMissing => trackingMode == 'SERIAL' && quantity > 0 && serials.length != quantity;
  bool get lotMissing => trackingMode == 'LOT' && quantity > 0 && lotNo.trim().isEmpty;
  bool get invalid => quantity > 0 && (over || serialsMissing || lotMissing);

  Map<String, dynamic> toJson() => {
        'materialCode': materialCode,
        'quantity': quantity,
        'unitCost': unitCost,
        if (trackingMode == 'SERIAL' && serials.isNotEmpty) 'serials': serials,
        if (trackingMode == 'LOT' && lotNo.trim().isNotEmpty)
          'lot': {'lotNo': lotNo.trim().toUpperCase(), if (expiresOn.isNotEmpty) 'expiresOn': expiresOn},
      };
}

/// Thân `POST /purchase-receipts/:mã/receive` (web `ReceivePurchaseRequest`): bỏ dòng số lượng 0.
Map<String, dynamic> buildReceivePurchaseBody({
  required PurchaseReceiptOrder order,
  required String receiptKey,
  required String warehouseCode,
  required String documentDate,
  required String supplierName,
  required String invoiceNumber,
  required String note,
  required List<PurchaseReceiveDraftLine> lines,
}) =>
    {
      'instanceId': order.instanceId,
      'receiptKey': receiptKey,
      'warehouseCode': warehouseCode,
      if (documentDate.isNotEmpty) 'documentDate': documentDate,
      'supplierName': supplierName.trim(),
      if (invoiceNumber.trim().isNotEmpty) 'invoiceNumber': invoiceNumber.trim(),
      if (note.trim().isNotEmpty) 'note': note.trim(),
      'lines': [for (final l in lines) if (l.quantity > 0) l.toJson()],
    };
