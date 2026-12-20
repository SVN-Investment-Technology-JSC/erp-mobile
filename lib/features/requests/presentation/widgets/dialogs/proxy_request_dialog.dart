import 'package:flutter/material.dart';
import '../../../../hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Dữ liệu Bước 1 của luồng "Tạo đơn hộ nhân viên" (đồng bộ 1:1 với Web):
/// Chọn Loại đơn -> Chọn Nhân viên (theo `/request-proxy/candidates?kind=`) -> Nhập Lý do tạo hộ -> Tiếp tục sang form chi tiết.
class ProxyRequestSelection {
  final String kind; // leave | ot | business_trip | correction | absence
  final String employeeId;
  final String employeeName;
  final String employeeCode;
  final String onBehalfReason;

  const ProxyRequestSelection({
    required this.kind,
    required this.employeeId,
    required this.employeeName,
    required this.employeeCode,
    required this.onBehalfReason,
  });
}

class ProxyRequestDialog extends StatefulWidget {
  final VoidCallback onSuccess;
  final bool embedded;
  final List<String> allowedKinds;
  final ValueChanged<ProxyRequestSelection>? onContinue;

  const ProxyRequestDialog({
    super.key,
    required this.onSuccess,
    this.embedded = false,
    this.allowedKinds = const ['leave', 'ot', 'business_trip', 'correction'],
    this.onContinue,
  });

  @override
  State<ProxyRequestDialog> createState() => _ProxyRequestDialogState();
}

class _ProxyRequestDialogState extends State<ProxyRequestDialog> {
  final _hrmService = HrmService();
  final _searchCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  List<Map<String, String>> _employees = [];
  bool _loadingEmps = true;
  String? _loadError;

  late List<String> _kinds;
  late String _selectedKind;
  String? _selectedEmployeeId;
  String _selectedEmployeeName = '';
  String _selectedEmployeeCode = '';

  static const Map<String, String> _kindLabels = {
    'leave': 'Nghỉ phép',
    'ot': 'Làm thêm giờ (OT)',
    'business_trip': 'Đi công tác',
    'correction': 'Giải trình công',
    'absence': 'Vắng mặt',
  };

  @override
  void initState() {
    super.initState();
    final valid = widget.allowedKinds.where(_kindLabels.containsKey).toList();
    _kinds = valid.isNotEmpty ? valid : const ['leave', 'ot', 'business_trip', 'correction'];
    _selectedKind = _kinds.first;
    _loadCandidates(_selectedKind);
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadCandidates(String kind) async {
    setState(() {
      _loadingEmps = true;
      _loadError = null;
      _selectedEmployeeId = null;
      _selectedEmployeeName = '';
      _selectedEmployeeCode = '';
    });
    try {
      final list = await _hrmService.getRequestProxyCandidates(kind);
      if (!mounted) return;
      setState(() {
        _employees = list
            .map((e) {
              final dept = (e['departmentName'] ?? e['department_name'] ?? e['department'] ?? e['unitName'] ?? '').toString().trim();
              return <String, String>{
                'id': (e['id'] ?? e['employeeId'] ?? e['employee_id'] ?? '').toString().trim(),
                'name': (e['fullName'] ?? e['full_name'] ?? e['name'] ?? '').toString().trim(),
                'code': (e['employeeCode'] ?? e['employee_code'] ?? e['code'] ?? '').toString().trim(),
                'department': (dept == 'null') ? '' : dept,
              };
            })
            .where((e) => (e['id'] ?? '').isNotEmpty && (e['name'] ?? '').isNotEmpty)
            .toList();
        _loadingEmps = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _employees = const [];
        _loadingEmps = false;
        _loadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _handleContinue() {
    if (_selectedEmployeeId == null || _selectedEmployeeId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn nhân viên cần tạo đơn hộ'), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập lý do tạo hộ'), behavior: SnackBarBehavior.floating),
      );
      return;
    }
    final selection = ProxyRequestSelection(
      kind: _selectedKind,
      employeeId: _selectedEmployeeId!,
      employeeName: _selectedEmployeeName,
      employeeCode: _selectedEmployeeCode,
      onBehalfReason: reason,
    );
    if (widget.onContinue != null) {
      widget.onContinue!(selection);
    } else {
      Navigator.pop(context, selection);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _employees
        : _employees.where((e) {
            final name = (e['name'] ?? '').toLowerCase();
            final code = (e['code'] ?? '').toLowerCase();
            final dept = (e['department'] ?? '').toLowerCase();
            return name.contains(q) || code.contains(q) || dept.contains(q);
          }).toList();

    final canContinue = _selectedEmployeeId != null && _reasonCtrl.text.trim().isNotEmpty;

    final formBody = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!widget.embedded) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(LucideIcons.userPlus, color: WebPalette.neutral900, size: 22),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Tạo đơn hộ nhân viên', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
                      SizedBox(height: 2),
                      Text(
                        'Đơn được gửi duyệt như đơn của nhân viên và ghi nhận bạn là người tạo.',
                        style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                      ),
                    ],
                  ),
                ),
                IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(context)),
              ],
            ),
          ),
          const Divider(height: 1),
        ],
        Flexible(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (widget.embedded) ...[
                  const Text(
                    'Đơn được gửi duyệt như đơn của nhân viên và ghi nhận bạn là người tạo.',
                    style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                  ),
                  const SizedBox(height: 12),
                ],
                // 1. Loại đơn (lọc theo capabilities)
                const Text('Loại đơn', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: _kinds.map((k) {
                    final selected = _selectedKind == k;
                    return ChoiceChip(
                      label: Text(_kindLabels[k] ?? k, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: selected ? Colors.white : WebPalette.neutral800)),
                      selected: selected,
                      selectedColor: WebPalette.info500,
                      onSelected: (_) {
                        if (_selectedKind == k) return;
                        setState(() => _selectedKind = k);
                        _loadCandidates(k);
                      },
                    );
                  }).toList(),
                ),
                const SizedBox(height: 14),

                // 2. Tạo cho (danh sách ứng viên từ /request-proxy/candidates?kind=)
                const Text('Tạo cho *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
                const SizedBox(height: 6),
                if (_loadError != null)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: WebPalette.danger50Xfef2f2,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: WebPalette.danger200Xfca5a5),
                    ),
                    child: Text(_loadError!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600)),
                  )
                else ...[
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (_) => setState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Tìm nhân viên theo tên hoặc mã...',
                      hintStyle: const TextStyle(fontSize: 13, color: WebPalette.neutral400),
                      prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                      suffixIcon: _searchCtrl.text.isNotEmpty
                          ? IconButton(
                              icon: const Icon(LucideIcons.x, size: 16),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() {});
                              },
                            )
                          : null,
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  if (_selectedEmployeeId != null)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral100Xeff6ff,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: WebPalette.info200Xbfdbfe),
                      ),
                      child: Row(
                        children: [
                          const Icon(LucideIcons.circleCheck, size: 16, color: WebPalette.info500),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '$_selectedEmployeeName${_selectedEmployeeCode.isNotEmpty ? ' ($_selectedEmployeeCode)' : ''}',
                              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.info800X1e3a8a),
                            ),
                          ),
                          InkWell(
                            onTap: () => setState(() {
                              _selectedEmployeeId = null;
                              _selectedEmployeeName = '';
                              _selectedEmployeeCode = '';
                            }),
                            child: const Icon(LucideIcons.x, size: 16, color: WebPalette.neutral500),
                          ),
                        ],
                      ),
                    ),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 190),
                    decoration: BoxDecoration(
                      border: Border.all(color: WebPalette.neutral200),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: _loadingEmps
                        ? const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator(strokeWidth: 2)))
                        : filtered.isEmpty
                            ? const Padding(
                                padding: EdgeInsets.all(16),
                                child: Center(child: Text('Không có nhân viên nào trong phạm vi tạo đơn hộ', style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500))),
                              )
                            : Scrollbar(
                                child: ListView.separated(
                                  shrinkWrap: true,
                                  itemCount: filtered.length,
                                  separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                                  itemBuilder: (_, i) {
                                    final emp = filtered[i];
                                    final isSelected = emp['id'] == _selectedEmployeeId;
                                    final subParts = <String>[
                                      if ((emp['code'] ?? '').isNotEmpty) emp['code']!,
                                      if ((emp['department'] ?? '').isNotEmpty) emp['department']!,
                                    ];
                                    return ListTile(
                                      dense: true,
                                      selected: isSelected,
                                      selectedTileColor: WebPalette.neutral100Xeff6ff,
                                      title: Text(emp['name'] ?? '', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900)),
                                      subtitle: subParts.isNotEmpty
                                          ? Text(subParts.join(' · '), style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500))
                                          : null,
                                      trailing: isSelected ? const Icon(LucideIcons.circleCheck, size: 18, color: WebPalette.info500) : null,
                                      onTap: () => setState(() {
                                        _selectedEmployeeId = emp['id'];
                                        _selectedEmployeeName = emp['name'] ?? '';
                                        _selectedEmployeeCode = emp['code'] ?? '';
                                      }),
                                    );
                                  },
                                ),
                              ),
                  ),
                ],
                const SizedBox(height: 14),

                // 3. Lý do tạo hộ * (bắt buộc, tối đa 500 ký tự — khớp Web 1:1)
                const Text('Lý do tạo hộ *', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
                const SizedBox(height: 6),
                TextField(
                  controller: _reasonCtrl,
                  maxLines: 3,
                  maxLength: 500,
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(
                    hintText: 'Ví dụ: nhân viên báo ốm qua điện thoại, đang công tác ngoài, chưa có máy tính...',
                    hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
              ],
            ),
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Huỷ', style: TextStyle(fontWeight: FontWeight.w700)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: canContinue ? _handleContinue : null,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.primary600Xeab308,
                    foregroundColor: WebPalette.neutral900,
                    disabledBackgroundColor: WebPalette.primary300Xfef08a,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Tiếp tục', style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ),
            ],
          ),
        ),
      ],
    );

    if (widget.embedded) return formBody;

    return Dialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.86),
        child: formBody,
      ),
    );
  }
}
