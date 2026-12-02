import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import '../../../core/i18n/app_i18n.dart';
import '../../../models/procedure_models.dart';
import '../../../services/module_business_service.dart';
import '../../../theme/colors.dart';
import '../../../widgets/user_avatar.dart';
import '../services/procedure_runtime_api.dart';
import 'procedure_admin_dialogs.dart';
import 'procedure_modals.dart';
import 'procedure_step_extras.dart';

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
  Timer? _pollingTimer;

  @override
  void initState() {
    super.initState();
    currentItem = widget.initialItem;
    _initExpandedSteps();
    _loadOrgContext();
    _loadAttachments();
    // Tự động tải lại mỗi 5s để cập nhật trao đổi và trạng thái mới nhất
    _pollingTimer = Timer.periodic(const Duration(seconds: 5), (_) => _pollLatestData());
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12.5)),
        backgroundColor: isError ? const Color(0xFFDC2626) : const Color(0xFF16A34A),
        behavior: SnackBarBehavior.floating,
      ),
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
        contentType: 'application/octet-stream',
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
          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFFD97706)),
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
              backgroundColor: const Color(0xFFF59E0B),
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
        color: const Color(0xFFFEF9C3), // yellow-100
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: const Color(0xFFFDE047)), // yellow-300
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF854D0E), // yellow-800
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          const SizedBox(width: 10),
          OutlinedButton(
            onPressed: isExecutingAction ? null : onWithdraw,
            style: OutlinedButton.styleFrom(
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFCBD5E1)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
            ),
            child: Text(
              'procedure.action.withdraw'.tr(),
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: Color(0xFF1E293B)),
            ),
          ),
        ],
      ),
    );
  }

  String? _getWaitingLabel(ProcedureInstanceStep step) {
    if (currentItem.status != 'running') return null;
    if (step.integration?.module == 'finance') return 'Tài chính';
    final stage = currentItem.authorization?.currentRoleStage ?? step.currentRoleStage;
    final rolesToSearch = stage != null ? [stage] : ['A', 'R', 'E', 'C'];
    final names = <String>[];
    for (final role in rolesToSearch) {
      for (final a in step.assignments) {
        if (a.role == role) {
          final label = a.subjectLabel?.trim();
          if (label != null && label.isNotEmpty) {
            names.add(label);
          } else if (a.subjectId != null) {
            final m = orgMembers.firstWhere(
              (x) => x['userId'] == a.subjectId || x['id'] == a.subjectId,
              orElse: () => {},
            );
            if (m['displayName'] != null && m['displayName']!.isNotEmpty) {
              names.add(m['displayName']!);
            }
          }
        }
      }
    }
    final uniqueNames = names.toSet().toList();
    if (uniqueNames.isEmpty) {
      return stage != null ? 'vai $stage' : null;
    }
    if (uniqueNames.length <= 2) {
      return uniqueNames.join(', ');
    }
    return '${uniqueNames.take(2).join(', ')} +${uniqueNames.length - 2}';
  }

  @override
  void dispose() {
    _pollingTimer?.cancel();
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

    final completedSteps = currentItem.steps.where((s) => s.isCompleted).length;
    final totalSteps = currentItem.steps.length;
    final progressLabel = '$completedSteps/$totalSteps';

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
                decoration: BoxDecoration(color: const Color(0xFFCBD5E1), borderRadius: BorderRadius.circular(2)),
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
                                    ? const Color(0xFFECFDF5)
                                    : (currentItem.isRejected ? const Color(0xFFFEF2F2) : const Color(0xFFEFF6FF)),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(
                                  color: currentItem.isCompleted
                                      ? const Color(0xFF86EFAC)
                                      : (currentItem.isRejected ? const Color(0xFFFCA5A5) : const Color(0xFFDBEAFE)),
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
                                      ? const Color(0xFF059669)
                                      : (currentItem.isRejected ? const Color(0xFFDC2626) : const Color(0xFF2563EB)),
                                ),
                              ),
                            ),
                            if (currentItem.slaCountdownText != null) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: currentItem.isSlaBreached
                                      ? const Color(0xFFFEE2E2)
                                      : (currentItem.isSlaWarning ? const Color(0xFFFEF3C7) : const Color(0xFFDCFCE7)),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: currentItem.isSlaBreached
                                        ? const Color(0xFFFCA5A5)
                                        : (currentItem.isSlaWarning ? const Color(0xFFFDE68A) : const Color(0xFF86EFAC)),
                                  ),
                                ),
                                child: Text(
                                  currentItem.slaCountdownText!,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: currentItem.isSlaBreached
                                        ? const Color(0xFFB91C1C)
                                        : (currentItem.isSlaWarning ? const Color(0xFFB45309) : const Color(0xFF15803D)),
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
                                  side: const BorderSide(color: Color(0xFFF59E0B)),
                                  backgroundColor: const Color(0xFFFFFBEB),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.action.withdraw'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFB45309))),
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
                                  side: const BorderSide(color: Color(0xFFBFDBFE)),
                                  backgroundColor: const Color(0xFFEFF6FF),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.relink_short'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF1D4ED8))),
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
                                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                                  backgroundColor: const Color(0xFFFEF2F2),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.reverse_title'.tr(), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFFDC2626))),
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
                                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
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
                                  side: const BorderSide(color: Color(0xFFCBD5E1)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.cancel_case'.tr(), style: const TextStyle(fontSize: 11, color: Color(0xFF475569))),
                              ),
                            if (auth?.canDelete == true) ...[
                              const SizedBox(width: 6),
                              OutlinedButton(
                                onPressed: () async {
                                  final confirm = await showDialog<bool>(
                                    context: context,
                                    builder: (ctx) => AlertDialog(
                                      title: Text('procedure.detail.delete_case'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Color(0xFFDC2626))),
                                      content: Text('procedure.detail.delete_confirm_message'.tr()),
                                      actions: [
                                        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.close'.tr())),
                                        ElevatedButton(
                                          style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFDC2626), foregroundColor: Colors.white),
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
                                  side: const BorderSide(color: Color(0xFFFCA5A5)),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
                                ),
                                child: Text('procedure.detail.delete_case'.tr(), style: const TextStyle(fontSize: 11, color: Color(0xFFDC2626))),
                              ),
                            ],
                            const SizedBox(width: 4),
                            IconButton(
                              icon: const Icon(Icons.close, size: 20, color: AppColors.slate500),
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
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    currentItem.code,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, fontFamily: 'monospace', color: Color(0xFF64748B)),
                  ),
                  const SizedBox(height: 6),
                  // Metadata line exactly as Web
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_initiated_by'.tr()),
                            TextSpan(text: submitterName, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                          ],
                        ),
                      ),
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_procedure'.tr()),
                            TextSpan(text: '${currentItem.definitionName} · v${currentItem.definitionVersion}', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                          ],
                        ),
                      ),
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_source'.tr()),
                            TextSpan(text: 'procedure.detail.meta_source_manual'.tr(), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
                          ],
                        ),
                      ),
                      RichText(
                        text: TextSpan(
                          style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                          children: [
                            TextSpan(text: 'procedure.detail.meta_opened_at'.tr()),
                            TextSpan(text: formatProcedureDateTime(currentItem.startedAt), style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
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
              labelColor: const Color(0xFF2563EB),
              unselectedLabelColor: const Color(0xFF64748B),
              indicatorColor: const Color(0xFF2563EB),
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
                        decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
                        child: Text(progressLabel, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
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
                          decoration: BoxDecoration(color: const Color(0xFFDBEAFE), borderRadius: BorderRadius.circular(10)),
                          child: Text('${comments.length}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                        ),
                      ],
                    ],
                  ),
                ),
                Tab(text: 'procedure.detail.tab_files'.tr()),
                Tab(
                  child: Row(
                    children: [
                      Text('procedure.detail.tab_log'.tr(), style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                      if (historyActivities.isNotEmpty) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: const Color(0xFFF1F5F9), borderRadius: BorderRadius.circular(10)),
                          child: Text('${historyActivities.length}', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF475569))),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 1, color: Color(0xFFE2E8F0)),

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
                        ...currentItem.steps.map((step) {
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
                              color: const Color(0xFFFFFDF5),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: const Color(0xFFFDE68A), width: 1.5),
                              boxShadow: [
                                BoxShadow(
                                  color: const Color(0xFFD97706).withValues(alpha: 0.04),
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
                                  // Step Header Row with amber node & SLA
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFFF59E0B),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: Text(
                                          '${step.order}',
                                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: RichText(
                                          text: TextSpan(
                                            children: [
                                              TextSpan(
                                                text: '${'procedure.detail.step_in_progress'.tr(args: {'order': step.order})}  ',
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFFB45309)),
                                              ),
                                              TextSpan(
                                                text: step.name,
                                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                              ),
                                              if (_getWaitingLabel(step) != null) ...[
                                                const TextSpan(text: '  '),
                                                TextSpan(
                                                  text: 'Đang chờ ${_getWaitingLabel(step)}',
                                                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w500, color: Color(0xFF64748B)),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                      ),
                                      if (currentItem.slaCountdownText != null)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: currentItem.isSlaBreached
                                                ? const Color(0xFFFEE2E2)
                                                : const Color(0xFFFEF3C7),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: Text(
                                            currentItem.slaCountdownText!,
                                            style: TextStyle(
                                              fontSize: 10,
                                              fontWeight: FontWeight.bold,
                                              color: currentItem.isSlaBreached
                                                  ? const Color(0xFFB91C1C)
                                                  : const Color(0xFFB45309),
                                            ),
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
                                  // Phân rã công việc WBS / Subtasks cho vai E
                                  ProcedureSubtasksInlinePanel(
                                    instance: currentItem,
                                    step: step,
                                    busy: isExecutingAction,
                                    onCompleteSubtask: (subtaskId) async {
                                      setState(() => isExecutingAction = true);
                                      final res = await ProcedureRuntimeApi.completeSubtask(
                                        widget.service.dio,
                                        instanceId: currentItem.id,
                                        subtaskId: subtaskId,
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
                                    onCancelSubtask: (subtaskId) async {
                                      setState(() => isExecutingAction = true);
                                      final res = await ProcedureRuntimeApi.cancelSubtask(
                                        widget.service.dio,
                                        instanceId: currentItem.id,
                                        subtaskId: subtaskId,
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
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                                    ),
                                    const SizedBox(height: 6),
                                    TextField(
                                      controller: stepNoteController,
                                      maxLines: 3,
                                      decoration: InputDecoration(
                                        hintText: 'procedure.detail.request_note_hint'.tr(),
                                        hintStyle: const TextStyle(fontSize: 12, color: Color(0xFF94A3B8)),
                                        filled: true,
                                        fillColor: Colors.white,
                                        contentPadding: const EdgeInsets.all(10),
                                        enabledBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
                                        ),
                                        focusedBorder: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(8),
                                          borderSide: const BorderSide(color: Color(0xFFF59E0B)),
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
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFFCBD5E1), style: BorderStyle.solid),
                                        ),
                                        child: Row(
                                          children: [
                                            const Icon(Icons.attach_file, size: 14, color: Color(0xFF64748B)),
                                            const SizedBox(width: 6),
                                            Expanded(
                                              child: Text(
                                                _attachments.isNotEmpty
                                                    ? '${'procedure.detail.attach_label'.tr()} (${_attachments.length})'
                                                    : 'procedure.detail.attach_label'.tr(),
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (_isUploadingFile)
                                              const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                            else
                                              Text(
                                                'procedure.detail.add_file'.tr(),
                                                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF2563EB)),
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
                                              foregroundColor: const Color(0xFFDC2626),
                                              side: const BorderSide(color: Color(0xFFFCA5A5)),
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
                                              foregroundColor: const Color(0xFFD97706),
                                              side: const BorderSide(color: Color(0xFFFDE68A)),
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
                                            backgroundColor: auth.canApprove ? const Color(0xFF16A34A) : const Color(0xFFFBBF24),
                                            foregroundColor: auth.canApprove ? Colors.white : const Color(0xFF78350F),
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
                                        style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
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
                              border: Border.all(color: const Color(0xFFE2E8F0)),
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
                                    children: [
                                      Container(
                                        width: 22,
                                        height: 22,
                                        decoration: const BoxDecoration(
                                          color: Color(0xFF10B981),
                                          shape: BoxShape.circle,
                                        ),
                                        alignment: Alignment.center,
                                        child: const Icon(Icons.check, size: 12, color: Colors.white),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'procedure.detail.step_label'.tr(args: {'order': step.order, 'name': step.name}),
                                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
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
                                              const Icon(Icons.keyboard_arrow_up, size: 14, color: Color(0xFF64748B)),
                                              const SizedBox(width: 2),
                                              Text(
                                                'Thu gọn bước ${step.order}',
                                                style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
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
                                    color: isDone ? const Color(0xFF10B981) : (isRejected ? const Color(0xFFEF4444) : Colors.white),
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: isDone ? const Color(0xFF10B981) : const Color(0xFFCBD5E1),
                                      width: 1.5,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: isDone
                                      ? const Icon(Icons.check, size: 12, color: Colors.white)
                                      : (isRejected
                                          ? const Icon(Icons.close, size: 12, color: Colors.white)
                                          : Text(
                                              '${step.order}',
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Color(0xFF64748B)),
                                            )),
                                ),
                                const SizedBox(width: 10),

                                // Right Step Info
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              'procedure.detail.step_label'.tr(args: {'order': step.order, 'name': step.name}),
                                              style: TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.w600,
                                                color: isDone ? const Color(0xFF334155) : const Color(0xFF1E293B),
                                              ),
                                            ),
                                          ),
                                          if (isDone)
                                            const Icon(Icons.keyboard_arrow_down, size: 14, color: Color(0xFF94A3B8))
                                          else
                                            const Text('—', style: TextStyle(fontSize: 12, color: Color(0xFF94A3B8))),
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
                    ],
                    ),
                  ),

                  // ==========================================
                  // TAB 2: TRAO ĐỔI (CHAT / COMMENTS)
                  // ==========================================
                  Column(
                    children: [
                      Expanded(
                        child: comments.isEmpty
                            ? Center(
                                child: Text('procedure.detail.no_discussion'.tr(), style: const TextStyle(color: AppColors.slate400, fontSize: 13)),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: comments.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 12),
                                itemBuilder: (context, index) {
                                  final act = comments[index];
                                  return Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFF8FAFC),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(color: const Color(0xFFE2E8F0)),
                                    ),
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            UserAvatar(
                                              userId: act.actorId,
                                              name: act.actorName,
                                              size: 20,
                                              background: const Color(0xFFDBEAFE),
                                              foreground: const Color(0xFF2563EB),
                                              fontSize: 8,
                                            ),
                                            const SizedBox(width: 6),
                                            Text(act.actorName, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                                            const Spacer(),
                                            Text(formatProcedureDateTime(act.createdAt), style: const TextStyle(fontSize: 10, color: AppColors.slate400)),
                                          ],
                                        ),
                                        const SizedBox(height: 6),
                                        Text(act.comment ?? act.summary, style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: const BoxDecoration(
                          color: Colors.white,
                          border: Border(top: BorderSide(color: Color(0xFFE2E8F0))),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: chatController,
                                decoration: InputDecoration(
                                  hintText: 'procedure.detail.discussion_hint'.tr(),
                                  hintStyle: const TextStyle(fontSize: 13, color: AppColors.slate400),
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                  filled: true,
                                  fillColor: const Color(0xFFF8FAFC),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(20), borderSide: const BorderSide(color: Color(0xFFCBD5E1))),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: const Icon(Icons.send, color: Color(0xFF2563EB)),
                              onPressed: () async {
                                final text = chatController.text.trim();
                                if (text.isEmpty) return;
                                final updated = await widget.service.postProcedureComment(instanceId: currentItem.id, body: text);
                                if (updated != null) {
                                  chatController.clear();
                                  setState(() => currentItem = updated);
                                  widget.onDataChanged();
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  // ==========================================
                  // TAB 3: TỆP & TÀI LIỆU
                  // ==========================================
                  Column(
                    children: [
                      if (!currentItem.isOneOfficeHistory && (currentItem.isRunning || auth?.canSupplement == true))
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                          child: SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: _isUploadingFile
                                  ? null
                                  : () => _pickAndUploadFile(supplement: !currentItem.isRunning),
                              icon: _isUploadingFile
                                  ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2))
                                  : const Icon(Icons.upload_file_outlined, size: 16),
                              label: Text('procedure.detail.upload_file'.tr(), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF2563EB),
                                side: const BorderSide(color: Color(0xFFBFDBFE)),
                                backgroundColor: const Color(0xFFEFF6FF),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: _attachments.isEmpty
                            ? Center(
                                child: Text('procedure.detail.no_files'.tr(), style: const TextStyle(color: AppColors.slate400, fontSize: 13)),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.all(16),
                                itemCount: _attachments.length,
                                separatorBuilder: (_, _) => const SizedBox(height: 10),
                                itemBuilder: (context, index) {
                                  final att = _attachments[index];
                                  final sizeKb = att.sizeBytes != null ? (att.sizeBytes! / 1024).round() : 0;
                                  return InkWell(
                                    borderRadius: BorderRadius.circular(10),
                                    onTap: () => ProcedureRuntimeApi.openAttachmentPreview(
                                      context,
                                      widget.service.dio,
                                      instanceId: currentItem.id,
                                      attachment: att,
                                    ),
                                    child: Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: const Color(0xFFE2E8F0)),
                                      ),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.attach_file, color: Color(0xFF2563EB), size: 20),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Text(att.fileName, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0F172A))),
                                                Text('procedure.detail.file_meta'.tr(args: {'size': sizeKb, 'user': att.uploadedBy}), style: const TextStyle(fontSize: 11, color: AppColors.slate500)),
                                              ],
                                            ),
                                          ),
                                          const Icon(Icons.visibility_outlined, size: 18, color: Color(0xFF64748B)),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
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
                                border: Border.all(color: const Color(0xFFE2E8F0)),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 24,
                                    height: 24,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFFF1F5F9),
                                      shape: BoxShape.circle,
                                    ),
                                    alignment: Alignment.center,
                                    child: const Icon(Icons.history, size: 14, color: Color(0xFF64748B)),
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
                                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                                            ),
                                            const Spacer(),
                                            Text(formatProcedureDateTime(act.createdAt), style: const TextStyle(fontSize: 10, color: Color(0xFF94A3B8))),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(act.summary, style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                                        if (act.comment != null && act.comment!.isNotEmpty) ...[
                                          const SizedBox(height: 4),
                                          Text('“${act.comment}”', style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: Color(0xFF64748B))),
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
