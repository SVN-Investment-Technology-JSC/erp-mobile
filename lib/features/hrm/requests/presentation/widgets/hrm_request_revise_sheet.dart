import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:io';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/services/hrm_service.dart';
import '../../data/approval_hidden_store.dart';
import '../../../../requests/presentation/widgets/components/leave_edit_fund_box.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Mục 3.1: Sheet sửa đơn đang chờ duyệt (đồng bộ 1:1 với Web `Chỉnh sửa nghỉ phép / OT / công tác / giải trình`).
/// Hỗ trợ cả Người duyệt (`POST /revise`) và Người nộp (`POST /edit`).
class HrmRequestReviseSheet extends StatefulWidget {
  final HrmService hrmService;
  final String kind; // leave | ot | business_trip | correction | shift_change
  final String requestId;
  final bool isApprover;
  final DateTime? initialFromAt;
  final DateTime? initialToAt;
  final String? initialDescription;
  final String? initialDestination;
  final String? initialLeaveTypeId;
  final String? initialLeaveTypeName;
  final String? initialReasonId;
  final String? expectedUpdatedAt;
  final VoidCallback onSuccess;

  /// Đơn nghỉ: nhân viên của đơn (rỗng = mình) và số ngày đã lưu, để ô quỹ cộng lại phần đơn này đang giữ.
  final String employeeId;
  final double? initialDurationDays;
  final LeaveFundSource? fundSource;

  /// Dịch vụ chấm công/nghỉ (danh mục loại nghỉ, quỹ); kiểm thử truyền bản giả.
  final HrmAttendanceService? attendanceService;

  const HrmRequestReviseSheet({
    super.key,
    required this.hrmService,
    required this.kind,
    required this.requestId,
    required this.isApprover,
    this.initialFromAt,
    this.initialToAt,
    this.initialDescription,
    this.initialDestination,
    this.initialLeaveTypeId,
    this.initialLeaveTypeName,
    this.initialReasonId,
    this.expectedUpdatedAt,
    required this.onSuccess,
    this.employeeId = '',
    this.initialDurationDays,
    this.fundSource,
    this.attendanceService,
  });

  @override
  State<HrmRequestReviseSheet> createState() => _HrmRequestReviseSheetState();
}

class _HrmRequestReviseSheetState extends State<HrmRequestReviseSheet> {
  late final TextEditingController _descCtrl;
  late final TextEditingController _destCtrl;
  late final TextEditingController _noteCtrl;

  DateTime? _fromAt;
  DateTime? _toAt;

  List<LeaveType> _leaveTypes = const [];
  String? _selectedLeaveTypeId;
  String? _selectedLeaveTypeName;

  /// Loại nghỉ của đơn trước khi sửa và lý do quỹ chặn gửi (nếu có).
  String? _originalLeaveTypeId;
  String? _fundProblem;
  late final LeaveFundSource _fundSource = widget.fundSource ?? HrmLeaveFundSource(widget.attendanceService);

  List<Map<String, dynamic>> _reasons = const [];
  String? _selectedReasonId;
  String? _selectedReasonName;

  bool _loadingMeta = false;
  bool _submitting = false;
  String? _errorText;
  List<Map<String, dynamic>>? _appliedChanges;

  @override
  void initState() {
    super.initState();
    _fromAt = widget.initialFromAt?.toLocal();
    _toAt = widget.initialToAt?.toLocal();
    _descCtrl = TextEditingController(text: widget.initialDescription ?? '');
    _destCtrl = TextEditingController(text: widget.initialDestination ?? '');
    _noteCtrl = TextEditingController();
    _selectedLeaveTypeId = widget.initialLeaveTypeId;
    _selectedLeaveTypeName = widget.initialLeaveTypeName;
    _selectedReasonId = widget.initialReasonId;
    _loadMetadata();
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _destCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  String get _sheetTitle {
    switch (widget.kind) {
      case 'leave':
        return 'Chỉnh sửa nghỉ phép';
      case 'ot':
        return 'Chỉnh sửa làm thêm giờ';
      case 'business_trip':
        return 'Chỉnh sửa công tác';
      case 'correction':
        return 'Chỉnh sửa giải trình công';
      case 'shift_change':
        return 'Chỉnh sửa đổi ca';
      default:
        return 'Chỉnh sửa đơn';
    }
  }

  bool get _supportsDateTimeRange =>
      widget.kind == 'leave' || widget.kind == 'ot' || widget.kind == 'business_trip' || widget.kind == 'shift_change';

  Future<void> _loadMetadata() async {
    if (widget.kind == 'leave') {
      setState(() => _loadingMeta = true);
      try {
        final types = await (widget.attendanceService ?? HrmAttendanceService()).getLeaveTypes();
        if (!mounted) return;
        String? matchedId = _selectedLeaveTypeId;
        String? matchedName = _selectedLeaveTypeName;
        if ((matchedId == null || matchedId.isEmpty) && matchedName != null && matchedName.isNotEmpty) {
          final lower = matchedName.toLowerCase();
          for (final t in types) {
            if (t.name.toLowerCase() == lower || lower.contains(t.name.toLowerCase())) {
              matchedId = t.id;
              matchedName = t.name;
              break;
            }
          }
        } else if (matchedId != null && matchedId.isNotEmpty) {
          final found = types.where((t) => t.id == matchedId).firstOrNull;
          if (found != null) matchedName = found.name;
        }
        setState(() {
          _leaveTypes = types;
          _selectedLeaveTypeId = matchedId;
          _selectedLeaveTypeName = matchedName;
          _originalLeaveTypeId = matchedId;
          _loadingMeta = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loadingMeta = false);
      }
    } else if (widget.kind == 'ot' || widget.kind == 'business_trip' || widget.kind == 'correction') {
      final apiKind = widget.kind == 'ot'
          ? 'OVERTIME'
          : (widget.kind == 'business_trip' ? 'BUSINESS_TRIP' : 'ATTENDANCE_CORRECTION');
      setState(() => _loadingMeta = true);
      try {
        final list = await widget.hrmService.getRequestReasons(apiKind);
        if (!mounted) return;
        String? matchedName;
        if (_selectedReasonId != null && _selectedReasonId!.isNotEmpty) {
          final found = list.where((r) => r['id']?.toString() == _selectedReasonId).firstOrNull;
          if (found != null) matchedName = (found['name'] ?? found['label'])?.toString();
        }
        setState(() {
          _reasons = list;
          _selectedReasonName = matchedName;
          _loadingMeta = false;
        });
      } catch (_) {
        if (mounted) setState(() => _loadingMeta = false);
      }
    }
  }

  Future<void> _openSearchablePicker({
    required String title,
    required List<({String id, String label})> options,
    required String? selectedId,
    required void Function(String id, String label) onSelected,
  }) async {
    final searchCtrl = TextEditingController();
    await showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final q = searchCtrl.text.trim().toLowerCase();
          final filtered = q.isEmpty
              ? options
              : options.where((o) => o.label.toLowerCase().contains(q)).toList();
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.55,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 12, 6),
                  child: Row(
                    children: [
                      Expanded(child: Text(title, style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700))),
                      IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(ctx)),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: TextField(
                    controller: searchCtrl,
                    onChanged: (_) => setModalState(() {}),
                    decoration: InputDecoration(
                      hintText: 'Tìm kiếm...',
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                Expanded(
                  child: Scrollbar(
                    child: ListView.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                      itemBuilder: (_, i) {
                        final opt = filtered[i];
                        final active = opt.id == selectedId;
                        return ListTile(
                          dense: true,
                          title: Text(opt.label, style: TextStyle(fontSize: 13.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500)),
                          trailing: active ? const Icon(LucideIcons.check, color: WebPalette.info500, size: 18) : null,
                          onTap: () {
                            onSelected(opt.id, opt.label);
                            Navigator.pop(ctx);
                          },
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    searchCtrl.dispose();
  }

  Future<void> _pickDate(bool isFrom) async {
    final current = (isFrom ? _fromAt : _toAt) ?? DateTime.now();
    if (Platform.isIOS) {
      DateTime temp = current;
      final confirmed = await showCupertinoModalPopup<DateTime>(
        context: context,
        builder: (ctx) => Container(
          height: 300,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                      Text(isFrom ? 'Chọn ngày bắt đầu' : 'Chọn ngày kết thúc', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, temp),
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info900X021e73)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.date,
                    initialDateTime: current,
                    minimumDate: DateTime(2020),
                    maximumDate: DateTime(2035),
                    onDateTimeChanged: (d) => temp = DateTime(d.year, d.month, d.day, current.hour, current.minute),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed == null || !mounted) return;
      setState(() {
        if (isFrom) {
          _fromAt = confirmed;
          if (_toAt != null && _toAt!.isBefore(confirmed)) _toAt = confirmed;
        } else {
          _toAt = confirmed;
        }
      });
      return;
    }

    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    setState(() {
      final dt = DateTime(date.year, date.month, date.day, current.hour, current.minute);
      if (isFrom) {
        _fromAt = dt;
        if (_toAt != null && _toAt!.isBefore(dt)) _toAt = dt;
      } else {
        _toAt = dt;
      }
    });
  }

  Future<void> _pickTime(bool isFrom) async {
    final current = (isFrom ? _fromAt : _toAt) ?? DateTime.now();
    if (Platform.isIOS) {
      DateTime temp = current;
      final confirmed = await showCupertinoModalPopup<DateTime>(
        context: context,
        builder: (ctx) => Container(
          height: 300,
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
          ),
          child: SafeArea(
            top: false,
            child: Column(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: WebPalette.neutral200))),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Huỷ')),
                      Text(isFrom ? 'Chọn giờ bắt đầu' : 'Chọn giờ kết thúc', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                      TextButton(
                        onPressed: () => Navigator.pop(ctx, temp),
                        child: const Text('Xong', style: TextStyle(fontWeight: FontWeight.w700, color: WebPalette.info900X021e73)),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: CupertinoDatePicker(
                    mode: CupertinoDatePickerMode.time,
                    use24hFormat: true,
                    initialDateTime: current,
                    onDateTimeChanged: (d) => temp = DateTime(current.year, current.month, current.day, d.hour, d.minute),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (confirmed == null || !mounted) return;
      setState(() {
        if (isFrom) {
          _fromAt = confirmed;
        } else {
          _toAt = confirmed;
        }
      });
      return;
    }

    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: current.hour, minute: current.minute),
    );
    if (time == null || !mounted) return;
    setState(() {
      final dt = DateTime(current.year, current.month, current.day, time.hour, time.minute);
      if (isFrom) {
        _fromAt = dt;
      } else {
        _toAt = dt;
      }
    });
  }

  String _formatLocalApiDateTime(DateTime dt) => DateFormat('yyyy-MM-ddTHH:mm').format(dt);
  String _formatLocalApiDate(DateTime dt) => DateFormat('yyyy-MM-dd').format(dt);

  Future<void> _submit({bool approveAfterSave = false}) async {
    if (widget.kind == 'leave' && _fundProblem != null) {
      setState(() => _errorText = _fundProblem);
      return;
    }
    final payload = <String, dynamic>{};

    if (widget.kind == 'leave' && _selectedLeaveTypeId != null && _selectedLeaveTypeId!.isNotEmpty) {
      payload['leaveTypeId'] = _selectedLeaveTypeId;
    }
    if (_selectedReasonId != null && _selectedReasonId!.isNotEmpty) {
      payload['reasonId'] = _selectedReasonId;
    }

    if (_supportsDateTimeRange) {
      if (widget.kind == 'shift_change') {
        if (_fromAt != null) payload['fromDate'] = _formatLocalApiDate(_fromAt!);
        if (_toAt != null) payload['toDate'] = _formatLocalApiDate(_toAt!);
      } else {
        if (_fromAt != null) payload['fromAt'] = _formatLocalApiDateTime(_fromAt!);
        if (_toAt != null) payload['toAt'] = _formatLocalApiDateTime(_toAt!);
      }
    }
    final desc = _descCtrl.text.trim();
    if (desc.isNotEmpty) payload['description'] = desc;
    if (widget.kind == 'business_trip' && _destCtrl.text.trim().isNotEmpty) {
      payload['destination'] = _destCtrl.text.trim();
    }

    if (widget.isApprover) {
      payload['approve'] = approveAfterSave;
      if (_noteCtrl.text.trim().isNotEmpty) payload['note'] = _noteCtrl.text.trim();
    } else if (widget.expectedUpdatedAt != null && widget.expectedUpdatedAt!.isNotEmpty) {
      payload['expectedUpdatedAt'] = widget.expectedUpdatedAt;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      final res = widget.isApprover
          ? await widget.hrmService.reviseRequest(kind: widget.kind, id: widget.requestId, payload: payload)
          : await widget.hrmService.editOwnRequest(kind: widget.kind, id: widget.requestId, payload: payload);
      if (!mounted) return;
      final rawChanges = (res['changes'] as List?) ?? const [];
      final changes = rawChanges.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      // Đơn cần tất cả cùng duyệt mà còn người chưa duyệt: máy chủ chỉ ghi lượt của mình (`partial`), đơn vẫn chờ.
      final partial = res['partial'] is Map ? Map<String, dynamic>.from(res['partial'] as Map) : null;
      final partialMessage = partial == null
          ? null
          : ((partial['message']?.toString().trim().isNotEmpty ?? false)
              ? partial['message'].toString().trim()
              : 'hrm_approval.partial_recorded'.tr());
      // Đã duyệt phần của mình (xong hẳn hay còn chờ người khác): rời "Chờ tôi duyệt" ngay, không chờ tải lại.
      if (widget.isApprover && approveAfterSave) ApprovalHiddenStore.instance.hide(widget.kind, widget.requestId);
      widget.onSuccess();
      final messenger = ScaffoldMessenger.of(context);
      if (changes.isNotEmpty) {
        setState(() {
          _submitting = false;
          _appliedChanges = changes;
        });
        if (partialMessage != null) {
          messenger.showSnackBar(SnackBar(content: Text('Đã lưu chỉnh sửa. $partialMessage'), behavior: SnackBarBehavior.floating));
        }
      } else {
        Navigator.pop(context);
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              partialMessage != null
                  ? 'Đã lưu chỉnh sửa. $partialMessage'
                  : (approveAfterSave ? 'Đã lưu chỉnh sửa và phê duyệt đơn' : 'Đã cập nhật đơn thành công'),
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorText = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final dFmt = DateFormat('dd/MM/yyyy');
    final tFmt = DateFormat('HH:mm');

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.9),
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(width: 40, height: 4, decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2))),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(_sheetTitle, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
                        const SizedBox(height: 4),
                        const Text(
                          'Đơn giữ nguyên mã và lịch sử. Mọi thay đổi được kiểm tra lại như khi tạo đơn, ghi vào trao đổi của đơn (giá trị cũ và mới) và báo cho người nộp.',
                          style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35),
                        ),
                      ],
                    ),
                  ),
                  IconButton(icon: const Icon(LucideIcons.x, size: 20), onPressed: () => Navigator.pop(context)),
                ],
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: _appliedChanges != null ? _buildChangesSummary() : _buildForm(dFmt, tFmt),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChangesSummary() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Row(
          children: [
            Icon(LucideIcons.circleCheck, color: WebPalette.success600X059669, size: 20),
            SizedBox(width: 8),
            Text('Đã áp dụng thay đổi', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.success600X059669)),
          ],
        ),
        const SizedBox(height: 12),
        ..._appliedChanges!.map((c) => Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: WebPalette.neutral50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: WebPalette.neutral200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text((c['label'] ?? c['field'] ?? '').toString(), style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
                  const SizedBox(height: 4),
                  Text('Trước: ${c['before'] ?? '—'}', style: const TextStyle(fontSize: 12, color: WebPalette.danger500, decoration: TextDecoration.lineThrough)),
                  Text('Sau: ${c['after'] ?? '—'}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.success600X059669)),
                ],
              ),
            )),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.pop(context),
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
            child: const Text('Đóng'),
          ),
        ),
      ],
    );
  }

  Widget _buildForm(DateFormat dFmt, DateFormat tFmt) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_errorText != null)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: WebPalette.danger50Xfef2f2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.danger200Xfca5a5),
            ),
            child: Text(_errorText!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600)),
          ),

        // 1. Loại nghỉ (cho đơn nghỉ phép) hoặc Lý do (cho OT / công tác / giải trình)
        if (widget.kind == 'leave') ...[
          const Text('Loại nghỉ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: _loadingMeta || _leaveTypes.isEmpty
                ? null
                : () => _openSearchablePicker(
                      title: 'Chọn loại nghỉ',
                      options: _leaveTypes.map((t) => (id: t.id, label: t.name)).toList(),
                      selectedId: _selectedLeaveTypeId,
                      onSelected: (id, label) => setState(() {
                        _selectedLeaveTypeId = id;
                        _selectedLeaveTypeName = label;
                      }),
                    ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.search, size: 17, color: WebPalette.neutral500),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _loadingMeta
                          ? 'Đang tải loại nghỉ...'
                          : (_selectedLeaveTypeName?.isNotEmpty == true ? _selectedLeaveTypeName! : 'Chọn loại nghỉ'),
                      style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral900, fontWeight: FontWeight.w500),
                    ),
                  ),
                  const Icon(LucideIcons.chevronDown, size: 20, color: WebPalette.neutral500),
                ],
              ),
            ),
          ),
          _buildFundBox(),
          const SizedBox(height: 14),
        ] else if (_reasons.isNotEmpty) ...[
          const Text('Lý do', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _openSearchablePicker(
              title: 'Chọn lý do',
              options: _reasons.map((r) => (id: r['id']?.toString() ?? '', label: (r['name'] ?? r['label'] ?? '').toString())).toList(),
              selectedId: _selectedReasonId,
              onSelected: (id, label) => setState(() {
                _selectedReasonId = id;
                _selectedReasonName = label;
              }),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: Row(
                children: [
                  const Icon(LucideIcons.search, size: 17, color: WebPalette.neutral500),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _selectedReasonName?.isNotEmpty == true ? _selectedReasonName! : 'Giữ nguyên lý do hiện tại',
                      style: const TextStyle(fontSize: 13.5, color: WebPalette.neutral900),
                    ),
                  ),
                  const Icon(LucideIcons.chevronDown, size: 20, color: WebPalette.neutral500),
                ],
              ),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 2. Từ ngày giờ & Đến ngày giờ (tách rõ ô Ngày và ô Giờ giống Web)
        if (_supportsDateTimeRange) ...[
          const Text('Từ ngày giờ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _dateOrTimeBox(
                  icon: LucideIcons.calendar,
                  text: _fromAt != null ? dFmt.format(_fromAt!) : 'Chọn ngày',
                  onTap: _submitting ? null : () => _pickDate(true),
                ),
              ),
              if (widget.kind != 'shift_change') ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _dateOrTimeBox(
                    icon: LucideIcons.clock,
                    text: _fromAt != null ? tFmt.format(_fromAt!) : 'Chọn giờ',
                    onTap: _submitting ? null : () => _pickTime(true),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          const Text('Đến ngày giờ', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: _dateOrTimeBox(
                  icon: LucideIcons.calendar,
                  text: _toAt != null ? dFmt.format(_toAt!) : 'Chọn ngày',
                  onTap: _submitting ? null : () => _pickDate(false),
                ),
              ),
              if (widget.kind != 'shift_change') ...[
                const SizedBox(width: 8),
                Expanded(
                  flex: 2,
                  child: _dateOrTimeBox(
                    icon: LucideIcons.clock,
                    text: _toAt != null ? tFmt.format(_toAt!) : 'Chọn giờ',
                    onTap: _submitting ? null : () => _pickTime(false),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
        ],

        if (widget.kind == 'business_trip') ...[
          const Text('Địa điểm công tác', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          TextField(
            controller: _destCtrl,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
          const SizedBox(height: 14),
        ],

        // 3. Mô tả
        const Text('Mô tả', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
        const SizedBox(height: 6),
        TextField(
          controller: _descCtrl,
          maxLines: 3,
          decoration: InputDecoration(
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
            contentPadding: const EdgeInsets.all(12),
          ),
        ),

        // 4. Ý kiến xử lý (kèm khi phê duyệt)
        if (widget.isApprover) ...[
          const SizedBox(height: 14),
          const Text('Ý kiến xử lý (kèm khi phê duyệt)', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
          const SizedBox(height: 6),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
              contentPadding: const EdgeInsets.all(12),
            ),
          ),
        ],
        const SizedBox(height: 18),

        // 5. Footer Buttons (khớp Web: Đóng | Lưu | Lưu và phê duyệt)
        if (widget.isApprover)
          Row(
            children: [
              OutlinedButton(
                onPressed: _submitting ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                child: const Text('Đóng', style: TextStyle(fontWeight: FontWeight.w600)),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: _submitting ? null : () => _submit(approveAfterSave: false),
                icon: const Icon(LucideIcons.save, size: 16),
                label: const Text('Lưu', style: TextStyle(fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: _submitting ? null : () => _submit(approveAfterSave: true),
                  icon: const Icon(LucideIcons.circleCheck, size: 17),
                  label: const Text('Lưu và phê duyệt', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.success600X059669,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          )
        else
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: _submitting ? null : () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  child: const Text('Đóng', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: _submitting ? null : () => _submit(approveAfterSave: false),
                  icon: _submitting
                      ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(LucideIcons.save, size: 17),
                  label: const Text('Lưu chỉnh sửa', style: TextStyle(fontWeight: FontWeight.w700)),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.info500,
                    foregroundColor: Colors.white,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                ),
              ),
            ],
          ),
      ],
    );
  }

  /// Ô quỹ phép năm / nghỉ bù: số còn lại sau khi trả phần chính đơn này đang giữ (máy chủ không tính đơn đang sửa).
  Widget _buildFundBox() {
    final type = _leaveTypes.where((t) => t.id == _selectedLeaveTypeId).firstOrNull;
    if (type == null) return const SizedBox.shrink();
    final originalId = _originalLeaveTypeId ?? '';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: LeaveEditFundBox(
        employeeId: widget.employeeId,
        leaveType: type,
        originalLeaveType: _leaveTypes.where((t) => t.id == originalId).firstOrNull,
        fromAt: _fromAt,
        toAt: _toAt,
        source: _fundSource,
        original: originalId.isEmpty
            ? null
            : LeaveEditOriginal(
                leaveTypeId: originalId,
                fromAt: widget.initialFromAt?.toLocal(),
                toAt: widget.initialToAt?.toLocal(),
                days: widget.initialDurationDays,
                approved: false,
              ),
        onProblemChanged: (p) {
          if (!mounted || p == _fundProblem) return;
          setState(() {
            if (_errorText != null && _errorText == _fundProblem) _errorText = null;
            _fundProblem = p;
          });
        },
      ),
    );
  }

  Widget _dateOrTimeBox({required IconData icon, required String text, VoidCallback? onTap}) {
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          children: [
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900))),
            Icon(icon, size: 16, color: WebPalette.neutral500),
          ],
        ),
      ),
    );
  }
}
