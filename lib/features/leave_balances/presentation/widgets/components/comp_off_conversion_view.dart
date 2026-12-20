import 'package:flutter/material.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../data/models/hrm_leave_balance_models.dart';
import '../../../../hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Màn hình/Tab Chuyển đổi tháng quỹ nghỉ bù (đồng bộ 1:1 với Web CompOffConversionPanel)
class CompOffConversionView extends StatefulWidget {
  final HrmService hrmService;
  final VoidCallback onDataChanged;

  const CompOffConversionView({
    super.key,
    required this.hrmService,
    required this.onDataChanged,
  });

  @override
  State<CompOffConversionView> createState() => _CompOffConversionViewState();
}

class _CompOffConversionViewState extends State<CompOffConversionView> {
  late String _month;
  HrmCompOffConversionPreview? _preview;
  bool _isLoading = true;
  String? _errorMessage;
  final Set<String> _selectedEmpIds = {};
  bool _isConverting = false;

  @override
  void initState() {
    super.initState();
    // Default to previous month matching Web: shiftMonth(currentMonthKey(), -1)
    final now = DateTime.now();
    final prevMonth = DateTime(now.year, now.month - 1);
    _month = '${prevMonth.year}-${prevMonth.month.toString().padLeft(2, '0')}';
    _loadPreview();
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
    _loadPreview();
  }

  Future<void> _loadPreview() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _selectedEmpIds.clear();
    });
    try {
      final res = await widget.hrmService.getCompOffConversionPreview(_month);
      if (mounted) {
        setState(() {
          _preview = res;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Không tải được dữ liệu chuyển đổi: $e';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _convertSelected() async {
    if (_preview == null || _selectedEmpIds.isEmpty || _isConverting) return;

    setState(() => _isConverting = true);
    final payloadRows = _selectedEmpIds.map((id) => {'employeeId': id}).toList();

    try {
      final res = await widget.hrmService.confirmCompOffConversion(
        month: _month,
        rows: payloadRows,
      );

      if (!mounted) return;
      setState(() => _isConverting = false);

      if (res != null) {
        final created = res['created'] ?? _selectedEmpIds.length;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Đã chuyển đổi thành công cho $created nhân viên.'),
            backgroundColor: WebPalette.success500X10b981,
          ),
        );
        _loadPreview();
        widget.onDataChanged();
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Không chuyển đổi được. Vui lòng kiểm tra lại.'),
            backgroundColor: WebPalette.danger400Xef4444,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isConverting = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Lỗi chuyển đổi: $e'),
            backgroundColor: WebPalette.danger400Xef4444,
          ),
        );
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
    final rows = _preview?.rows ?? [];
    final convertible = rows.where((r) => r.isConvertible).toList();
    final canConfirm = (_preview?.locked == true) &&
        (_preview?.enabled == true) &&
        HrmCapabilities.instance.can('hrm.comp_off.convert');
    final allSelected = convertible.isNotEmpty && convertible.every((r) => _selectedEmpIds.contains(r.employeeId));

    return RefreshIndicator(
      onRefresh: _loadPreview,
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
          const SizedBox(height: 10),

          // Warnings if any
          if (_preview != null && !_preview!.enabled)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: WebPalette.primary100Xfef3c7,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.primary300Xfde68a),
              ),
              child: const Row(
                children: [
                  Icon(LucideIcons.triangleAlert, size: 18, color: WebPalette.warning600Xd97706),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Quy tắc làm thêm và nghỉ bù chưa được bật cho tháng này nên không có giờ dư để chuyển đổi.',
                      style: TextStyle(fontSize: 11.5, color: WebPalette.warning800X92400e),
                    ),
                  ),
                ],
              ),
            ),

          if (_preview != null && _preview!.enabled && !_preview!.locked)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: WebPalette.neutral100Xeff6ff,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.info200Xbfdbfe),
              ),
              child: const Row(
                children: [
                  Icon(LucideIcons.lockKeyhole, size: 18, color: WebPalette.info500),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Tháng này chưa chốt công. Số liệu dưới đây chỉ để xem; chuyển đổi sau khi chốt công.',
                      style: TextStyle(fontSize: 11.5, color: WebPalette.info700X1e40af),
                    ),
                  ),
                ],
              ),
            ),

          // Action Toolbar: Select all & Convert Button
          if (convertible.isNotEmpty && canConfirm)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: WebPalette.neutral50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Row(
                children: [
                  Checkbox(
                    value: allSelected,
                    onChanged: (val) {
                      setState(() {
                        if (val == true) {
                          _selectedEmpIds.addAll(convertible.map((r) => r.employeeId));
                        } else {
                          _selectedEmpIds.clear();
                        }
                      });
                    },
                    visualDensity: VisualDensity.compact,
                  ),
                  const Text('Chọn tất cả', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  const Spacer(),
                  ElevatedButton(
                    onPressed: _selectedEmpIds.isEmpty || _isConverting ? null : _convertSelected,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.info500,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    child: _isConverting
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                        : Text('Chuyển đổi (${_selectedEmpIds.length})', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ],
              ),
            ),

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
          else if (rows.isEmpty)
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
                  Icon(LucideIcons.hourglass, size: 36, color: WebPalette.neutral400),
                  SizedBox(height: 8),
                  Text(
                    'Không có nhân viên nào có giờ làm thêm trong tháng.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 13, color: WebPalette.neutral500),
                  ),
                ],
              ),
            )
          else
            ...rows.map((r) {
              final isSel = _selectedEmpIds.contains(r.employeeId);
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: isSel ? WebPalette.neutral100Xf0fdf4 : Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: isSel ? WebPalette.success300X86efac : WebPalette.neutral200),
                ),
                child: InkWell(
                  onTap: r.isConvertible && canConfirm
                      ? () {
                          setState(() {
                            if (isSel) {
                              _selectedEmpIds.remove(r.employeeId);
                            } else {
                              _selectedEmpIds.add(r.employeeId);
                            }
                          });
                        }
                      : null,
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            if (canConfirm && r.isConvertible)
                              Checkbox(
                                value: isSel,
                                onChanged: (val) {
                                  setState(() {
                                    if (val == true) {
                                      _selectedEmpIds.add(r.employeeId);
                                    } else {
                                      _selectedEmpIds.remove(r.employeeId);
                                    }
                                  });
                                },
                                visualDensity: VisualDensity.compact,
                              ),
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
                            _buildStatusBadge(r),
                          ],
                        ),
                        const SizedBox(height: 10),
                        // 4 metrics grid
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: WebPalette.neutral50,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceAround,
                            children: [
                              _buildMetricCol('Làm thêm', '${_formatNumber(r.actualOtHours)}h'),
                              _buildMetricCol('Tính lương', '${_formatNumber(r.countedOtHours)}h'),
                              _buildMetricCol('Giờ dư', '${_formatNumber(r.excessOtHours)}h'),
                              _buildMetricCol(
                                'Nghỉ bù',
                                '${_formatNumber(r.compDays)} ngày',
                                isHighlight: true,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildMetricCol(String label, String value, {bool isHighlight = false}) {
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

  Widget _buildStatusBadge(HrmCompOffConversionRow r) {
    Color bg;
    Color fg;
    switch (r.status) {
      case 'READY':
        bg = WebPalette.neutral100Xeff6ff;
        fg = WebPalette.info600X1d4ed8;
        break;
      case 'CONVERTED':
        bg = WebPalette.success50Xecfdf5;
        fg = WebPalette.success700X047857;
        break;
      case 'CAP_REACHED':
        bg = WebPalette.primary100Xfef3c7;
        fg = WebPalette.warning700Xb45309;
        break;
      default:
        bg = WebPalette.neutral100;
        fg = WebPalette.neutral500;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        r.statusLabel,
        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: fg),
      ),
    );
  }
}
