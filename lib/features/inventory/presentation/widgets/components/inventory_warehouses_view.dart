import 'package:flutter/material.dart';
import '../../../data/models/inventory_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class InventoryWarehousesView extends StatefulWidget {
  final List<WarehouseItem> warehouses;
  final bool isLoading;
  final Future<void> Function() onRefresh;
  final ValueChanged<WarehouseItem>? onSelectWarehouse;

  const InventoryWarehousesView({
    super.key,
    required this.warehouses,
    required this.isLoading,
    required this.onRefresh,
    this.onSelectWarehouse,
  });

  @override
  State<InventoryWarehousesView> createState() => _InventoryWarehousesViewState();
}

class _InventoryWarehousesViewState extends State<InventoryWarehousesView> {
  String _searchQuery = '';

  List<WarehouseItem> get _filteredWarehouses {
    if (_searchQuery.trim().isEmpty) {
      return widget.warehouses;
    }
    final q = _searchQuery.trim().toLowerCase();
    return widget.warehouses.where((wh) {
      final code = wh.code.toLowerCase();
      final name = wh.name.toLowerCase();
      final loc = (wh.location ?? '').toLowerCase();
      return code.contains(q) || name.contains(q) || loc.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    if (widget.isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    final filtered = _filteredWarehouses;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
          child: _buildSearchBar(),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefresh,
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top Metric Summary Card
                  _buildSummaryCard(),
                  const SizedBox(height: 14),

                  // List of Warehouses
                  if (filtered.isEmpty)
                    _buildEmptyState()
                  else
                    ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 12),
                      itemBuilder: (context, index) {
                        return _buildWarehouseCard(filtered[index]);
                      },
                    ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSummaryCard() {
    final activeCount = widget.warehouses.where((w) => w.isActive).length;
    double totalStock = 0;
    int totalMaterials = 0;
    for (final w in widget.warehouses) {
      totalStock += w.totalItems;
      totalMaterials += w.materialCount;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Mạng lưới Nhà kho Vật lý',
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: WebPalette.neutral900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: WebPalette.neutral100Xeff6ff,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.info200Xbfdbfe),
                ),
                child: Text(
                  '$activeCount/${widget.warehouses.length} hoạt động',
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: WebPalette.info500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: _buildMiniKpi(
                  label: 'Tổng tồn tất cả kho',
                  value: _formatNumber(totalStock),
                  color: WebPalette.info700X0284c7,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _buildMiniKpi(
                  label: 'Tổng loại vật tư',
                  value: '$totalMaterials mặt hàng',
                  color: WebPalette.success600X059669,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMiniKpi({
    required String label,
    required String value,
    required Color color,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              color: WebPalette.neutral500,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        onChanged: (val) => setState(() => _searchQuery = val),
        decoration: InputDecoration(
          hintText: 'Tìm theo mã, tên hoặc vị trí kho...',
          hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
          prefixIcon: const Icon(LucideIcons.search, size: 20, color: WebPalette.neutral400),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(LucideIcons.x, size: 18, color: WebPalette.neutral400),
                  onPressed: () => setState(() => _searchQuery = ''),
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
    );
  }

  Widget _buildWarehouseCard(WarehouseItem wh) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Code Badge + Status
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100Xeff6ff,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(color: WebPalette.info200Xbfdbfe),
                    ),
                    child: Text(
                      wh.code,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: WebPalette.info600X1d4ed8,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: WebPalette.neutral100,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      wh.type == 'PHYSICAL' ? 'Kho vật lý' : wh.type,
                      style: const TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: WebPalette.neutral600,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: wh.isActive ? WebPalette.success50Xecfdf5 : WebPalette.danger50Xfef2f2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: wh.isActive ? WebPalette.success200Xa7f3d0 : WebPalette.danger100Xfecaca,
                  ),
                ),
                child: Text(
                  wh.isActive ? 'Đang dùng' : 'Ngưng',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: wh.isActive ? WebPalette.success600X059669 : WebPalette.danger500,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),

          // Name
          Text(
            wh.name,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: WebPalette.neutral900,
              letterSpacing: -0.2,
            ),
          ),

          // Location (if present)
          if (wh.location != null && wh.location!.trim().isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(LucideIcons.mapPin, size: 14, color: WebPalette.neutral500),
                const SizedBox(width: 4),
                Expanded(
                  child: Text(
                    wh.location!,
                    style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 14),

          // Divider
          const Divider(height: 1, color: WebPalette.neutral100),
          const SizedBox(height: 12),

          // Two metrics: Total Items & Material Types
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Tổng lượng tồn',
                      style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _formatNumber(wh.totalItems),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Số loại vật tư',
                      style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${wh.materialCount} mặt hàng',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Action Button: View Stock in this Warehouse
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () => widget.onSelectWarehouse?.call(wh),
              icon: const Icon(LucideIcons.package, size: 16),
              label: const Text('Xem hàng hóa trong kho này'),
              style: OutlinedButton.styleFrom(
                foregroundColor: WebPalette.info500,
                side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                padding: const EdgeInsets.symmetric(vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 36),
        child: Column(
          children: [
            const Icon(LucideIcons.warehouse, size: 48, color: WebPalette.neutral400),
            const SizedBox(height: 12),
            const Text(
              'Không tìm thấy nhà kho nào phù hợp.',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: WebPalette.neutral600,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _searchQuery.isNotEmpty
                  ? 'Thử thay đổi từ khóa tìm kiếm.'
                  : 'Chưa có thông tin kho lưu trữ trên hệ thống.',
              style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
            ),
          ],
        ),
      ),
    );
  }

  String _formatNumber(num val) {
    final parts = val.toString().split('.');
    final intPart = parts[0];
    final regExp = RegExp(r'\B(?=(\d{3})+(?!\d))');
    final formatted = intPart.replaceAllMapped(regExp, (Match m) => '.');
    if (parts.length > 1 && parts[1] != '0' && parts[1] != '00') {
      return '$formatted,${parts[1]}';
    }
    return formatted;
  }
}

