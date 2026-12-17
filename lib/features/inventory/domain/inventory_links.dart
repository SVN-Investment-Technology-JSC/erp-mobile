import '../data/goods/goods_models.dart';

/// Đoạn sau `#stock/` đã có nghĩa riêng (tab con của trang Kho hàng và hash cũ `reorder`), web `STOCK_HASH_RESERVED`.
const Set<String> stockHashReserved = {'goods', 'warehouse', 'serials', 'movements', 'history', 'stocktakes', 'reorder'};

/// Id mặt hàng cần mở từ hash `#stock/<id mặt hàng>` (thông báo "Tồn kho dưới ngưỡng", `/inventory/materials/<id>`),
/// như web `stockMaterialHashTarget`. Nhận hash (`#stock/<id>`, `stock/<id>`) hoặc cả đường dẫn có `#`
/// (`/modules/inventory#stock/<id>`). Hash khác (tab con, chứng từ...) trả `null`.
String? stockMaterialHashTarget(String link) {
  final hashIndex = link.indexOf('#');
  final hash = hashIndex < 0 ? link : link.substring(hashIndex + 1);
  final parts = hash.split('/');
  if (parts.length != 2 || parts[0] != 'stock') return null;
  final second = parts[1];
  if (second.isEmpty || stockHashReserved.contains(second)) return null;
  try {
    final value = Uri.decodeComponent(second).trim();
    return value.isEmpty ? null : value;
  } catch (_) {
    return null;
  }
}

/// Mặt hàng mở từ liên kết `#stock/<id>` đã tìm được trong dữ liệu Kho hàng.
class StockMaterialFocus {
  final GoodsMaterial material;

  /// Dòng tồn (một kho) để mở chi tiết tồn khi mặt hàng chỉ có tồn ở đúng một kho. `null` khi mặt hàng có tồn ở
  /// nhiều kho hoặc chưa có dòng tồn nào: khi đó mở chi tiết mặt hàng (tồn theo từng kho), như drawer web.
  final String? stockRowId;

  const StockMaterialFocus(this.material, this.stockRowId);
}

/// Tìm mặt hàng [materialId] trong [ws] (web `WarehouseStockTab.focusMaterialId`): không thấy (đã xoá, chưa tải) trả `null`.
StockMaterialFocus? resolveStockMaterialFocus(GoodsWorkspace ws, String materialId) {
  final id = materialId.trim();
  if (id.isEmpty) return null;
  GoodsMaterial? material;
  for (final m in ws.materials) {
    if (m.id == id) {
      material = m;
      break;
    }
  }
  if (material == null) return null;
  final rows = ws.stock.where((s) => s.materialId == id).toList();
  return StockMaterialFocus(material, rows.length == 1 ? rows.first.id : null);
}
