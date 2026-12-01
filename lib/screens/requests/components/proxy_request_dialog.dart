import 'package:flutter/material.dart';
import '../../../services/hrm_attendance_service.dart';
import '../../../services/hrm_service.dart';
import '../../../models/hrm_models.dart';

/// Hộp thoại "Tạo đơn hộ" đồng bộ Web (`ProxyRequestDialog`, quyền `hrm.request.create.behalf`).
class ProxyRequestDialog extends StatefulWidget {
  final VoidCallback onSuccess;
  final bool embedded;

  const ProxyRequestDialog({
    super.key,
    required this.onSuccess,
    this.embedded = false,
  });

  static Future<void> show(BuildContext context, {required VoidCallback onSuccess}) {
    return showDialog<void>(
      context: context,
      builder: (_) => ProxyRequestDialog(onSuccess: onSuccess),
    );
  }

  @override
  State<ProxyRequestDialog> createState() => _ProxyRequestDialogState();
}

class _ProxyRequestDialogState extends State<ProxyRequestDialog> {
  final HrmService _hrmService = HrmService();
  final TextEditingController _searchCtrl = TextEditingController();
  final TextEditingController _reasonCtrl = TextEditingController();

  List<Map<String, String>> _employees = [];
  bool _loadingEmps = true;
  bool _submitting = false;
  String? _selectedEmployeeId;
  String _selectedEmployeeName = '';
  HrmRequestType _selectedType = HrmRequestType.leave;
  DateTime _fromDate = DateTime.now();
  DateTime _toDate = DateTime.now();

  @override
  void initState() {
    super.initState();
    _loadEmployees();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadEmployees() async {
    final list = await _hrmService.getEmployeeOptions();
    if (!mounted) return;
    setState(() {
      _employees = list;
      _loadingEmps = false;
    });
  }

  Future<void> _pickDate({required bool isFrom}) async {
    final initial = isFrom ? _fromDate : _toDate;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _fromDate = picked;
        if (_toDate.isBefore(_fromDate)) _toDate = _fromDate;
      } else {
        _toDate = picked;
      }
    });
  }

  String _fmtDate(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  Future<void> _submit() async {
    if (_selectedEmployeeId == null || _selectedEmployeeId!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng chọn nhân sự cần tạo đơn hộ')),
      );
      return;
    }
    final reason = _reasonCtrl.text.trim();
    if (reason.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Vui lòng nhập lý do đơn')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final attService = HrmAttendanceService();
      final fromIso = '${_fromDate.year}-${_fromDate.month.toString().padLeft(2, '0')}-${_fromDate.day.toString().padLeft(2, '0')}';
      final toIso = '${_toDate.year}-${_toDate.month.toString().padLeft(2, '0')}-${_toDate.day.toString().padLeft(2, '0')}';
      String reqKind = 'LEAVE';
      String? leaveTypeId;
      switch (_selectedType) {
        case HrmRequestType.leave:
          reqKind = 'LEAVE';
          final lts = await attService.getLeaveTypes();
          if (lts.isNotEmpty) leaveTypeId = lts.first.id;
          break;
        case HrmRequestType.overtime:
          reqKind = 'OVERTIME';
          break;
        case HrmRequestType.businessTrip:
          reqKind = 'BUSINESS_TRIP';
          break;
        case HrmRequestType.attendanceCorrection:
        case HrmRequestType.shiftChange:
        case HrmRequestType.advance:
          reqKind = 'ATTENDANCE_CORRECTION';
          break;
      }
      final days = (_toDate.difference(_fromDate).inDays + 1).clamp(1, 365).toDouble();
      await attService.createCorrection(
        employeeId: _selectedEmployeeId,
        leaveTypeId: leaveTypeId,
        requestKind: reqKind,
        requestDate: fromIso,
        fromDate: fromIso,
        toDate: toIso,
        newCheckInAt: '${fromIso}T08:00:00',
        newCheckOutAt: '${toIso}T17:30:00',
        reason: reason,
        duration: days,
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSuccess();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Đã tạo đơn hộ cho $_selectedEmployeeName thành công'),
          backgroundColor: const Color(0xFF059669),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Không thể tạo đơn hộ: $e'),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _searchCtrl.text.trim().toLowerCase();
    final filtered = q.isEmpty
        ? _employees
        : _employees
            .where((e) =>
                e['name']!.toLowerCase().contains(q) ||
                e['code']!.toLowerCase().contains(q))
            .toList();

    final formBody = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text('1. Chọn nhân sự', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        TextField(
          controller: _searchCtrl,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'Tìm theo mã hoặc tên nhân sự...',
            prefixIcon: const Icon(Icons.search, size: 18),
            isDense: true,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
          ),
        ),
        const SizedBox(height: 6),
        Container(
          constraints: const BoxConstraints(maxHeight: 150),
          decoration: BoxDecoration(
            border: Border.all(color: const Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.circular(10),
          ),
          child: _loadingEmps
              ? const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator(strokeWidth: 2)))
              : Scrollbar(
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filtered.length,
                    itemBuilder: (_, i) {
                      final emp = filtered[i];
                      final selected = emp['id'] == _selectedEmployeeId;
                      return ListTile(
                        dense: true,
                        selected: selected,
                        selectedTileColor: const Color(0xFFEFF6FF),
                        title: Text(emp['name']!, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: Text('${emp['code']} · ${emp['dept']}', style: const TextStyle(fontSize: 11)),
                        trailing: selected ? const Icon(Icons.check_circle, size: 18, color: Color(0xFF2563EB)) : null,
                        onTap: () => setState(() {
                          _selectedEmployeeId = emp['id'];
                          _selectedEmployeeName = emp['name']!;
                        }),
                      );
                    },
                  ),
                ),
        ),
        const SizedBox(height: 12),
        const Text('2. Loại đơn', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            _typeChip(HrmRequestType.leave, 'Xin nghỉ'),
            _typeChip(HrmRequestType.overtime, 'Tăng ca'),
            _typeChip(HrmRequestType.businessTrip, 'Công tác'),
            _typeChip(HrmRequestType.attendanceCorrection, 'Giải trình'),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(isFrom: true),
                icon: const Icon(Icons.calendar_today_outlined, size: 14),
                label: Text('Từ: ${_fmtDate(_fromDate)}', style: const TextStyle(fontSize: 11.5)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => _pickDate(isFrom: false),
                icon: const Icon(Icons.calendar_today_outlined, size: 14),
                label: Text('Đến: ${_fmtDate(_toDate)}', style: const TextStyle(fontSize: 11.5)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _reasonCtrl,
          maxLines: 2,
          decoration: InputDecoration(
            labelText: 'Lý do',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            isDense: true,
          ),
        ),
      ],
    );

    if (widget.embedded) {
      return Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: formBody,
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: _submitting ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    side: const BorderSide(color: Color(0xFFCBD5E1)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: const Text(
                    'Hủy',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                  ),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _submitting ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                    elevation: 0,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: _submitting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                      : const Text('Gửi đơn hộ', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return AlertDialog(
      title: const Text('Tạo đơn hộ nhân sự', style: TextStyle(fontSize: 16.5, fontWeight: FontWeight.bold)),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(child: formBody),
      ),
      actions: [
        TextButton(onPressed: _submitting ? null : () => Navigator.pop(context), child: const Text('Hủy')),
        ElevatedButton(
          onPressed: _submitting ? null : _submit,
          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2563EB), foregroundColor: Colors.white),
          child: _submitting
              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
              : const Text('Gửi đơn hộ'),
        ),
      ],
    );
  }

  Widget _typeChip(HrmRequestType type, String label) {
    final active = _selectedType == type;
    return ChoiceChip(
      label: Text(label, style: TextStyle(fontSize: 12, color: active ? Colors.white : const Color(0xFF334155))),
      selected: active,
      selectedColor: const Color(0xFF2563EB),
      onSelected: (_) => setState(() => _selectedType = type),
    );
  }
}
