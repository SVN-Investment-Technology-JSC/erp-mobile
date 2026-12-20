import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../domain/models/correspondence_models.dart';
import '../../../utils/correspondence_flow_logic.dart';
import 'units_picker_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Trạng thái phần "chọn cho bước kế tiếp" của một ô thao tác (web `useNextStep`): phòng ban xử lý (cả phòng hay
/// một người xử lý), phòng giao cố định theo quy trình, thời hạn. Dùng cho ô gửi văn thư và ô văn thư kiểm tra;
/// ô giao của văn thư và ô duyệt tự quản lý phần này.
class NextStepUnitsController extends ChangeNotifier {
  final LetterDetail letter;
  final CorrespondenceConfig config;
  final CorrespondenceDirectory directory;
  final String? workflowId;

  late NextStepPlan plan;
  late List<UnitPick> units;
  late String dueOn;

  NextStepUnitsController({required this.letter, required this.config, required this.directory, this.workflowId}) {
    plan = _plan(workflowId);
    units = _initialUnits();
    dueOn = (plan.directs ? null : letter.directive?.dueOn) ?? letter.dueOn ?? '';
  }

  NextStepPlan _plan(String? id) => NextStepPlan.of(letter, config, workflowId: id);

  List<UnitPick> _initialUnits() {
    final up = plan.upcoming;
    final hasDirective = letter.directive != null && letter.directive!.units.isNotEmpty;
    if (up != null && plan.fixed && !(hasDirective && !plan.directs)) {
      final fixed = CorrespondenceFlowLogic.fixedUnitPicks(up, directory);
      if (fixed.isNotEmpty) return fixed;
    }
    return CorrespondenceFlowLogic.suggestedUnits(
      config,
      directory,
      letter.kind,
      assignments: letter.assignments,
      directive: plan.directs ? null : letter.directive,
    );
  }

  /// Đổi quy trình đã chọn (ô gửi văn thư): tính lại bước kế tiếp theo quy trình đó.
  void changeWorkflow(String? id) {
    plan = _plan(id);
    units = _initialUnits();
    notifyListeners();
  }

  void setUnits(List<UnitPick> next) {
    units = next;
    notifyListeners();
  }

  void setDue(String value) {
    dueOn = value;
    notifyListeners();
  }

  bool get blocked => plan.unitsBlocked(config, units);

  /// Thông báo vì sao chưa gửi được (null khi đủ điều kiện).
  String? get blockedReason {
    if (plan.unitsRequired && units.isEmpty) return 'correspondence.panel.units_required'.tr();
    if (plan.needsUnits && units.isNotEmpty && !units.any((u) => u.role == 'lead')) return 'correspondence.picker.lead_required'.tr();
    if (plan.needsUnits && CorrespondenceFlowLogic.missingHandler(config, units)) return 'correspondence.panel.handler_required'.tr();
    return null;
  }

  /// Phần thân yêu cầu: phòng ban và hạn chỉ gửi khi bước kế tiếp cần chọn phòng ban.
  Map<String, dynamic> payload() => {
        if (plan.needsUnits && units.isNotEmpty)
          'units': units
              .map((u) => {
                    'unitId': u.unitId,
                    if (u.handlerUserId.isNotEmpty) 'handlerUserId': u.handlerUserId,
                    'role': u.role,
                  })
              .toList(),
        if (plan.needsUnits && dueOn.isNotEmpty) 'dueOn': dueOn,
      };
}

/// Phần chọn phòng ban của bước kế tiếp: ghi chú phòng cố định / bút phê, ô chọn phòng ban, thời hạn hoàn thành.
class NextStepUnitsSection extends StatelessWidget {
  final NextStepUnitsController controller;
  final bool showDue;
  final bool enabled;

  const NextStepUnitsSection({super.key, required this.controller, this.showDue = true, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final plan = controller.plan;
        final letter = controller.letter;
        final byId = {for (final u in controller.directory.units) u.id: u.name};
        String roleName(String role) => (role == 'lead'
                ? 'correspondence.assignment.role_lead'
                : role == 'support'
                    ? 'correspondence.assignment.role_support'
                    : 'correspondence.assignment.role_info')
            .tr()
            .toLowerCase();
        final directive = letter.directive;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (plan.locked && plan.upcoming != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'correspondence.panel.locked_units'.tr(args: {
                    'units': plan.upcoming!.units.map((u) => '${byId[u.unitId] ?? 'correspondence.panel.unit_fallback'.tr()} (${roleName(u.role)})').join(', '),
                  }),
                  style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700),
                ),
              ),
            if (!plan.directs && plan.needsUnits && directive != null && directive.units.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Text(
                  'correspondence.panel.by_directive'.tr(args: {
                    'by': directive.byName.isEmpty ? '' : ' ${'correspondence.panel.by_directive_of'.tr(args: {'name': directive.byName})}',
                    'units': directive.units.map((u) => '${u.unitName} (${roleName(u.role)})').join(', '),
                    'due': (directive.dueOn ?? '').isEmpty ? '' : '; ${'correspondence.panel.due_short'.tr(args: {'date': CorrespondenceDateUtils.formatDay(directive.dueOn)})}',
                  }),
                  style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral700),
                ),
              ),
            if (plan.needsUnits) ...[
              UnitsPickerView(
                allUnits: controller.directory.units,
                selectedUnits: controller.units,
                onUnitsChanged: enabled ? controller.setUnits : (_) {},
              ),
              if (showDue) ...[
                const SizedBox(height: 10),
                Text('correspondence.panel.due_date_label'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral700)),
                const SizedBox(height: 6),
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: !enabled
                      ? null
                      : () async {
                          final now = DateTime.now();
                          final first = now.subtract(const Duration(days: 365));
                          final last = now.add(const Duration(days: 3650));
                          var initial = DateTime.tryParse(controller.dueOn) ?? now;
                          if (initial.isBefore(first)) initial = first;
                          if (initial.isAfter(last)) initial = last;
                          final picked = await showDatePicker(context: context, initialDate: initial, firstDate: first, lastDate: last);
                          if (picked != null) controller.setDue(CorrespondenceDateUtils.localToday(picked));
                        },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(border: Border.all(color: WebPalette.neutral300), borderRadius: BorderRadius.circular(8)),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            controller.dueOn.isEmpty ? 'correspondence.panel.approve.pick_due_date'.tr() : CorrespondenceDateUtils.formatDay(controller.dueOn),
                            style: TextStyle(fontSize: 13, color: controller.dueOn.isEmpty ? WebPalette.neutral400 : WebPalette.neutral800),
                          ),
                        ),
                        const Icon(LucideIcons.calendar, size: 16, color: WebPalette.neutral500),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
            ],
          ],
        );
      },
    );
  }
}
