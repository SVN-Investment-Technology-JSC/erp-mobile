import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../data/models/hrm_models.dart';
import '../../../data/services/hrm_service.dart';
import '../widgets/hrm_request_detail_bottom_sheet.dart';
import '../../data/approval_hidden_store.dart';
import '../../data/hrm_approval_progress_service.dart';
import '../../domain/approval_done_tab_logic.dart';
import '../../domain/approval_progress_logic.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Quản lý Đơn từ & Phê duyệt (Approvals & Requests Management - 1:1 Web Pixel-Perfect)
class HrmApprovalsView extends StatefulWidget {
  final List<HrmRequestItem> requests;
  final HrmService hrmService;
  final Future<void> Function() onRefreshData;
  final String Function(double?)? formatCurrency;
  final String Function(DateTime?)? formatDate;
  final String Function(DateTime?)? formatTime;
  final String? initialRequestId;
  final String? initialEmployeeName;
  final HrmRequestType? initialRequestType;
  final String? initialCommentId;
  final DateTime? selectedMonth;
  final bool isMonthLoading;
  final ValueChanged<DateTime>? onMonthChanged;

  const HrmApprovalsView({
    super.key,
    required this.requests,
    required this.hrmService,
    required this.onRefreshData,
    this.formatCurrency,
    this.formatDate,
    this.formatTime,
    this.initialRequestId,
    this.initialEmployeeName,
    this.initialRequestType,
    this.initialCommentId,
    this.selectedMonth,
    this.isMonthLoading = false,
    this.onMonthChanged,
  });

  @override
  State<HrmApprovalsView> createState() => _HrmApprovalsViewState();
}

class _HrmApprovalsViewState extends State<HrmApprovalsView> {
  HrmService get _hrmService => widget.hrmService;
  List<HrmRequestItem> get _requests => widget.requests;
  Future<void> _loadAllHrmData() => widget.onRefreshData();

  bool _hasOpenedInitialRequest = false;

  /// Web `scopeWarning` (`/approval-scope`): người duyệt chưa có cấp dưới do thiếu "Báo cáo cho"/trưởng đơn vị.
  String _scopeWarning = '';

  /// Tiến độ duyệt trực tiếp theo đơn (`request-direct-approvals`). Số trên các thẻ đầu màn đếm từ danh sách đã tải để
  /// luôn khớp với danh sách hiện bên dưới khi bấm vào thẻ.
  Map<String, DirectApprovalSummary> _direct = const {};
  int _progressLoadSeq = 0;

  Future<void> _loadProgress() async {
    final seq = ++_progressLoadSeq;
    final service = HrmApprovalProgressService.instance;
    final direct = await service.fetchDirectApprovals();
    if (!mounted || seq != _progressLoadSeq) return;
    setState(() => _direct = direct);
  }

  DirectApprovalSummary? _directOf(HrmRequestItem r) => _direct[directApprovalKey(r.apiKind, r.id)];

  /// Tôi đã duyệt phần của mình, đơn còn chờ người khác.
  bool _myPartDone(HrmRequestItem r) => r.status == HrmRequestStatus.pending && (_directOf(r)?.myPartDone ?? false);

  void _onHiddenChanged() {
    if (mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    ApprovalHiddenStore.instance.addListener(_onHiddenChanged);
    _loadProgress();
    _checkAndOpenInitialRequest();
    _hrmService.getApprovalScopeWarning().then((msg) {
      if (mounted && msg != _scopeWarning) setState(() => _scopeWarning = msg);
    });
  }

  @override
  void didUpdateWidget(covariant HrmApprovalsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.requests, widget.requests)) _loadProgress();
    _checkAndOpenInitialRequest();
  }

  void _checkAndOpenInitialRequest() {
    if (_hasOpenedInitialRequest) return;
    if (_requests.isEmpty) return;

    HrmRequestItem? target;

    // 1. By ID
    if (widget.initialRequestId != null && widget.initialRequestId!.isNotEmpty) {
      target = _requests.cast<HrmRequestItem?>().firstWhere(
        (r) => r?.id == widget.initialRequestId,
        orElse: () => null,
      );
    }

    // 2. By Employee Name + Type
    if (target == null && widget.initialEmployeeName != null && widget.initialEmployeeName!.isNotEmpty) {
      final nameLower = widget.initialEmployeeName!.toLowerCase();
      final candidates = _requests.where((r) {
        final rName = r.employeeName.toLowerCase();
        return rName.contains(nameLower) || nameLower.contains(rName);
      }).toList();

      if (candidates.isNotEmpty) {
        if (widget.initialRequestType != null) {
          target = candidates.cast<HrmRequestItem?>().firstWhere(
            (r) => r?.type == widget.initialRequestType && r?.status == HrmRequestStatus.pending,
            orElse: () => candidates.firstWhere(
              (r) => r.type == widget.initialRequestType,
              orElse: () => candidates.first,
            ),
          );
        } else {
          target = candidates.firstWhere(
            (r) => r.status == HrmRequestStatus.pending,
            orElse: () => candidates.first,
          );
        }
      }
    }

    if (target != null) {
      _hasOpenedInitialRequest = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          _showRequestDetailModal(target!, highlightCommentId: widget.initialCommentId);
        }
      });
    }
  }

  String _formatDate(DateTime? dt) {
    if (widget.formatDate != null) return widget.formatDate!(dt);
    if (dt == null) return '--/--/----';
    final local = dt.isUtc ? dt.toLocal() : dt;
    return '${local.day.toString().padLeft(2, '0')}/${local.month.toString().padLeft(2, '0')}/${local.year}';
  }

  String _formatTime(DateTime? dt) {
    if (widget.formatTime != null) return widget.formatTime!(dt);
    if (dt == null) return '';
    final local = dt.isUtc ? dt.toLocal() : dt;
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }

  String _formatCurrency(double? val) {
    if (widget.formatCurrency != null) return widget.formatCurrency!(val);
    if (val == null) return '0 ₫';
    final str = val.toStringAsFixed(0);
    final reg = RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))');
    return '${str.replaceAllMapped(reg, (Match m) => '${m[1]}.')} ₫';
  }

  String _getEmployeeInitials(String name) {
    if (name.trim().isEmpty) return 'NV';
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length == 1) {
      return parts[0].substring(0, parts[0].length.clamp(1, 2)).toUpperCase();
    }
    return '${parts[0][0]}${parts[parts.length - 1][0]}'.toUpperCase();
  }

  /// Thẻ đang chọn ở đầu màn: 'PENDING' (Chờ tôi duyệt, mặc định), 'PROCESSING' (Đang xử lý), 'PROCESSED' (Đã xử lý, như web).
  String _approvalTab = 'PENDING';
  String _approvalTypeFilter = 'ALL';
  String _approvalDeptFilter = 'ALL';
  String _approvalStepFilter = 'ALL';
  String _approvalStatusFilter = 'ALL';
  DateTime? _approvalStartDateFilter;
  DateTime? _approvalEndDateFilter;
  String _approvalSearchQuery = '';
  final Set<String> _selectedApprovalIds = {};
  final TextEditingController _approvalSearchCtrl = TextEditingController();

  @override
  void dispose() {
    ApprovalHiddenStore.instance.removeListener(_onHiddenChanged);
    _approvalSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return _buildApprovalsTab();
  }

  // 13. ĐƠN TỪ CẦN XỬ LÝ (WEB 1:1 APPROVALS)
  // ==========================================
  Widget _buildApprovalStatCard({
    required String title,
    required String value,
    required IconData icon,
    required Color bgColor,
    required Color borderColor,
    required Color iconColor,
    String? tabKey,
  }) {
    final selected = tabKey != null && _approvalTab == tabKey;
    final card = AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: selected ? iconColor : borderColor, width: selected ? 2 : 1),
        boxShadow: selected
            ? [BoxShadow(color: iconColor.withValues(alpha: 0.18), blurRadius: 8, offset: const Offset(0, 2))]
            : null,
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: borderColor),
            ),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                ),
              ],
            ),
          ),
        ],
      ),
    );
    if (tabKey == null) return card;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() {
          _approvalTab = tabKey;
          // Duyệt hàng loạt chỉ dùng cho đơn đến lượt tôi: đổi thẻ thì bỏ chọn.
          if (tabKey != 'PENDING') _selectedApprovalIds.clear();
        }),
        child: card,
      ),
    );
  }

  /// Web `isMine`: đơn đang chờ và đến lượt người dùng duyệt (đúng quyền, đúng QLTT khi nhân viên đang điều động).
  /// Đơn tôi đã duyệt phần của mình (chờ người còn lại) không còn là "Chờ tôi duyệt": nằm ở "Đang xử lý".
  /// Đơn tôi vừa duyệt trong phiên cũng không còn "cần tôi xử lý" (dự phòng máy chủ cũ chưa có cờ `myPartDone`).
  bool _isMine(HrmRequestItem r) => needsMyAction(
        isPending: r.status == HrmRequestStatus.pending,
        canDecide: r.canCurrentUserApprove(
          currentUserId: HrmCapabilities.instance.userId,
          hasApproveAll: HrmCapabilities.instance.can('hrm.request.approve.all'),
          hasApprove: HrmCapabilities.instance.can('hrm.request.approve'),
        ),
        myPartDone: _myPartDone(r),
        hiddenLocally: ApprovalHiddenStore.instance.isHidden(r.apiKind, r.id),
      );

  /// Web `isProcessing`: đơn chưa xong nhưng chưa đến lượt người dùng (bước của người khác, QLTT khác, đang qua quy trình).
  bool _isProcessing(HrmRequestItem r) =>
      r.status == HrmRequestStatus.processing || (r.status == HrmRequestStatus.pending && !_isMine(r));

  Future<void> _handleBulkApprove() async {
    if (_selectedApprovalIds.isEmpty) return;
    final count = _selectedApprovalIds.length;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: Text('hrm_requests.bulk_title'.tr(), style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
        content: Text('hrm_requests.bulk_msg'.tr(args: {'count': count})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: Text('common.cancel'.tr())),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: WebPalette.success600X059669, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(dCtx, true),
            child: Text('hrm_requests.bulk_confirm'.tr()),
          ),
        ],
      ),
    );

    if (confirm == true) {
      // Web `approveSelected`: chỉ duyệt đơn đến lượt mình, lần lượt từng đơn, DỪNG ở đơn lỗi đầu tiên.
      int successCount = 0;
      HrmRequestItem? failed;
      final selected = _requests.where((r) => _selectedApprovalIds.contains(r.id) && _isMine(r)).toList();
      for (final r in selected) {
        final ok = await _hrmService.approveRequest(r.id, type: r.type);
        if (ok) ApprovalHiddenStore.instance.hide(r.apiKind, r.id);
        if (!ok) {
          failed = r;
          break;
        }
        successCount++;
      }
      if (!mounted) return;
      if (failed != null) {
        setState(() => _selectedApprovalIds.clear());
        await _loadAllHrmData();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('hrm_requests.bulk_stopped'.tr(args: {'success': successCount, 'name': failed.employeeName})),
            backgroundColor: WebPalette.danger500,
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      setState(() {
        _selectedApprovalIds.clear();
      });
      await _loadAllHrmData();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('hrm_requests.bulk_success'.tr(args: {'success': successCount, 'count': count})),
            backgroundColor: WebPalette.success600X059669,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  void _showRequestDetailModal(HrmRequestItem r, {String? highlightCommentId}) {
    showAppModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => HrmRequestDetailBottomSheet(
        request: r,
        highlightCommentId: highlightCommentId,
        hrmService: _hrmService,
        onRefreshData: _loadAllHrmData,
        formatDate: _formatDate,
        formatTime: _formatTime,
        formatCurrency: _formatCurrency,
        getEmployeeInitials: _getEmployeeInitials,
      ),
    );
  }

  Widget _buildStatusBadge(HrmRequestStatus status, {bool partlyApproved = false}) {
    Color bg = WebPalette.warning50Xfff7ed;
    Color fg = WebPalette.warning500Xea580c;
    Color border = WebPalette.warning100Xffedd5;
    String label = 'hrm_requests.status_pending'.tr();

    switch (status) {
      case HrmRequestStatus.approved:
        bg = WebPalette.success50Xdcfce7;
        fg = WebPalette.success500;
        border = WebPalette.success100Xbbf7d0;
        label = 'hrm_requests.status_approved'.tr();
        break;
      case HrmRequestStatus.rejected:
        bg = WebPalette.danger50Xfee2e2;
        fg = WebPalette.danger500;
        border = WebPalette.danger100Xfecaca;
        label = 'common.reject'.tr();
        break;
      case HrmRequestStatus.draft:
        bg = WebPalette.neutral100;
        fg = WebPalette.neutral500;
        border = WebPalette.neutral200;
        label = 'hrm_requests.status_draft'.tr();
        break;
      case HrmRequestStatus.cancelled:
        bg = WebPalette.neutral100;
        fg = WebPalette.neutral500;
        border = WebPalette.neutral200;
        label = 'hrm_requests.status_cancelled'.tr();
        break;
      case HrmRequestStatus.processing:
        bg = WebPalette.neutral100Xeff6ff;
        fg = WebPalette.info500;
        border = WebPalette.info100Xdbeafe;
        label = 'hrm_requests.status_processing'.tr();
        break;
      case HrmRequestStatus.pending:
        bg = WebPalette.warning50Xfff7ed;
        fg = WebPalette.warning500Xea580c;
        border = WebPalette.warning100Xffedd5;
        label = 'hrm_requests.status_pending'.tr();
        // Đã có người duyệt nhưng chưa đủ (1/2): "Đang duyệt" màu xanh dương, khác "Chờ duyệt" (cam, chưa ai duyệt).
        if (partlyApproved) {
          bg = WebPalette.neutral100Xeff6ff;
          fg = WebPalette.info600X1d4ed8;
          border = WebPalette.info200Xbfdbfe;
          label = 'hrm_approval.status_in_review'.tr();
        }
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: border),
      ),
      child: Text(label, style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: fg)),
    );
  }

  // ==========================================
  Widget _buildApprovalsTab() {
    final canApprove = HrmCapabilities.instance.canAny(const [
      'hrm.request.approve',
      'hrm.request.approve.all',
    ]);
    final pendingCount = _requests.where(_isMine).length;
    final processingCount = _requests.where(_isProcessing).length;
    // Web tab "Đã xử lý": mọi đơn không còn chờ trong dữ liệu đã nạp theo tháng đang chọn (không theo tháng hiện tại).
    bool isDone(HrmRequestItem r) => isDoneRequest(r.status);

    final doneCount = _requests.where(isDone).length;
    // Filter list
    var filteredList = List<HrmRequestItem>.from(_requests);

    // 1. Status sub-tab
    if (_approvalTab == 'PENDING') {
      filteredList = filteredList.where(_isMine).toList();
    } else if (_approvalTab == 'PROCESSING') {
      filteredList = filteredList.where(_isProcessing).toList();
    } else if (_approvalTab == 'PROCESSED') {
      filteredList = filteredList.where(isDone).toList();
    }

    // 2. Type filter
    if (_approvalTypeFilter != 'ALL') {
      filteredList = filteredList.where((r) {
        switch (_approvalTypeFilter) {
          case 'LEAVE':
            return r.type == HrmRequestType.leave;
          case 'OVERTIME':
            return r.type == HrmRequestType.overtime;
          case 'ATTENDANCE_CORRECTION':
            return r.type == HrmRequestType.attendanceCorrection;
          case 'BUSINESS_TRIP':
            return r.type == HrmRequestType.businessTrip;
          case 'SHIFT_CHANGE':
            return r.type == HrmRequestType.shiftChange;
          case 'ABSENCE':
            return r.type == HrmRequestType.absence;
          case 'ADVANCE':
            return r.type == HrmRequestType.advance;
          default:
            return true;
        }
      }).toList();
    }

    // 3. Dept filter
    if (_approvalDeptFilter != 'ALL') {
      filteredList = filteredList.where((r) => r.department == _approvalDeptFilter).toList();
    }

    // 3b. Step filter (lọc thực tế theo người/bước duyệt hiện tại)
    if (_approvalStepFilter != 'ALL') {
      filteredList = filteredList.where((r) {
        final step = (r.currentAssigneeName ?? r.approverName ?? '').trim();
        return step == _approvalStepFilter;
      }).toList();
    }

    // 4. Status filter dropdown
    if (_approvalStatusFilter != 'ALL') {
      filteredList = filteredList.where((r) => r.status.name.toUpperCase() == _approvalStatusFilter).toList();
    }

    // 5. Date range filter (Mục 3.4: giao khoảng ngày áp dụng của đơn, không phải ngày gửi)
    if (_approvalStartDateFilter != null || _approvalEndDateFilter != null) {
      filteredList = filteredList
          .where((r) => r.overlapsDateRange(_approvalStartDateFilter, _approvalEndDateFilter))
          .toList();
    }

    // 6. Search query
    if (_approvalSearchQuery.trim().isNotEmpty) {
      final q = _approvalSearchQuery.toLowerCase();
      filteredList = filteredList.where((r) =>
        r.employeeName.toLowerCase().contains(q) ||
        r.employeeCode.toLowerCase().contains(q) ||
        r.reason.toLowerCase().contains(q) ||
        r.title.toLowerCase().contains(q)
      ).toList();
    }

    final hasMonthPicker = widget.selectedMonth != null && widget.onMonthChanged != null;
    // Web: "Đã xử lý" theo tháng, không lọc gì mà trống thì báo "Không có đơn nào trong tháng MM/YYYY."
    final filtering = _approvalTypeFilter != 'ALL' ||
        _approvalDeptFilter != 'ALL' ||
        _approvalStepFilter != 'ALL' ||
        _approvalStatusFilter != 'ALL' ||
        _approvalStartDateFilter != null ||
        _approvalEndDateFilter != null ||
        _approvalSearchQuery.trim().isNotEmpty;
    final emptyMonth = _approvalTab == 'PROCESSED'
        ? doneEmptyMonthLabel(month: hasMonthPicker ? widget.selectedMonth : null, filtering: filtering)
        : null;
    final emptyText =
        emptyMonth != null ? 'hrm_requests.empty_month'.tr(args: {'month': emptyMonth}) : 'hrm_requests.empty'.tr();
    final showBulk = _approvalTab == 'PENDING' && canApprove;
    final bulkButton = ElevatedButton.icon(
      onPressed: _selectedApprovalIds.isNotEmpty ? _handleBulkApprove : null,
      icon: const Icon(LucideIcons.checkCheck, size: 14),
      label: Text(
        '${'hrm_requests.approve_selected'.tr()} (${_selectedApprovalIds.length})',
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold),
      ),
      style: ElevatedButton.styleFrom(
        backgroundColor: WebPalette.success500,
        foregroundColor: Colors.white,
        disabledBackgroundColor: WebPalette.neutral100,
        disabledForegroundColor: WebPalette.neutral400,
        minimumSize: const Size(0, 34),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
        elevation: 0,
      ),
    );

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: WebPalette.neutral200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  controller: _approvalSearchCtrl,
                  decoration: InputDecoration(
                    hintText: 'hrm_requests.search_hint'.tr(),
                    hintStyle: const TextStyle(fontSize: 12, color: WebPalette.neutral400),
                    prefixIcon: const Icon(LucideIcons.search, size: 18, color: WebPalette.neutral500),
                    suffixIcon: _approvalSearchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(LucideIcons.x, size: 16),
                            onPressed: () {
                              _approvalSearchCtrl.clear();
                              setState(() => _approvalSearchQuery = '');
                            },
                          )
                        : null,
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: WebPalette.neutral200)),
                  ),
                  onChanged: (v) => setState(() => _approvalSearchQuery = v),
                ),
                const SizedBox(height: 10),

                // Horizontal Web Dropdown Selectors
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      _buildDropdownFilterBox(
                        label: 'hrm_requests.filter_type'.tr(),
                        valueDisplay: _getTypeFilterLabel(_approvalTypeFilter),
                        onTap: _showTypeFilterPicker,
                        hasActiveValue: _approvalTypeFilter != 'ALL',
                      ),
                      const SizedBox(width: 8),
                      _buildDropdownFilterBox(
                        label: 'hrm_requests.filter_dept'.tr(),
                        valueDisplay: _approvalDeptFilter == 'ALL' ? 'common.all'.tr() : _approvalDeptFilter,
                        onTap: _showDeptFilterPicker,
                        hasActiveValue: _approvalDeptFilter != 'ALL',
                      ),
                      const SizedBox(width: 8),
                      _buildDropdownFilterBox(
                        label: 'hrm_requests.filter_step'.tr(),
                        valueDisplay: _approvalStepFilter == 'ALL' ? 'common.all'.tr() : _approvalStepFilter,
                        onTap: _showStepFilterPicker,
                        hasActiveValue: _approvalStepFilter != 'ALL',
                      ),
                      const SizedBox(width: 8),
                      _buildDropdownFilterBox(
                        label: 'common.status'.tr(),
                        valueDisplay: _getStatusFilterLabel(_approvalStatusFilter),
                        onTap: _showStatusFilterPicker,
                        hasActiveValue: _approvalStatusFilter != 'ALL',
                      ),
                      const SizedBox(width: 8),
                      _buildDateRangeFilterBox(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _loadAllHrmData,
            child: CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
            // Breadcrumbs
            Row(
              children: [
                Text('hrm_requests.breadcrumb_hr'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral500, fontWeight: FontWeight.w500)),
                SizedBox(width: 4),
                Icon(LucideIcons.chevronRight, size: 14, color: WebPalette.neutral400),
                SizedBox(width: 4),
                Text('hrm_requests.page_title'.tr(), style: TextStyle(fontSize: 11, color: WebPalette.neutral800, fontWeight: FontWeight.w600)),
              ],
            ),
            const SizedBox(height: 6),

            // Title & Action Button Row (Removed Quỹ phép and Tạo đơn per instruction)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'hrm_requests.page_title'.tr(),
                        style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800, color: WebPalette.neutral900, letterSpacing: -0.3),
                      ),
                      SizedBox(height: 3),
                      Text(
                        'hrm_requests.page_desc'.tr(),
                        style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500, height: 1.3),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            if (_scopeWarning.isNotEmpty) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: WebPalette.primary50,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: WebPalette.primary300Xfde68a),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(LucideIcons.info, size: 18, color: WebPalette.warning700Xb45309),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(_scopeWarning, style: const TextStyle(fontSize: 12, color: WebPalette.warning800X92400e, height: 1.35)),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // 4 Metric Stat Cards (Web 1:1)
            Row(
              children: [
                Expanded(
                  child: _buildApprovalStatCard(
                    title: 'hrm_requests.stat_pending_me'.tr(),
                    value: '$pendingCount',
                    tabKey: 'PENDING',
                    icon: LucideIcons.triangleAlert,
                    bgColor: WebPalette.primary50,
                    borderColor: WebPalette.primary300Xfde68a,
                    iconColor: WebPalette.warning600Xd97706,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildApprovalStatCard(
                    title: 'hrm_requests.status_processing'.tr(),
                    value: '$processingCount',
                    tabKey: 'PROCESSING',
                    icon: LucideIcons.clock,
                    bgColor: WebPalette.neutral100Xeff6ff,
                    borderColor: WebPalette.info100Xdbeafe,
                    iconColor: WebPalette.info500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                // Web: tab "Đã xử lý" (đơn đã duyệt / từ chối của tháng đang chọn); mở chi tiết để Hoàn duyệt / Chỉnh sửa.
                Expanded(
                  child: _buildApprovalStatCard(
                    title: 'hrm_requests.stat_done'.tr(),
                    value: '$doneCount',
                    tabKey: 'PROCESSED',
                    icon: LucideIcons.circleCheck,
                    bgColor: WebPalette.neutral100Xf0fdf4,
                    borderColor: WebPalette.success100Xbbf7d0,
                    iconColor: WebPalette.success500,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),

            // Danh sách theo thẻ đang chọn ở trên (không còn hàng tab riêng). Duyệt hàng loạt chỉ ở "Chờ tôi duyệt",
            // nằm cùng dòng chọn tháng; màn không có chọn tháng thì đứng riêng một dòng.
            if (showBulk && !hasMonthPicker)
              Row(mainAxisAlignment: MainAxisAlignment.end, children: [bulkButton]),
            if (hasMonthPicker) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Container(
                    height: scaledExtent(context, 34),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(9),
                      border: Border.all(color: WebPalette.info200Xbfdbfe),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: WebPalette.neutral600),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
                          onPressed: widget.isMonthLoading
                              ? null
                              : () => widget.onMonthChanged!(
                                    DateTime(widget.selectedMonth!.year, widget.selectedMonth!.month - 1),
                                  ),
                        ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(LucideIcons.calendar, size: 13, color: WebPalette.info500),
                              const SizedBox(width: 6),
                              Text(
                                'Tháng ${widget.selectedMonth!.month.toString().padLeft(2, '0')}/${widget.selectedMonth!.year}',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(LucideIcons.chevronRight, size: 18, color: WebPalette.neutral600),
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          constraints: const BoxConstraints(minWidth: 30, minHeight: 32),
                          onPressed: widget.isMonthLoading
                              ? null
                              : () => widget.onMonthChanged!(
                                    DateTime(widget.selectedMonth!.year, widget.selectedMonth!.month + 1),
                                  ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.isMonthLoading) ...[
                    const SizedBox(width: 10),
                    const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  ],
                  if (showBulk) ...[
                    const Spacer(),
                    bulkButton,
                  ],
                ],
              ),
            ],
            const SizedBox(height: 12),
                ],
              ),
            ),
          ),

          // Request Items List (Virtualized SliverList so 10,000+ items render in <16ms)
          if (filteredList.isEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
              sliver: SliverToBoxAdapter(
                child: Container(
                  padding: const EdgeInsets.all(32),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: WebPalette.neutral200),
                  ),
                  child: Column(
                    children: [
                      const Icon(LucideIcons.clipboardCheck, size: 32, color: WebPalette.neutral300),
                      const SizedBox(height: 8),
                      Text(emptyText, style: const TextStyle(color: WebPalette.neutral400, fontSize: 13), textAlign: TextAlign.center),
                    ],
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 24),
              sliver: SliverList.separated(
                itemCount: filteredList.length,
                separatorBuilder: (context, index) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final r = filteredList[index];
                  // Chỉ đơn đến lượt mình mới chọn được để duyệt gom (web: chỉ đơn duyệt trực tiếp được duyệt).
                  final isPending = _isMine(r);
                  final isSelected = _selectedApprovalIds.contains(r.id);

                  final String timeStr = r.displayPeriodCompact;

                  String durationBadge = '';
                  if (r.durationDays != null && r.durationDays! > 0) {
                    final d = r.durationDays!;
                    durationBadge = d == d.toInt() ? '${d.toInt()}' : '$d';
                  } else if (r.totalOtHours != null && r.totalOtHours! > 0) {
                    // Đơn làm thêm nhiều khoản: tổng giờ của cả nhóm.
                    final h = r.totalOtHours!;
                    durationBadge = h == h.toInt() ? '${h.toInt()}h' : '${h}h';
                  }

                  return InkWell(
                    onTap: () => _showRequestDetailModal(r),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: isSelected ? WebPalette.info500 : WebPalette.neutral200),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.015),
                            blurRadius: 4,
                            offset: const Offset(0, 1),
                          ),
                        ],
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Row 1: Checkbox + Avatar + Employee info + Type Badge
                          Row(
                            children: [
                              if (isPending && canApprove)
                                SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: Checkbox(
                                    value: isSelected,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                                    onChanged: (val) {
                                      setState(() {
                                        if (val == true) {
                                          _selectedApprovalIds.add(r.id);
                                        } else {
                                          _selectedApprovalIds.remove(r.id);
                                        }
                                      });
                                    },
                                  ),
                                ),
                              CircleAvatar(
                                radius: 16,
                                backgroundColor: WebPalette.neutral100,
                                child: Text(
                                  _getEmployeeInitials(r.employeeName),
                                  style: const TextStyle(color: WebPalette.neutral800, fontSize: 11, fontWeight: FontWeight.bold),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.employeeName,
                                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
                                    ),
                                    Text(
                                      r.department.isNotEmpty ? '${r.employeeCode} · ${r.department}' : r.employeeCode,
                                      style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ],
                                ),
                              ),
                              _buildTypeBadge(r.type, r.typeLabel),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Row 2: Time and duration
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(LucideIcons.calendar, size: 12, color: WebPalette.neutral500),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  timeStr,
                                  style: const TextStyle(fontSize: 11, color: WebPalette.neutral600),
                                ),
                              ),
                              if (durationBadge.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: WebPalette.neutral100,
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(durationBadge, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: WebPalette.neutral700)),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Row 3: Reason
                          Text(
                            r.reason,
                            style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral800),
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 8),

                          // Row 4: Status & Details indicator
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  _buildStatusBadge(r.status, partlyApproved: _directOf(r)?.partlyApproved == true),
                                  ..._buildProgressChips(r),
                                ],
                              ),
                              Row(
                                children: [
                                  Text(
                                    'common.view_detail'.tr(),
                                    style: TextStyle(fontSize: 11, color: WebPalette.info500, fontWeight: FontWeight.w500),
                                  ),
                                  SizedBox(width: 2),
                                  Icon(LucideIcons.chevronRight, size: 10, color: WebPalette.info500),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    ),
        ),
      ],
    );
  }

  /// "1/2 đã duyệt" (đơn nhiều người duyệt) và "Bạn đã duyệt" khi tôi đã duyệt phần mình, đơn còn chờ.
  List<Widget> _buildProgressChips(HrmRequestItem r) {
    final summary = _directOf(r);
    if (summary == null || r.status != HrmRequestStatus.pending) return const [];
    final progress = summary.progress;
    Widget chip(String text, Color fg, Color bg) => Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
          child: Text(text, style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: fg)),
        );
    return [
      if (progress != null)
        chip(
          'hrm_approval.progress'.tr(args: {'done': progress.done, 'total': progress.total}),
          WebPalette.info600X1d4ed8,
          WebPalette.info100Xdbeafe,
        ),
      if (summary.myPartDone)
        chip(_waitingChipText(summary), WebPalette.success700X047857, WebPalette.success100Xd1fae5),
    ];
  }

  /// "Bạn đã duyệt, đang chờ (tên người còn thiếu)" để phân biệt với đơn đang chờ người khác mà tôi chưa tham gia.
  String _waitingChipText(DirectApprovalSummary summary) {
    final names = waitingNames(summary.waitingFor);
    return names.isEmpty
        ? 'hrm_approval.my_part_done_generic'.tr()
        : 'hrm_approval.my_part_done'.tr(args: {'names': names});
  }

  // Helper: Dropdown Box matching Web Screenshot 2
  Widget _buildDropdownFilterBox({
    required String label,
    required String valueDisplay,
    required VoidCallback onTap,
    bool hasActiveValue = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        constraints: const BoxConstraints(minWidth: 105),
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: hasActiveValue ? WebPalette.neutral100Xf0fdf4 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hasActiveValue ? WebPalette.success300X86efac : WebPalette.neutral300),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: const TextStyle(fontSize: 9.5, color: WebPalette.neutral500, fontWeight: FontWeight.w500),
            ),
            const SizedBox(height: 2),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(LucideIcons.search, size: 12, color: WebPalette.neutral400),
                const SizedBox(width: 4),
                Text(
                  valueDisplay,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: hasActiveValue ? WebPalette.success500 : WebPalette.neutral800,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(width: 4),
                const Icon(LucideIcons.chevronDown, size: 14, color: WebPalette.neutral500),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDateRangeFilterBox() {
    final hasDate = _approvalStartDateFilter != null || _approvalEndDateFilter != null;
    String display = 'dd/mm/yyyy - dd/mm/yyyy';
    if (_approvalStartDateFilter != null && _approvalEndDateFilter != null) {
      display = '${_formatDate(_approvalStartDateFilter!)} - ${_formatDate(_approvalEndDateFilter!)}';
    } else if (_approvalStartDateFilter != null) {
      display = 'hrm_requests.from_date'.tr(args: {'date': _formatDate(_approvalStartDateFilter!)});
    }

    return InkWell(
      onTap: _selectDateRangeFilter,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
        decoration: BoxDecoration(
          color: hasDate ? WebPalette.neutral100Xf0fdf4 : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: hasDate ? WebPalette.success300X86efac : WebPalette.neutral300),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.calendarDays, size: 14, color: WebPalette.neutral500),
            const SizedBox(width: 6),
            Text(
              display,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: hasDate ? FontWeight.bold : FontWeight.normal,
                color: hasDate ? WebPalette.success500 : WebPalette.neutral500,
              ),
            ),
            if (hasDate) ...[
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _approvalStartDateFilter = null;
                    _approvalEndDateFilter = null;
                  });
                },
                child: const Icon(LucideIcons.x, size: 13, color: WebPalette.neutral500),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Future<void> _selectDateRangeFilter() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(2030),
      initialDateRange: _approvalStartDateFilter != null && _approvalEndDateFilter != null
          ? DateTimeRange(start: _approvalStartDateFilter!, end: _approvalEndDateFilter!)
          : null,
    );
    if (range != null) {
      setState(() {
        _approvalStartDateFilter = range.start;
        _approvalEndDateFilter = range.end;
      });
    }
  }

  String _getTypeFilterLabel(String key) {
    switch (key) {
      case 'LEAVE':
        return 'hrm_requests.type_leave'.tr();
      case 'OVERTIME':
        return 'hrm_requests.type_overtime'.tr();
      case 'ATTENDANCE_CORRECTION':
        return 'hrm_requests.type_attendance_correction'.tr();
      case 'BUSINESS_TRIP':
        return 'hrm_requests.type_business_trip'.tr();
      case 'SHIFT_CHANGE':
        return 'hrm_requests.type_shift_change'.tr();
      case 'ADVANCE':
        return 'hrm_requests.type_advance'.tr();
      default:
        return 'common.all'.tr();
    }
  }

  String _getStatusFilterLabel(String key) {
    switch (key) {
      case 'PENDING':
        return 'hrm_requests.status_pending'.tr();
      case 'PROCESSING':
        return 'hrm_requests.status_processing'.tr();
      case 'APPROVED':
        return 'hrm_requests.status_approved'.tr();
      case 'CANCELLED':
        return 'hrm_requests.status_cancelled'.tr();
      case 'REJECTED':
        return 'common.reject'.tr();
      default:
        return 'common.all'.tr();
    }
  }

  void _showTypeFilterPicker() {
    final types = [
      {'key': 'ALL', 'label': '${'common.all'.tr()} (${_requests.length})'},
      {'key': 'LEAVE', 'label': '${'hrm_requests.type_leave'.tr()} (${_requests.where((r) => r.type == HrmRequestType.leave).length})'},
      {'key': 'OVERTIME', 'label': '${'hrm_requests.type_overtime'.tr()} (${_requests.where((r) => r.type == HrmRequestType.overtime).length})'},
      {'key': 'ATTENDANCE_CORRECTION', 'label': '${'hrm_requests.type_attendance_correction'.tr()} (${_requests.where((r) => r.type == HrmRequestType.attendanceCorrection).length})'},
      {'key': 'BUSINESS_TRIP', 'label': '${'hrm_requests.type_business_trip'.tr()} (${_requests.where((r) => r.type == HrmRequestType.businessTrip).length})'},
      {'key': 'SHIFT_CHANGE', 'label': '${'hrm_requests.type_shift_change'.tr()} (${_requests.where((r) => r.type == HrmRequestType.shiftChange).length})'},
      {'key': 'ABSENCE', 'label': '${'hrm_absence.kind'.tr()} (${_requests.where((r) => r.type == HrmRequestType.absence).length})'},
      {'key': 'ADVANCE', 'label': '${'hrm_requests.type_advance'.tr()} (${_requests.where((r) => r.type == HrmRequestType.advance).length})'},
    ];

    showAppModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('hrm_requests.filter_by_type'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            ),
            const Divider(),
            ...types.map((t) {
              final isSel = _approvalTypeFilter == t['key'];
              return ListTile(
                title: Text(t['label']!, style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.normal, color: isSel ? WebPalette.info500 : WebPalette.neutral800)),
                trailing: isSel ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                onTap: () {
                  setState(() => _approvalTypeFilter = t['key']!);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showDeptFilterPicker() {
    final depts = <String>{'common.all'.tr(), ..._requests.map((r) => r.department).where((d) => d.isNotEmpty)};
    showAppModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('hrm_requests.filter_by_dept'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            ),
            const Divider(),
            ...depts.map((d) {
              final val = d == 'common.all'.tr() ? 'ALL' : d;
              final isSel = _approvalDeptFilter == val;
              final count = val == 'ALL' ? _requests.length : _requests.where((r) => r.department == d).length;
              return ListTile(
                title: Text('$d ($count)', style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.normal, color: isSel ? WebPalette.info500 : WebPalette.neutral800)),
                trailing: isSel ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                onTap: () {
                  setState(() => _approvalDeptFilter = val);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showStepFilterPicker() {
    final dynamicSteps = <String>{
      'common.all'.tr(),
      ..._requests
          .map((r) => (r.currentAssigneeName ?? r.approverName ?? '').trim())
          .where((s) => s.isNotEmpty),
    }.toList();
    showAppModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('hrm_requests.filter_by_step'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            ),
            const Divider(),
            ...dynamicSteps.map((s) {
              final val = s == 'common.all'.tr() ? 'ALL' : s;
              final isSel = _approvalStepFilter == val;
              return ListTile(
                title: Text(s, style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.normal, color: isSel ? WebPalette.info500 : WebPalette.neutral800)),
                trailing: isSel ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                onTap: () {
                  setState(() => _approvalStepFilter = val);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  void _showStatusFilterPicker() {
    final stats = [
      {'key': 'ALL', 'label': '${'common.all'.tr()} (${_requests.length})'},
      {'key': 'PENDING', 'label': '${'hrm_requests.status_pending'.tr()} (${_requests.where((r) => r.status == HrmRequestStatus.pending).length})'},
      {'key': 'PROCESSING', 'label': '${'hrm_requests.status_processing'.tr()} (${_requests.where((r) => r.status == HrmRequestStatus.processing).length})'},
      {'key': 'APPROVED', 'label': '${'hrm_requests.status_approved'.tr()} (${_requests.where((r) => r.status == HrmRequestStatus.approved).length})'},
      {'key': 'CANCELLED', 'label': '${'hrm_requests.status_cancelled'.tr()} (${_requests.where((r) => r.status == HrmRequestStatus.cancelled).length})'},
      {'key': 'REJECTED', 'label': '${'common.reject'.tr()} (${_requests.where((r) => r.status == HrmRequestStatus.rejected).length})'},
    ];

    showAppModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('hrm_requests.filter_by_status'.tr(), style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            ),
            const Divider(),
            ...stats.map((s) {
              final isSel = _approvalStatusFilter == s['key'];
              return ListTile(
                title: Text(s['label']!, style: TextStyle(fontWeight: isSel ? FontWeight.bold : FontWeight.normal, color: isSel ? WebPalette.info500 : WebPalette.neutral800)),
                trailing: isSel ? const Icon(LucideIcons.check, color: WebPalette.info500) : null,
                onTap: () {
                  setState(() => _approvalStatusFilter = s['key']!);
                  Navigator.pop(ctx);
                },
              );
            }),
          ],
        ),
      ),
    );
  }

  /// Cột "Loại đơn" (web `approval-table.tsx`, 2026-12-05): chỉ tên loại đơn bằng chữ, không icon/màu trang trí.
  Widget _buildTypeBadge(HrmRequestType type, String label) {
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 150),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        textAlign: TextAlign.right,
        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: WebPalette.neutral700),
      ),
    );
  }



}
