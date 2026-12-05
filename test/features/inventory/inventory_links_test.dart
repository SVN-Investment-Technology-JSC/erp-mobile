// Port spec web: stock-levels.model `stockMaterialHashTarget` và cách `InventoryScreen`/`WarehouseStockTab` mở mặt hàng
// từ liên kết `#stock/<id>` (thông báo tồn kho dưới ngưỡng).
import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/inventory/data/goods/goods_models.dart';
import 'package:power_quality_analysis/features/inventory/domain/inventory_links.dart';
import 'package:power_quality_analysis/features/inventory/presentation/screens/inventory_items_screen.dart';

GoodsMaterial _material(String id, String code) =>
    GoodsMaterial(id: id, code: code, name: 'Vật tư $code', unit: 'cái', kind: 'goods', isActive: true);

GoodsStockRow _stock(String id, String materialId, String warehouseId, double qty) => GoodsStockRow(
      id: id,
      warehouseId: warehouseId,
      materialId: materialId,
      quantity: qty,
      quantityReserved: 0,
      quantityBlocked: 0,
      available: qty,
    );

void main() {
  group('stockMaterialHashTarget', () {
    test('lấy id mặt hàng từ hash và từ đường dẫn web đầy đủ', () {
      expect(stockMaterialHashTarget('#stock/mat-1'), 'mat-1');
      expect(stockMaterialHashTarget('stock/mat-1'), 'mat-1');
      expect(stockMaterialHashTarget('/modules/inventory#stock/mat-1'), 'mat-1');
      expect(stockMaterialHashTarget('https://erp.vn/modules/inventory#stock/a%20b'), 'a b');
    });

    test('bỏ qua tab con, hash cũ và hash nhiều đoạn', () {
      for (final sub in ['goods', 'warehouse', 'serials', 'movements', 'history', 'stocktakes', 'reorder']) {
        expect(stockMaterialHashTarget('#stock/$sub'), isNull, reason: sub);
      }
      expect(stockMaterialHashTarget('#stock/movements/doc-1'), isNull);
      expect(stockMaterialHashTarget('#stock/warehouse/need-order'), isNull);
      expect(stockMaterialHashTarget('#stock/'), isNull);
      expect(stockMaterialHashTarget('#stock'), isNull);
      expect(stockMaterialHashTarget('#vouchers/doc-1'), isNull);
      expect(stockMaterialHashTarget('#stock/%E0%A4%A'), isNull);
    });
  });

  group('resolveStockMaterialFocus', () {
    final ws = GoodsWorkspace(
      materials: [_material('m1', 'VT-01'), _material('m2', 'VT-02'), _material('m3', 'VT-03')],
      warehouses: const [GoodsWarehouse(id: 'w1', code: 'K1', name: 'Kho 1'), GoodsWarehouse(id: 'w2', code: 'K2', name: 'Kho 2')],
      stock: [_stock('s1', 'm1', 'w1', 5), _stock('s2', 'm2', 'w1', 1), _stock('s3', 'm2', 'w2', 0)],
    );

    test('tồn ở đúng một kho: mở dòng tồn đó', () {
      final focus = resolveStockMaterialFocus(ws, 'm1');
      expect(focus?.material.code, 'VT-01');
      expect(focus?.stockRowId, 's1');
    });

    test('tồn ở nhiều kho hoặc chưa có tồn: mở chi tiết mặt hàng', () {
      expect(resolveStockMaterialFocus(ws, 'm2')?.stockRowId, isNull);
      expect(resolveStockMaterialFocus(ws, 'm2')?.material.code, 'VT-02');
      expect(resolveStockMaterialFocus(ws, 'm3')?.stockRowId, isNull);
    });

    test('mặt hàng lạ hoặc rỗng: không thấy', () {
      expect(resolveStockMaterialFocus(ws, 'khong-co'), isNull);
      expect(resolveStockMaterialFocus(ws, '  '), isNull);
      expect(resolveStockMaterialFocus(GoodsWorkspace.empty, 'm1'), isNull);
    });
  });

  group('InventoryItemsScreen.resolveInitialTab', () {
    test('liên kết mặt hàng luôn mở tab Nhà kho', () {
      expect(InventoryItemsScreen.resolveInitialTab(0, 'm1'), 1);
      expect(InventoryItemsScreen.resolveInitialTab(2, 'm1'), 1);
    });

    test('không có mặt hàng thì giữ tab được yêu cầu (giới hạn 0..4)', () {
      expect(InventoryItemsScreen.resolveInitialTab(2, null), 2);
      expect(InventoryItemsScreen.resolveInitialTab(3, ' '), 3);
      expect(InventoryItemsScreen.resolveInitialTab(9, null), 4);
    });
  });
}
