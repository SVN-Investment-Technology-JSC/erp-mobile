import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/widgets/app_bottom_sheet.dart';
import '../data/hrm_absence_service.dart';
import '../domain/absence_logic.dart';
import '../domain/absence_models.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khoá lưu lý do dùng gần nhất trên máy này (cùng tên với web `hrm.absence.lastReasonId`).
const String kAbsenceLastReasonKey = 'hrm.absence.lastReasonId';

/// Người được tạo đơn hộ (luồng "Tạo đơn hộ"): đơn gửi kèm `employeeId` và `onBehalfReason`.
class AbsenceProxyTarget {
  final String employeeId;
  final String employeeName;
  final String employeeCode;

  /// Lý do tạo hộ đã nhập trước (ví dụ ở bước chọn nhân viên); rỗng thì người dùng nhập ngay trong biểu mẫu.
  final String onBehalfReason;

  const AbsenceProxyTarget({
    required this.employeeId,
    required this.employeeName,
    this.employeeCode = '',
    this.onBehalfReason = '',
  });
}

/// Mở biểu mẫu "Đơn vắng mặt". Trả về đơn vừa tạo, null khi đóng không gửi.
/// [preset] điền sẵn ngày và khoảng giờ (nút "Tạo đơn vắng mặt" ở ngày công); người dùng chỉ cần chọn lý do rồi gửi.
Future<HrmAbsenceRequest?> showAbsenceRequestSheet(
  BuildContext context, {
  AbsencePreset? preset,
  AbsenceProxyTarget? proxy,
  HrmAbsenceService? service,
}) {
  return showAppModalBottomSheet<HrmAbsenceRequest>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) =>
        AbsenceRequestSheet(preset: preset, proxy: proxy, service: service),
  );
}

class AbsenceRequestSheet extends StatefulWidget {
  final AbsencePreset? preset;
  final AbsenceProxyTarget? proxy;
  final HrmAbsenceService? service;

  const AbsenceRequestSheet({super.key, this.preset, this.proxy, this.service});

  @override
  State<AbsenceRequestSheet> createState() => _AbsenceRequestSheetState();
}

class _AbsenceRequestSheetState extends State<AbsenceRequestSheet> {
  late final HrmAbsenceService _service =
      widget.service ?? HrmAbsenceService.instance;
  final _descCtrl = TextEditingController();
  final _behalfCtrl = TextEditingController();

  late String _date;
  late String _from;
  late String _to;
  AbsenceShift? _shift;
  int _shiftToken = 0;

  List<AbsenceReason> _reasons = const [];
  bool _loadingReasons = true;
  bool _reasonsFailed = false;
  AbsenceReason? _reason;

  bool _submitting = false;
  String? _error;

  bool get _isProxy => widget.proxy != null;

  @override
  void initState() {
    super.initState();
    final p = widget.preset;
    final now = DateTime.now();
    _date = p?.date ?? _isoDate(now);
    _from = p?.from ?? '07:30';
    _to = p?.to ?? '08:30';
    _behalfCtrl.text = widget.proxy?.onBehalfReason ?? '';
    _loadReasons();
    _loadShift();
  }

  @override
  void dispose() {
    _descCtrl.dispose();
    _behalfCtrl.dispose();
    super.dispose();
  }

  static String _isoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Future<void> _loadReasons() async {
    try {
      final list = await _service.reasons();
      String? last;
      try {
        last = (await SharedPreferences.getInstance()).getString(
          kAbsenceLastReasonKey,
        );
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _reasons = list;
        _loadingReasons = false;
        _reasonsFailed = false;
        // Chỉ điền lý do gần nhất khi người dùng chưa chọn và lý do đó còn trong danh mục.
        if (_reason == null && last != null) {
          for (final r in list) {
            if (r.id == last) _reason = r;
          }
        }
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loadingReasons = false;
        _reasonsFailed = true;
      });
    }
  }

  /// Ca của ngày để báo sớm khoảng ngoài ca. Tạo hộ: bảng công tải về là của người đang đăng nhập nên bỏ qua,
  /// máy chủ kiểm ca khi gửi.
  Future<void> _loadShift() async {
    if (_isProxy) return;
    final token = ++_shiftToken;
    final shift = await _service.myShiftOn(_date);
    if (!mounted || token != _shiftToken) return;
    setState(() => _shift = shift);
  }

  TimeOfDay? _timeOf(String hhmm) {
    final m = absenceTimeToMinutes(hhmm);
    return m == null ? null : TimeOfDay(hour: m ~/ 60, minute: m % 60);
  }

  String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _pickDate() async {
    final current = DateTime.tryParse(_date) ?? DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(current.year - 1),
      lastDate: DateTime(current.year + 1, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _date = _isoDate(picked);
      _error = null;
    });
    _loadShift();
  }

  Future<void> _pickTime({required bool isFrom}) async {
    final picked = await showTimePicker(
      context: context,
      initialTime:
          _timeOf(isFrom ? _from : _to) ?? const TimeOfDay(hour: 7, minute: 30),
      builder: (ctx, child) => MediaQuery(
        data: MediaQuery.of(ctx).copyWith(alwaysUse24HourFormat: true),
        child: child ?? const SizedBox.shrink(),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isFrom) {
        _from = _hhmm(picked);
      } else {
        _to = _hhmm(picked);
      }
      _error = null;
    });
  }

  Future<void> _submit() async {
    final problem = absenceFormProblem(
      date: _date,
      from: _from,
      to: _to,
      shift: _shift,
      reason: _reason,
      description: _descCtrl.text,
      onBehalf: _isProxy,
      onBehalfReason: _behalfCtrl.text,
    );
    if (problem != null) {
      setState(() => _error = problem);
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final created = await _service.create(
        absencePayload(
          employeeId: widget.proxy?.employeeId,
          date: _date,
          from: _from,
          to: _to,
          reasonId: _reason!.id,
          description: _descCtrl.text,
          onBehalfReason: _isProxy ? _behalfCtrl.text : null,
        ),
      );
      if (!_isProxy) {
        try {
          await (await SharedPreferences.getInstance()).setString(
            kAbsenceLastReasonKey,
            _reason!.id,
          );
        } catch (_) {}
      }
      if (mounted) Navigator.of(context).pop(created);
    } on HrmAbsenceException catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = e.message;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _submitting = false;
          _error = 'hrm_absence.err.generic'.tr();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    return Container(
      constraints: BoxConstraints(maxHeight: media.size.height * 0.92),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: WebPalette.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
              child: Row(
                children: [
                  const Icon(
                    LucideIcons.userX,
                    size: 20,
                    color: WebPalette.danger500Xe11d48,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'hrm_absence.form.title'.tr(),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: WebPalette.neutral900,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      LucideIcons.x,
                      size: 22,
                      color: WebPalette.neutral500,
                    ),
                    tooltip: 'common.close'.tr(),
                    onPressed: _submitting
                        ? null
                        : () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral200),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (_isProxy) ..._buildProxy(),
                    _fieldLabel('hrm_absence.form.date'.tr()),
                    _PickerBox(
                      key: const ValueKey('absence-date'),
                      icon: LucideIcons.calendar,
                      text: _dateText(_date),
                      onTap: _submitting ? null : _pickDate,
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _fieldLabel('hrm_absence.form.from'.tr()),
                              _PickerBox(
                                key: const ValueKey('absence-from'),
                                icon: LucideIcons.clock,
                                text: _from,
                                onTap: _submitting
                                    ? null
                                    : () => _pickTime(isFrom: true),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _fieldLabel('hrm_absence.form.to'.tr()),
                              _PickerBox(
                                key: const ValueKey('absence-to'),
                                icon: LucideIcons.clock,
                                text: _to,
                                onTap: _submitting
                                    ? null
                                    : () => _pickTime(isFrom: false),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    _fieldLabel('hrm_absence.form.reason'.tr()),
                    _buildReasons(),
                    const SizedBox(height: 14),
                    _fieldLabel(
                      (_reason?.requiresDescription ?? false)
                          ? 'hrm_absence.form.description_required'.tr()
                          : 'hrm_absence.form.description'.tr(),
                    ),
                    TextField(
                      key: const ValueKey('absence-description'),
                      controller: _descCtrl,
                      enabled: !_submitting,
                      minLines: 2,
                      maxLines: 4,
                      textInputAction: TextInputAction.newline,
                      decoration: _inputDecoration(),
                      style: const TextStyle(fontSize: 14),
                      onChanged: (_) {
                        if (_error != null) setState(() => _error = null);
                      },
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        key: const ValueKey('absence-error'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: WebPalette.danger50Xfef2f2,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: WebPalette.danger100Xfecdd3),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Icon(
                              LucideIcons.circleAlert,
                              size: 18,
                              color: WebPalette.danger500,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _error!,
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  color: WebPalette.danger600Xb91c1c,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral200),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(),
                      child: Text(
                        'common.cancel'.tr(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      key: const ValueKey('absence-submit'),
                      onPressed: _submitting ? null : _submit,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: WebPalette.neutral900,
                        foregroundColor: Colors.white,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : Text(
                              'hrm_absence.form.submit'.tr(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildProxy() {
    final p = widget.proxy!;
    final who = p.employeeCode.isNotEmpty
        ? '${p.employeeName} (${p.employeeCode})'
        : p.employeeName;
    return [
      Container(
        key: const ValueKey('absence-proxy'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WebPalette.primary50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.primary300Xfde68a),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              LucideIcons.userPlus,
              size: 18,
              color: WebPalette.warning700Xb45309,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'hrm_absence.form.proxy_for'.tr(args: {'name': who}),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: WebPalette.warning800X92400e,
                ),
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 12),
      _fieldLabel('hrm_absence.form.proxy_reason'.tr()),
      TextField(
        key: const ValueKey('absence-proxy-reason'),
        controller: _behalfCtrl,
        enabled: !_submitting,
        decoration: _inputDecoration(),
        style: const TextStyle(fontSize: 14),
        onChanged: (_) {
          if (_error != null) setState(() => _error = null);
        },
      ),
      const SizedBox(height: 14),
    ];
  }

  Widget _buildReasons() {
    if (_loadingReasons) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
        ),
      );
    }
    if (_reasons.isEmpty) {
      return Container(
        key: const ValueKey('absence-no-reasons'),
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: WebPalette.neutral50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.neutral200),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                (_reasonsFailed
                        ? 'hrm_absence.form.reasons_failed'
                        : 'hrm_absence.form.reasons_empty')
                    .tr(),
                style: const TextStyle(
                  fontSize: 12.5,
                  color: WebPalette.neutral500,
                ),
              ),
            ),
            TextButton(
              onPressed: () {
                setState(() => _loadingReasons = true);
                _loadReasons();
              },
              child: Text('common.retry'.tr()),
            ),
          ],
        ),
      );
    }
    return Column(
      children: [
        for (final r in _reasons)
          _ReasonTile(
            key: ValueKey('absence-reason-${r.id}'),
            reason: r,
            selected: _reason?.id == r.id,
            onTap: _submitting
                ? null
                : () => setState(() {
                    _reason = r;
                    _error = null;
                  }),
          ),
      ],
    );
  }

  Widget _fieldLabel(String text) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 12.5,
        fontWeight: FontWeight.w700,
        color: WebPalette.neutral800,
      ),
    ),
  );

  InputDecoration _inputDecoration() => InputDecoration(
    isDense: true,
    filled: true,
    fillColor: WebPalette.neutral50,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: WebPalette.neutral300),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: WebPalette.neutral300),
    ),
  );

  String _dateText(String iso) {
    if (iso.length < 10) return iso;
    return '${iso.substring(8, 10)}/${iso.substring(5, 7)}/${iso.substring(0, 4)}';
  }
}

class _PickerBox extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? onTap;

  const _PickerBox({
    super.key,
    required this.icon,
    required this.text,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: double.infinity,
        constraints: const BoxConstraints(minHeight: 44),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: WebPalette.neutral50,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: WebPalette.neutral300),
        ),
        child: Row(
          children: [
            Icon(icon, size: 17, color: WebPalette.neutral500),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: WebPalette.neutral900,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReasonTile extends StatelessWidget {
  final AbsenceReason reason;
  final bool selected;
  final VoidCallback? onTap;

  const _ReasonTile({
    super.key,
    required this.reason,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final badge = absenceTreatmentBadge(reason.treatment);
    final (bg, fg) = switch (reason.treatment) {
      AbsenceTreatment.paid => (
        WebPalette.success50Xecfdf5,
        WebPalette.success700X047857,
      ),
      AbsenceTreatment.unpaid => (
        WebPalette.warning50Xfff7ed,
        WebPalette.warning600Xc2410c,
      ),
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: selected ? WebPalette.neutral100 : Colors.white,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected
                  ? WebPalette.neutral900
                  : WebPalette.neutral200,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? LucideIcons.circleDot
                    : LucideIcons.circle,
                size: 19,
                color: selected
                    ? WebPalette.neutral900
                    : WebPalette.neutral400,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  reason.name,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: WebPalette.neutral900,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: bg,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: fg,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
