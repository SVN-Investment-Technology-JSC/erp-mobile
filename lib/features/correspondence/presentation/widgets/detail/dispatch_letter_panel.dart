import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../domain/repositories/i_correspondence_repository.dart';
import 'cancel_letter_dialog.dart';
import 'letter_action_buttons.dart';
import 'units_picker_view.dart';
import 'step_choice_field.dart';
import 'catalog_picker_field.dart';
import 'workflow_preview_view.dart';
import '../../../utils/correspondence_flow_logic.dart';
import '../../../utils/correspondence_letter_logic.dart';
import '../dialogs/return_letter_dialog.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Panel "Phân loại và chuyển bước" của văn thư với công văn đến (web `DispatchForm`): chọn loại văn bản, độ khẩn,
/// độ mật, quy trình; bước kế tiếp theo quy trình áp dụng quyết định có phải chọn phòng ban (cả phòng hay một người
/// xử lý), phòng ban cố định, hay chọn người duyệt.
class DispatchLetterPanel extends StatefulWidget {
  final LetterDetail letter;
  final CorrespondenceConfig config;
  final CorrespondenceDirectory directory;
  /// Được thêm nhanh danh mục bằng nút "+"; mục mới báo lên để màn hình có ngay.
  final bool canQuickAdd;
  final ValueChanged<CatalogItem>? onCatalogAdded;
  /// Kho dữ liệu dùng cho người duyệt bước sắp tới; mặc định là kho thật (chỉ đổi khi kiểm thử).
  final ICorrespondenceRepository? repository;
  final Future<void> Function(Map<String, dynamic> body) onDispatch;
  final Future<void> Function(Map<String, dynamic> body) onReturn;
  final Future<void> Function(String reason) onCancel;

  const DispatchLetterPanel({
    super.key,
    required this.letter,
    required this.config,
    required this.directory,
    this.canQuickAdd = false,
    this.onCatalogAdded,
    this.repository,
    required this.onDispatch,
    required this.onReturn,
    required this.onCancel,
  });

  @override
  State<DispatchLetterPanel> createState() => _DispatchLetterPanelState();
}

class _DispatchLetterPanelState extends State<DispatchLetterPanel> {
  final TextEditingController _noteController = TextEditingController();
  List<UnitPick> _selectedUnits = [];
  String? _dueDate;
  bool _isSubmitting = false;
  late final StepChoiceController _choice;
  late String _kind;
  late String _urgency;
  late String _confidentiality;
  late String _workflowId;
  CorrespondenceConfig? _configOverride;

  CorrespondenceConfig get _config => _configOverride ?? widget.config;

  /// Bước kế tiếp theo phân loại đang chọn (web `useNextStep`).
  NextStepPlan get _plan => NextStepPlan.of(
        widget.letter,
        _config,
        kind: _kind,
        urgency: _urgency,
        confidentiality: _confidentiality,
        workflowId: _workflowId,
      );

  /// Chỉ chọn phòng ban khi bước kế tiếp của quy trình là "Phòng ban xử lý" chưa khoá phòng (web `needsUnits`).
  /// Không có cấu hình quy trình (chưa tải được) thì theo thanh tiến trình như trước.
  bool get _needsUnits {
    if (_config.workflows.isEmpty) return CorrespondenceLetterLogic.dispatchNeedsUnits(widget.letter);
    return _plan.needsUnits;
  }

  @override
  void initState() {
    super.initState();
    final l = widget.letter;
    _kind = l.kind;
    _urgency = l.urgency;
    _confidentiality = l.confidentiality;
    _workflowId = l.chosenWorkflowId ?? '';
    _dueDate = l.directive?.dueOn ?? l.dueOn ?? CorrespondenceDateUtils.localToday();
    _selectedUnits = _initialUnits();
    _choice = StepChoiceController(letterId: l.id, repository: widget.repository)..addListener(_onChoiceChanged);
    _choice.load(kind: _kind);
  }

  /// Phòng cố định của bước đầu (nếu không có bút phê), không thì gợi ý theo bút phê / lượt giao trước / loại văn bản.
  List<UnitPick> _initialUnits() {
    final l = widget.letter;
    final plan = _plan;
    final up = plan.upcoming;
    if (up != null && plan.fixed && !(l.directive != null && l.directive!.units.isNotEmpty)) {
      final fixed = CorrespondenceFlowLogic.fixedUnitPicks(up, widget.directory);
      if (fixed.isNotEmpty) return fixed;
    }
    return CorrespondenceFlowLogic.suggestedUnits(
      _config,
      widget.directory,
      _kind,
      assignments: l.assignments,
      directive: l.directive,
    );
  }

  void _onChoiceChanged() {
    if (mounted) setState(() {});
  }

  void _onKindChanged(String value) {
    setState(() {
      _kind = value;
      // Chưa chọn phòng nào thì gợi ý phòng ban của loại văn bản (web `changeKind`).
      if (_selectedUnits.isEmpty) {
        _selectedUnits = CorrespondenceFlowLogic.suggestedUnits(_config, widget.directory, value);
      }
    });
    _choice.load(kind: value);
  }

  void _onCatalogAdded(CatalogItem item) {
    setState(() => _configOverride = _config.withCatalogItem(item));
    widget.onCatalogAdded?.call(item);
  }

  @override
  void dispose() {
    _noteController.dispose();
    _choice
      ..removeListener(_onChoiceChanged)
      ..dispose();
    super.dispose();
  }

  Future<void> _handleReturn() async {
    // Nơi trả về, bước, phòng ban làm lại và lý do: chọn trong hộp thoại dùng chung (như web).
    final body = await ReturnLetterDialog.show(context, widget.letter);
    if (body == null || !mounted) return;
    setState(() => _isSubmitting = true);
    try {
      await widget.onReturn(body);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _handleCancel() async {
    final reason = await CancelLetterDialog.show(context, displayNo: widget.letter.displayNo);
    if (reason != null && reason.isNotEmpty) {
      setState(() => _isSubmitting = true);
      try {
        await widget.onCancel(reason);
      } finally {
        if (mounted) setState(() => _isSubmitting = false);
      }
    }
  }

  Future<void> _submitDispatch() async {
    final needsUnits = _needsUnits;
    if (_kind.isEmpty || _urgency.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.panel.classify_required'.tr())));
      return;
    }
    if (_config.workflows.isNotEmpty && CorrespondenceFlowLogic.plannedWorkflow(_config, widget.letter.direction, _kind, urgency: _urgency, confidentiality: _confidentiality, workflowId: _workflowId) == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.workflow.none_for_flow'.tr())));
      return;
    }
    if (_choice.blocks) {
      if (!_choice.loading) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.step_choice.required'.tr())));
      }
      return;
    }
    if (needsUnits && _selectedUnits.isEmpty && (_config.workflows.isEmpty || _plan.unitsRequired)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.panel.units_required'.tr())));
      return;
    }
    if (needsUnits && _selectedUnits.isNotEmpty && !_selectedUnits.any((u) => u.role == 'lead')) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.picker.lead_required'.tr())));
      return;
    }
    if (needsUnits && CorrespondenceFlowLogic.missingHandler(_config, _selectedUnits)) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('correspondence.panel.handler_required'.tr())));
      return;
    }
    setState(() => _isSubmitting = true);
    try {
      await widget.onDispatch(CorrespondenceLetterLogic.withAssignee({
        'kind': _kind,
        'urgency': _urgency,
        'confidentiality': _confidentiality,
        if (_workflowId.isNotEmpty) 'workflowId': _workflowId,
        'note': _noteController.text.trim(),
        'dueOn': _dueDate,
        if (needsUnits && _selectedUnits.isNotEmpty)
          'units': _selectedUnits.map((u) => {
            'unitId': u.unitId,
            if (u.handlerUserId.isNotEmpty) 'handlerUserId': u.handlerUserId,
            'role': u.role,
          }).toList(),
      }, _choice.assigneeOrNull));
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  /// Bước kế tiếp là phòng ban xử lý đã khoá phòng: hiện phòng giao cố định theo quy trình (không chọn lại).
  Widget _buildFixedUnitsNote() {
    final plan = _plan;
    final up = plan.upcoming;
    if (up == null || !plan.locked) return const SizedBox.shrink();
    final byId = {for (final u in widget.directory.units) u.id: u.name};
    final roleLabel = {'lead': 'correspondence.assignment.role_lead'.tr(), 'support': 'correspondence.assignment.role_support'.tr(), 'info': 'correspondence.assignment.role_info'.tr()};
    final text = up.units
        .map((u) => '${byId[u.unitId] ?? 'correspondence.panel.unit_fallback'.tr()} (${(roleLabel[u.role] ?? u.role).toLowerCase()})')
        .join(', ');
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Text(
        'correspondence.panel.locked_units'.tr(args: {'units': text}),
        style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral300, width: 1.0),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            widget.letter.currentStepName ?? 'correspondence.panel.dispatch_title'.tr(),
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: WebPalette.info500,
            ),
          ),
          const SizedBox(height: 12),
          CatalogPickerField(
            label: 'correspondence.intake_dialog.kind_label'.tr(),
            kind: 'letter_type',
            catalog: _config.catalog,
            value: _kind,
            keep: widget.letter.kind,
            required: true,
            canAdd: widget.canQuickAdd,
            enabled: !_isSubmitting,
            onChanged: _onKindChanged,
            onAdded: _onCatalogAdded,
          ),
          const SizedBox(height: 10),
          CatalogPickerField(
            label: 'correspondence.intake_dialog.urgency_label'.tr(),
            kind: 'urgency',
            catalog: _config.catalog,
            value: _urgency,
            keep: widget.letter.urgency,
            required: true,
            canAdd: widget.canQuickAdd,
            enabled: !_isSubmitting,
            onChanged: (v) => setState(() => _urgency = v),
            onAdded: _onCatalogAdded,
          ),
          const SizedBox(height: 10),
          CatalogPickerField(
            label: 'correspondence.intake_dialog.confidentiality_label'.tr(),
            kind: 'confidentiality',
            catalog: _config.catalog,
            value: _confidentiality,
            keep: widget.letter.confidentiality,
            canAdd: widget.canQuickAdd,
            enabled: !_isSubmitting,
            onChanged: (v) => setState(() => _confidentiality = v),
            onAdded: _onCatalogAdded,
          ),
          const SizedBox(height: 12),
          WorkflowPreviewView(
            config: _config,
            direction: 'incoming',
            kind: _kind,
            urgency: _urgency,
            confidentiality: _confidentiality,
            selectedWorkflowId: _workflowId,
            directory: widget.directory,
            onWorkflowChanged: (id) => setState(() => _workflowId = id),
          ),
          const SizedBox(height: 12),
          _buildFixedUnitsNote(),
          Text(
            'correspondence.panel.dispatch_note_label'.tr(),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _noteController,
            maxLines: 2,
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'correspondence.panel.dispatch.note_hint'.tr(),
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
          ),
          const SizedBox(height: 12),
          if (_needsUnits) ...[
            UnitsPickerView(
              allUnits: widget.directory.units,
              selectedUnits: _selectedUnits,
              onUnitsChanged: (updated) => setState(() => _selectedUnits = updated),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            'correspondence.panel.due_date_label'.tr(),
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
          ),
          const SizedBox(height: 6),
          InkWell(
            onTap: () async {
              final picked = await showDatePicker(
                context: context,
                initialDate: DateTime.now(),
                firstDate: DateTime.now().subtract(const Duration(days: 30)),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (picked != null) {
                setState(() => _dueDate = CorrespondenceDateUtils.localToday(picked));
              }
            },
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: WebPalette.neutral300),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    _dueDate != null ? CorrespondenceDateUtils.formatDay(_dueDate) : 'correspondence.panel.dispatch.pick_due_date'.tr(),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: WebPalette.neutral800),
                  ),
                  const Icon(LucideIcons.calendar, size: 16, color: WebPalette.neutral500),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // Người duyệt bước đầu khi bước đó để người trình chọn (web ChoiceField)
          StepChoiceField(controller: _choice, enabled: !_isSubmitting),
          LetterActionButtons(
            cancelButton: widget.letter.actions.cancel
                ? OutlinedButton.icon(
                    onPressed: _isSubmitting ? null : _handleCancel,
                    icon: const Icon(LucideIcons.ban, size: 15, color: WebPalette.danger500),
                    label: Text('correspondence.panel.cancel_letter'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: WebPalette.danger500)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  )
                : null,
            returnButton: widget.letter.actions.returnTargets.isNotEmpty
                ? OutlinedButton.icon(
                    onPressed: _isSubmitting ? null : _handleReturn,
                    icon: const Icon(LucideIcons.undo2, size: 15, color: WebPalette.warning600Xd97706),
                    label: Text('correspondence.panel.return'.tr(), maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, color: WebPalette.warning600Xd97706)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: WebPalette.warning500),
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    ),
                  )
                : null,
            primaryButton: ElevatedButton.icon(
              onPressed: _isSubmitting || _choice.blocks ? null : _submitDispatch,
              icon: _isSubmitting
                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(LucideIcons.circleCheck, size: 16),
              label: Text(
                _needsUnits
                    ? 'correspondence.panel.dispatch_submit'.tr()
                    : 'correspondence.panel.forward_to'.tr(args: {
                        'name': _plan.upcoming?.name ??
                            CorrespondenceLetterLogic.upcomingNode(widget.letter.flow)?.label ??
                            widget.letter.flow.lastOrNull?.label ??
                            '',
                      }),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: WebPalette.info700X0284c7,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
