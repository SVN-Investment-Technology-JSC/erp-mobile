import 'package:power_quality_analysis/shared/utils/erp_share_link.dart';
import '../../../../../shared/widgets/related_projects_card.dart';
import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import 'package:power_quality_analysis/features/hrm/data/models/hrm_models.dart';
import 'package:power_quality_analysis/features/hrm/data/services/hrm_service.dart';
import 'package:power_quality_analysis/core/utils/user_resolver.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../absence/domain/absence_logic.dart';
import '../../../absence/domain/absence_models.dart';
import 'hrm_request_comments_section.dart';
import 'hrm_multi_approver_section.dart';
import '../../data/approval_hidden_store.dart';
import '../../data/hrm_approval_progress_service.dart';
import '../../domain/approval_done_tab_logic.dart';
import '../../domain/approval_progress_logic.dart';
import 'hrm_request_formatters.dart';
import 'hrm_request_revise_sheet.dart';
import 'hrm_post_approval_edit_action.dart';
import 'hrm_post_approval_history_section.dart';
import '../../../../attendance/data/services/linkable_projects.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class HrmRequestDetailBottomSheet extends StatefulWidget {
  final HrmRequestItem request;
  final HrmService hrmService;

  /// Trao đổi cần tô (thông báo `&comment=<id>`).
  final String? highlightCommentId;
  final VoidCallback onRefreshData;
  final String Function(DateTime) formatDate;
  final String Function(DateTime) formatTime;
  final String Function(double?) formatCurrency;
  final String Function(String) getEmployeeInitials;

  const HrmRequestDetailBottomSheet({
    super.key,
    required this.request,
    this.highlightCommentId,
    required this.hrmService,
    required this.onRefreshData,
    required this.formatDate,
    required this.formatTime,
    required this.formatCurrency,
    required this.getEmployeeInitials,
  });

  @override
  State<HrmRequestDetailBottomSheet> createState() => _HrmRequestDetailBottomSheetState();
}

class _HrmRequestDetailBottomSheetState extends State<HrmRequestDetailBottomSheet> {
  late HrmRequestItem _request;
  String? _opinionError;
  final TextEditingController _opinionCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();

  bool _isActionBusy = false;

  /// Tiến độ duyệt trực tiếp của đơn (người duyệt từng suất, `myPartDone`, `waitingFor`); null khi không thuộc nhóm này.
  DirectApprovalSummary? _summary;
  int _reloadToken = 0;

  void _reloadApprovalProgress() => setState(() => _reloadToken++);

  /// Dòng "Bạn đã duyệt, đang chờ" kèm tên người còn thiếu.
  String _waitingNotice() {
    final names = waitingNames(_summary?.waitingFor ?? const []);
    return names.isEmpty
        ? 'hrm_approval.my_part_done_generic'.tr()
        : 'hrm_approval.my_part_done'.tr(args: {'names': names});
  }

  @override
  void initState() {
    super.initState();
    _request = widget.request;
    _opinionCtrl.addListener(_onOpinionChanged);
  }

  void _onOpinionChanged() {
    if (_opinionError != null && _opinionCtrl.text.trim().isNotEmpty) {
      setState(() => _opinionError = null);
    }
  }

  @override
  void dispose() {
    _opinionCtrl.removeListener(_onOpinionChanged);
    _opinionCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollCtrl.hasClients) {
        _scrollCtrl.animateTo(
          _scrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _resolveApproverName(HrmRequestItem req) {
    final uuidPattern = RegExp(
      r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$',
    );

    // 1. Tên người phân công / xử lý hiện tại (currentAssigneeName)
    if (req.currentAssigneeName != null &&
        req.currentAssigneeName!.trim().isNotEmpty &&
        req.currentAssigneeName != 'Cấp quản lý' &&
        !uuidPattern.hasMatch(req.currentAssigneeName!.trim())) {
      return req.currentAssigneeName!.trim();
    }

    // 2. Tra cứu qua approverName nếu không phải UUID hoặc Cấp quản lý
    if (req.approverName != null &&
        req.approverName!.trim().isNotEmpty &&
        req.approverName != 'Cấp quản lý' &&
        !uuidPattern.hasMatch(req.approverName!.trim())) {
      return req.approverName!.trim();
    }

    // 3. Tra cứu qua UserResolver nếu approverName hoặc currentAssigneeName là UUID
    final candidateId = (req.approverName != null && uuidPattern.hasMatch(req.approverName!.trim()))
        ? req.approverName!.trim()
        : (req.currentAssigneeName != null && uuidPattern.hasMatch(req.currentAssigneeName!.trim()))
            ? req.currentAssigneeName!.trim()
            : null;
    if (candidateId != null) {
      final resolved = UserResolver.resolveName(candidateId);
      if (resolved.isNotEmpty && resolved != '—' && !uuidPattern.hasMatch(resolved)) {
        return resolved;
      }
    }

    // 4. Fallback mặc định
    return 'Cấp quản lý';
  }

  Future<void> _handleReverseApprovedRequest() async {
    final messenger = ScaffoldMessenger.of(context);
    final nav = Navigator.of(context);
    String reasonDraft = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('hrm_approval.reverse'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('hrm_approval.reverse_desc'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
              const SizedBox(height: 10),
              TextField(
                maxLines: 3,
                onChanged: (v) => reasonDraft = v,
                decoration: InputDecoration(
                  hintText: 'hrm_approval.reverse_hint'.tr(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
          ElevatedButton(
            onPressed: () {
              final text = reasonDraft.trim();
              if (text.isEmpty) return;
              Navigator.pop(ctx, text);
            },
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
            child: Text('hrm_approval.reverse_confirm'.tr()),
          ),
        ],
      ),
    );
    if (reason == null || reason.isEmpty || !mounted) return;

    setState(() => _isActionBusy = true);
    final res = await widget.hrmService.reverseApprovedRequest(
      type: _request.type,
      id: _request.id,
      reason: reason,
      expectedUpdatedAt: _request.updatedAt,
    );
    if (!mounted) return;
    if (res.ok) {
      nav.pop();
      WidgetsBinding.instance.addPostFrameCallback((_) {
        widget.onRefreshData();
        messenger.showSnackBar(
          SnackBar(
            content: Text('hrm_approval.reverse_done'.tr()),
            backgroundColor: WebPalette.success600X059669,
            behavior: SnackBarBehavior.floating,
          ),
        );
      });
    } else {
      setState(() => _isActionBusy = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(res.errorMessage ?? 'hrm_approval.reverse_failed'.tr()),
          backgroundColor: Colors.redAccent,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  /// "Rút lại duyệt của tôi": hỏi lý do (bắt buộc), xóa lượt duyệt của mình rồi nạp lại để duyệt / từ chối lại.
  Future<void> _handleWithdrawApproval() async {
    final messenger = ScaffoldMessenger.of(context);
    String reasonDraft = '';
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('hrm_approval.withdraw'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('hrm_approval.withdraw_desc'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral600)),
              const SizedBox(height: 10),
              TextField(
                maxLines: 3,
                onChanged: (v) => reasonDraft = v,
                decoration: InputDecoration(
                  hintText: 'hrm_approval.withdraw_hint'.tr(),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                  isDense: true,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('common.cancel'.tr())),
          ElevatedButton(
            onPressed: () {
              final text = reasonDraft.trim();
              if (text.isEmpty) return;
              Navigator.pop(ctx, text);
            },
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.warning600Xd97706, foregroundColor: Colors.white),
            child: Text('hrm_approval.withdraw_confirm'.tr()),
          ),
        ],
      ),
    );
    if (reason == null || reason.isEmpty || !mounted) return;

    setState(() => _isActionBusy = true);
    String? error;
    try {
      await HrmApprovalProgressService.instance.withdrawApproval(_request.apiKind, _request.id, reason);
    } on HrmApprovalException catch (e) {
      error = e.message;
    } catch (_) {
      error = 'hrm_approval.withdraw_failed'.tr();
    }
    if (!mounted) return;
    setState(() => _isActionBusy = false);
    if (error == null) ApprovalHiddenStore.instance.unhide(_request.apiKind, _request.id);
    // Thành công hay lỗi 409 (đã đổi trạng thái) đều nạp lại để thẻ và nút khớp máy chủ.
    _reloadApprovalProgress();
    widget.onRefreshData();
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(error ?? 'hrm_approval.withdraw_done'.tr()),
        backgroundColor: error == null ? WebPalette.success600X059669 : Colors.redAccent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  /// Nút "Chỉnh sửa đơn" của người duyệt (dùng cho cả lúc chờ duyệt lẫn lúc đã duyệt phần mình).
  Widget _buildReviseButton() {
    // Đơn vắng mặt chưa có luồng sửa (từ chối hoặc huỷ rồi tạo lại).
    if (_request.type == HrmRequestType.absence) return const SizedBox.shrink();
    return Align(
      alignment: Alignment.centerRight,
      child: TextButton.icon(
        onPressed: _isActionBusy
            ? null
            : () => showAppModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => HrmRequestReviseSheet(
                    hrmService: widget.hrmService,
                    kind: _request.apiKind,
                    requestId: _request.id,
                    isApprover: true,
                    initialFromAt: _request.startDate,
                    initialToAt: _request.endDate,
                    initialDescription: _request.note ?? _request.reason,
                    initialLeaveTypeName: _request.type == HrmRequestType.leave ? _request.title : null,
                    expectedUpdatedAt: _request.updatedAt,
                    onSuccess: widget.onRefreshData,
                    employeeId: _request.employeeId,
                    initialDurationDays: _request.type == HrmRequestType.leave &&
                            _request.leaveUnit != 'HOURS' &&
                            (_request.groupRanges?.length ?? 0) <= 1
                        ? _request.durationDays
                        : null,
                  ),
                ),
        icon: const Icon(LucideIcons.pencil, size: 16),
        label: const Text('Chỉnh sửa đơn', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
      ),
    );
  }

  /// Khoá loại `linkable` của HRM theo loại đơn (cùng `linkable.mapper.ts` của máy chủ).
  static String? _relatedKind(String apiKind) {
    switch (apiKind) {
      case 'leave':
        return 'hrm.leave-request';
      case 'ot':
        return 'hrm.ot-request';
      case 'business_trip':
        return 'hrm.business-trip';
      default:
        return null;
    }
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(label, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500)),
          ),
          Expanded(
            child: Text(
              value,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: WebPalette.neutral900),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isPending = _request.status == HrmRequestStatus.pending;
    final isApproved = _request.status == HrmRequestStatus.approved;
    final String timeDisplay = _request.displayPeriod;

    String quantityLabel = 'hrm_requests.qty_leave'.tr();
    String quantityValue = '1';
    if (_request.type == HrmRequestType.leave) {
      quantityLabel = 'hrm_requests.qty_leave'.tr();
      if (_request.durationDays != null) {
        final d = _request.durationDays!;
        quantityValue = d == d.toInt() ? '${d.toInt()}' : '$d';
      }
    } else if (_request.type == HrmRequestType.overtime) {
      quantityLabel = 'hrm_requests.qty_ot_hours'.tr();
      double? totalOtHours = _request.durationHours;
      if (_request.groupRanges != null && _request.groupRanges!.isNotEmpty) {
        final sumHours = _request.groupRanges!.fold<double>(0, (acc, r) => acc + r.hours);
        if (sumHours > 0) totalOtHours = sumHours;
      }
      if (totalOtHours != null) {
        final h = totalOtHours;
        quantityValue = 'hrm_requests.hours_value'.tr(args: {'hours': h == h.toInt() ? h.toInt() : h.toStringAsFixed(1)});
      } else {
        quantityValue = '—';
      }
    } else if (_request.type == HrmRequestType.businessTrip) {
      quantityLabel = 'hrm_requests.qty_trip_days'.tr();
      quantityValue = _request.durationDays != null ? '${_request.durationDays}' : '—';
    } else if (_request.type == HrmRequestType.advance) {
      quantityLabel = 'hrm_requests.qty_amount'.tr();
      quantityValue = widget.formatCurrency(_request.amount);
    } else if (_request.type == HrmRequestType.absence) {
      final absence = HrmAbsenceRequest.fromJson(_request.raw ?? const {});
      quantityLabel = 'hrm_absence.detail.duration'.tr();
      quantityValue = '${absenceRangeLength(absence.durationMinutes)} · ${absenceTreatmentBadge(absence.treatment)}';
    } else if (_request.type == HrmRequestType.attendanceCorrection) {
      quantityLabel = 'hrm_requests.qty_explain_type'.tr();
      quantityValue = _request.reason.isNotEmpty ? _request.reason : 'hrm_requests.forgot_checkin'.tr();
    }

    final shortId = _request.id.length > 8 ? _request.id.substring(_request.id.length - 8).toUpperCase() : _request.id.toUpperCase();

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
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Sticky Header: Drag Handle, Title & Close Button
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 38,
                      height: 4,
                      margin: const EdgeInsets.only(bottom: 12),
                      decoration: BoxDecoration(
                        color: WebPalette.neutral300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'hrm_requests.detail_title'.tr(),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Chia sẻ link đơn: cho người làm đơn gửi người khác và cho người duyệt gửi người xử lý (như web).
                          if (_request.id.isNotEmpty)
                            ErpShareButton(
                              targets: [ErpShareTarget(label: 'share_link.label_request'.tr(), url: ErpShareLink.hrmRequest(_request.id))],
                            ),
                          IconButton(
                            icon: const Icon(LucideIcons.x, size: 20, color: WebPalette.neutral500),
                            onPressed: () => Navigator.pop(context),
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(),
                          ),
                        ],
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: WebPalette.neutral100),

            // Scrollable Content
            Flexible(
              child: SingleChildScrollView(
                controller: _scrollCtrl,
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Top Card Banner matching Web
                    Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: WebPalette.primary50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.primary100Xfef3c7),
                ),
                child: Row(
                  children: [
                    // Web: tiêu đề chi tiết đơn chỉ có tên loại đơn, không icon trang trí.
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _request.typeLabel,
                            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'hrm_requests.request_id'.tr(args: {'id': shortId}),
                            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: isPending
                            ? WebPalette.warning50Xfff7ed
                            : (isApproved ? WebPalette.success50Xecfdf5 : WebPalette.neutral100),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isPending
                              ? WebPalette.warning100Xffedd5
                              : (isApproved ? WebPalette.success200Xa7f3d0 : WebPalette.neutral200),
                        ),
                      ),
                      child: Text(
                        isPending
                            ? 'hrm_requests.status_pending'.tr()
                            : (isApproved
                                ? 'hrm_requests.flow_approved'.tr()
                                : (_request.status == HrmRequestStatus.rejected ? 'common.reject'.tr() : 'hrm_requests.status_cancelled'.tr())),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: isPending
                              ? WebPalette.warning500Xea580c
                              : (isApproved ? WebPalette.success600X059669 : WebPalette.neutral500),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Section: Thông tin nhân viên
              Text(
                'hrm_requests.sec_employee'.tr(),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: WebPalette.neutral200,
                    child: Text(
                      widget.getEmployeeInitials(_request.employeeName),
                      style: const TextStyle(color: WebPalette.neutral600, fontWeight: FontWeight.bold, fontSize: 13),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _request.employeeName,
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _request.department.isNotEmpty ? '${_request.employeeCode} · ${_request.department}' : _request.employeeCode,
                          style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Details Key-Value Table matching Web
              const Divider(color: WebPalette.neutral100, height: 1),
              _buildDetailRow('hrm_requests.filter_type'.tr(), _request.typeLabel),
              const Divider(color: WebPalette.neutral100, height: 1),
              _buildDetailRow('hrm_requests.row_time'.tr(), timeDisplay),
              const Divider(color: WebPalette.neutral100, height: 1),
              _buildDetailRow('hrm_requests.row_reason'.tr(), _request.reason.isNotEmpty ? _request.reason : '—'),
              const Divider(color: WebPalette.neutral100, height: 1),
              _buildDetailRow('common.description'.tr(), (_request.note != null && _request.note!.isNotEmpty) ? _request.note! : '—'),
              const Divider(color: WebPalette.neutral100, height: 1),
              _buildDetailRow(quantityLabel, quantityValue),
              const Divider(color: WebPalette.neutral100, height: 1),
              // Dự án, công việc đã gắn đơn này ở Không gian làm việc; ẩn khi chưa có hoặc loại đơn chưa gắn được.
              if (_relatedKind(_request.apiKind) != null)
                RelatedProjectsCard(kind: _relatedKind(_request.apiKind)!, objectId: _request.id, margin: const EdgeInsets.only(top: 10)),
              if (_request.type == HrmRequestType.overtime) ...[
                Builder(builder: (_) {
                  final restText = formatNextDayRestLabel(
                    _request.nextDayRest,
                    isOvernight: isOvernightDateRange(_request.startDate, _request.endDate),
                  );
                  if (restText == null) return const SizedBox.shrink();
                  return Column(
                    children: [
                      _buildDetailRow('Sáng hôm sau', restText),
                      const Divider(color: WebPalette.neutral100, height: 1),
                    ],
                  );
                }),
              ],
              if (_request.groupRanges != null && _request.groupRanges!.isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            _request.type == HrmRequestType.overtime
                                ? 'Số khoảng làm thêm'
                                : 'Chi tiết các khoản nghỉ',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
                          ),
                          Text(
                            _request.type == HrmRequestType.overtime
                                ? '${_request.groupRanges!.length} khoảng'
                                : '${_request.groupRanges!.length} khoản',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: WebPalette.info500),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ..._request.groupRanges!.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final r = entry.value;
                        final isOt = _request.type == HrmRequestType.overtime;
                        if (isOt) {
                          final row = formatCompactOtRange(r, fallbackNextDayRest: _request.nextDayRest);
                          return Container(
                            margin: EdgeInsets.only(top: idx > 0 ? 6 : 0),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: WebPalette.neutral100),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text('${row.dayLabel} • ${row.timeLabel}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800)),
                                    Text(row.hoursLabel, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.success600X059669)),
                                  ],
                                ),
                                if (row.nextDayRestLabel != null) ...[
                                  const SizedBox(height: 3),
                                  Text('Sáng hôm sau: ${row.nextDayRestLabel}', style: const TextStyle(fontSize: 11, color: WebPalette.neutral500)),
                                ],
                              ],
                            ),
                          );
                        }
                        final periodStr = r.displayPeriod;
                        return Container(
                          margin: EdgeInsets.only(top: idx > 0 ? 6 : 0),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: WebPalette.neutral100),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Khoản ${idx + 1}', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: WebPalette.neutral500)),
                                    const SizedBox(height: 2),
                                    Text(periodStr, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.neutral800)),
                                  ],
                                ),
                              ),
                              Text(
                                formatLeaveDuration(r.duration, _request.leaveUnit),
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.success600X059669),
                              ),
                            ],
                          ),
                        );
                      }),
                      if (_request.type == HrmRequestType.overtime && _request.totalOtHours != null) ...[
                        const Divider(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Tổng thời gian làm thêm', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: WebPalette.neutral700)),
                            Text(formatOtHours(_request.totalOtHours!), style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: WebPalette.success600X059669)),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 8),
                const Divider(color: WebPalette.neutral100, height: 1),
              ],
              if (_request.projectName != null || _request.projectCode != null || _request.projectId != null) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: WebPalette.neutral100Xeff6ff,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: WebPalette.info200Xbfdbfe),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Dự án liên quan:', style: TextStyle(fontSize: 12, color: WebPalette.neutral600)),
                          Flexible(
                            child: Text(
                              _request.projectName ?? _request.projectCode ?? _request.projectId!,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.info800X1e3a8a),
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      if (_request.projectCode != null && _request.projectCode!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Mã dự án:', style: TextStyle(fontSize: 11.5, color: WebPalette.neutral600)),
                            Text(_request.projectCode!, style: const TextStyle(fontSize: 11.5, fontFamily: 'monospace', fontWeight: FontWeight.w600, color: WebPalette.neutral800)),
                          ],
                        ),
                      ],
                      if (_request.projectStatus != null && _request.projectStatus!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Trạng thái dự án:', style: TextStyle(fontSize: 11.5, color: WebPalette.neutral600)),
                            Text(hrmProjectStatusLabel(_request.projectStatus), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral800)),
                          ],
                        ),
                      ],
                      if (_request.projectLinkStatus != null && _request.projectLinkStatus!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Ghi nhận ở Workspace:', style: TextStyle(fontSize: 11.5, color: WebPalette.neutral600)),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: _request.projectLinkStatus == 'REJECTED'
                                    ? WebPalette.danger50Xfef2f2
                                    : WebPalette.success50Xecfdf5,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                hrmProjectLinkStatusLabel(_request.projectLinkStatus),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: _request.projectLinkStatus == 'REJECTED' ? WebPalette.danger600Xb91c1c : WebPalette.success700X047857,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (_request.projectLinkStatus == 'REJECTED' && _request.projectLinkRejectionReason != null && _request.projectLinkRejectionReason!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Lý do từ chối:', style: TextStyle(fontSize: 11.5, color: WebPalette.danger600Xb91c1c)),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _request.projectLinkRejectionReason!,
                                style: const TextStyle(fontSize: 11.5, color: WebPalette.danger600Xb91c1c),
                                textAlign: TextAlign.right,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // Section: Quy trình phê duyệt matching Web
              Text(
                'hrm_requests.sec_flow'.tr(),
                style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Step 1: Người gửi
                  Expanded(
                    child: Column(
                      children: [
                        const CircleAvatar(
                          radius: 13,
                          backgroundColor: WebPalette.success500X10b981,
                          child: Icon(LucideIcons.check, size: 16, color: Colors.white),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'hrm_requests.flow_sender'.tr(),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        const SizedBox(height: 2),
                        if (_request.employeeName.isNotEmpty) ...[
                          Text(
                            _request.employeeName,
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 2),
                        ],
                        Builder(
                          builder: (_) {
                            final senderDt = _request.createdAt ?? _request.requestDate;
                            final hm = '${senderDt.hour.toString().padLeft(2, '0')}:${senderDt.minute.toString().padLeft(2, '0')}';
                            final dm = '${senderDt.day.toString().padLeft(2, '0')}/${senderDt.month.toString().padLeft(2, '0')}';
                            return Text(
                              '$hm $dm',
                              style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  // Connecting Line
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Container(
                      width: 40,
                      height: 2.5,
                      color: WebPalette.success500X10b981,
                    ),
                  ),
                  // Step 2: Người duyệt
                  Expanded(
                    child: Column(
                      children: [
                        CircleAvatar(
                          radius: 13,
                          backgroundColor: isPending
                              ? WebPalette.warning500Xea580c
                              : (isApproved ? WebPalette.success500X10b981 : WebPalette.neutral500),
                          child: isApproved
                              ? const Icon(LucideIcons.check, size: 16, color: Colors.white)
                              : const Text('2', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'hrm_requests.flow_approver'.tr(),
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _resolveApproverName(_request),
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isPending
                              ? 'hrm_requests.flow_waiting'.tr()
                              : (isApproved
                                  ? 'hrm_requests.flow_approved'.tr()
                                  : (_request.status == HrmRequestStatus.rejected ? 'hrm_requests.st_rejected_done'.tr() : 'hrm_requests.status_cancelled'.tr())),
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isPending
                                ? WebPalette.warning500Xea580c
                                : (isApproved ? WebPalette.success600X059669 : WebPalette.neutral500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'hrm_requests.flow_direct_note'.tr(),
                style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
              ),
              HrmMultiApproverSection(
                hrmService: widget.hrmService,
                kind: _request.apiKind,
                requestId: _request.id,
                directApprovalMode: _request.directApprovalMode,
                procedureApprovalNotes: _request.procedureApprovalNotes,
                initialSummary: _summary,
                reloadToken: _reloadToken,
                onSummary: (summary) {
                  if (mounted) setState(() => _summary = summary);
                },
              ),
              const SizedBox(height: 18),

              // Section: Đã chỉnh sửa sau duyệt (lịch sử điều chỉnh của đơn đã duyệt; không hiện khi chưa có lần nào).
              HrmPostApprovalHistorySection(kind: _request.apiKind, requestId: _request.id),

              // Section: Trao đổi và ý kiến — Mục 3.2: luôn mở, không khoá theo trạng thái.
              HrmRequestCommentsSection(
                hrmService: widget.hrmService,
                kind: _request.apiKind,
                requestId: _request.id,
                highlightCommentId: widget.highlightCommentId,
                closedByStatus: false,
                onSent: _scrollToBottom,
              ),
            const SizedBox(height: 18),

              // Bottom Action Area matching Web (chỉ hiện khi user có quyền phê duyệt đơn & đúng QLTT nếu có).
              // Đã duyệt phần của mình: ẩn Duyệt / Từ chối, hiện "Bạn đã duyệt, đang chờ ..." và Rút lại duyệt.
              if (approvalActionMode(
                    isPending: isPending,
                    canDecide: _request.canCurrentUserApprove(
                      currentUserId: HrmCapabilities.instance.userId,
                      hasApproveAll: HrmCapabilities.instance.can('hrm.request.approve.all'),
                      hasApprove: HrmCapabilities.instance.can('hrm.request.approve'),
                    ),
                    myPartDone: _summary?.myPartDone ?? false,
                  ) ==
                  ApprovalActionMode.myPartDone) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(color: WebPalette.success50Xecfdf5, borderRadius: BorderRadius.circular(8)),
                  child: Text(
                    _waitingNotice(),
                    key: const Key('hrm-my-part-done'),
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.success700X047857),
                  ),
                ),
                const SizedBox(height: 8),
                _buildReviseButton(),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    key: const Key('hrm-withdraw-approval'),
                    onPressed: _isActionBusy ? null : _handleWithdrawApproval,
                    icon: const Icon(LucideIcons.undo2, size: 16, color: WebPalette.warning700Xb45309),
                    label: Text('hrm_approval.withdraw'.tr(),
                        style: const TextStyle(color: WebPalette.warning700Xb45309, fontWeight: FontWeight.bold, fontSize: 13)),
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: WebPalette.primary400Xfcd34d),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.neutral900,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text('common.close'.tr()),
                  ),
                ),
              ] else if (_request.canCurrentUserApprove(
                currentUserId: HrmCapabilities.instance.userId,
                hasApproveAll: HrmCapabilities.instance.can('hrm.request.approve.all'),
                hasApprove: HrmCapabilities.instance.can('hrm.request.approve'),
              )) ...[
                _buildReviseButton(),
                TextField(
                  controller: _opinionCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'hrm_requests.opinion_hint'.tr(),
                    hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    errorText: _opinionError,
                    errorStyle: const TextStyle(fontSize: 11, color: WebPalette.danger500, fontWeight: FontWeight.w600),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: _opinionError != null ? WebPalette.danger500 : WebPalette.neutral200),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: _opinionError != null ? WebPalette.danger500 : WebPalette.neutral200),
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(8),
                      borderSide: BorderSide(color: _opinionError != null ? WebPalette.danger500 : WebPalette.info500, width: 1.5),
                    ),
                    contentPadding: const EdgeInsets.all(12),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isActionBusy
                            ? null
                            : () async {
                                final opinion = _opinionCtrl.text.trim();
                                if (opinion.isEmpty) {
                                  setState(() => _opinionError = 'Vui lòng nhập lý do từ chối trước khi xác nhận');
                                  return;
                                }
                                setState(() {
                                  _opinionError = null;
                                  _isActionBusy = true;
                                });
                                final messenger = ScaffoldMessenger.of(context);
                                final nav = Navigator.of(context);
                                var ok = await widget.hrmService.rejectRequest(
                                  _request.id,
                                  reason: opinion,
                                  type: _request.type,
                                );
                                if (!ok) {
                                  ok = await widget.hrmService.executeProcedureRequestAction(
                                    type: _request.type,
                                    id: _request.id,
                                    action: 'reject',
                                    note: opinion,
                                  );
                                }
                                if (ok) {
                                  await widget.hrmService.postRequestComment(
                                    kind: _request.apiKind,
                                    requestId: _request.id,
                                    body: opinion,
                                    commentKind: 'DECISION',
                                    decision: 'REJECT',
                                  );
                                }
                                if (!mounted) return;
                                if (ok) {
                                  nav.pop();
                                  WidgetsBinding.instance.addPostFrameCallback((_) {
                                    widget.onRefreshData();
                                    messenger.hideCurrentSnackBar();
                                    messenger.showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          'hrm_requests.reject_success'.tr(),
                                          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                        ),
                                        backgroundColor: WebPalette.danger500,
                                        behavior: SnackBarBehavior.floating,
                                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                        duration: const Duration(seconds: 3),
                                      ),
                                    );
                                  });
                                } else {
                                  setState(() => _isActionBusy = false);
                                  messenger.hideCurrentSnackBar();
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'hrm_requests.reject_failed'.tr(),
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                      ),
                                      backgroundColor: WebPalette.neutral800,
                                      behavior: SnackBarBehavior.floating,
                                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      duration: const Duration(seconds: 3),
                                    ),
                                  );
                                }
                              },
                        icon: const Icon(LucideIcons.x, size: 16, color: WebPalette.danger400Xf43f5e),
                        label: Text('common.reject'.tr(), style: TextStyle(color: WebPalette.danger400Xf43f5e, fontWeight: FontWeight.bold, fontSize: 13)),
                        style: OutlinedButton.styleFrom(
                          side: const BorderSide(color: WebPalette.danger100Xfecdd3),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: _isActionBusy
                            ? null
                            : () async {
                                final opinion = _opinionCtrl.text.trim();
                                setState(() {
                                  _opinionError = null;
                                  _isActionBusy = true;
                                });
                                final messenger = ScaffoldMessenger.of(context);
                                final nav = Navigator.of(context);
                                final outcome = await widget.hrmService.approveRequestDetailed(
                                  _request.id,
                                  note: opinion.isNotEmpty ? opinion : null,
                                  type: _request.type,
                                );
                                if (outcome.alreadyApprovedByMe) {
                                  // 409 HRM_ALREADY_APPROVED_BY_ME: hiện đúng thông điệp máy chủ, không đóng; nạp lại để
                                  // thẻ chuyển sang "Bạn đã duyệt, đang chờ ..." và ẩn Duyệt / Từ chối.
                                  ApprovalHiddenStore.instance.hide(_request.apiKind, _request.id);
                                  if (!mounted) return;
                                  setState(() => _isActionBusy = false);
                                  _reloadApprovalProgress();
                                  widget.onRefreshData();
                                  messenger.hideCurrentSnackBar();
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        outcome.failure?.message ?? 'hrm_approval.already_approved'.tr(),
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                      ),
                                      backgroundColor: WebPalette.neutral800,
                                      behavior: SnackBarBehavior.floating,
                                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      duration: const Duration(seconds: 4),
                                    ),
                                  );
                                  return;
                                }
                                var ok = outcome.ok;
                                var partialMessage = outcome.partialMessage;
                                var failure = outcome.failure;
                                if (!ok) {
                                  final fallback = await widget.hrmService.executeProcedureRequestActionDetailed(
                                    type: _request.type,
                                    id: _request.id,
                                    action: 'approve',
                                    note: opinion.isNotEmpty ? opinion : null,
                                  );
                                  ok = fallback.ok;
                                  partialMessage = fallback.partialMessage;
                                  failure = fallback.failure ?? failure;
                                }
                                if (ok && opinion.isNotEmpty) {
                                  await widget.hrmService.postRequestComment(
                                    kind: _request.apiKind,
                                    requestId: _request.id,
                                    body: opinion,
                                    commentKind: 'DECISION',
                                    decision: 'APPROVE',
                                  );
                                }
                                if (ok) ApprovalHiddenStore.instance.hide(_request.apiKind, _request.id);
                                widget.onRefreshData();
                                if (mounted) {
                                  nav.pop();
                                  messenger.hideCurrentSnackBar();
                                  messenger.showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        ok
                                            ? (partialMessage ?? 'hrm_requests.approve_success'.tr())
                                            : (failure?.message ?? 'hrm_requests.approve_failed'.tr()),
                                        style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                                      ),
                                      backgroundColor: ok ? WebPalette.success600X00a86b : WebPalette.neutral800,
                                      behavior: SnackBarBehavior.floating,
                                      margin: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      duration: const Duration(seconds: 3),
                                    ),
                                  );
                                }
                              },
                        icon: const Icon(LucideIcons.circleCheck, size: 16, color: Colors.white),
                        label: Text('common.approve'.tr(), style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 13)),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: WebPalette.success600X00a86b,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          elevation: 0,
                        ),
                      ),
                    ),
                  ],
                ),
              ] else ...[
                // Đơn đã duyệt: người có thẩm quyền sửa thẳng đơn (giữ trạng thái đã duyệt, không duyệt lại).
                if (isApproved)
                  HrmPostApprovalEditAction(
                    request: _request,
                    hrmService: widget.hrmService,
                    onChanged: (_) {
                      widget.onRefreshData();
                      if (mounted) Navigator.pop(context);
                    },
                  ),
                // Web `canReverse`: đơn đã duyệt thuộc nghỉ phép, làm thêm, công tác, giải trình công, tạm ứng và có quyền duyệt.
                if (canReverseApproved(
                  status: _request.status,
                  type: _request.type,
                  canApprove: HrmCapabilities.instance.canAny(const [
                    'hrm.request.approve',
                    'hrm.request.approve.all',
                  ]),
                )) ...[
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: _isActionBusy ? null : _handleReverseApprovedRequest,
                      icon: const Icon(LucideIcons.undo2, size: 16, color: WebPalette.danger500),
                      label: Text(
                        'hrm_approval.reverse'.tr(),
                        style: const TextStyle(color: WebPalette.danger500, fontWeight: FontWeight.bold, fontSize: 13),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: WebPalette.danger100Xfecaca),
                        padding: const EdgeInsets.symmetric(vertical: 11),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                ],
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: WebPalette.neutral900,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: Text('common.close'.tr()),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ],
  ),
),
);
  }
}
