import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../procedure/presentation/widgets/dialogs/procedure_modals.dart';
import '../../../../core/services/module_business_service.dart';
import '../../data/opportunities/tender_repository.dart';
import '../../data/orders/orders_repository.dart';
import '../../data/quotes/crm_quotes_repository.dart';
import '../../data/receivables/receivables_repository.dart';
import '../../domain/tasks/crm_task_models.dart';
import '../common/crm_ui.dart';
import '../crm_nav.dart';
import '../crm_routes.dart';

/// Nhãn, màu và cách mở một việc (web `tasks.model.ts` + `openTask` + `task-decision.ts`).

/// Web `CRM_TASK_KIND_LABELS`.
String crmTaskKindLabel(String kind) {
  final key = 'crm.tasks.kind.${kind.toLowerCase()}';
  final translated = key.tr();
  return translated == key ? kind : translated;
}

/// Web `TASK_KIND_TONE`.
CrmTone crmTaskKindTone(String kind) {
  if (kind.endsWith('_APPROVAL')) return CrmTone.warning;
  if (kind.endsWith('_REJECTED') || kind.endsWith('_RETURNED')) return CrmTone.danger;
  if (kind.endsWith('_READY_TO_SEND')) return CrmTone.success;
  return CrmTone.info;
}

/// Web `taskActionLabel`.
String crmTaskActionLabel(CrmTask task) {
  if (task.procedureTarget != null) return 'crm.tasks.action.procedure'.tr();
  if (!task.isWaiting && task.kind.endsWith('_APPROVAL')) return 'crm.tasks.action.open_to_approve'.tr();
  return switch (task.subject) {
    'BUSINESS_PLAN' => 'crm.tasks.action.open_plan'.tr(),
    'ORDER_CREDIT' => 'crm.tasks.action.open_order'.tr(),
    'ADJUSTMENT' || 'RECEIPT' => 'crm.tasks.action.open_receivables'.tr(),
    'TENDER_PLAN' => 'crm.tasks.action.open_opportunity'.tr(),
    _ => 'crm.tasks.action.open_quote'.tr(),
  };
}

/// Web `approvalModeText`.
String crmApprovalModeText(CrmTaskApprovalTarget? target) {
  if (target == null) return '';
  if (target.mode != 'PROCEDURE') return 'crm.tasks.mode.direct'.tr();
  final code = target.procedureInstanceCode;
  if (code != null && code.isNotEmpty) return 'crm.tasks.mode.procedure_code'.tr(args: {'code': code});
  return (target.procedureInstanceId != null && target.procedureInstanceId!.isNotEmpty)
      ? 'crm.tasks.mode.procedure'.tr()
      : 'crm.tasks.mode.procedure_creating'.tr();
}

/// Ra quyết định Duyệt / Từ chối trực tiếp cho một việc "Chờ tôi duyệt" (web `decideTask`).
Future<void> decideCrmTask(CrmTask task, String decision, String comment) async {
  final reason = comment.trim().isEmpty ? null : comment.trim();
  final id = task.effectiveSubjectId;
  switch (task.subject) {
    case 'QUOTE':
      final revision = task.revision ?? (await CrmQuotesRepository.instance.getQuote(task.quoteId, task.versionNo)).version.revision;
      await CrmQuotesRepository.instance.action(task.quoteId, task.versionNo, decision, revision: revision, reason: reason);
      return;
    case 'BUSINESS_PLAN':
      final version = task.revision ?? (await CrmQuotesRepository.instance.getBusinessPlan(task.quoteId, task.versionNo))?.version;
      if (version == null) throw Exception('crm.tasks.error.plan_not_found'.tr());
      await CrmQuotesRepository.instance.businessPlanAction(
        task.quoteId,
        task.versionNo,
        decision,
        version: version,
        reason: reason,
      );
      return;
    case 'ORDER_CREDIT':
      await OrdersRepository.instance.decideCredit(task.orderId ?? id, decision, reason: reason);
      return;
    case 'ADJUSTMENT':
      var revision = task.revision;
      if (revision == null) {
        final page = await CrmReceivablesRepository.instance.listAdjustments(
          customerId: task.customerId,
          status: 'DRAFT',
          page: 1,
        );
        final match = page.items.where((i) => i.id == id);
        if (match.isEmpty) throw Exception('crm.tasks.error.adjustment_not_found'.tr());
        revision = match.first.revision;
      }
      await CrmReceivablesRepository.instance.adjustmentAction(
        id,
        decision == 'approve' ? 'approve' : 'cancel',
        revision: revision,
        reason: reason,
      );
      return;
    case 'TENDER_PLAN':
      final oppId = task.opportunityId ?? id;
      final version = task.revision ?? (await TenderRepository.instance.get(oppId))?.version;
      if (version == null) throw Exception('crm.tasks.error.tender_not_found'.tr());
      await TenderRepository.instance.planAction(oppId, decision, version: version, reason: reason);
      return;
    case 'RECEIPT':
      throw Exception('crm.tasks.error.receipt_open_to_edit'.tr());
  }
}

/// Mở một việc (web `openTask` + `taskTarget`): hỗ trợ đủ 6 loại hồ sơ CRM + Quy trình.
Future<void> openCrmTask(BuildContext context, CrmTask task, {bool fromTasks = true}) async {
  final procedureId = task.procedureTarget;
  if (procedureId != null) {
    final service = ModuleBusinessService();
    final instance = await service.getProcedureInstance(procedureId);
    if (!context.mounted) return;
    if (instance == null) {
      showCrmSnack(context, 'crm.tasks.procedure_failed'.tr(), error: true);
      return;
    }
    await showAppModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => ProcedureDetailSheetWidget(initialItem: instance, service: service, onDataChanged: () {}),
    );
    return;
  }
  switch (task.subject) {
    case 'ORDER_CREDIT':
      final orderId = task.orderId ?? task.effectiveSubjectId;
      if (orderId.isNotEmpty) {
        await CrmRoutes.openOrder(context, orderId);
      } else {
        await CrmRoutes.open(context, CrmView.orders);
      }
      return;
    case 'ADJUSTMENT':
      if (task.customerId != null && task.customerId!.isNotEmpty) {
        await CrmRoutes.openSub(context, CrmView.receivables, task.customerId!);
      } else {
        await CrmRoutes.open(context, CrmView.receivables);
      }
      return;
    case 'RECEIPT':
      final rId = task.receiptId ?? task.effectiveSubjectId;
      if (task.customerId != null && task.customerId!.isNotEmpty) {
        final sub = rId.isNotEmpty ? '${task.customerId!}?receipt=$rId' : task.customerId!;
        await CrmRoutes.openSub(context, CrmView.receivables, sub);
      } else {
        await CrmRoutes.open(context, CrmView.receivables);
      }
      return;
    case 'TENDER_PLAN':
      final oppId = task.opportunityId ?? task.effectiveSubjectId;
      if (oppId.isNotEmpty) {
        await CrmRoutes.openOpportunity(context, oppId);
      } else {
        await CrmRoutes.open(context, CrmView.opportunities);
      }
      return;
    default:
      await CrmRoutes.openQuote(
        context,
        task.quoteId,
        panel: task.isBusinessPlan ? 'business-plan' : null,
        fromTasks: fromTasks,
      );
  }
}
