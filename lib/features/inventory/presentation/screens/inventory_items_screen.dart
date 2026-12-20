import 'package:flutter/material.dart';
import '../../../../core/theme/colors.dart';
import '../widgets/components/inventory_items_view.dart';
import '../widgets/components/inventory_trade_items_view.dart';
import '../widgets/components/inventory_history_view.dart';
import '../widgets/components/inventory_stocktakes_view.dart';
import '../widgets/tabs/inventory_stock_movement_tab.dart';
import '../serials/inventory_serials_view.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../goods/goods_store.dart';
import '../utils/inventory_scope.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class InventoryItemsScreen extends StatefulWidget {
  final String? initialWarehouseFilter;
  final int initialTabIndex;

  /// Mở tab "Xuất/nhập kho" ở góc nhìn này (`all`/`pending`/`requests`) và mở sẵn chứng từ (link thông báo, web `movementHashTarget`).
  final String? initialMovementView;
  final String? initialDocumentKey;

  /// Mặt hàng mở từ liên kết `#stock/<id mặt hàng>` (thông báo tồn kho dưới ngưỡng, web `focusMaterialId`): mở tab
  /// Nhà kho, tìm sẵn mặt hàng đó và mở chi tiết của nó. Không thấy mặt hàng thì báo một dòng.
  final String? initialMaterialId;

  /// Tab mở đầu: liên kết mặt hàng luôn mở Nhà kho (tab 1) như web `initialStockSubTab`.
  static int resolveInitialTab(int initialTabIndex, String? initialMaterialId) =>
      (initialMaterialId ?? '').trim().isNotEmpty ? 1 : initialTabIndex.clamp(0, 4);

  const InventoryItemsScreen({
    super.key,
    this.initialWarehouseFilter,
    this.initialTabIndex = 0,
    this.initialMovementView,
    this.initialDocumentKey,
    this.initialMaterialId,
  });

  @override
  State<InventoryItemsScreen> createState() => _InventoryItemsScreenState();
}

class _InventoryItemsScreenState extends State<InventoryItemsScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  // Data states
  // Tab Hàng hóa và Nhà kho (đọc thẳng Inventory API như web `loadInventoryWorkspace`).
  final GoodsStore _goods = GoodsStore();

  String? _warehouseFilter;

  @override
  void initState() {
    super.initState();
    _warehouseFilter = widget.initialWarehouseFilter;
    _tabController = TabController(
      length: 6,
      vsync: this,
      initialIndex: InventoryItemsScreen.resolveInitialTab(widget.initialTabIndex, widget.initialMaterialId),
    );

    InventoryScope.instance.ensureCapabilities();
    _loadAllData();
  }

  @override
  void dispose() {
    _goods.dispose();
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadAllData() => _goods.reload();





  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'inventory.goods.screen_title'.tr(),
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'inventory.goods.screen_subtitle'.tr(),
              style: const TextStyle(fontSize: 11, color: AppColors.slate400),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw),
            tooltip: 'inventory.goods.refresh'.tr(),
            onPressed: _loadAllData,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(48),
          child: Container(
            color: Colors.white,
            child: TabBar(
              controller: _tabController,
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: WebPalette.info500,
              unselectedLabelColor: WebPalette.neutral500,
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              indicatorColor: WebPalette.info500,
              indicatorWeight: 3,
              tabs: [
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.package, size: 16),
                      const SizedBox(width: 6),
                      Text('inventory.goods.tab_goods'.tr()),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.warehouse, size: 16),
                      const SizedBox(width: 6),
                      Text('inventory.goods.tab_warehouse'.tr()),
                    ],
                  ),
                ),
                // Web: Hàng hóa - Nhà kho - Xuất/nhập kho - Lịch sử xuất nhập - Lịch sử kiểm đếm.
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.truck, size: 16),
                      const SizedBox(width: 6),
                      Text('inventory.movement.tab'.tr()),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.arrowLeftRight, size: 16),
                      const SizedBox(width: 6),
                      Text('inventory.goods.tab_history'.tr()),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.clipboardCheck, size: 16),
                      const SizedBox(width: 6),
                      Text('inventory.goods.tab_stocktakes'.tr()),
                    ],
                  ),
                ),
                // Tab Serial thêm ở CUỐI để không đổi chỉ số các tab cũ (router thông báo dùng 0..4).
                Tab(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(LucideIcons.qrCode, size: 16),
                      const SizedBox(width: 6),
                      Text('inventory.goods.tab_serials'.tr()),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // Tab 1: Hàng hóa (web TradeItemsPage)
          InventoryTradeItemsView(store: _goods),

          // Tab 2: Nhà kho (web WarehouseStockTab)
          InventoryItemsView(
            store: _goods,
            // Form phiếu tự nạp danh mục qua Inventory API (web `workspace.materials`).
            movementItems: const [],
            initialWarehouseCode: _warehouseFilter,
            focusMaterialId: widget.initialMaterialId,
            onMovementSubmitted: () => _goods.reload(),
            // Web: tạo đợt kiểm kê xong chuyển sang tab con "Lịch sử kiểm đếm".
            onStocktakeCreated: () => _tabController.animateTo(4),
          ),

          // Tab 3: Xuất/nhập kho (Tất cả / Chờ duyệt / Yêu cầu xuất từ đơn bán)
          InventoryStockMovementTab(
            initialView: widget.initialMovementView,
            initialDocumentKey: widget.initialDocumentKey,
            onStockChanged: () => _goods.reload(),
          ),

          // Tab 4: Lịch sử xuất nhập
          // Tab tự nạp sổ cái; onRefresh chỉ làm mới dữ liệu dùng chung sau khi ghi phiếu.
          InventoryHistoryView(
            transactions: const [],
            items: const [],
            warehouses: const [],
            isLoading: false,
            onRefresh: () => _goods.reload(),
          ),

          // Tab 5: Lịch sử kiểm đếm
          // Tab tự nạp danh sách đợt kiểm kê.
          InventoryStocktakesView(
            stocktakes: const [],
            isLoading: false,
            onRefresh: () async {},
          ),

          // Tab 6: Serial toàn kho (web SerialHub)
          InventorySerialsView(store: _goods),
        ],
      ),
    );
  }
}
