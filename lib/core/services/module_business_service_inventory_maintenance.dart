part of 'module_business_service.dart';

extension ModuleBusinessServiceInventoryMaintenance on ModuleBusinessService {
  Future<Map<String, dynamic>?> getInventorySettings() async {
    try {
      final res = await _inventoryGet('/settings');
      if (res is Map<String, dynamic>) return res;
    } catch (_) {}
    return null;
  }

  // Inventory Overview, Workspace & Ledger
  Future<InventoryOverviewData> getInventoryOverview() async {
    try {
      final results = await Future.wait([
        _inventoryGet('/warehouses'),
        _inventoryGet('/materials', queryParameters: {'all': 'true'}),
        _inventoryGet('/assets'),
        _inventoryGet('/transactions', queryParameters: {'limit': 50}),
        _inventoryGet('/items'),
        _inventoryGet('/installations'),
      ]);

      // 1. Warehouses
      List<WarehouseItem> warehouses = [];
      final rawWarehouses = results[0];
      if (rawWarehouses is List) {
        warehouses = rawWarehouses.map((e) => WarehouseItem.fromJson(e as Map<String, dynamic>)).toList();
      } else if (rawWarehouses is Map && rawWarehouses['warehouses'] is List) {
        warehouses = (rawWarehouses['warehouses'] as List)
            .map((e) => WarehouseItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }

      // 2. Materials
      List<MaterialItem> materials = [];
      final rawMaterials = results[1];
      if (rawMaterials is List) {
        materials = rawMaterials.map((e) => MaterialItem.fromJson(e as Map<String, dynamic>)).toList();
      } else if (rawMaterials is Map && rawMaterials['materials'] is List) {
        materials = (rawMaterials['materials'] as List)
            .map((e) => MaterialItem.fromJson(e as Map<String, dynamic>))
            .toList();
      }
      final materialById = {for (final m in materials) m.id: m};
      final materialByCode = {for (final m in materials) m.code: m};

      // 3. Assets
      List<AssetItem> assets = [];
      final rawAssets = results[2];
      if (rawAssets is List) {
        assets = rawAssets.map((e) => AssetItem.fromJson(e as Map<String, dynamic>)).toList();
      } else if (rawAssets is Map && rawAssets['assets'] is List) {
        assets = (rawAssets['assets'] as List).map((e) => AssetItem.fromJson(e as Map<String, dynamic>)).toList();
      }
      final assetById = {for (final a in assets) a.id: a};
      final assetByCode = {for (final a in assets) a.code: a};

      // 4. Installations (Đang sử dụng)
      final Map<String, double> inUseByMaterialCode = {};
      final rawInstallations = results.length > 5 ? results[5] : null;
      final instList = rawInstallations is List
          ? rawInstallations
          : (rawInstallations is Map && rawInstallations['installations'] is List
                ? rawInstallations['installations']
                : null);
      if (instList is List) {
        for (final line in instList) {
          if (line is Map) {
            final mCode = line['materialCode']?.toString() ?? line['material_code']?.toString() ?? '';
            final qty = (line['quantity'] as num?)?.toDouble() ?? 1.0;
            if (mCode.isNotEmpty) {
              inUseByMaterialCode[mCode] = (inUseByMaterialCode[mCode] ?? 0.0) + qty;
            }
          }
        }
      }

      // 5. Per-warehouse stock (Tải song song tất cả các kho)
      final List<StockInventoryRow> allStockRows = [];
      final updatedWarehouses = <WarehouseItem>[];
      final warehouseStockFutures = warehouses.map((wh) async {
        try {
          final stockData = await _inventoryGet('/warehouses/${Uri.encodeComponent(wh.code)}/stock');
          final rawRows = stockData is List
              ? stockData
              : (stockData is Map && stockData['stock'] is List
                    ? stockData['stock']
                    : (stockData is Map && stockData['data'] is List ? stockData['data'] : null));
          if (rawRows is List) {
            final rows = rawRows.map((e) {
              final rowMap = Map<String, dynamic>.from(e as Map);
              rowMap['warehouseCode'] = wh.code;
              final matId = rowMap['materialId']?.toString() ?? rowMap['material_id']?.toString() ?? '';
              if (matId.isNotEmpty) {
                if (materialById.containsKey(matId)) {
                  rowMap['materialCode'] = materialById[matId]?.code;
                } else if (materialByCode.containsKey(matId)) {
                  rowMap['materialCode'] = matId;
                }
              }
              return StockInventoryRow.fromJson(rowMap);
            }).toList();
            final whTotalQty = rows.fold(0.0, (sum, r) => sum + r.quantity);
            return (wh: wh.copyWith(totalItems: whTotalQty, materialCount: rows.length), rows: rows);
          }
        } catch (_) {}
        return (wh: wh, rows: <StockInventoryRow>[]);
      });
      final stockResults = await Future.wait(warehouseStockFutures);
      for (final res in stockResults) {
        updatedWarehouses.add(res.wh);
        allStockRows.addAll(res.rows);
      }

      // Group stock by material code and id
      final Map<String, List<StockInventoryRow>> stockByCode = {};
      final Map<String, List<StockInventoryRow>> stockById = {};
      for (final s in allStockRows) {
        if (s.materialCode != null && s.materialCode!.isNotEmpty) {
          stockByCode.putIfAbsent(s.materialCode!, () => []).add(s);
          stockByCode.putIfAbsent(s.materialCode!.toLowerCase(), () => []).add(s);
        }
        if (s.materialId.isNotEmpty) {
          stockById.putIfAbsent(s.materialId, () => []).add(s);
          stockById.putIfAbsent(s.materialId.toLowerCase(), () => []).add(s);
        }
      }
      final warehouseByCode = {for (final w in updatedWarehouses) w.code: w};

      // 6. Items (Danh mục hợp nhất)
      List<InventoryItem> items = [];
      final rawItems = results[4];
      final itemsList = rawItems is List
          ? rawItems
          : (rawItems is Map && rawItems['items'] is List ? rawItems['items'] : null);
      if (itemsList is List && itemsList.isNotEmpty) {
        items = itemsList
            .map<InventoryItem>((e) => InventoryItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();
      } else if (materials.isNotEmpty) {
        items = materials.map<InventoryItem>((m) {
          return InventoryItem(
            code: m.code,
            name: m.name,
            kind: 'STOCK',
            unit: m.unit,
            category: m.category,
            type: m.type,
            status: m.status,
            usageState: m.usageState,
            isSerialized: m.isSerialized,
            available: m.onHand,
            minStock: m.minStock,
            maxStock: m.maxStock,
            createdAt: m.createdAt,
          );
        }).toList();
      }

      final updatedItems = items.map<InventoryItem>((item) {
        final mat = materialByCode[item.code] ?? materialById[item.code];
        final asset = assetByCode[item.code] ?? assetById[item.code];
        final isSerialized = mat?.isSerialized ?? item.isSerialized;
        final trackingType = isSerialized
            ? 'SERIAL'
            : (mat?.category == 'CONSUMABLE' ? 'LOT' : (item.trackingType ?? 'NONE'));

        final matId = mat?.id ?? '';
        final assetId = asset?.id ?? '';
        final rows =
            stockByCode[item.code] ??
            stockByCode[item.code.toLowerCase()] ??
            (matId.isNotEmpty ? stockById[matId] : null) ??
            (matId.isNotEmpty ? stockById[matId.toLowerCase()] : null) ??
            (assetId.isNotEmpty ? stockById[assetId] : null) ??
            (assetId.isNotEmpty ? stockById[assetId.toLowerCase()] : null) ??
            stockById[item.code] ??
            <StockInventoryRow>[];

        final onHand = rows.fold(0.0, (sum, r) => sum + r.quantity);
        final inUse = inUseByMaterialCode[item.code] ?? (item.isAsset ? 1.0 : 0.0);
        final reserved = rows.fold(0.0, (sum, r) => sum + r.quantityReserved);
        final blocked = rows.fold(0.0, (sum, r) => sum + r.quantityBlocked);
        final avail = rows.isNotEmpty ? rows.fold(0.0, (sum, r) => sum + r.available) : item.available;
        final totalOwned = onHand + inUse;

        final whStocks = <ItemWarehouseStock>[];
        for (final r in rows) {
          final whName = r.warehouseCode != null && warehouseByCode.containsKey(r.warehouseCode)
              ? warehouseByCode[r.warehouseCode]!.name
              : (r.warehouseCode ?? '');
          whStocks.add(
            ItemWarehouseStock(
              warehouseCode: r.warehouseCode ?? '',
              warehouseName: whName,
              quantity: r.quantity,
              available: r.available,
              reserved: r.quantityReserved,
            ),
          );
        }

        return item.copyWith(
          name: (item.name.isNotEmpty) ? item.name : (mat?.name ?? asset?.name ?? ''),
          type: (item.type != null && item.type!.isNotEmpty) ? item.type : (mat?.type ?? asset?.type),
          usageState: (item.usageState != null && item.usageState!.isNotEmpty) ? item.usageState : mat?.usageState,
          status: (item.status != null && item.status!.isNotEmpty) ? item.status : (mat?.status ?? asset?.status),
          category: (item.category != null && item.category!.isNotEmpty) ? item.category : mat?.category,
          unit: item.unit.isNotEmpty ? item.unit : (mat?.unit ?? ''),
          minStock: item.minStock ?? mat?.minStock,
          maxStock: item.maxStock ?? mat?.maxStock,
          isSerialized: isSerialized,
          trackingType: trackingType,
          onHand: onHand,
          inUse: inUse,
          available: avail,
          reserved: reserved,
          blocked: blocked,
          totalOwned: totalOwned,
          warehouseStocks: whStocks,
          createdAt: item.createdAt ?? mat?.createdAt ?? asset?.createdAt,
        );
      }).toList();

      // Sort items: mới nhất lên đầu, cũ nhất xuống dưới (từ trên xuống, mới xuống cũ)
      final itemIndexMap = <InventoryItem, int>{};
      for (int i = 0; i < updatedItems.length; i++) {
        itemIndexMap[updatedItems[i]] = i;
      }
      updatedItems.sort((a, b) {
        if (a.createdAt != null && b.createdAt != null) {
          final cmp = b.createdAt!.compareTo(a.createdAt!);
          if (cmp != 0) return cmp;
        } else if (a.createdAt != null) {
          return -1;
        } else if (b.createdAt != null) {
          return 1;
        }
        final idxA = itemIndexMap[a] ?? 0;
        final idxB = itemIndexMap[b] ?? 0;
        return idxB.compareTo(idxA);
      });

      // Update materials onHand and warehouseName
      final updatedMaterials = materials.map((m) {
        final rows = stockByCode[m.code] ?? stockById[m.id] ?? <StockInventoryRow>[];
        final onHand = rows.fold(0.0, (sum, r) => sum + r.quantity);
        final avail = rows.fold(0.0, (sum, r) => sum + r.available);
        final whName =
            rows.isNotEmpty && rows[0].warehouseCode != null && warehouseByCode.containsKey(rows[0].warehouseCode)
            ? warehouseByCode[rows[0].warehouseCode]!.name
            : m.warehouseName;
        return m.copyWith(onHand: onHand > 0 ? onHand : avail, warehouseName: whName);
      }).toList();

      final matIndexMap = <MaterialItem, int>{};
      for (int i = 0; i < updatedMaterials.length; i++) {
        matIndexMap[updatedMaterials[i]] = i;
      }
      updatedMaterials.sort((a, b) {
        if (a.createdAt != null && b.createdAt != null) {
          final cmp = b.createdAt!.compareTo(a.createdAt!);
          if (cmp != 0) return cmp;
        } else if (a.createdAt != null) {
          return -1;
        } else if (b.createdAt != null) {
          return 1;
        }
        final idxA = matIndexMap[a] ?? 0;
        final idxB = matIndexMap[b] ?? 0;
        return idxB.compareTo(idxA);
      });

      // 6. Transactions
      List<StockTransaction> transactions = [];
      final rawTransactions = results[3];
      final txList = rawTransactions is List
          ? rawTransactions
          : (rawTransactions is Map && rawTransactions['transactions'] is List
                ? rawTransactions['transactions']
                : null);
      if (txList is List) {
        transactions = txList.map((e) {
          final txMap = Map<String, dynamic>.from(e as Map);
          final matId = txMap['materialId']?.toString();
          if (matId != null && materialById.containsKey(matId)) {
            final mat = materialById[matId]!;
            if (txMap['materialCode'] == null || txMap['materialCode'].toString().isEmpty) {
              txMap['materialCode'] = mat.code;
            }
            if (txMap['materialName'] == null || txMap['materialName'].toString().isEmpty) {
              txMap['materialName'] = mat.name;
            }
            if (txMap['unit'] == null || txMap['unit'].toString().isEmpty) {
              txMap['unit'] = mat.unit;
            }
          }
          return StockTransaction.fromJson(txMap);
        }).toList();
      }

      // Calculate total available stock
      final totalAvail = allStockRows.fold(0.0, (sum, r) => sum + r.available);

      return InventoryOverviewData(
        availableStock: totalAvail,
        activeWarehousesCount: updatedWarehouses.length,
        installedAssetsCount: assets.length,
        warehouses: updatedWarehouses,
        recentTransactions: transactions,
        materials: updatedMaterials,
        items: updatedItems,
      );
    } catch (_) {
      return InventoryOverviewData.empty();
    }
  }

  // Inventory Materials & Transactions
  Future<List<MaterialItem>> getInventoryMaterials() async {
    try {
      final data = await _inventoryGet('/materials', queryParameters: {'all': 'true'});
      final rawList = data is List ? data : (data is Map && data['materials'] is List ? data['materials'] : null);
      if (rawList is List && rawList.isNotEmpty) {
        return rawList.map((e) => MaterialItem.fromJson(e as Map<String, dynamic>)).toList();
      }
    } catch (_) {}
    return [];
  }

  Future<Map<String, String>> getUserDirectory() async {
    if (ModuleBusinessService._userDirectoryCache != null && ModuleBusinessService._userDirectoryCache!.isNotEmpty) {
      return ModuleBusinessService._userDirectoryCache!;
    }
    final endpoints = ['/api/workspace/v1/directory', '/workspace/v1/directory'];
    for (final ep in endpoints) {
      try {
        final res = await _dio.get(ep);
        if (res.statusCode == 200 && res.data != null) {
          final data = res.data;
          final people = data is Map ? (data['people'] as List?) : (data is List ? data : null);
          if (people != null) {
            final map = <String, String>{};
            for (final p in people) {
              if (p is Map) {
                final uid = p['userId']?.toString() ?? p['id']?.toString() ?? '';
                final name = p['displayName']?.toString() ?? p['name']?.toString() ?? p['fullName']?.toString() ?? '';
                if (uid.isNotEmpty && name.trim().isNotEmpty) {
                  map[uid] = name.trim();
                }
              }
            }
            if (map.isNotEmpty) {
              ModuleBusinessService._userDirectoryCache = map;
              return map;
            }
          }
        }
      } catch (_) {}
    }
    return ModuleBusinessService._userDirectoryCache ?? {};
  }

  Future<List<StockTransaction>> getInventoryTransactions({int limit = 50}) async {
    try {
      final futures = await Future.wait([
        _inventoryGet('/transactions', queryParameters: {'limit': limit}),
        getInventoryMaterials(),
        getWarehouses(),
        getUserDirectory(),
      ]);

      final data = futures[0];
      final materials = futures[1] as List<MaterialItem>;
      final warehouses = futures[2] as List<WarehouseItem>;
      final userDir = futures[3] as Map<String, String>;

      final matById = {for (final m in materials) m.id: m};
      final matByCode = {for (final m in materials) m.code: m};
      final whById = {for (final w in warehouses) w.id: w};
      final whByCode = {for (final w in warehouses) w.code: w};

      final rawList = data is List
          ? data
          : (data is Map && data['transactions'] is List
                ? data['transactions']
                : (data is Map && data['data'] is List ? data['data'] : null));

      if (rawList is List && rawList.isNotEmpty) {
        return rawList.map((e) {
          final txMap = Map<String, dynamic>.from(e as Map);
          final matId = txMap['materialId']?.toString() ?? txMap['material_id']?.toString() ?? '';
          final mat = (matId.isNotEmpty && matById.containsKey(matId))
              ? matById[matId]
              : ((matId.isNotEmpty && matByCode.containsKey(matId)) ? matByCode[matId] : null);

          if (mat != null) {
            if (txMap['materialCode'] == null || txMap['materialCode'].toString().isEmpty) {
              txMap['materialCode'] = mat.code;
            }
            if (txMap['materialName'] == null || txMap['materialName'].toString().isEmpty) {
              txMap['materialName'] = mat.name;
            }
            if (txMap['unit'] == null || txMap['unit'].toString().isEmpty) {
              txMap['unit'] = mat.unit;
            }
          }

          final whId =
              txMap['warehouseId']?.toString() ??
              txMap['warehouse_id']?.toString() ??
              txMap['warehouseCode']?.toString() ??
              '';
          final wh = (whId.isNotEmpty && whById.containsKey(whId))
              ? whById[whId]
              : ((whId.isNotEmpty && whByCode.containsKey(whId)) ? whByCode[whId] : null);

          if (wh != null) {
            txMap['warehouseCode'] = wh.code;
            txMap['warehouseName'] = wh.name;
          }

          // Counterparty warehouse
          final cpWhId =
              txMap['counterpartyWarehouseId']?.toString() ?? txMap['counterparty_warehouse_id']?.toString() ?? '';
          if (cpWhId.isNotEmpty) {
            final cpWh = whById[cpWhId] ?? whByCode[cpWhId];
            if (cpWh != null) {
              txMap['counterpartyName'] = '${cpWh.name} (${cpWh.code})';
            }
          }

          // User Name mapping from Directory (1:1 with Web useUserLabel)
          final creatorId = txMap['createdBy']?.toString() ?? txMap['created_by']?.toString() ?? '';
          if (creatorId.isNotEmpty) {
            if (userDir.containsKey(creatorId)) {
              txMap['createdByName'] = userDir[creatorId];
            } else if (RegExp(r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}').hasMatch(creatorId)) {
              txMap['createdByName'] = creatorId.substring(0, 8);
            }
          }

          return StockTransaction.fromJson(txMap);
        }).toList();
      }
    } catch (_) {}
    return [];
  }

  // Maintenance Schedules & Incidents
  Future<Map<String, dynamic>?> getMaintenanceWorkspace() async {
    final endpoints = ['/api/maintenance/v1/workspace', '/maintenance/v1/workspace'];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(ep);
        if (response.statusCode == 200 && response.data != null) {
          return response.data is Map<String, dynamic> ? response.data as Map<String, dynamic> : null;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Map<String, dynamic>?> getMaintenanceMatrix() async {
    final endpoints = ['/api/maintenance/v1/matrix', '/maintenance/v1/matrix'];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(ep);
        if (response.statusCode == 200 && response.data != null) {
          return response.data is Map<String, dynamic> ? response.data as Map<String, dynamic> : null;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<List<Map<String, dynamic>>> getMaintenanceOccurrences() async {
    final endpoints = ['/api/maintenance/v1/occurrences', '/maintenance/v1/occurrences'];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(ep);
        if (response.statusCode == 200 && response.data != null) {
          final raw = response.data is List
              ? response.data
              : (response.data is Map && response.data['occurrences'] is List ? response.data['occurrences'] : null);
          if (raw is List) {
            return raw.whereType<Map<String, dynamic>>().toList();
          }
        }
      } catch (_) {}
    }
    return [];
  }

  Future<List<Map<String, dynamic>>> getMaintenanceHistory() async {
    final endpoints = ['/api/maintenance/v1/occurrences/history', '/maintenance/v1/occurrences/history'];
    for (final ep in endpoints) {
      try {
        final response = await _dio.get(ep);
        if (response.statusCode == 200 && response.data != null) {
          final raw = response.data is List
              ? response.data
              : (response.data is Map && response.data['items'] is List
                    ? response.data['items']
                    : (response.data is Map && response.data['history'] is List ? response.data['history'] : null));
          if (raw is List) {
            return raw.whereType<Map<String, dynamic>>().toList();
          }
        }
      } catch (_) {}
    }
    return [];
  }

  Future<List<MaintenanceSchedule>> getMaintenanceSchedules() async {
    try {
      final response = await _dio.get('/maintenance/v1/schedules');
      if (response.statusCode == 200 && response.data != null) {
        final rawList = response.data['schedules'] as List<dynamic>? ?? response.data as List<dynamic>? ?? [];
        if (rawList.isNotEmpty) {
          return rawList.map((e) => MaintenanceSchedule.fromJson(e as Map<String, dynamic>)).toList();
        }
      }
    } catch (_) {}
    return [];
  }

  Future<List<MaintenanceIncident>> getMaintenanceIncidents() async {
    try {
      final response = await _dio.get('/maintenance/v1/occurrences/incidents');
      if (response.statusCode == 200 && response.data != null) {
        final rawList = response.data['incidents'] as List<dynamic>? ?? response.data as List<dynamic>? ?? [];
        if (rawList.isNotEmpty) {
          return rawList.map((e) => MaintenanceIncident.fromJson(e as Map<String, dynamic>)).toList();
        }
      }
    } catch (_) {}
    return [];
  }
}
