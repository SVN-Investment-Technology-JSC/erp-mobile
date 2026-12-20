import 'package:power_quality_analysis/shared/utils/erp_share_link.dart';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/models/procedure_models.dart';
import '../../../../../core/services/module_business_service.dart';
import '../../../../../core/theme/colors.dart';
import '../../services/procedure_runtime_api.dart';
import '../tabs/procedure_instance_attachments_tab.dart';
import '../tabs/procedure_instance_comments_tab.dart';
import '../dialogs/procedure_admin_dialogs.dart';
import '../dialogs/procedure_modals.dart';
import '../components/procedure_step_extras.dart';
import '../components/procedure_linked_panel.dart';
import '../components/procedure_project_allocation_editor.dart';
import '../components/procedure_linked_refs.dart';
import '../components/procedure_skipped_branch.dart';
import '../components/procedure_wbs_section.dart';
import '../components/procedure_material_status.dart';
import '../../../../../core/lifecycle/polling_controller.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class ProcedureDetailSheetWidget extends StatefulWidget {
  final ProcedureInstance initialItem;
  final ModuleBusinessService service;
  final VoidCallback onDataChanged;

  const ProcedureDetailSheetWidget({
    super.key,
    required this.initialItem,
    required this.service,
    required this.onDataChanged,
  });

  @override
  State<ProcedureDetailSheetWidget> createState() => _ProcedureDetailSheetWidgetState();
}

class _ProcedureDetailSheetWidgetState extends State<ProcedureDetailSheetWidget> {
  late ProcedureInstance currentItem;
  final stepNoteController = TextEditingController();
  final chatController = TextEditingController();
  Map<String, RoleSubjectInfo> roleLabels = {};
  List<Map<String, String>> orgMembers = [];
  List<ProcedureAttachment> _attachments = [];
  Map<String, dynamic> _attributeDraft = {};
  final Set<String> _expandedSteps = {};
  bool isExecutingAction = false;
  bool _isSavingDraft = false;
  bool _isUploadingFile = false;
  late final PollingController _poll;

  @override
  void initState() {
    super.initState();
    currentItem = widget.initialItem;
    _initExpandedSteps();
    _loadOrgContext();
    _loadAttachments();
    // Tự động tải lại mỗi 5s để cập nhật trao đổi và trạng thái mới nhất
    _poll = PollingController(name: 'procedure_sheet', interval: const Duration(seconds: 5), onTick: _pollLatestData)..start();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Màn hình bị che (route khác đè lên / tab ẩn) thì tạm dừng polling, hiện lại thì chạy bù một lần.
    syncPollingVisibility(_poll, context);
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12.5)),
        backgroundColor: isError ? WebPalette.danger500 : WebPalette.success500,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Mở hồ sơ liên quan (hồ sơ mẹ, nhánh rẽ, nối tiếp) trong một ngăn chi tiết mới.
  /// Hồ sơ người xem đang thấy (bản nhớ tạm của workspace): dùng khi server chưa ghi quyền xem của liên kết nối tiếp.
  Set<String>? _visibleInstanceIds() =>
      ModuleBusinessService.cachedProcedureWorkspace?.instances.map((instance) => instance.id).toSet();

  Future<void> _openLinkedInstance(String instanceId) async {
    final instance = await widget.service.getProcedureInstance(instanceId);
    if (!mounted) return;
    if (instance == null) {
      _showSnack('procedure.notification.open_failed'.tr(), isError: true);
      return;
    }
    showProcedureDetailSheet(
      context: context,
      initialItem: instance,
      service: widget.service,
      onDataChanged: widget.onDataChanged,
    );
  }

  Future<void> _loadAttachments() async {
    final list = await widget.service.getProcedureAttachments(currentItem.id);
    if (mounted) setState(() => _attachments = list);
  }

  Future<void> _pickAndUploadFile({bool supplement = false}) async {
    if (_isUploadingFile) return;
    try {
      final file = await FilePicker.pickFile(type: FileType.any);
      if (file == null || !mounted) return;
      setState(() => _isUploadingFile = true);
      final bytes = await file.readAsBytes();
      final res = await ProcedureRuntimeApi.uploadAttachment(
        widget.service.dio,
        instanceId: currentItem.id,
        fileName: file.name,
        contentType: ProcedureRuntimeApi.resolveContentType(file.name),
        bytes: bytes,
        supplement: supplement,
      );
      if (!mounted) return;
      setState(() => _isUploadingFile = false);
      if (res.attachment != null) {
        await _loadAttachments();
        _showSnack('procedure.detail.upload_success'.tr(args: {'name': file.name}));
        widget.onDataChanged();
      } else {
        _showSnack(res.error ?? 'procedure.detail.upload_failed'.tr(), isError: true);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isUploadingFile = false);
        _showSnack('procedure.detail.upload_failed'.tr(), isError: true);
      }
    }
  }

  Future<void> _handleSaveDraft() async {
    if (_attributeDraft.isEmpty || _isSavingDraft) return;
    setState(() => _isSavingDraft = true);
    final res = await ProcedureRuntimeApi.saveAttributeValues(
      widget.service.dio,
      instanceId: currentItem.id,
      values: _attributeDraft,
    );
    if (!mounted) return;
    setState(() => _isSavingDraft = false);
    if (res.isSuccess) {
      setState(() {
        currentItem = res.instance!;
        _attributeDraft = {};
      });
      _showSnack('procedure.attribute.save_draft_success'.tr());
      widget.onDataChanged();
    } else {
      _showSnack(res.errorMessage ?? 'procedure.action.failed'.tr(), isError: true);
    }
  }

  Future<void> _executeStepAction(String action, {String? returnToStepId}) async {
    if (action == 'approve' || action == 'complete') {
      final stepOrder = currentItem.currentStep?.order;
      final missing = ProcedureAttributeForm.validateRequired(
        currentItem,
        _attributeDraft,
        targetStepOrder: stepOrder,
      );
      if (missing.isNotEmpty) {
        _showSnack(
          'procedure.attribute.missing_required'.tr(args: {'fields': missing.join(', ')}),
          isError: true,
        );
        return;
      }
    }
    setState(() => isExecutingAction = true);
    final res = await ProcedureRuntimeApi.applyAction(
      widget.service.dio,
      instanceId: currentItem.id,
      action: action,
      comment: stepNoteController.text.trim(),
      returnToStepId: returnToStepId,
      attributeValues: _attributeDraft.isNotEmpty ? _attributeDraft : null,
    );
    if (!mounted) return;
    setState(() => isExecutingAction = false);
    if (res.isSuccess) {
      _attributeDraft = {};
      stepNoteController.clear();
      setState(() {
        currentItem = res.instance!;
        _initExpandedSteps();
      });
      widget.onDataChanged();
    } else {
      _showSnack(res.errorMessage ?? 'procedure.action.failed'.tr(), isError: true);
    }
  }

  Future<void> _handleReturn() async {
    final targetIds = currentItem.authorization?.returnTargetStepIds ?? const [];
    String? chosenStepId;
    if (targetIds.length > 1) {
      chosenStepId = await showProcedureReturnStepDialog(
        context: context,
        instance: currentItem,
        targetStepIds: targetIds,
      );
      if (chosenStepId == null || !mounted) return;
    } else if (targetIds.length == 1) {
      chosenStepId = targetIds.first;
    }
    await _executeStepAction('return', returnToStepId: chosenStepId);
  }

  void _initExpandedSteps() {
    final auth = currentItem.authorization;
    if (auth?.withdrawStepId != null) {
      _expandedSteps.add(auth!.withdrawStepId!);
    }
    for (final s in currentItem.steps) {
      if (s.order == 1 && s.isCompleted) {
        _expandedSteps.add(s.id);
      }
    }
  }

  Future<void> _handleWithdraw() async {
    final auth = currentItem.authorization;
    final targetName = auth?.withdrawStepName ?? 'trước';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'procedure.action.withdraw'.tr(),
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.warning600Xd97706),
        ),
        content: Text(
          'procedure.detail.withdraw_confirm_message'.tr(args: {'stepName': targetName}),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('common.close'.tr()),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: WebPalette.warning500,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('procedure.action.withdraw'.tr()),
          ),
        ],
      ),
    );
    if (confirm == true) {
      setState(() => isExecutingAction = true);
      final updated = await widget.service.applyProcedureAction(
        instanceId: currentItem.id,
        action: 'withdraw',
      );
      setState(() => isExecutingAction = false);
      if (updated != null) {
        setState(() {
          currentItem = updated;
          _attributeDraft = {};
          _initExpandedSteps();
        });
        widget.onDataChanged();
      }
    }
  }

  Widget _buildWithdrawCallout({required String text, required VoidCallback onWithdraw}) {
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: WebPalette.primary200Xfef9c3, // yellow-100
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: WebPalette.primary400Xfde047), // yellow-300
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                color: WebPalette.warning800X854d0e, // yellow-800
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: isExecutingAction ? null : onWithdraw,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: WebPalette.neutral300),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            child: Text(
              'procedure.action.withdraw'.tr(),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _poll.dispose();
    stepNoteController.dispose();
    chatController.dispose();
    super.dispose();
  }

  Future<void> _loadOrgContext() async {
    final org = await widget.service.getProcedureOrganizationContext();
    if (org != null && mounted) {
      final rawMembers = (org['members'] as List<dynamic>? ?? []).cast<Map<String, dynamic>>();
      setState(() {
        roleLabels = buildSubjectRoleLabels(org);
        orgMembers = rawMembers
            .map((m) => {
                  'userId': (m['userId'] ?? m['id'] ?? '').toString(),
                  'displayName': (m['displayName'] ?? '').toString(),
                })
            .where((m) => m['userId']!.isNotEmpty)
            .toList();
      });
    }
  }

  Future<void> _pollLatestData() async {
    if (!mounted || isExecutingAction) return;
    try {
      final updated = await widget.service.getProcedureInstance(currentItem.id);
      if (updated != null && mounted && !isExecutingAction) {
        setState(() {
          currentItem = updated;
        });
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final auth = currentItem.authorization;
    final availableActions = auth?.availableActions ?? [];
    final submitterName = currentItem.submitterDisplayName;

    // Tiến độ trên ĐƯỜNG ĐI thực tế (máy chủ tính), không đếm bước ở nhánh không đi: "2/3" chứ không phải "2/13".
    final progressLabel = currentItem.progressLabel;

    final comments = currentItem.activity.where((a) => a.action == 'comment').toList();
    final historyActivities = currentItem.activity.where((a) => a.action != 'comment').toList();

    return DefaultTabController(
      length: 4,
      child: Container(
        height: MediaQuery.of(context).size.height * 0.92,
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Drag handle
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 10, bottom: 8),
                width: 36,
                height: 4,
                decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
              ),
            ),

            // Top Bar: Badges + Action Buttons (Chống overflow ngang)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: LayoutBuilder(
                builder: (context, topBarConstraints) => SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  physics: const BouncingScrollPhysics(),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: topBarConstraints.maxWidth),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Status Badge
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: currentItem.isCompleted
                                    ? WebPalette.success50Xecfdf5
                                    : (currentItem.isRejected ? WebPalette.danger50Xfef2f2 : WebPalette.neutral100Xeff6ff),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: currentItem.isCompleted
                                      ? WebPalette.success300X86efac
                                      : (currentItem.isRejected ? WebPalette.danger200Xfca5a5 : WebPalette.info100Xdbeafe),
                                ),
                              ),
                              child: Text(
                                currentItem.isHistoryOpen
                                    ? 'Đang xử lý ở 1Office'
                                    : currentItem.isCompleted
                                        ? 'procedure.status.completed'.tr()
                                        : currentItem.isRejected
                                            ? 'procedure.status.rejected'.tr()
                                            : currentItem.isCancelled
                                                ? 'procedure.status.cancelled'.tr()
                                                : 'procedure.status.running'.tr(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: currentItem.isCompleted
                                      ? WebPalette.success600X059669
                                      : (currentItem.isRejected ? WebPalette.danger500 : WebPalette.info500),
                                ),
                              ),
                            ),
                            if (currentItem.slaCountdownText != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: currentItem.isSlaBreached
                                      ? WebPalette.danger50Xfee2e2
                                      : (currentItem.isSlaWarning ? WebPalette.primary100Xfef3c7 : WebPalette.success50Xdcfce7),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: currentItem.isSlaBreached
                                        ? WebPalette.danger200Xfca5a5
                                        : (currentItem.isSlaWarning ? WebPalette.primary300Xfde68a : WebPalette.success300X86efac),
                                  ),
                                ),
                                child: Text(
                                  currentItem.slaCountdownText!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: currentItem.isSlaBreached
                                        ? WebPalette.danger600Xb91c1c
                                        : (currentItem.isSlaWarning ? WebPalette.warning700Xb45309 : WebPalette.success600X15803d),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(width: 8),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Top Right Actions: Hoàn duyệt / Đổi dự án / Huỷ hiệu lực / Huỷ hồ sơ / Xoá đơn
                            if (auth?.canWithdraw == true) ...[
                              OutlinedButton(
                                onPressed: isExecutingAction ? null : _handleWithdraw,
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  side: const BorderSide(color: WebPalette.warning500),
                                  backgroundColor: WebPalette.primary50,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.action.withdraw'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.warning700Xb45309)),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (auth?.canRelinkWorkspace == true) ...[
                              OutlinedButton(
                                onPressed: isExecutingAction
                                    ? null
                                    : () async {
                                        final updated = await showProcedureRelinkDialog(
                                          context: context,
                                          instance: currentItem,
                                          service: widget.service,
                                        );
                                        if (updated != null && mounted) {
                                          setState(() => currentItem = updated);
                                          _showSnack('procedure.detail.relink_success'.tr());
                                          widget.onDataChanged();
                                        }
                                      },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  side: const BorderSide(color: WebPalette.info200Xbfdbfe),
                                  backgroundColor: WebPalette.neutral100Xeff6ff,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.relink_short'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.info600X1d4ed8)),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (currentItem.isCompleted && auth?.isOverride == true) ...[
                              OutlinedButton(
                                onPressed: isExecutingAction
                                    ? null
                                    : () async {
                                        final updated = await showProcedureReverseDialog(
                                          context: context,
                                          instance: currentItem,
                                          service: widget.service,
                                        );
                                        if (updated != null && mounted) {
                                          setState(() => currentItem = updated);
                                          _showSnack('procedure.detail.reverse_success'.tr());
                                          widget.onDataChanged();
                                        }
                                      },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                                  backgroundColor: WebPalette.danger50Xfef2f2,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.reverse_title'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.danger500)),
                              ),
                              const SizedBox(width: 6),
                            ],
                            if (currentItem.isRunning && !currentItem.isOneOfficeHistory)
                              OutlinedButton(
                                onPressed: () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('procedure.detail.cancel_case'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                                      content: Text('procedure.detail.cancel_confirm_message'.tr()),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.close'.tr())),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
                                          onPressed: () => Navigator.pop(ctx, true),
                                          child: Text('procedure.detail.cancel_confirm_button'.tr()),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) {
                                    final updated = await widget.service.applyProcedureAction(instanceId: currentItem.id, action: 'cancel');
                                    if (updated != null) {
                                      setState(() => currentItem = updated);
                                      widget.onDataChanged();
                                    }
                                  }
                                },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  side: const BorderSide(color: WebPalette.neutral300),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.cancel_case'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.neutral600)),
                              ),
                            if (auth?.canDelete == true) ...[
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('procedure.detail.delete_case'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.danger500)),
                                      content: Text('procedure.detail.delete_confirm_message'.tr()),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.close'.tr())),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
                                          onPressed: () => Navigator.pop(ctx, true),
                                          child: Text('procedure.detail.delete_confirm_button'.tr()),
                                        ),
                                      ],
                                    ),
                                  );
                                  if (confirm == true) {
                                    final ok = await widget.service.deleteProcedureInstance(
                                      instanceId: currentItem.id,
                                      reason: 'Người dùng xoá từ ứng dụng mobile',
                                    );
                                    if (ok && context.mounted) {
                                      Navigator.pop(context);
                                      widget.onDataChanged();
                                    }
                                  }
                                },
                                style: OutlinedButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.delete_case'.tr(), style: const TextStyle(fontSize: 11, color: WebPalette.danger500)),
                              ),
                            ],
                            const SizedBox(width: 4),
                            if (currentItem.id.isNotEmpty)
                              ErpShareButton(
                                targets: [ErpShareTarget(label: 'share_link.label_procedure'.tr(), url: ErpShareLink.procedureInstance(currentItem.id))],
                              ),
                            IconButton(
                              icon: const Icon(LucideIcons.x, size: 20, color: AppColors.slate500),
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(),
                              onPressed: () => Navigator.pop(context),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),

            // Title & Code
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    currentItem.title,
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    currentItem.code,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace', color: WebPalette.neutral500),
                  ),
                  const SizedBox(height: 6),
                  // Metadata line exactly as Web
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_initiated_by'.tr()),
                            TextSpan(text: submitterName, style: const TextStyle(fontWeight: FontWeight.bold, color: WebPalette.neutral800)),
                          ],
                        ),
                      ),
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_procedure'.tr()),
                            TextSpan(text: '${currentItem.definitionName} · v${currentItem.definitionVersion}', style: const TextStyle(fontWeight: FontWeight.bold, color: WebPalette.neutral800)),
                          ],
                        ),
                      ),
                      // Hồ sơ nối tiếp: "Nối tiếp từ HS-xxx" (bấm mở khi có quyền xem), như hàng Nguồn của web.
                      if (currentItem.isLinkedProcedure && currentItem.linkedFrom != null)
                        ProcedureLinkedFromMeta(
                          parent: currentItem.linkedFrom!,
                          visibleIds: _visibleInstanceIds(),
                          onOpen: _openLinkedInstance,
                        )
                      else
                        RichText(
                          text: TextSpan(
                            style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                            children: [
                              TextSpan(text: 'procedure.detail.meta_source'.tr()),
                              TextSpan(text: 'procedure.detail.meta_source_manual'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, color: WebPalette.neutral800)),
                            ],
                          ),
                        ),
                      if (currentItem.linkedChildren.isNotEmpty)
                        ProcedureLinkedChildrenMeta(
                          children: currentItem.linkedChildren,
                          visibleIds: _visibleInstanceIds(),
                          onOpen: _openLinkedInstance,
                        ),
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_opened_at'.tr()),
                            TextSpan(text: formatProcedureDateTime(currentItem.startedAt), style: const TextStyle(fontWeight: FontWeight.bold, color: WebPalette.neutral800)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // 4 Tabs matching Web: Tiến trình [0/7] · Trao đổi · Tệp & tài liệu · Nhật ký [1]
            TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              labelColor: WebPalette.info500,
              unselectedLabelColor: WebPalette.neutral500,
              indicatorColor: WebPalette.info500,
              indicatorWeight: 2.5,
              labelPadding: const EdgeInsets.symmetric(horizontal: 14),
              tabs: [
                Tab(
                  child: Row(
                    children: [
                      Text('procedure.detail.tab_progress'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      const SizedBox(width: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
                        child: Text(progressLabel, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
                      ),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    children: [
                      Text('procedure.detail.tab_discussion'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      if (comments.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: WebPalette.info100Xdbeafe, borderRadius: BorderRadius.circular(10)),
                          child: Text('${comments.length}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.info500)),
                        ),
                      ],
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    children: [
                      Text('procedure.detail.tab_files'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      if (_attachments.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: WebPalette.info100Xdbeafe, borderRadius: BorderRadius.circular(10)),
                          child: Text('${_attachments.length}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.info500)),
                        ),
                      ],
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    children: [
                      Text('procedure.detail.tab_log'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      if (historyActivities.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: WebPalette.neutral100, borderRadius: BorderRadius.circular(10)),
                          child: Text('${historyActivities.length}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral600)),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 1, color: WebPalette.neutral200),

            // Tab Views
            Expanded(
              child: TabBarView(
                children: [
                  // ==========================================
                  // TAB 1: TIẾN TRÌNH CÁC BƯỚC (MATCHING WEB)
                  // ==========================================
                  SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        // Hồ sơ liên quan: hồ sơ mẹ, nhánh rẽ (đơn vật tư), nối tiếp
                        ProcedureLinkedPanel(
                          instance: currentItem,
                          service: widget.service,
                          onOpen: _openLinkedInstance,
                        ),
                        // Hồ sơ nhiều dự án: bảng phân bổ và phiếu của từng dự án (sửa phân bổ trên web).
                        if (currentItem.projectAllocations.isNotEmpty)
                          ProcedureProjectAllocationList(
                            allocations: currentItem.projectAllocations,
                            vouchers: currentItem.steps
                                .where((step) => step.integration?.splitByProject == true)
                                .expand((step) => step.financeVoucher?.vouchers ?? const <ProcedureStepFinanceVoucherItem>[])
                                .toList(),
                          ),
                        ...currentItem.pathSteps.map((step) {
                        final isCurrent = step.id == currentItem.currentStepId;
                        final isDone = step.isCompleted;
                        final isRejected = step.status == 'rejected';

                        // RACI roles list for this step (S, R, E, C, A, I)
                        const roleKeys = ['S', 'R', 'E', 'C', 'A', 'I'];
                        final activeRoles = roleKeys.where((r) => step.assignments.any((a) => a.role == r)).toList();

                        // 1. Current Step: Rendered as yellow card with action controls
                        if (isCurrent) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: WebPalette.primary50Xfffdf5,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: WebPalette.primary300Xfde68a, width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: WebPalette.warning600Xd97706.withValues(alpha: 0.04),
                                  blurRadius: 8,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Step Header Row: Hàng 1 = Bước ... · ĐANG THỰC HIỆN, Hàng 2 = Tên bước
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 1),
                                        child: Container(
                                          width: 22,
                                          height: 22,
                                          decoration: const BoxDecoration(
                                            color: WebPalette.warning500,
                                            shape: BoxShape.circle,
                                          ),
                                          alignment: Alignment.center,
                                          child: Text(
                                            '${step.order}',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'procedure.detail.step_in_progress'.tr(args: {'order': step.order}),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: WebPalette.warning700Xb45309,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              step.name,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.bold,
                                                color: WebPalette.neutral900,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),

                                  // RACI Roles Row with real names!
                                  Wrap(
                                    children: activeRoles.map((role) {
                                      final people = getPeopleForRole(role, step.assignments, roleLabels, submitterName);
                                      return buildRaciRoleTag(role, people);
                                    }).toList(),
                                  ),

                                  // Thẻ Bước Tài chính (Phiếu thu / Phiếu chi) đồng bộ với Web
                                  if (step.isFinanceStep) buildFinanceVoucherCard(context, step),
                                  // Tiến độ từng pha/người trong bước
                                  ProcedureStepPeopleProgress(instance: currentItem, step: step),
                                  // Phân rã công việc WBS cho vai E: nạp / sửa đầu việc, thiết bị, vật tư, bằng chứng
                                  ProcedureWbsSection(
                                    instance: currentItem,
                                    step: step,
                                    service: widget.service,
                                    attachments: _attachments,
                                    busy: isExecutingAction,
                                    onInstanceChanged: (updated) {
                                      setState(() => currentItem = updated);
                                      widget.onDataChanged();
                                    },
                                    onNotice: (message, {bool isError = false}) => _showSnack(message, isError: isError),
                                    onAttachmentsChanged: _loadAttachments,
                                  ),
                                  // Vật tư cần cho bước này + Kiểm lại tồn kho (web MaterialStatus)
                                  ProcedureMaterialStatusCard(
                                    step: step,
                                    busy: isExecutingAction,
                                    onRecheck: () async {
                                      setState(() => isExecutingAction = true);
                                      final res = await ProcedureRuntimeApi.recheckMaterials(
                                        widget.service.dio,
                                        instanceId: currentItem.id,
                                      );
                                      if (!mounted) return;
                                      setState(() => isExecutingAction = false);
                                      if (res.isSuccess) {
                                        setState(() => currentItem = res.instance!);
                                        widget.onDataChanged();
                                      } else {
                                        _showSnack(res.errorMessage ?? 'procedure.action.failed'.tr(), isError: true);
                                      }
                                    },
                                  ),
                                  const SizedBox(height: 6),

                                  // Dynamic Attribute Form (chỉ cho bước hiện tại)
                                  ProcedureAttributeForm(
                                    instance: currentItem,
                                    service: widget.service,
                                    draft: _attributeDraft,
                                    members: orgMembers,
                                    attachments: _attachments,
                                    onSaveDraft: _handleSaveDraft,
                                    isSavingDraft: _isSavingDraft,
                                    targetStepOrder: step.order,
                                    disabled: isExecutingAction,
                                    onDraftChanged: (nextDraft) {
                                      setState(() {
                                        _attributeDraft = nextDraft;
                                      });
                                    },
                                  ),
                                  const SizedBox(height: 8),

                                  // If user can act on this step: input note & action buttons
                                  if (availableActions.any((a) => a != 'comment')) ...[
                                    Text(
                                      'procedure.detail.request_note_label'.tr(),
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral600),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: stepNoteController,
                                      maxLines: 3,
                                      decoration: InputDecoration(
                                        hintText: 'procedure.detail.request_note_hint'.tr(),
                                        hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                                        filled: true,
                                        fillColor: Colors.white,
                                        contentPadding: const EdgeInsets.all(10),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: WebPalette.neutral200),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: WebPalette.warning500),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 10),

                                    // Clickable attachment upload box (đồng bộ Web uploadProcedureAttachment)
                                    InkWell(
                                      onTap: _isUploadingFile ? null : () => _pickAndUploadFile(),
                                      borderRadius: BorderRadius.circular(8),
                                      child: Container(
                                        width: double.infinity,
                                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: WebPalette.neutral50,
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: WebPalette.neutral300, style: BorderStyle.solid),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(LucideIcons.paperclip, size: 14, color: WebPalette.neutral500),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                _attachments.isNotEmpty
                                                    ? '${'procedure.detail.attach_label'.tr()} (${_attachments.length})'
                                                    : 'procedure.detail.attach_label'.tr(),
                                                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (_isUploadingFile)
                                              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                            else
                                              Text(
                                                'procedure.detail.add_file'.tr(),
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.info500),
                                              ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 12),

                                    // Action buttons row (Từ chối, Trả lại, Hoàn tất / Phê duyệt)
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (auth!.canReject)
                                          OutlinedButton(
                                            onPressed: isExecutingAction ? null : () => _executeStepAction('reject'),
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: WebPalette.danger500,
                                              side: const BorderSide(color: WebPalette.danger200Xfca5a5),
                                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            child: Text('common.reject'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
                                          ),
                                        if (auth.canReturn) ...[
                                          const SizedBox(width: 8),
                                          OutlinedButton(
                                            onPressed: isExecutingAction ? null : _handleReturn,
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: WebPalette.warning600Xd97706,
                                              side: const BorderSide(color: WebPalette.primary300Xfde68a),
                                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                            ),
                                            child: Text('procedure.action.return'.tr(), style: const TextStyle(fontWeight: FontWeight.bold)),
                                          ),
                                        ],
                                        const SizedBox(width: 8),
                                        ElevatedButton(
                                          onPressed: isExecutingAction
                                              ? null
                                              : () => _executeStepAction(auth.canApprove ? 'approve' : 'complete'),
                                          style: ElevatedButton.styleFrom(
                                            backgroundColor: auth.canApprove ? WebPalette.success500 : WebPalette.primary500Xfbbf24,
                                            foregroundColor: auth.canApprove ? Colors.white : WebPalette.warning800X78350f,
                                            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                                            elevation: 0,
                                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                          ),
                                          child: isExecutingAction
                                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                              : Text(
                                                  auth.canApprove ? 'common.approve'.tr() : 'procedure.action.complete'.tr(),
                                                  style: const TextStyle(fontWeight: FontWeight.bold),
                                                ),
                                        ),
                                      ],
                                    ),
                                  ] else ...[
                                    // Thông báo khi người dùng không giữ vai ở bước này (đồng bộ Web)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8),
                                      child: Text(
                                        auth?.myRoles.contains('I') == true
                                            ? 'procedure.detail.role_i_notice'.tr()
                                            : 'procedure.detail.no_role_notice'.tr(),
                                        style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
                                      ),
                                    ),
                                    if (auth?.canWithdraw == true)
                                      _buildWithdrawCallout(
                                        text: 'procedure.detail.withdraw_notice'.tr(args: {'stepName': auth?.withdrawStepName ?? 'trước'}),
                                        onWithdraw: _handleWithdraw,
                                      ),
                                  ],
                                ],
                              ),
                            ),
                          );
                        }

                        // 2. Bước đã hoàn thành: có thể mở rộng xem "Thông tin đã nhập" & "Hoàn duyệt"
                        if (isDone && _expandedSteps.contains(step.id)) {
                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: WebPalette.neutral200),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.02),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Padding(
                                        padding: const EdgeInsets.only(top: 1),
                                        child: Container(
                                          width: 22,
                                          height: 22,
                                          decoration: const BoxDecoration(
                                            color: WebPalette.success500X10b981,
                                            shape: BoxShape.circle,
                                          ),
                                          alignment: Alignment.center,
                                          child: const Icon(LucideIcons.check, size: 12, color: Colors.white),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              'procedure.detail.step_order'.tr(args: {'order': step.order}),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: WebPalette.neutral500,
                                              ),
                                            ),
                                            const SizedBox(height: 2),
                                            Text(
                                              step.name,
                                              style: const TextStyle(
                                                fontSize: 13.5,
                                                fontWeight: FontWeight.bold,
                                                color: WebPalette.neutral900,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () {
                                          setState(() {
                                            _expandedSteps.remove(step.id);
                                          });
                                        },
                                        borderRadius: BorderRadius.circular(4),
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(LucideIcons.chevronUp, size: 14, color: WebPalette.neutral500),
                                              const SizedBox(width: 2),
                                              Text(
                                                'Thu gọn bước ${step.order}',
                                                style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),

                                  // RACI Roles
                                  Wrap(
                                    children: activeRoles.map((role) {
                                      final people = getPeopleForRole(role, step.assignments, roleLabels, submitterName);
                                      return buildRaciRoleTag(role, people);
                                    }).toList(),
                                  ),

                                  // Thông tin đã nhập của chính bước này
                                  ProcedureStepSubmittedAttributes(
                                    instance: currentItem,
                                    stepOrder: step.order,
                                    members: orgMembers,
                                  ),

                                  // Lời mời Hoàn duyệt ngay trên bước nếu được phép
                                  if (auth?.canWithdraw == true &&
                                      (auth?.withdrawStepId == step.id || auth?.withdrawStepName == step.name))
                                    _buildWithdrawCallout(
                                      text: 'procedure.detail.withdraw_current_step_notice'.tr(),
                                      onWithdraw: _handleWithdraw,
                                    ),

                                  if (step.isFinanceStep) buildFinanceVoucherCard(context, step),
                                ],
                              ),
                            ),
                          );
                        }

                        // 3. Normal Step (completed gọn hoặc pending): Timeline Row
                        return InkWell(
                          onTap: isDone
                              ? () {
                                  setState(() {
                                    _expandedSteps.add(step.id);
                                  });
                                }
                              : null,
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Left Circle Node
                                Container(
                                  width: 22,
                                  height: 22,
                                  decoration: BoxDecoration(
                                    color: isDone ? WebPalette.success500X10b981 : (isRejected ? WebPalette.danger400Xef4444 : Colors.white),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isDone ? WebPalette.success500X10b981 : WebPalette.neutral300,
                                      width: 1.5,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: isDone
                                      ? const Icon(LucideIcons.check, size: 12, color: Colors.white)
                                      : (isRejected
                                          ? const Icon(LucideIcons.x, size: 12, color: Colors.white)
                                          : Text(
                                              '${step.order}',
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral500),
                                            )),
                                ),
                                const SizedBox(width: 10),

                                // Right Step Info
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  'procedure.detail.step_order'.tr(args: {'order': step.order}),
                                                  style: const TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: WebPalette.neutral500,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  step.name,
                                                  style: TextStyle(
                                                    fontSize: 13.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDone ? WebPalette.neutral700 : WebPalette.neutral900,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          if (isDone)
                                            const Icon(LucideIcons.chevronDown, size: 16, color: WebPalette.neutral400)
                                          else
                                            const Text('—', style: TextStyle(fontSize: 12, color: WebPalette.neutral400)),
                                        ],
                                      ),
                                      const SizedBox(height: 5),

                                      // RACI Role Line for this step
                                      Wrap(
                                        children: activeRoles.map((role) {
                                          final people = getPeopleForRole(role, step.assignments, roleLabels, submitterName);
                                          return buildRaciRoleTag(role, people);
                                        }).toList(),
                                      ),

                                      // Thẻ Bước Tài chính (Phiếu thu / Phiếu chi) đồng bộ với Web
                                      if (step.isFinanceStep) buildFinanceVoucherCard(context, step),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      }),
                      ...currentItem.decisions.map((d) => ProcedureDecisionCard(decision: d)),
                      ProcedureSkippedBranch(steps: currentItem.skippedSteps),
                    ],
                    ),
                  ),

                  // ==========================================
                  // TAB 2: TRAO ĐỔI (CHAT / COMMENTS)
                  // ==========================================
                  ProcedureInstanceCommentsTab(
                    // Người chỉ xem nhờ phạm vi nhánh (`procedure.instance`) không gửi trao đổi.
                    canComment: auth == null || auth.canComment,
                    dio: widget.service.dio,
                    instanceId: currentItem.id,
                    comments: comments,
                    chatController: chatController,
                    onSendComment: (text) async {
                      final updated = await widget.service.postProcedureComment(instanceId: currentItem.id, body: text);
                      if (updated != null && mounted) {
                        chatController.clear();
                        setState(() => currentItem = updated);
                        widget.onDataChanged();
                      }
                    },
                    onInstanceUpdated: (updated) {
                      if (!mounted) return;
                      setState(() => currentItem = updated);
                      widget.onDataChanged();
                    },
                  ),

                  // ==========================================
                  // TAB 3: TỆP & TÀI LIỆU
                  // ==========================================
                  ProcedureInstanceAttachmentsTab(
                    dio: widget.service.dio,
                    instanceId: currentItem.id,
                    attachments: _attachments,
                    // Đang chạy: người trong hồ sơ (canComment) mới tải lên; người chỉ xem theo nhánh thì không.
                    canUpload: !currentItem.isOneOfficeHistory &&
                        ((currentItem.isRunning && (auth == null || auth.canComment)) || auth?.canSupplement == true),
                    isUploading: _isUploadingFile,
                    onUploadTap: () => _pickAndUploadFile(supplement: !currentItem.isRunning),
                    onAttachmentDeleted: () {
                      _loadAttachments();
                      _pollLatestData();
                      widget.onDataChanged();
                    },
                  ),

                  // ==========================================
                  // TAB 4: NHẬT KÝ (AUDIT TRAIL)
                  // ==========================================
                  historyActivities.isEmpty
                      ? Center(
                          child: Text('procedure.detail.no_history'.tr(), style: const TextStyle(color: AppColors.slate400, fontSize: 13)),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(16),
                          itemCount: historyActivities.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 10),
                          itemBuilder: (context, index) {
                            final act = historyActivities[index];
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: WebPalette.neutral200),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 24,
                                    height: 24,
                                    decoration: const BoxDecoration(
                                      color: WebPalette.neutral100,
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(LucideIcons.history, size: 14, color: WebPalette.neutral500),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Text(
                                              act.actorName.isNotEmpty ? act.actorName : 'procedure.detail.system_actor'.tr(),
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                            ),
                                            const Spacer(),
                                            Text(formatProcedureDateTime(act.createdAt), style: const TextStyle(fontSize: 10, color: WebPalette.neutral400)),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(act.summary, style: const TextStyle(fontSize: 12, color: WebPalette.neutral700)),
                                        if (act.comment != null && act.comment!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text('“${act.comment}”', style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: WebPalette.neutral500)),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
