part of 'module_business_service.dart';

extension ModuleBusinessServiceStockDocuments on ModuleBusinessService {
  // --- Chứng từ kho (Stock Documents - T1-28 / T1-29 / T1-31) ---
  Future<List<StockDocumentItem>> getStockDocuments({
    String? docType,
    String? docTypes,
    String? status,
    String? warehouseCode,
    String? sourceType,
    String? fromDate,
    String? toDate,
    int limit = 50,
    int offset = 0,
  }) async {
    try {
      final Map<String, dynamic> query = {'limit': limit, 'offset': offset};
      if (docType != null && docType.isNotEmpty) query['docType'] = docType;
      if (docTypes != null && docTypes.isNotEmpty) query['docTypes'] = docTypes;
      if (status != null && status.isNotEmpty) query['status'] = status;
      if (warehouseCode != null && warehouseCode.isNotEmpty) query['warehouseCode'] = warehouseCode;
      if (sourceType != null && sourceType.isNotEmpty) query['sourceType'] = sourceType;
      if (fromDate != null && fromDate.isNotEmpty) query['fromDate'] = fromDate;
      if (toDate != null && toDate.isNotEmpty) query['toDate'] = toDate;

      final res = await _inventoryGet('/stock-documents', queryParameters: query);
      final list = res is List
          ? res
          : (res is Map && res['items'] is List
                ? res['items']
                : (res is Map && res['data'] is List ? res['data'] : null));
      if (list is List) {
        return list
            .map<StockDocumentItem>((e) => StockDocumentItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      }
    } catch (_) {}
    return [];
  }

  Future<StockDocumentItem?> getStockDocumentDetail(String id) async {
    try {
      final res = await _inventoryGet('/stock-documents/${Uri.encodeComponent(id)}');
      if (res is Map<String, dynamic>) {
        return StockDocumentItem.fromJson(res);
      }
    } catch (_) {}
    return null;
  }

  Future<bool> approveStockDocument(String id) async {
    try {
      final res = await _inventoryPost('/stock-documents/${Uri.encodeComponent(id)}/approve');
      return res != null;
    } catch (_) {
      return false;
    }
  }

  Future<bool> rejectStockDocument(String id, {String? reason}) async {
    try {
      final res = await _inventoryPost(
        '/stock-documents/${Uri.encodeComponent(id)}/reject',
        data: reason != null ? {'reason': reason} : null,
      );
      return res != null;
    } catch (_) {
      return false;
    }
  }

  Future<bool> postStockDocument(String id) async {
    try {
      final res = await _inventoryPost('/stock-documents/${Uri.encodeComponent(id)}/post');
      return res != null;
    } catch (_) {
      return false;
    }
  }

  Future<bool> reverseStockDocument(String id, {String? reason}) async {
    try {
      final res = await _inventoryPost(
        '/stock-documents/${Uri.encodeComponent(id)}/reverse',
        data: reason != null ? {'reason': reason} : null,
      );
      return res != null;
    } catch (_) {
      try {
        final res2 = await _inventoryPost(
          '/stock-documents/${Uri.encodeComponent(id)}/reversal',
          data: reason != null ? {'reason': reason} : null,
        );
        return res2 != null;
      } catch (_) {
        return false;
      }
    }
  }

  Future<bool> cancelStockDocument(String id) async {
    try {
      final res = await _inventoryPost('/stock-documents/${Uri.encodeComponent(id)}/cancel');
      return res != null;
    } catch (_) {
      return false;
    }
  }

  Future<bool> submitStockDocument(String id) async {
    try {
      final res = await _inventoryPost('/stock-documents/${Uri.encodeComponent(id)}/submit');
      return res != null;
    } catch (_) {
      return false;
    }
  }

  Future<StockDocumentItem?> updateStockDocument(
    String id, {
    String? warehouseCode,
    String? targetWarehouseCode,
    String? documentDate,
    String? note,
    List<Map<String, dynamic>>? lines,
  }) async {
    try {
      final payload = {
        'warehouseCode': ?warehouseCode,
        'targetWarehouseCode': ?targetWarehouseCode,
        'documentDate': ?documentDate,
        'note': ?note,
        'lines': ?lines,
      };
      final res = await _inventoryPatch('/stock-documents/${Uri.encodeComponent(id)}', data: payload);
      if (res is Map<String, dynamic>) {
        return StockDocumentItem.fromJson(res);
      }
    } catch (_) {}
    return null;
  }

  Future<StockDocumentItem?> createStockDocument({
    required String docType,
    required String warehouseCode,
    String? targetWarehouseCode,
    required String documentDate,
    String? sourceType,
    String? note,
    bool postImmediately = false,
    required List<Map<String, dynamic>> lines,
  }) async {
    try {
      final payload = {
        'docType': docType,
        'warehouseCode': warehouseCode,
        if (targetWarehouseCode != null && targetWarehouseCode.isNotEmpty) 'targetWarehouseCode': targetWarehouseCode,
        'documentDate': documentDate,
        if (sourceType != null && sourceType.isNotEmpty) 'sourceType': sourceType,
        if (note != null && note.isNotEmpty) 'note': note,
        'lines': lines,
      };
      final res = await _inventoryPost('/stock-documents', data: payload);
      if (res is Map<String, dynamic>) {
        final doc = StockDocumentItem.fromJson(res);
        if (postImmediately && doc.status != 'POSTED') {
          await postStockDocument(doc.id);
        }
        return doc;
      }
    } catch (_) {}
    return null;
  }
}
