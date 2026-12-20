import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/hrm_models.dart';
import '../../../data/models/hrm_personnel_decision_model.dart';
import '../../../data/services/hrm_service.dart';
import 'dialog_parts/decision_dialog_helpers.dart';
import 'dialog_parts/decision_employee_picker.dart';
import 'dialog_parts/decision_position_picker.dart';
import 'dialog_parts/decision_basic_info_form.dart';
import 'dialog_parts/decision_compare_card.dart';
import 'dialog_parts/decision_salary_form.dart';
import 'dialog_parts/decision_1office_sections.dart';
import '../../domain/decision_1office_rules.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../../../core/utils/error_handler.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/utils/money_input_formatter.dart';
import '../../../../../core/utils/salary_raise.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class PersonnelDecisionDialog extends StatefulWidget {
  final HrmPersonnelDecision? decision;
  final List<HrmEmployeeItem> employees;
  final List<HrmPositionItem> positions;
  final VoidCallback onSuccess;

  /// Loại chọn sẵn khi lập mới (vd. `REWARD`); bỏ trống là Điều chuyển như cũ.
  final String? initialType;

  const PersonnelDecisionDialog({
    super.key,
    this.decision,
    required this.employees,
    required this.positions,
    required this.onSuccess,
    this.initialType,
  });

  static Future<void> show(
    BuildContext context, {
    HrmPersonnelDecision? decision,
    required List<HrmEmployeeItem> employees,
    required List<HrmPositionItem> positions,
    required VoidCallback onSuccess,
    String? initialType,
  }) {
    return showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => PersonnelDecisionDialog(
        decision: decision,
        employees: employees,
        positions: positions,
        onSuccess: onSuccess,
        initialType: initialType,
      ),
    );
  }

  @override
  State<PersonnelDecisionDialog> createState() => _PersonnelDecisionDialogState();
}

class _PersonnelDecisionDialogState extends State<PersonnelDecisionDialog> {
  final _formKey = GlobalKey<FormState>();

  String _decisionType = 'TRANSFER';
  String _mode = 'REPLACE'; // 'REPLACE' (Thay thế) | 'CONCURRENT' (Kiêm nhiệm)
  String? _selectedEmployeeId;
  DateTime _effectiveDate = DateTime.now();
  late TextEditingController _reasonCtrl;
  String? _selectedPositionNodeId;

  bool _salaryChanged = false;
  late TextEditingController _baseSalaryCtrl;

  late final TextEditingController _pctCtrl = TextEditingController();
  late final TextEditingController _deltaCtrl = TextEditingController();

  Map<String, dynamic>? _appointmentContext;

  bool _isLoading = false;
  bool _employeeHasError = false;
  bool _positionHasError = false;

  // --- Quyết định chuẩn 1Office (khen thưởng, kỷ luật, tiếp nhận, chấm dứt HĐLĐ) ---
  /// Người được khen thưởng / bị kỷ luật.
  List<DecisionMemberDraft> _members = [];
  final TextEditingController _commonAmountCtrl = TextEditingController();
  /// Hình thức khen thưởng / kỷ luật, kiểu chấm dứt HĐLĐ.
  String _decisionForm = '';
  String _payrollMode = 'PAYROLL';
  /// Cách lưu: `RECORD` chỉ ghi nhận | `APPLY` duyệt rồi áp dụng.
  String _saveMode = 'RECORD';
  /// Lỗi lần bấm lưu gần nhất (hiện ngay trên nút lưu).
  List<String> _errors = const [];

  /// Người lập xem được lương (máy chủ `canSeeSalaryFields`): mới nhập tiền, đổi lương.
  bool get _seesSalary => HrmCapabilities.instance.any(const ['hrm.salary.read', 'hrm.manage', 'tenant.manage']);

  bool get _is1Office => kDecision1OfficeTypes.contains(_decisionType);
  bool get _isMember => isMemberDecisionType(_decisionType);
  bool get _isTermination => _decisionType == 'TERMINATION';
  bool get _editing => widget.decision != null;

  Map<String, String> get _typeLabels => {
    'TRANSFER': 'hrm_decisions.type_transfer'.tr(),
    'APPOINT': 'hrm_decisions.type_appoint'.tr(),
    'PROMOTE': 'hrm_decisions.type_promote'.tr(),
    'CONCURRENT': 'hrm_decisions.type_concurrent'.tr(),
    'DISMISS': 'hrm_decisions.type_dismiss'.tr(),
    'REVOKE': 'hrm_decisions.type_revoke'.tr(),
    'SALARY_ADJUST': 'hrm_decisions.type_salary_adjust'.tr(),
    'REWARD': 'hrm_decisions.type_reward'.tr(),
    'DISCIPLINE': 'hrm_decisions.type_discipline'.tr(),
    'RECEPTION': 'hrm_decisions.type_reception'.tr(),
    'TERMINATION': 'hrm_decisions.type_termination'.tr(),
  };

  @override
  void initState() {
    super.initState();
    final d = widget.decision;
    _decisionType = d?.decisionType ?? 'TRANSFER';
    if (!_typeLabels.containsKey(_decisionType)) _decisionType = 'TRANSFER';
    _mode = _decisionType == 'CONCURRENT' ? 'CONCURRENT' : 'REPLACE';

    _selectedEmployeeId = d?.employeeId;
    if (_selectedEmployeeId == null && widget.employees.isNotEmpty) {
      _selectedEmployeeId = widget.employees.first.id;
    }
    _effectiveDate = d != null && d.effectiveDate.isNotEmpty
        ? DateTime.tryParse(d.effectiveDate) ?? DateTime.now()
        : DateTime.now();
    _reasonCtrl = TextEditingController(text: d?.reason ?? '');
    _selectedPositionNodeId = d?.toPositionNodeId;

    _salaryChanged = (d?.salaryChanged ?? false) || _salaryOnly;
    _baseSalaryCtrl = TextEditingController(
      text: d?.toBaseSalary != null ? moneyInputText(d!.toBaseSalary!.toInt(), zeroAsEmpty: false) : '',
    );

    if (d != null && _is1Office) {
      // Sửa quyết định chuẩn 1Office: nạp người, số tiền, hình thức như web `decisionToForm`.
      _members = [
        for (final m in d.members) DecisionMemberDraft(m.employeeId, m.amount != null ? moneyInputText(m.amount!) : ''),
      ];
      _decisionForm = d.decisionForm ?? '';
      _payrollMode = d.payrollMode ?? 'PAYROLL';
      _saveMode = d.status == 'RECORDED' ? 'RECORD' : 'APPLY';
    } else if (d == null) {
      _saveMode = 'RECORD';
    }

    if (d == null && widget.initialType != null && _typeLabels.containsKey(widget.initialType)) {
      _applyType(widget.initialType!);
    }

    if (_selectedEmployeeId != null && !_isMember) {
      _loadAppointmentContext(_selectedEmployeeId!);
    }
  }

  @override
  void dispose() {
    _reasonCtrl.dispose();
    _baseSalaryCtrl.dispose();
    _pctCtrl.dispose();
    _deltaCtrl.dispose();
    _commonAmountCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadAppointmentContext(String empId) async {
    final ctx = await HrmService().getAppointmentContext(empId);
    if (mounted) {
      setState(() {
        _appointmentContext = ctx;
        // Đổi nhân viên thì mức hiện tại đổi: xoá hai ô tăng đã tính.
        _pctCtrl.clear();
        _deltaCtrl.clear();
      });
    }
  }

  /// Mức lương đang áp dụng: hồ sơ lương trong ngữ cảnh bổ nhiệm, không có thì lương trên hồ sơ nhân viên.
  num? get _ctxSalary {
    final fromContext = _appointmentContext?['salary']?['baseSalary'];
    if (fromContext is num) return fromContext;
    final base = _selectedEmployee?.baseSalary;
    return base != null && base > 0 ? base : null;
  }

  /// Một trong ba ô (mức mới, %, tăng thêm) vừa được sửa: tính lại hai ô còn lại.
  void _onRaiseEdited(SalaryRaiseField field) {
    final value = switch (field) {
      SalaryRaiseField.base => _baseSalaryCtrl.text,
      SalaryRaiseField.pct => _pctCtrl.text,
      SalaryRaiseField.delta => _deltaCtrl.text,
    };
    final next = linkSalaryFields(
      usableCurrentSalary(_ctxSalary),
      field,
      value,
      SalaryRaiseValues(base: _baseSalaryCtrl.text, pct: _pctCtrl.text, delta: _deltaCtrl.text),
    );
    setState(() {
      if (field != SalaryRaiseField.base && _baseSalaryCtrl.text != next.base) _baseSalaryCtrl.text = next.base;
      if (field != SalaryRaiseField.pct && _pctCtrl.text != next.pct) _pctCtrl.text = next.pct;
      if (field != SalaryRaiseField.delta && _deltaCtrl.text != next.delta) _deltaCtrl.text = next.delta;
    });
  }

  bool get _isPositionChanging =>
      _decisionType == 'APPOINT' ||
      _decisionType == 'PROMOTE' ||
      _decisionType == 'TRANSFER' ||
      _decisionType == 'CONCURRENT';

  /// Điều chỉnh lương: chỉ đổi mức lương, luôn lập để duyệt.
  bool get _salaryOnly => _decisionType == 'SALARY_ADJUST';

  bool get _showsTargetPosition =>
      _isPositionChanging || _decisionType == 'REVOKE' || _decisionType == 'RECEPTION';

  /// Đổi loại quyết định, điền sẵn mặc định hợp lý như web `changeType` (khen thưởng tiền mặt cộng vào lương, kỷ luật
  /// khiển trách, chấm dứt HĐLĐ do người lao động xin nghỉ); chuyển qua lại giữa một người và nhiều người giữ người đầu.
  void _changeType(String newType) {
    final wasMembers = _isMember;
    final firstEmployee = wasMembers ? (_members.isEmpty ? null : _members.first.employeeId) : _selectedEmployeeId;
    setState(() => _applyType(newType));
    if (wasMembers && !isMemberDecisionType(newType) && firstEmployee != null) _loadAppointmentContext(firstEmployee);
  }

  /// Phần đổi trạng thái của [_changeType] (dùng cả khi mở hộp với loại chọn sẵn).
  void _applyType(String newType) {
    final wasMembers = _isMember;
    final firstEmployee = wasMembers ? (_members.isEmpty ? null : _members.first.employeeId) : _selectedEmployeeId;
    if (newType == 'SALARY_ADJUST') {
      _salaryChanged = true;
    } else if (_decisionType == 'SALARY_ADJUST') {
      _salaryChanged = false;
    }
    if (isMemberDecisionType(newType)) {
      if (newType != _decisionType) _decisionForm = defaultDecisionForm(newType, seesSalary: _seesSalary);
      if (!wasMembers) _members = firstEmployee != null ? [DecisionMemberDraft(firstEmployee)] : [];
      _salaryChanged = false;
      _payrollMode = 'PAYROLL';
      if (decisionFormHasMoney(newType, _decisionForm)) _saveMode = 'APPLY';
    } else {
      _selectedEmployeeId = firstEmployee;
      _decisionForm = newType == 'TERMINATION' ? defaultDecisionForm(newType, seesSalary: _seesSalary) : '';
    }
    if (newType == 'TERMINATION') {
      _saveMode = 'APPLY';
      _salaryChanged = false;
    }
    if (!_showsTargetPositionFor(newType)) _selectedPositionNodeId = null;
    _decisionType = newType;
    _mode = (newType == 'CONCURRENT') ? 'CONCURRENT' : 'REPLACE';
    _errors = const [];
  }

  static bool _showsTargetPositionFor(String type) =>
      const ['APPOINT', 'PROMOTE', 'TRANSFER', 'CONCURRENT', 'REVOKE', 'RECEPTION'].contains(type);

  String _dateStr(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  Decision1OfficeDraft get _draft1Office => Decision1OfficeDraft(
        type: _decisionType,
        employeeId: _selectedEmployeeId ?? '',
        members: _members,
        commonAmountText: _commonAmountCtrl.text,
        decisionForm: _decisionForm,
        payrollMode: _payrollMode,
        mode: _saveMode,
        effectiveDate: _dateStr(_effectiveDate),
        reason: _reasonCtrl.text,
        toPositionNodeId: _selectedPositionNodeId ?? '',
        salaryChanged: _seesSalary && _salaryChanged,
        toBaseSalaryText: _baseSalaryCtrl.text,
      );

  /// Lưu bốn loại chuẩn 1Office: kiểm như web + máy chủ trước khi gửi, báo lỗi máy chủ bằng lời của máy chủ.
  Future<void> _submit1Office() async {
    final draft = _draft1Office;
    final hasAccount = _appointmentContext?['hasAccount'];
    final errors = validateDecision1Office(
      draft,
      hasAccount: _decisionType == 'RECEPTION' && hasAccount is bool ? hasAccount : null,
    );
    setState(() {
      _errors = errors;
      _employeeHasError = !_isMember && draft.employeeId.isEmpty;
      _positionHasError = _decisionType == 'RECEPTION' && draft.toPositionNodeId.isEmpty;
    });
    if (errors.isNotEmpty) return;
    setState(() => _isLoading = true);
    try {
      final d = widget.decision;
      if (d != null) {
        await HrmService().updatePersonnelDecision(
          d.id,
          buildDecision1OfficeUpdate(draft, withSalary: _seesSalary, version: d.version),
        );
      } else {
        await HrmService().createPersonnelDecision(buildDecision1OfficePayload(draft, withSalary: _seesSalary));
      }
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      widget.onSuccess();
      messenger.showSnackBar(
        SnackBar(
          backgroundColor: WebPalette.success600X059669,
          content: Text(d != null
              ? 'Đã cập nhật quyết định'
              : (draft.mode == 'APPLY'
                  ? 'Đã lập quyết định, chờ duyệt để áp dụng'
                  : 'Đã ghi nhận quyết định vào lịch sử công tác')),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _errors = [ApiErrorHandler.parse(e, defaultMessage: 'Không lưu được quyết định')]);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  HrmEmployeeItem? get _selectedEmployee {
    if (_selectedEmployeeId == null) return null;
    try {
      return widget.employees.firstWhere((e) => e.id == _selectedEmployeeId);
    } catch (_) {
      return null;
    }
  }

  HrmPositionItem? get _selectedPosition {
    if (_selectedPositionNodeId == null) return null;
    try {
      return widget.positions.firstWhere((p) => p.id == _selectedPositionNodeId);
    } catch (_) {
      return null;
    }
  }

  Future<void> _submit() async {
    if (_is1Office) {
      _formKey.currentState!.validate();
      return _submit1Office();
    }
    if (!_formKey.currentState!.validate()) return;
    if (_selectedEmployeeId == null || _selectedEmployeeId!.isEmpty) {
      setState(() => _employeeHasError = true);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('hrm_decisions.employee_required'.tr())),
      );
      return;
    }

    if (_showsTargetPosition && _decisionType != 'REVOKE') {
      if (_selectedPositionNodeId == null || _selectedPositionNodeId!.isEmpty) {
        setState(() => _positionHasError = true);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('hrm_decisions.position_required'.tr())),
        );
        return;
      }
    }

    if (_salaryOnly && (tryParseMoney(_baseSalaryCtrl.text) ?? 0) <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('hrm_decisions.salary_required'.tr())),
      );
      return;
    }

    setState(() => _isLoading = true);
    try {
      final dateStr =
          '${_effectiveDate.year.toString().padLeft(4, '0')}-${_effectiveDate.month.toString().padLeft(2, '0')}-${_effectiveDate.day.toString().padLeft(2, '0')}';

      final finalType = _mode == 'CONCURRENT' ? 'CONCURRENT' : _decisionType;

      final payload = <String, dynamic>{
        'decisionType': finalType,
        'employeeId': _selectedEmployeeId,
        'effectiveDate': dateStr,
        'reason': _reasonCtrl.text.trim(),
        'toPositionNodeId': _showsTargetPosition ? _selectedPositionNodeId : null,
        'salaryChanged': _salaryChanged,
        if (_salaryChanged) 'toBaseSalary': tryParseMoney(_baseSalaryCtrl.text),
        if (_salaryOnly) 'mode': 'APPLY',
      };

      if (widget.decision != null) {
        await HrmService().updatePersonnelDecision(widget.decision!.id, payload);
      } else {
        await HrmService().createPersonnelDecision(payload);
      }

      if (mounted) {
        Navigator.pop(context);
        widget.onSuccess();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: WebPalette.success600X059669,
            content: Text(widget.decision != null
                ? 'hrm_decisions.update_success'.tr()
                : 'hrm_decisions.create_success'.tr()),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            backgroundColor: WebPalette.danger500,
            content: Text('hrm_decisions.save_error'.tr(args: {'error': '$e'})),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final emp = _selectedEmployee;
    final pos = _selectedPosition;

    // Tính toán Trước / Sau
    final beforePosition = emp?.position.isNotEmpty == true ? emp!.position : '----';
    final afterPosition = _decisionType == 'DISMISS'
        ? 'hrm_decisions.type_dismiss'.tr()
        : _decisionType == 'REVOKE'
            ? 'hrm_decisions.type_revoke'.tr()
            : (pos?.title ?? '----');
    final isPosChanged = afterPosition != '----' && afterPosition != beforePosition;

    final beforeUnit = emp?.department.isNotEmpty == true ? emp!.department : '----';
    final afterUnit = _showsTargetPosition
        ? (pos?.departmentName ?? (beforeUnit != '----' ? beforeUnit : '----'))
        : beforeUnit;
    final isUnitChanged = afterUnit != '----' && afterUnit != beforeUnit;

    // Lương cơ bản Trước / Sau (1:1 Web)
    final num? ctxSalary = _ctxSalary;

    final beforeSalary = ctxSalary != null ? formatDecisionMoney(ctxSalary.toInt().toString()) : '----';
    final afterSalary = _salaryChanged
        ? (_baseSalaryCtrl.text.trim().isNotEmpty
            ? formatDecisionMoney(_baseSalaryCtrl.text)
            : '----')
        : beforeSalary;
    final isSalaryChanged = _salaryChanged && afterSalary != beforeSalary;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.92,
      ),
      margin: EdgeInsets.only(bottom: bottomInset),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Column(
        children: [
          // Drag handle
          Center(
            child: Container(
              margin: const EdgeInsets.only(top: 10, bottom: 6),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: WebPalette.neutral300,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),

          // Header (Matching Web 1:1)
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 6, 12, 12),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.decision != null
                        ? 'hrm_decisions.dialog_edit_title'.tr(args: {'no': widget.decision?.decisionNo ?? ''})
                        : 'hrm_decisions.dialog_create_title'.tr(),
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: WebPalette.neutral900,
                    ),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.pop(context),
                  icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
          ),

          const Divider(height: 1, color: WebPalette.neutral200),

          // Scrollable Form Body
          Expanded(
            child: Form(
              key: _formKey,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 1. NHÂN VIÊN (khen thưởng / kỷ luật chọn nhiều người ở khung riêng bên dưới)
                    if (!_isMember) ...[
                    IgnorePointer(
                      // Sửa quyết định chuẩn 1Office không đổi nhân viên (web khoá ô này).
                      ignoring: _editing && _is1Office,
                      child: DecisionEmployeePicker(
                      employees: widget.employees,
                      selectedEmployeeId: _selectedEmployeeId,
                      hasError: _employeeHasError,
                      onSelectEmployee: (employee) {
                        setState(() {
                          _selectedEmployeeId = employee.id;
                          _employeeHasError = false;
                        });
                        _loadAppointmentContext(employee.id);
                      },
                      onClear: () {
                        setState(() {
                          _selectedEmployeeId = null;
                        });
                      },
                    ),
                    ),
                    const SizedBox(height: 14),
                    ],

                    // 2. LOẠI QUYẾT ĐỊNH, NGÀY HIỆU LỰC, HÌNH THỨC, LÝ DO, INFO BANNER
                    DecisionBasicInfoForm(
                      decisionType: _decisionType,
                      onDecisionTypeChanged: _changeType,
                      typeLocked: _editing && _is1Office,
                      showInfoBanner: !_is1Office,
                      effectiveDateLabel: _isTermination ? 'Nghỉ việc từ ngày' : null,
                      effectiveDate: _effectiveDate,
                      onEffectiveDateChanged: (newDate) {
                        setState(() => _effectiveDate = newDate);
                      },
                      isPositionChanging: _isPositionChanging,
                      mode: _mode,
                      onModeChanged: (newMode) {
                        setState(() {
                          _mode = newMode;
                          if (newMode == 'CONCURRENT') {
                            _decisionType = 'CONCURRENT';
                          } else if (_decisionType == 'CONCURRENT') {
                            _decisionType = 'APPOINT';
                          }
                        });
                      },
                      reasonCtrl: _reasonCtrl,
                      typeLabels: _typeLabels,
                    ),
                    const SizedBox(height: 14),

                    // 2b. KHEN THƯỞNG / KỶ LUẬT: người, hình thức, tiền, thanh toán
                    if (_isMember) ...[
                      DecisionMemberSection(
                        type: _decisionType,
                        employees: widget.employees,
                        members: _members,
                        hasError: _errors.isNotEmpty && _members.isEmpty,
                        onMembersChanged: (list) => setState(() => _members = list),
                        decisionForm: _decisionForm,
                        onFormChanged: (v) => setState(() {
                          _decisionForm = v;
                          if (decisionFormHasMoney(_decisionType, v) && _payrollMode == 'PAYROLL') _saveMode = 'APPLY';
                        }),
                        commonAmountCtrl: _commonAmountCtrl,
                        onCommonAmountChanged: () => setState(() {}),
                        payrollMode: _payrollMode,
                        onPayrollModeChanged: (v) => setState(() {
                          _payrollMode = v;
                          if (v == 'PAYROLL') _saveMode = 'APPLY';
                        }),
                        seesSalary: _seesSalary,
                      ),
                      const SizedBox(height: 14),
                    ],

                    // 2c. CHẤM DỨT HĐLĐ: kiểu chấm dứt và việc hệ thống sẽ làm
                    if (_isTermination) ...[
                      buildDecisionFieldLabel('Kiểu chấm dứt'),
                      DecisionChoicePills(
                        options: kTerminationKindLabels,
                        value: _decisionForm,
                        onChanged: (v) => setState(() => _decisionForm = v),
                      ),
                      const SizedBox(height: 14),
                    ],

                    // 3. CHỨC DANH MỚI
                    if (_showsTargetPosition && _decisionType != 'REVOKE') ...[
                      DecisionPositionPicker(
                        positions: widget.positions,
                        selectedPositionNodeId: _selectedPositionNodeId,
                        hasError: _positionHasError,
                        onSelectPosition: (posItem) {
                          setState(() {
                            _selectedPositionNodeId = posItem.id;
                            _positionHasError = false;
                          });
                        },
                        onClear: () {
                          setState(() {
                            _selectedPositionNodeId = null;
                          });
                        },
                      ),
                      const SizedBox(height: 14),
                    ],

                    // 4. KHUNG SO SÁNH "TRƯỚC / SAU" (Matching Web 1:1)
                    if (!_isMember && !_isTermination) ...[
                    DecisionCompareCard(
                      beforePosition: beforePosition,
                      afterPosition: afterPosition,
                      isPosChanged: isPosChanged,
                      beforeUnit: beforeUnit,
                      afterUnit: afterUnit,
                      isUnitChanged: isUnitChanged,
                      beforeSalary: beforeSalary,
                      afterSalary: afterSalary,
                      isSalaryChanged: isSalaryChanged,
                      salaryOnly: _salaryOnly,
                    ),
                    const SizedBox(height: 14),
                    ],

                    // 5. KHUNG ĐIỀU CHỈNH LƯƠNG (mức hiện tại, tăng %, loại lương, lương cơ bản mới)
                    if (!_isMember && !_isTermination && (!_is1Office || _seesSalary))
                    DecisionSalaryForm(
                      salaryChanged: _salaryChanged,
                      alwaysChanged: _salaryOnly,
                      onSalaryChangedToggle: (val) {
                        setState(() => _salaryChanged = val);
                      },
                      currentSalary: usableCurrentSalary(ctxSalary),
                      pctCtrl: _pctCtrl,
                      deltaCtrl: _deltaCtrl,
                      onPctChanged: () => _onRaiseEdited(SalaryRaiseField.pct),
                      onDeltaChanged: () => _onRaiseEdited(SalaryRaiseField.delta),
                      baseSalaryCtrl: _baseSalaryCtrl,
                      onBaseSalaryChanged: () => _onRaiseEdited(SalaryRaiseField.base),
                    ),
                    const SizedBox(height: 14),

                    // 6. CÁCH LƯU (loại chuẩn 1Office): chỉ ghi nhận hoặc duyệt rồi áp dụng; sửa thì không đổi được
                    if (_is1Office) ...[
                      DecisionSaveModeSelector(
                        type: _decisionType,
                        mode: _saveMode,
                        isMember: _isMember,
                        moneyToPayroll: _isMember &&
                            decisionFormHasMoney(_decisionType, _decisionForm) &&
                            _payrollMode == 'PAYROLL',
                        onChanged: _editing ? null : (v) => setState(() => _saveMode = v),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (_errors.isNotEmpty)
                      Container(
                        key: const Key('decisionFormErrors'),
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: WebPalette.danger50Xfef2f2,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: WebPalette.danger100Xfecaca),
                        ),
                        child: Text(
                          _errors.map((e) => '• $e').join('\n'),
                          style: const TextStyle(fontSize: 12, color: WebPalette.danger600Xb91c1c, height: 1.4),
                        ),
                      ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          ),

          // Footer (Matching Web 1:1: Đóng + Tạo quyết định [Gold/Yellow])
          Container(
            padding: EdgeInsets.fromLTRB(16, 12, 16, MediaQuery.of(context).padding.bottom + 12),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(top: BorderSide(color: WebPalette.neutral200)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: WebPalette.neutral300),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: Text('common.close'.tr(), style: TextStyle(color: WebPalette.neutral700, fontWeight: FontWeight.w600)),
                ),
                const SizedBox(width: 10),
                ElevatedButton(
                  onPressed: _isLoading ? null : _submit,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: WebPalette.primary600Xeab308, // Web Yellow/Gold
                    foregroundColor: WebPalette.warning950X451a03,
                    elevation: 0,
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                  ),
                  child: _isLoading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(color: WebPalette.warning950X451a03, strokeWidth: 2),
                        )
                      : Text(
                          widget.decision != null ? 'hrm_decisions.save_changes'.tr() : 'hrm_decisions.create_decision'.tr(),
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
