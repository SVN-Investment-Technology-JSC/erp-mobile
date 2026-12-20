import 'package:flutter/material.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../data/services/hrm_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class HrmEmployeeCustodySection extends StatefulWidget {
  final String employeeId;
  final String employeeName;

  const HrmEmployeeCustodySection({
    super.key,
    required this.employeeId,
    required this.employeeName,
  });

  @override
  State<HrmEmployeeCustodySection> createState() => _HrmEmployeeCustodySectionState();
}

class _HrmEmployeeCustodySectionState extends State<HrmEmployeeCustodySection> {
  final HrmService _service = HrmService();

  List<Map<String, dynamic>> _items = [];
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadCustody();
  }

  Future<void> _loadCustody() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final list = await _service.getEmployeeCustody(widget.employeeId);
      if (mounted) {
        setState(() {
          _items = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Không tải được danh sách vật tư cấp phát: $e';
        });
      }
    }
  }

  Future<void> _revokeAsset(String materialCode, String assetName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Xác nhận thu hồi tài sản', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
        content: Text('Bạn có chắc chắn muốn thu hồi tài sản $materialCode ($assetName) từ nhân viên ${widget.employeeName}?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Hủy')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Thu hồi', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );

    if (confirm != true) return;

    final ok = await _service.revokeEmployeeCustody(widget.employeeId, materialCode);
    if (!mounted) return;

    if (ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã thu hồi tài sản $materialCode thành công.'),
          backgroundColor: WebPalette.success600X059669,
        ),
      );
      _loadCustody();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Thu hồi tài sản thất bại. Vui lòng thử lại.'),
          backgroundColor: WebPalette.danger500,
        ),
      );
    }
  }

  Future<void> _showAssignModal() async {
    final assignable = await _service.getAssignableCustodyAssets();
    if (!mounted) return;

    if (assignable.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Không còn tài sản khả dụng trong kho để cấp phát.'),
          backgroundColor: WebPalette.neutral500,
        ),
      );
      return;
    }

    String? selectedCode = assignable.first['code']?.toString();

    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Cấp phát tài sản cho nhân sự', style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Cấp tài sản công ty cho ${widget.employeeName}:', style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  border: Border.all(color: WebPalette.neutral300),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: selectedCode,
                    isExpanded: true,
                    style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral900),
                    items: assignable.map((a) {
                      final code = a['code']?.toString() ?? '';
                      final name = a['name']?.toString() ?? '';
                      return DropdownMenuItem(
                        value: code,
                        child: Text('$code - $name', overflow: TextOverflow.ellipsis),
                      );
                    }).toList(),
                    onChanged: (val) {
                      if (val != null) setDialogState(() => selectedCode = val);
                    },
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Hủy')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
              onPressed: selectedCode != null ? () => Navigator.pop(ctx, selectedCode) : null,
              child: const Text('Cấp tài sản', style: TextStyle(color: Colors.white)),
            ),
          ],
        ),
      ),
    );

    if (result != null && result.isNotEmpty) {
      final ok = await _service.assignEmployeeCustody(widget.employeeId, result);
      if (!mounted) return;
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã cấp phát tài sản $result cho ${widget.employeeName}'),
            backgroundColor: WebPalette.success600X059669,
          ),
        );
        _loadCustody();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Cấp phát tài sản thất bại.'),
            backgroundColor: WebPalette.danger500,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Vật tư & Tài sản cấp phát',
                          style: TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                        ),
                        if (!_isLoading) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                              color: WebPalette.neutral100,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              '${_items.length}',
                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Tài sản, thiết bị công ty đang bàn giao cho nhân sự chịu trách nhiệm.',
                      style: TextStyle(fontSize: 10, color: WebPalette.neutral500),
                    ),
                  ],
                ),
              ),
              if (HrmCapabilities.instance.can('hrm.custody.manage'))
                ElevatedButton.icon(
                  onPressed: _showAssignModal,
                  icon: const Icon(LucideIcons.plus, size: 14),
                  label: const Text('Cấp tài sản', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    minimumSize: const Size(0, 28),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                    elevation: 0,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 10),

          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(_error!, style: const TextStyle(fontSize: 11.5, color: WebPalette.danger500)),
            )
          else if (_items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: const Center(
                child: Text(
                  'Chưa được cấp phát vật tư, tài sản nào.',
                  style: TextStyle(fontSize: 11.5, fontStyle: FontStyle.italic, color: WebPalette.neutral400),
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _items.length,
              separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
              itemBuilder: (ctx, idx) {
                final item = _items[idx];
                final code = item['code']?.toString() ?? '';
                final name = item['name']?.toString() ?? '';
                final category = item['assetCategory']?.toString() ?? item['category']?.toString() ?? '';
                final serial = item['serialNumber']?.toString() ?? '';
                final assignedAt = item['assignedAt']?.toString() ?? '';

                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(7),
                        decoration: BoxDecoration(
                          color: WebPalette.neutral100Xeff6ff,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Icon(LucideIcons.hardDrive, size: 16, color: WebPalette.info500),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Mã: $code${serial.isNotEmpty ? " • S/N: $serial" : ""}${category.isNotEmpty ? " • $category" : ""}',
                              style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                            ),
                            if (assignedAt.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                'Ngày cấp: ${assignedAt.split("T").first}',
                                style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral400),
                              ),
                            ],
                          ],
                        ),
                      ),
                      if (HrmCapabilities.instance.can('hrm.custody.manage'))
                        IconButton(
                          icon: const Icon(LucideIcons.undo2, size: 18, color: WebPalette.danger500),
                          tooltip: 'Thu hồi',
                          onPressed: () => _revokeAsset(code, name),
                        ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }
}

