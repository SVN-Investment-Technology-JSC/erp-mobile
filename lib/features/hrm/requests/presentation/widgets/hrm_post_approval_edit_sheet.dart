import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/money_input_formatter.dart';
import '../../../../../shared/widgets/app_bottom_sheet.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../data/models/hrm_models.dart';
import '../../../data/services/hrm_service.dart';
import '../../data/hrm_post_approval_service.dart';
import '../../domain/post_approval_edit_logic.dart';
import '../../domain/post_approval_edit_models.dart';
import 'hrm_post_approval_changes_view.dart';
import '../../../../requests/presentation/widgets/components/leave_edit_fund_box.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Kết quả đóng sheet: đã sửa được, hoặc bản đơn đã cũ (409 `HRM_STALE_VERSION`, cần nạp lại).
enum PostApprovalEditOutcome { edited, stale }

/// Danh mục lý do theo loại đơn (`GET /request-reasons?kind=`), như web `reasonCatalogKindOf`.
const _reasonCatalogKinds = {
  'ot': 'OVERTIME',
  'business_trip': 'BUSINESS_TRIP',
  'shift_change': 'SHIFT_CHANGE',
  'correction': 'ATTENDANCE_CORRECTION',
};

/// Biểu mẫu "Chỉnh sửa đơn đã duyệt" (web `RequestRevisionDialog` chế độ `approved`): điền sẵn giá trị của đơn, chỉ hiện các
/// trường máy chủ cho phép (`editableFields`), bắt buộc "Lý do chỉnh sửa", "Xem hậu quả" chạy thử, "Lưu" ghi thật.
/// Đơn nhiều khoản (nhóm): chỉ sửa khoản đang hiển thị, như web.
class HrmPostApprovalEditSheet extends StatefulWidget {
  final HrmRequestItem request;
  final HrmPostApprovalCapability capability;
  final HrmPostApprovalService? service;

  /// Chỉ dùng để nạp danh mục (lý do, ca); loại đơn không cần thì không đụng tới.
  final HrmService? hrmService;

  /// Gọi ngay khi máy chủ đã ghi lần sửa (để nạp lại danh sách đơn dù người dùng vuốt đóng sheet).
  final VoidCallback? onEdited;

  /// Nguồn số liệu ô quỹ phép (kiểm thử).
  final LeaveFundSource? fundSource;

  /// Dịch vụ chấm công/nghỉ (danh mục loại nghỉ, quỹ); kiểm thử truyền bản giả.
  final HrmAttendanceService? attendanceService;

  const HrmPostApprovalEditSheet({
    super.key,
    required this.request,
    required this.capability,
    this.service,
    this.hrmService,
    this.onEdited,
    this.fundSource,
    this.attendanceService,
  });

  @override
  State<HrmPostApprovalEditSheet> createState() => _HrmPostApprovalEditSheetState();
}

class _HrmPostApprovalEditSheetState extends State<HrmPostApprovalEditSheet> {
  late final String _kind;
  late final Map<String, dynamic> _raw;
  late final PostApprovalForm _initial;
  late PostApprovalForm _form;
  late final int? _requestedAmount;

  final _descCtrl = TextEditingController();
  final _destCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  final _reasonCtrl = TextEditingController();

  List<LeaveType> _leaveTypes = const [];
  List<Map<String, dynamic>> _reasons = const [];
  List<HrmShift> _shifts = const [];
  bool _loadingMeta = false;

  HrmPostApprovalPreview? _preview;
  HrmPostApprovalResult? _result;
  bool _previewing = false;
  bool _saving = false;
  String? _error;

  /// Lý do quỹ phép năm / nghỉ bù không đủ cho nội dung mới (máy chủ sẽ từ chối).
  String? _fundProblem;
  late final LeaveFundSource _fundSource = widget.fundSource ?? HrmLeaveFundSource(widget.attendanceService);

  // Cùng nội dung gửi lại (mạng lỗi giữa chừng) thì dùng lại khoá idempotent; đổi nội dung thì sinh khoá mới.
  String? _idemKey;
  String? _idemSignature;

  HrmPostApprovalService get _service => widget.service ?? HrmPostApprovalService.instance;

  @override
  void initState() {
    super.initState();
    _kind = postApprovalKindOf(widget.request.apiKind) ?? widget.request.apiKind;
    _raw = _rawOf(widget.request);
    _initial = PostApprovalForm.initial(_kind, _raw);
    _form = _initial;
    final requested = _raw['requestedAmount'] ?? _raw['amount'] ?? widget.request.amount;
    _requestedAmount = requested is num ? requested.round() : int.tryParse('${requested ?? ''}'.split('.').first);
    _descCtrl.text = _initial.description;
    _destCtrl.text = _initial.destination;
    _amountCtrl.text = moneyInputText(_initial.approvedAmount);
    _loadMetadata();
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _destCtrl.dispose();
    _amountCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  /// Dữ liệu gốc của đơn; thiếu thì dựng tạm từ các trường đã đọc.
  static Map<String, dynamic> _rawOf(HrmRequestItem r) {
    final base = <String, dynamic>{...?r.raw};
    base.putIfAbsent('fromAt', () => r.startDate == null ? null : formatLocalDateTime(r.startDate!.toLocal()));
    base.putIfAbsent('toAt', () => r.endDate == null ? null : formatLocalDateTime(r.endDate!.toLocal()));
    if ((base['description'] ?? '').toString().isEmpty) {
      base['description'] = r.apiKind == 'advance' ? (r.note ?? r.reason) : (r.note ?? '');
    }
    if (r.apiKind == 'advance') base.putIfAbsent('requestedAmount', () => r.amount);
    return base;
  }

  bool _visible(String group) => postApprovalFieldVisible(_kind, group, widget.capability);

  Future<void> _loadMetadata() async {
    // Đơn nghỉ luôn cần danh mục loại nghỉ: ô quỹ phép dựa vào loại nghỉ (kể cả khi không được đổi loại nghỉ).
    final needsLeave = _kind == 'leave';
    final catalog = _reasonCatalogKinds[_kind];
    final needsReasons = catalog != null && _visible('reason');
    final needsShifts = _kind == 'shift_change' && _visible('shift');
    if (!needsLeave && !needsReasons && !needsShifts) return;
    setState(() => _loadingMeta = true);
    try {
      final hrm = widget.hrmService ?? HrmService();
      final types = needsLeave ? await (widget.attendanceService ?? HrmAttendanceService()).getLeaveTypes() : const <LeaveType>[];
      final reasons = needsReasons ? await hrm.getRequestReasons(catalog) : const <Map<String, dynamic>>[];
      final shifts = needsShifts ? await hrm.getShifts() : const <HrmShift>[];
      if (!mounted) return;
      setState(() {
        _leaveTypes = types;
        _reasons = reasons;
        _shifts = shifts;
        _loadingMeta = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loadingMeta = false);
    }
  }

  /// Mọi thay đổi ở biểu mẫu làm kết quả xem trước cũ không còn đúng.
  void _edit(PostApprovalForm Function(PostApprovalForm f) change) {
    setState(() {
      _form = change(_form);
      _preview = null;
      _error = null;
    });
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Xem trước và lưu

  /// Nội dung gửi lên và lý do đã chuẩn hoá; null (kèm thông báo lỗi) khi nhập chưa hợp lệ.
  ({Map<String, dynamic> changes, String reason, String version})? _prepare() {
    try {
      final changes = buildPostApprovalChanges(
        kind: _kind,
        initial: _initial,
        current: _form,
        allows: widget.capability.allows,
        requestedAmount: _requestedAmount,
      );
      if (changes.isEmpty) throw PostApprovalInputError('hrm_post_edit.no_changes'.tr());
      if (_kind == 'leave' && _fundProblem != null) throw PostApprovalInputError(_fundProblem!);
      final reasonError = validateEditReason(_reasonCtrl.text);
      if (reasonError != null) throw PostApprovalInputError(reasonError);
      final version = widget.request.updatedAt ?? widget.capability.updatedAt ?? '';
      if (version.isEmpty) throw PostApprovalInputError('hrm_post_edit.no_version'.tr());
      return (changes: changes, reason: normalizeEditReason(_reasonCtrl.text), version: version);
    } on PostApprovalInputError catch (e) {
      setState(() => _error = e.message);
      return null;
    }
  }

  void _onServerError(HrmPostApprovalException e) {
    if (e.isStale) {
      // Dữ liệu đơn đã đổi: đóng sheet để màn gọi nạp lại và báo người dùng.
      Navigator.of(context).pop(PostApprovalEditOutcome.stale);
      return;
    }
    setState(() {
      _previewing = false;
      _saving = false;
      _error = e.message;
    });
  }

  Future<void> _runPreview() async {
    final p = _prepare();
    if (p == null) return;
    setState(() {
      _previewing = true;
      _error = null;
      _preview = null;
    });
    try {
      final res = await _service.preview(
        _kind,
        widget.request.id,
        reason: p.reason,
        expectedUpdatedAt: p.version,
        changes: p.changes,
      );
      if (!mounted) return;
      setState(() {
        _preview = res;
        _previewing = false;
      });
    } on HrmPostApprovalException catch (e) {
      if (mounted) _onServerError(e);
    } catch (_) {
      if (mounted) {
        setState(() {
          _previewing = false;
          _error = 'hrm_post_edit.preview_failed'.tr();
        });
      }
    }
  }

  Future<void> _save() async {
    final p = _prepare();
    if (p == null) return;
    final signature = '${p.version}|${p.reason}|${p.changes}';
    if (_idemSignature != signature) {
      _idemSignature = signature;
      _idemKey = newIdempotencyKey();
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final res = await _service.edit(
        _kind,
        widget.request.id,
        reason: p.reason,
        expectedUpdatedAt: p.version,
        changes: p.changes,
        idempotencyKey: _idemKey,
      );
      if (!mounted) return;
      widget.onEdited?.call();
      setState(() {
        _result = res;
        _saving = false;
      });
    } on HrmPostApprovalException catch (e) {
      if (mounted) _onServerError(e);
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = 'hrm_post_edit.save_failed'.tr();
        });
      }
    }
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Chọn ngày giờ / danh mục

  DateTime? _parse(String s) => s.isEmpty ? null : DateTime.tryParse(s);

  Future<void> _pickRangeDate(bool isFrom) async {
    final current = _parse(isFrom ? _form.fromAt : _form.toAt) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    final dt = DateTime(date.year, date.month, date.day, current.hour, current.minute);
    _edit((f) {
      if (isFrom) {
        final to = _parse(f.toAt);
        return f.copyWith(
          fromAt: formatLocalDateTime(dt),
          toAt: (to != null && to.isBefore(dt)) ? formatLocalDateTime(dt) : null,
        );
      }
      return f.copyWith(toAt: formatLocalDateTime(dt));
    });
  }

  Future<void> _pickRangeTime(bool isFrom) async {
    final current = _parse(isFrom ? _form.fromAt : _form.toAt) ?? DateTime.now();
    final time = await showTimePicker(context: context, initialTime: TimeOfDay(hour: current.hour, minute: current.minute));
    if (time == null || !mounted) return;
    final dt = DateTime(current.year, current.month, current.day, time.hour, time.minute);
    _edit((f) => isFrom ? f.copyWith(fromAt: formatLocalDateTime(dt)) : f.copyWith(toAt: formatLocalDateTime(dt)));
  }

  Future<void> _pickShiftDate(bool isFrom) async {
    final current = _parse(isFrom ? _form.fromDate : _form.toDate) ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (date == null || !mounted) return;
    final text = formatLocalDate(date);
    _edit((f) {
      if (isFrom) {
        final to = _parse(f.toDate);
        return f.copyWith(fromDate: text, toDate: (to != null && to.isBefore(date)) ? text : null);
      }
      return f.copyWith(toDate: text);
    });
  }

  Future<void> _pickPunchTime() async {
    final parts = _form.punchTime.split(':');
    final initial = parts.length == 2
        ? TimeOfDay(hour: int.tryParse(parts[0]) ?? 8, minute: int.tryParse(parts[1]) ?? 0)
        : const TimeOfDay(hour: 8, minute: 0);
    final time = await showTimePicker(context: context, initialTime: initial);
    if (time == null || !mounted) return;
    final text = '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';
    _edit((f) => f.copyWith(punchTime: text));
  }

  Future<void> _pickOption({
    required String title,
    required List<({String id, String label})> options,
    required String selectedId,
    required void Function(String id) onSelected,
  }) async {
    final search = TextEditingController();
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) {
          final q = search.text.trim().toLowerCase();
          final shown = q.isEmpty ? options : options.where((o) => o.label.toLowerCase().contains(q)).toList();
          return Container(
            height: MediaQuery.of(ctx).size.height * 0.55,
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(18)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
                ),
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
                    controller: search,
                    onChanged: (_) => setModal(() {}),
                    decoration: InputDecoration(
                      hintText: 'hrm_post_edit.search'.tr(),
                      prefixIcon: const Icon(LucideIcons.search, size: 18),
                      isDense: true,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, color: WebPalette.neutral100),
                    itemBuilder: (_, i) {
                      final o = shown[i];
                      final active = o.id == selectedId;
                      return ListTile(
                        dense: true,
                        title: Text(
                          o.label,
                          style: TextStyle(fontSize: 13.5, fontWeight: active ? FontWeight.w700 : FontWeight.w500),
                        ),
                        trailing: active ? const Icon(LucideIcons.check, color: WebPalette.info500, size: 18) : null,
                        onTap: () {
                          onSelected(o.id);
                          Navigator.pop(ctx);
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
    search.dispose();
  }

  // ---------------------------------------------------------------------------------------------------------------
  // Giao diện

  String get _title => 'hrm_post_edit.title.$_kind'.tr();

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('post-approval-edit-sheet'),
      constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.92),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_title, style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
                      const SizedBox(height: 4),
                      Text(
                        'hrm_post_edit.subtitle'.tr(),
                        style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.35),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(LucideIcons.x, size: 20),
                  onPressed: _saving ? null : () => Navigator.of(context).pop(_result == null ? null : PostApprovalEditOutcome.edited),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: _result != null ? _buildResult() : _buildForm(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResult() {
    final changes = [for (final e in _result!.edits) ...e.changes];
    final consequences = [for (final e in _result!.edits) ...e.consequences];
    return Column(
      key: const ValueKey('post-approval-edit-result'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(LucideIcons.circleCheck, color: WebPalette.success600X059669, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'hrm_post_edit.saved'.tr(),
                style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: WebPalette.success600X059669),
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text('hrm_post_edit.saved_hint'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
        const SizedBox(height: 12),
        HrmPostApprovalChangesView(
          changes: changes,
          consequences: consequences,
          consequencesTitle: 'hrm_post_edit.consequences_done'.tr(),
        ),
        const SizedBox(height: 14),
        SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: () => Navigator.of(context).pop(PostApprovalEditOutcome.edited),
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.info500, foregroundColor: Colors.white),
            child: Text('hrm_post_edit.close'.tr()),
          ),
        ),
      ],
    );
  }

  Widget _label(String text, {bool required = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(
          required ? '$text *' : text,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: WebPalette.neutral700),
        ),
      );

  Widget _box({required IconData icon, required String text, VoidCallback? onTap, Key? key}) => InkWell(
        key: key,
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: WebPalette.neutral300),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  text,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
                ),
              ),
              Icon(icon, size: 17, color: WebPalette.neutral500),
            ],
          ),
        ),
      );

  InputDecoration _decoration({String? hint}) => InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 12.5, color: WebPalette.neutral400),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
        contentPadding: const EdgeInsets.all(12),
      );

  String _dayText(DateTime? d) => d == null ? 'hrm_post_edit.pick_date'.tr() : '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

  String _timeText(DateTime? d) => d == null ? 'hrm_post_edit.pick_time'.tr() : '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

  Widget _rangeRow(String label, bool isFrom) {
    final dt = _parse(isFrom ? _form.fromAt : _form.toAt);
    final tag = isFrom ? 'from' : 'to';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        Row(
          children: [
            Expanded(
              flex: 3,
              child: _box(
                key: ValueKey('post-edit-$tag-date'),
                icon: LucideIcons.calendar,
                text: _dayText(dt),
                onTap: _saving ? null : () => _pickRangeDate(isFrom),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: _box(
                key: ValueKey('post-edit-$tag-time'),
                icon: LucideIcons.clock,
                text: _timeText(dt),
                onTap: _saving ? null : () => _pickRangeTime(isFrom),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _shiftDateRow(String label, bool isFrom) {
    final dt = _parse(isFrom ? _form.fromDate : _form.toDate);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        _box(
          icon: LucideIcons.calendar,
          text: _dayText(dt),
          onTap: _saving ? null : () => _pickShiftDate(isFrom),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  Widget _picker({
    required String label,
    required String valueText,
    required String pickTitle,
    required List<({String id, String label})> options,
    required String selectedId,
    required void Function(String id) onSelected,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _label(label),
        _box(
          icon: LucideIcons.chevronDown,
          text: _loadingMeta ? 'hrm_post_edit.loading'.tr() : valueText,
          onTap: (_loadingMeta || _saving || options.isEmpty)
              ? null
              : () => _pickOption(title: pickTitle, options: options, selectedId: selectedId, onSelected: onSelected),
        ),
        const SizedBox(height: 12),
      ],
    );
  }

  /// Số ngày đã lưu của khoản đang sửa (đơn tính theo giờ thì để null, tính lại theo ca).
  double? get _originalDays {
    final unit = (_raw['unit'] ?? widget.request.leaveUnit ?? '').toString().toUpperCase();
    if (unit == 'HOURS') return null;
    final v = _raw['duration'] ?? _raw['days'] ?? widget.request.durationDays;
    return v is num ? v.toDouble() : double.tryParse('${v ?? ''}');
  }

  /// Ô quỹ phép năm / nghỉ bù: máy chủ trả quỹ theo số ngày cũ rồi trừ theo số ngày mới, nên số còn lại cộng lại đơn này.
  Widget _buildFundBox() {
    final type = _leaveTypes.where((t) => t.id == _form.leaveTypeId).firstOrNull;
    if (type == null) return const SizedBox.shrink();
    final reserved = _raw['balanceReserved'] ?? _raw['balance_reserved'];
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: LeaveEditFundBox(
        employeeId: widget.request.employeeId,
        leaveType: type,
        originalLeaveType: _leaveTypes.where((t) => t.id == _initial.leaveTypeId).firstOrNull,
        fromAt: _parse(_form.fromAt),
        toAt: _parse(_form.toAt),
        source: _fundSource,
        original: _initial.leaveTypeId.isEmpty
            ? null
            : LeaveEditOriginal(
                leaveTypeId: _initial.leaveTypeId,
                fromAt: _parse(_initial.fromAt),
                toAt: _parse(_initial.toAt),
                days: _originalDays,
                approved: true,
                deducted: reserved is bool ? reserved : null,
              ),
        onProblemChanged: (p) {
          if (!mounted || p == _fundProblem) return;
          setState(() {
            if (_error != null && _error == _fundProblem) _error = null;
            _fundProblem = p;
          });
        },
      ),
    );
  }

  Widget _buildForm() {
    final reasonName = () {
      final id = _form.reasonId;
      final found = _reasons.where((r) => r['id']?.toString() == id).firstOrNull;
      final name = (found?['name'] ?? found?['label'])?.toString();
      if (name != null && name.isNotEmpty) return name;
      return widget.request.reason.isNotEmpty ? widget.request.reason : 'hrm_post_edit.keep_current'.tr();
    }();
    final leaveName = () {
      final found = _leaveTypes.where((t) => t.id == _form.leaveTypeId).firstOrNull;
      return found?.name ?? (widget.request.title.isNotEmpty ? widget.request.title : 'hrm_post_edit.keep_current'.tr());
    }();
    final shiftName = () {
      final found = _shifts.where((s) => s.id == _form.requestedShiftId).firstOrNull;
      if (found == null) return 'hrm_post_edit.keep_current'.tr();
      return found.code.isNotEmpty ? '${found.code} · ${found.name}' : found.name;
    }();
    final inGroup = widget.capability.groupMemberIds.length > 1 || (widget.request.groupRanges?.length ?? 0) > 1;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_error != null)
          Container(
            key: const ValueKey('post-approval-edit-error'),
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: WebPalette.danger50Xfef2f2,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.danger200Xfca5a5),
            ),
            child: Text(_error!, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger700X991b1b, fontWeight: FontWeight.w600)),
          ),
        if (inGroup)
          Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: WebPalette.primary50,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.primary300Xfde68a),
            ),
            child: Text('hrm_post_edit.group_note'.tr(), style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e)),
          ),

        if (_visible('leaveType'))
          _picker(
            label: 'hrm_post_edit.leave_type'.tr(),
            valueText: leaveName,
            pickTitle: 'hrm_post_edit.pick_leave_type'.tr(),
            options: [for (final t in _leaveTypes) (id: t.id, label: t.name)],
            selectedId: _form.leaveTypeId,
            onSelected: (id) => _edit((f) => f.copyWith(leaveTypeId: id)),
          ),
        if (_kind == 'leave') _buildFundBox(),

        if (_visible('reason'))
          _picker(
            label: 'hrm_post_edit.reason'.tr(),
            valueText: reasonName,
            pickTitle: 'hrm_post_edit.pick_reason'.tr(),
            options: [
              for (final r in _reasons) (id: r['id']?.toString() ?? '', label: (r['name'] ?? r['label'] ?? '').toString()),
            ],
            selectedId: _form.reasonId,
            onSelected: (id) => _edit((f) => f.copyWith(reasonId: id)),
          ),

        if (_visible('range')) ...[
          _rangeRow('hrm_post_edit.from_at'.tr(), true),
          _rangeRow('hrm_post_edit.to_at'.tr(), false),
        ],

        if (_visible('dates')) ...[
          _shiftDateRow('hrm_post_edit.from_date'.tr(), true),
          _shiftDateRow('hrm_post_edit.to_date'.tr(), false),
        ],

        if (_visible('shift'))
          _picker(
            label: 'hrm_post_edit.shift'.tr(),
            valueText: shiftName,
            pickTitle: 'hrm_post_edit.pick_shift'.tr(),
            options: [
              for (final s in _shifts) (id: s.id, label: s.code.isNotEmpty ? '${s.code} · ${s.name}' : s.name),
            ],
            selectedId: _form.requestedShiftId,
            onSelected: (id) => _edit((f) => f.copyWith(requestedShiftId: id)),
          ),

        if (_visible('punches')) ...[
          _label('hrm_post_edit.work_date'.tr()),
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              _form.punchDate.isEmpty ? '—' : _form.punchDate.split('-').reversed.join('/'),
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
            ),
          ),
          _label('hrm_post_edit.punch_kind'.tr()),
          Wrap(
            spacing: 8,
            children: [
              for (final k in const ['IN', 'OUT'])
                ChoiceChip(
                  key: ValueKey('post-edit-punch-$k'),
                  label: Text(k == 'IN' ? 'hrm_post_edit.punch_in'.tr() : 'hrm_post_edit.punch_out'.tr()),
                  selected: _form.punchKind == k,
                  onSelected: _saving ? null : (_) => _edit((f) => f.copyWith(punchKind: k)),
                ),
            ],
          ),
          const SizedBox(height: 10),
          _label('hrm_post_edit.punch_time'.tr()),
          _box(
            icon: LucideIcons.clock,
            text: _form.punchTime.isEmpty ? 'hrm_post_edit.pick_time'.tr() : _form.punchTime,
            onTap: _saving ? null : _pickPunchTime,
          ),
          const SizedBox(height: 12),
        ],

        if (_visible('destination')) ...[
          _label('hrm_post_edit.destination'.tr()),
          TextField(
            key: const ValueKey('post-edit-destination'),
            controller: _destCtrl,
            enabled: !_saving,
            onChanged: (v) => _edit((f) => f.copyWith(destination: v)),
            decoration: _decoration(),
          ),
          const SizedBox(height: 12),
        ],

        if (_visible('amount')) ...[
          _label('hrm_post_edit.amount'.tr()),
          TextField(
            key: const ValueKey('post-edit-amount'),
            controller: _amountCtrl,
            enabled: !_saving,
            keyboardType: TextInputType.number,
            inputFormatters: [MoneyInputFormatter(), FilteringTextInputFormatter.deny(RegExp(r'[-]'))],
            onChanged: (v) => _edit((f) => f.copyWith(approvedAmount: parseMoney(v).round())),
            decoration: _decoration(),
          ),
          if (_requestedAmount != null && _requestedAmount > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'hrm_post_edit.requested_amount'.tr(args: {'amount': formatMoney(_requestedAmount)}),
                style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
              ),
            ),
          const SizedBox(height: 12),
        ],

        if (_visible('description')) ...[
          _label('hrm_post_edit.description'.tr()),
          TextField(
            key: const ValueKey('post-edit-description'),
            controller: _descCtrl,
            enabled: !_saving,
            maxLines: 3,
            maxLength: 2000,
            onChanged: (v) => _edit((f) => f.copyWith(description: v)),
            decoration: _decoration().copyWith(counterText: ''),
          ),
          const SizedBox(height: 12),
        ],

        const Divider(height: 24),
        _label('hrm_post_edit.edit_reason'.tr(), required: true),
        TextField(
          key: const ValueKey('post-edit-reason'),
          controller: _reasonCtrl,
          enabled: !_saving,
          maxLines: 3,
          maxLength: 2000,
          onChanged: (_) => setState(() {
            _preview = null;
            _error = null;
          }),
          decoration: _decoration(hint: 'hrm_post_edit.edit_reason_hint'.tr()).copyWith(counterText: ''),
        ),

        if (_preview != null) ...[
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('post-approval-edit-preview'),
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: WebPalette.neutral100Xeef2ff,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: WebPalette.info200Xc7d2fe),
            ),
            child: HrmPostApprovalChangesView(
              changes: _preview!.allChanges,
              consequences: _preview!.allConsequences,
              consequencesTitle: 'hrm_post_edit.consequences_preview'.tr(),
              showEmptyConsequences: true,
            ),
          ),
        ],

        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('post-edit-preview-btn'),
                onPressed: (_previewing || _saving) ? null : _runPreview,
                icon: _previewing
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(LucideIcons.eye, size: 17),
                label: Text('hrm_post_edit.preview_btn'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ElevatedButton.icon(
                key: const ValueKey('post-edit-save-btn'),
                onPressed: (_previewing || _saving) ? null : _save,
                icon: _saving
                    ? const SizedBox(width: 15, height: 15, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(LucideIcons.save, size: 17),
                label: Text('hrm_post_edit.save_btn'.tr(), style: const TextStyle(fontWeight: FontWeight.w700)),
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
}
