import 'package:flutter/material.dart';
import '../../../data/models/hrm_leave_balance_models.dart';
import '../../../../hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn hình/Tab Phân loại làm thêm quỹ nghỉ bù (đồng bộ 1:1 với Web OvertimeClassifyPanel)
class CompOffClassifyView extends StatefulWidget {
  final HrmService hrmService;

  const CompOffClassifyView({
    super.key,
    required this.hrmService,
  });

  @override
  State<CompOffClassifyView> createState() => _CompOffClassifyViewState();
}

class _CompOffClassifyViewState extends State<CompOffClassifyView> {
  late String _month;
  List<HrmOvertimeMonthSummary> _rows = [];
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    _loadData();
  }

  void _shiftMonth(int delta) {
    final parts = _month.split('-');
    if (parts.length != 2) return;
    final y = int.tryParse(parts[0]) ?? DateTime.now().year;
    final m = int.tryParse(parts[1]) ?? DateTime.now().month;
    final shifted = DateTime(y, m + delta);
    setState(() {
      _month = '${shifted.year}-${shifted.month.toString().padLeft(2, '0')}';
    });
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });
    try {
      final list = await widget.hrmService.getOvertimeMonthSummary(_month);
      if (mounted) {
        setState(() {
          _rows = list;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không tải được dữ liệu làm thêm: $e';
          _isLoading = false;
        });
      }
    }
  }

  String _formatNumber(double val) {
    if (val == val.roundToDouble()) {
      return val.toInt().toString();
    }
    return val.toStringAsFixed(1);
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadData,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // Month Stepper
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                IconButton(
                  icon: const Icon(LucideIcons.chevronLeft, size: 22),
                  onPressed: () => _shiftMonth(-1),
                ),
                Text(
                  'Tháng $_month',
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.chevronRight, size: 22),
                  onPressed: () => _shiftMonth(1),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          // Summary header
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Tổng hợp làm thêm (${_rows.length} nhân viên)',
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold, color: WebPalette.neutral700),
              ),
            ],
          ),
          const SizedBox(height: 10),

          if (_isLoading)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_errorMessage != null)
            Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(_errorMessage!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
              ),
            )
          else if (_rows.isEmpty)
            Container(
              padding: const EdgeInsets.all(32),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: const Column(
                children: [
                  Icon(LucideIcons.moon, size: 36, color: WebPalette.neutral400),
                  SizedBox(height: 8),
                  Text(
                    'Chưa có dữ liệu làm thêm của tháng.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                  ),
                ],
              ),
            )
          else
            ..._rows.map(
              (r) => Container(
                margin: const EdgeInsets.only(bottom: 10),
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
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                r.employeeName ?? r.employeeId,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                              ),
                              if (r.employeeCode != null)
                                Text(
                                  r.employeeCode!,
                                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral100Xeff6ff,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            '${r.blockCount} ca làm thêm',
                            style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: WebPalette.info600X1d4ed8),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Metrics 2x3 grid
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral50,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              Expanded(child: _buildMetricItem('Làm thêm thực tế', '${_formatNumber(r.actualOtHours)}h')),
                              Expanded(child: _buildMetricItem('Tính lương', '${_formatNumber(r.countedOtHours)}h')),
                              Expanded(child: _buildMetricItem('Ca đêm', '${_formatNumber(r.nightHours)}h')),
                            ],
                          ),
                          const Divider(height: 12, color: WebPalette.neutral200),
                          Row(
                            children: [
                              Expanded(child: _buildMetricItem('Giờ dư', '${_formatNumber(r.excessOtHours)}h')),
                              Expanded(child: _buildMetricItem('Nghỉ bù đề xuất', '${_formatNumber(r.compDays)} ngày', isHighlight: true)),
                              Expanded(child: _buildMetricItem('Nghỉ sau đêm', '${_formatNumber(r.nightRestDays)} ngày')),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildMetricItem(String label, String value, {bool isHighlight = false}) {
    return Column(
      children: [
        Text(label, style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500)),
        const SizedBox(height: 2),
        Text(
          value,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: isHighlight ? WebPalette.info600X1d4ed8 : WebPalette.neutral900,
          ),
        ),
      ],
    );
  }
}
