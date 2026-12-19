import 'package:flutter/material.dart';
import '../../data/models/inventory_models.dart';
import '../../../../core/services/module_business_service.dart';
import '../../../../core/theme/colors.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class InventorySettingsScreen extends StatefulWidget {
  const InventorySettingsScreen({super.key});

  @override
  State<InventorySettingsScreen> createState() => _InventorySettingsScreenState();
}

class _InventorySettingsScreenState extends State<InventorySettingsScreen> {
  final ModuleBusinessService _service = ModuleBusinessService();
  InventoryOverviewData _overview = InventoryOverviewData.empty();
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    final data = await _service.getInventoryOverview();
    if (mounted) {
      setState(() {
        _overview = data;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.slate50,
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        title: const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Cài đặt Kho & Vật tư',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'Cấu hình danh mục kho, phân quyền & tham số',
              style: TextStyle(fontSize: 11, color: AppColors.slate400),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw),
            tooltip: 'Làm mới',
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadData,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Text(
                                'Danh sách Kho lưu trữ',
                                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                              Text(
                                '${_overview.warehouses.length} kho',
                                style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ..._overview.warehouses.map((wh) => Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: WebPalette.neutral50,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: WebPalette.neutral200),
                            ),
                            child: Row(
                              children: [
                                const Icon(LucideIcons.warehouse, size: 20, color: WebPalette.info500),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(wh.name, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
                                      Text('Mã: ${wh.code} • Loại: ${wh.type}', style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                  decoration: BoxDecoration(
                                    color: wh.isActive ? WebPalette.success50Xdcfce7 : WebPalette.neutral100,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    wh.isActive ? 'Hoạt động' : 'Đóng',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: wh.isActive ? WebPalette.success600X15803d : WebPalette.neutral500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          )),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }
}

