import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../../leave_balances/data/models/hrm_leave_balance_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../../notifications/presentation/providers/notification_provider.dart';
import '../../../../leave_balances/presentation/screens/leave_balances_screen.dart';
import '../../../../notifications/presentation/screens/notification_center_screen.dart';
import '../../../../procedure/presentation/screens/procedure_screen.dart';
import '../../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../data/services/hrm_service.dart';
import '../../../requests/data/approval_hidden_store.dart';
import '../../../requests/domain/approval_progress_logic.dart';
import '../../../data/models/hrm_models.dart';
import '../../../requests/data/hrm_approval_progress_service.dart';
import '../widgets/hrm_dashboard_personal_cards.dart';
import '../../../../../core/lifecycle/polling_controller.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Bàn làm việc HRM đồng bộ 1:1 với Web `dashboard-screen.tsx` + `my-dashboard.tsx`
/// (theo đúng phân quyền `dashboardPlan`, bỏ khối "Thao tác nhanh" theo yêu cầu).
class HrmDashboardView extends StatefulWidget {
  final VoidCallback onOpenMyAttendance;
  final VoidCallback onOpenMyRequests;
  final VoidCallback onOpenCreateLeaveRequest;
  final VoidCallback onOpenLeaveBalances;
  final VoidCallback onOpenMyPayslips;
  final VoidCallback onOpenApprovals;

  const HrmDashboardView({
    super.key,
    required this.onOpenMyAttendance,
    required this.onOpenMyRequests,
    required this.onOpenCreateLeaveRequest,
    required this.onOpenLeaveBalances,
    required this.onOpenMyPayslips,
    required this.onOpenApprovals,
  });

  @override
  State<HrmDashboardView> createState() => _HrmDashboardViewState();
}

class _HrmDashboardViewState extends State<HrmDashboardView> {
  final HrmService _hrmService = HrmService();
  final HrmAttendanceService _attendanceService = HrmAttendanceService();

  DateTime _vnNow = nowVietnamTime();
  late final PollingController _clockPoll;

  late String _todayIso;
  late String _currentMonthKey;
  late String _calendarMonthKey;

  bool _personalLoading = true;
  bool _calendarLoading = false;
  bool _approvalsLoading = false;
  String? _boardError;

  AttendanceContext? _attendanceCtx;
  HrmBoardEmployee? _currentMonthEmployee;
  HrmBoardEmployee? _calendarMonthEmployee;
  HrmAnnualLeaveSummary? _annualBalance;
  List<Map<String, dynamic>>? _payslips;
  Map<String, ({String status, int count})> _approvalCounts = const {};

  @override
  void initState() {
    super.initState();
    _syncTimeKeys();
    _calendarMonthKey = _currentMonthKey;
    // Đồng hồ chỉ cần chạy khi đang nhìn thấy; quay lại thì cập nhật ngay một lần.
    _clockPoll = PollingController(
      name: 'hrm_dashboard_clock',
      interval: const Duration(seconds: 30),
      onTick: () {
        if (!mounted) return;
        setState(() => _vnNow = nowVietnamTime());
      },
    )..start();
    ApprovalHiddenStore.instance.addListener(_onApprovalHidden);
    _loadAll();
  }

  /// Vừa duyệt xong một đơn: nạp lại số "cần xử lý" ngay để không còn đếm đơn đó.
  void _onApprovalHidden() {
    if (mounted && _canSeeApprovals) _loadApprovalCounts();
  }

  @override
  void dispose() {
    ApprovalHiddenStore.instance.removeListener(_onApprovalHidden);
    _clockPoll.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    syncPollingVisibility(_clockPoll, context);
  }

  void _syncTimeKeys() {
    _vnNow = nowVietnamTime();
    final y = _vnNow.year.toString().padLeft(4, '0');
    final m = _vnNow.month.toString().padLeft(2, '0');
    final d = _vnNow.day.toString().padLeft(2, '0');
    _todayIso = '$y-$m-$d';
    _currentMonthKey = '$y-$m';
  }

  bool get _canPersonal => HrmCapabilities.instance.can('hrm.self.read');
  bool get _canSeePayslip => HrmCapabilities.instance.can('hrm.self.payslip');
  /// Thẻ đơn từ là phần XEM: tính cả phạm vi xem theo nhánh (`hrm.request` ⇒ như `hrm.request.read`).
  bool get _canSeeApprovals => HrmCapabilities.instance.anyView(const [
        'hrm.request.approve',
        'hrm.request.approve.all',
        'hrm.request.read',
        'hrm.request.manage',
      ]);
  bool get _canSeeCompOff =>
      HrmCapabilities.instance.pageAllowed('/leave') ||
      HrmCapabilities.instance.canAny(const [
        'hrm.leave.read',
        'hrm.leave.manage',
        'hrm.comp_off.read',
        'hrm.comp_off.manage',
      ]);

  List<HrmCompOffBalanceItem> _compOffBalances = [];
  bool _compOffLoading = false;

  Future<void> _loadAll() async {
    final jobs = <Future<void>>[];
    if (_canPersonal) {
      jobs.add(_loadPersonalData());
    } else if (mounted) {
      setState(() => _personalLoading = false);
    }
    if (_canSeeApprovals) {
      jobs.add(_loadApprovalCounts());
    }
    if (_canSeeCompOff) {
      jobs.add(_loadCompOffSummary());
    }
    await Future.wait(jobs);
  }

  Future<void> _loadCompOffSummary() async {
    if (mounted) setState(() => _compOffLoading = true);
    try {
      final raw = await _hrmService.getCompOffBalances();
      final parsed = raw.map((e) => HrmCompOffBalanceItem.fromJson(e)).toList();
      if (mounted) {
        setState(() {
          _compOffBalances = parsed;
          _compOffLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _compOffLoading = false);
    }
  }

  Future<void> _loadPersonalData() async {
    if (mounted) {
      setState(() {
        _personalLoading = true;
        _boardError = null;
      });
    }

    final boardFuture = _attendanceService
        .getTimesheetBoard(month: _currentMonthKey, self: true)
        .catchError((_) => null);
    final ctxFuture = _attendanceService.getAttendanceContext().catchError((_) => null);
    final annualFuture = _loadAnnualBalance();
    final payslipFuture = _canSeePayslip
        ? _attendanceService.getMyPayslips().catchError((_) => <Map<String, dynamic>>[])
        : Future<List<Map<String, dynamic>>?>.value(null);

    final results = await Future.wait([boardFuture, ctxFuture, annualFuture, payslipFuture]);
    if (!mounted) return;

    final board = results[0] as HrmTimesheetBoard?;
    final ctx = results[1] as AttendanceContext?;
    final annual = results[2] as HrmAnnualLeaveSummary?;
    final slips = results[3] as List<Map<String, dynamic>>?;
    final emp = (board != null && board.employees.isNotEmpty) ? board.employees.first : null;

    setState(() {
      _attendanceCtx = ctx;
      _currentMonthEmployee = emp;
      if (_calendarMonthKey == _currentMonthKey) {
        _calendarMonthEmployee = emp;
      }
      _annualBalance = annual;
      _payslips = slips;
      _boardError = board == null ? 'Không tải được bảng công của bạn.' : null;
      _personalLoading = false;
    });
  }

  Future<HrmAnnualLeaveSummary?> _loadAnnualBalance() async {
    try {
      final results = await Future.wait([
        _attendanceService.getMyProfile().catchError((_) => null),
        _attendanceService.getLeaveTypes().catchError((_) => <LeaveType>[]),
      ]);
      final profile = results[0] as Map<String, dynamic>?;
      final types = results[1] as List<LeaveType>;
      var empId = (profile?['employeeId'] ?? profile?['employee_id'] ?? profile?['id'] ?? '').toString();
      if (empId.isEmpty) {
        final ctx = await _attendanceService.getAttendanceContext().catchError((_) => null);
        empId = ctx?.employeeId ?? '';
      }
      if (empId.isEmpty) return null;

      LeaveType? annualType;
      for (final t in types) {
        if (t.isAnnual || t.code.toUpperCase() == 'AL' || t.name.toLowerCase().contains('phép năm')) {
          annualType = t;
          break;
        }
      }
      if (annualType == null) return null;

      final balances = await _attendanceService.getEmployeeLeaveBalances(empId);
      for (final row in balances) {
        final typeId = (row['leaveTypeId'] ?? row['leave_type_id'] ?? '').toString();
        if (typeId == annualType.id) {
          double numOf(dynamic v) => (v is num) ? v.toDouble() : (double.tryParse(v?.toString() ?? '') ?? 0.0);
          final total = row['projectedEntitlement'] != null
              ? numOf(row['projectedEntitlement'])
              : numOf(row['openingBalance']) + numOf(row['accrued']) + numOf(row['adjusted']);
          final used = numOf(row['used']);
          final pending = numOf(row['pending']);
          final remaining = numOf(row['available'] ?? row['remaining']);
          return HrmAnnualLeaveSummary(
            total: total,
            used: used,
            pending: pending,
            remaining: remaining,
          );
        }
      }
    } catch (_) {}
    return null;
  }

  Future<void> _stepCalendarMonth(int delta) async {
    final parts = _calendarMonthKey.split('-');
    final y = int.tryParse(parts[0]) ?? _vnNow.year;
    final m = int.tryParse(parts[1]) ?? _vnNow.month;
    final next = DateTime(y, m + delta, 1);
    final nextKey = '${next.year.toString().padLeft(4, '0')}-${next.month.toString().padLeft(2, '0')}';

    setState(() {
      _calendarMonthKey = nextKey;
      _calendarLoading = true;
    });

    final board = await _attendanceService.getTimesheetBoard(month: nextKey, self: true).catchError((_) => null);
    if (!mounted || _calendarMonthKey != nextKey) return;
    setState(() {
      _calendarMonthEmployee = (board != null && board.employees.isNotEmpty) ? board.employees.first : null;
      _calendarLoading = false;
    });
  }

  Future<void> _loadApprovalCounts() async {
    if (mounted) setState(() => _approvalsLoading = true);
    final direct = await HrmApprovalProgressService.instance.fetchDirectApprovals();
    final excluded = <String>{
      ...direct.entries.where((e) => e.value.myPartDone).map((e) => e.key),
      ...ApprovalHiddenStore.instance.keys,
    };
    final counts = Map<String, ({String status, int count})>.of(
      await _hrmService.getDashboardApprovalPendingCounts(excludeKeys: excluded),
    );
    // "Chờ tôi duyệt" phải khớp đúng danh sách ở màn Đơn từ cần xử lý: chỉ đơn ĐẾN LƯỢT TÔI (đúng quyền, đúng QLTT, tôi chưa duyệt
    // phần của mình). Đơn tôi đã duyệt (chờ người còn lại) hay của người khác là "Đang xử lý", không tính vào đây.
    try {
      final caps = HrmCapabilities.instance;
      final mine = (await _hrmService.getRequests(forApproval: true, forceRefresh: true)).where((r) {
        final key = directApprovalKey(r.apiKind, r.id);
        return needsMyAction(
          isPending: r.status == HrmRequestStatus.pending,
          canDecide: r.canCurrentUserApprove(
            currentUserId: caps.userId,
            hasApproveAll: caps.can('hrm.request.approve.all'),
            hasApprove: caps.can('hrm.request.approve'),
          ),
          myPartDone: direct.entries.any((e) => e.key == key && e.value.myPartDone),
          hiddenLocally: ApprovalHiddenStore.instance.isHidden(r.apiKind, r.id),
        );
      });
      final byKind = <String, int>{};
      for (final r in mine) {
        byKind[r.apiKind] = (byKind[r.apiKind] ?? 0) + 1;
      }
      for (final key in counts.keys.toList()) {
        // Đơn tuỳ chỉnh (`custom`) chưa có trong HrmRequestItem: giữ số đếm cũ (đã loại đơn tôi duyệt rồi).
        if (key == 'custom' || counts[key]!.status != 'ok') continue;
        counts[key] = (status: 'ok', count: byKind[key] ?? 0);
      }
    } catch (_) {
      // Không đọc được danh sách chi tiết: giữ số đếm đã loại đơn tôi duyệt rồi.
    }
    if (!mounted) return;
    setState(() {
      _approvalCounts = counts;
      _approvalsLoading = false;
    });
  }

  List<({HrmDayRequest req, String date})> _collectMonthRequests(HrmBoardEmployee? emp) {
    if (emp == null) return const [];
    final seen = <String>{};
    final out = <({HrmDayRequest req, String date})>[];
    final sortedDates = emp.days.keys.toList()..sort((a, b) => b.compareTo(a));
    for (final date in sortedDates) {
      final day = emp.days[date];
      if (day == null) continue;
      for (final req in day.requests) {
        final key = '${req.kind}:${req.id}';
        if (seen.add(key)) {
          out.add((req: req, date: date));
        }
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    context.watch<HrmCapabilities>();
    final auth = context.watch<AuthProvider>();
    final notifProvider = context.watch<NotificationProvider>();

    final displayName = _attendanceCtx?.fullName.isNotEmpty == true
        ? _attendanceCtx!.fullName
        : (auth.fullName?.isNotEmpty == true ? auth.fullName! : (auth.email?.split('@').first ?? ''));

    final monthNo = _vnNow.month;
    final monthReqs = _collectMonthRequests(_currentMonthEmployee);
    final pendingCount = monthReqs
        .where((e) => e.req.status == 'PENDING' || e.req.status == 'PEER_CONFIRMED')
        .length;

    return RefreshIndicator(
      onRefresh: _loadAll,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 28),
        children: [
          if (_canPersonal) ...[
            // 1. Hero Banner + 4 KPI Cards
            HrmDashboardHeroSection(
              displayName: displayName,
              vnNow: _vnNow,
              loading: _personalLoading,
              todayStateLabel: resolveTodayStateLabel(
                _currentMonthEmployee?.days[_todayIso],
                _attendanceCtx?.shift != null,
              ),
              annual: _annualBalance,
              pendingRequestCount: pendingCount,
              workedDays: _currentMonthEmployee?.totals.workdayUnits ?? 0,
              standardDays: _currentMonthEmployee?.standard?.workdays ?? 0,
              monthNumber: monthNo,
              onTapRequests: widget.onOpenMyRequests,
              onTapTimesheet: widget.onOpenMyAttendance,
              onTapLeave: widget.onOpenLeaveBalances,
            ),

            // Lỗi tải bảng công cá nhân (giống Web)
            if (_boardError != null) ...[
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: WebPalette.danger50Xfef2f2,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.danger100Xfecaca),
                ),
                child: Text(
                  _boardError!,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.danger600Xb91c1c),
                ),
              ),
            ],

            // Xem nhanh Quỹ nghỉ bù (nằm ngay trên Phép năm của tôi cho Admin/Quản lý)
            if (_canSeeCompOff) ...[
              _buildCompOffQuickCard(),
              const SizedBox(height: 12),
            ],

            // 2. Phép năm của tôi
            HrmDashboardLeaveCard(
              annual: _annualBalance,
              onViewDetail: widget.onOpenLeaveBalances,
              onCreateLeaveRequest: widget.onOpenCreateLeaveRequest,
            ),
            const SizedBox(height: 12),

            // 3. Bảng công tháng
            HrmDashboardMonthCalendarCard(
              monthKey: _calendarMonthKey,
              loading: _calendarLoading,
              employee: _calendarMonthEmployee,
              todayIso: _todayIso,
              onStepMonth: _stepCalendarMonth,
              onViewDetail: widget.onOpenMyAttendance,
            ),
            const SizedBox(height: 12),

            // 4. Tổng công tháng
            HrmDashboardMonthTotalsCard(
              monthNumber: monthNo,
              employee: _currentMonthEmployee,
              onViewDetail: widget.onOpenMyAttendance,
            ),
            const SizedBox(height: 12),

            // 5. Đơn từ của tôi
            _buildMyRequestsCard(monthReqs),
            const SizedBox(height: 12),

            // 6. Phiếu lương gần nhất (chỉ hiện khi có quyền hrm.self.payslip)
            if (_canSeePayslip) ...[
              _buildLatestPayslipCard(),
              const SizedBox(height: 12),
            ],

            // 7. Thông báo (Bỏ "Thao tác nhanh" theo yêu cầu user)
            _buildNotificationsCard(notifProvider),
            const SizedBox(height: 16),
          ],

          // Xem nhanh Quỹ nghỉ bù (trường hợp tài khoản không có mục cá nhân)
          if (!_canPersonal && _canSeeCompOff) ...[
            _buildCompOffQuickCard(),
            const SizedBox(height: 12),
          ],

          // 8. Công việc quản lý (chỉ hiện theo quyền duyệt / đọc đơn)
          if (_canSeeApprovals) _buildManagerApprovalsSection(),
        ],
      ),
    );
  }

  Widget _buildMyRequestsCard(List<({HrmDayRequest req, String date})> items) {
    return _cardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            title: 'Đơn từ của tôi',
            actionLabel: 'Xem tất cả',
            onAction: widget.onOpenMyRequests,
          ),
          const SizedBox(height: 10),
          if (items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
              decoration: BoxDecoration(
                color: WebPalette.neutral50,
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: const Text(
                'Chưa có đơn từ nào trong tháng này.',
                style: TextStyle(fontSize: 12.5, color: WebPalette.neutral500),
              ),
            )
          else
            Column(
              children: items.take(4).map((e) {
                final req = e.req;
                final stColor = req.status == 'APPROVED'
                    ? WebPalette.success600X059669
                    : req.status == 'REJECTED'
                        ? WebPalette.danger500
                        : WebPalette.warning600Xd97706;
                final stLabel = req.status == 'APPROVED'
                    ? 'Đã duyệt'
                    : req.status == 'REJECTED'
                        ? 'Từ chối'
                        : 'Chờ duyệt';
                return InkWell(
                  onTap: widget.onOpenMyRequests,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                req.label ?? req.reasonName ?? req.kind,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: WebPalette.neutral900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                e.date,
                                style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral500),
                              ),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: stColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            stLabel,
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: stColor),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildLatestPayslipCard() {
    final slips = _payslips;
    final latest = (slips != null && slips.isNotEmpty) ? slips.first : null;
    final netVal = latest != null
        ? (latest['netSalary'] ?? latest['net_salary'] ?? latest['netPay'])
        : null;
    final periodTitle = latest != null
        ? (latest['periodName'] ?? latest['month'] ?? latest['payrollPeriodName'] ?? 'Kỳ lương gần nhất').toString()
        : null;

    return _cardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _sectionHeader(
            icon: const Icon(LucideIcons.banknote, size: 17, color: WebPalette.success600X059669),
            title: 'Phiếu lương gần nhất',
            actionLabel: 'Xem tất cả',
            onAction: widget.onOpenMyPayslips,
          ),
          const SizedBox(height: 10),
          if (slips == null)
            _emptyBox('Không xem được phiếu lương.')
          else if (latest == null)
            _emptyBox('Chưa có phiếu lương nào.')
          else
            InkWell(
              onTap: widget.onOpenMyPayslips,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: WebPalette.neutral50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: WebPalette.neutral200),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            periodTitle ?? 'Kỳ lương',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                          ),
                          const SizedBox(height: 2),
                          const Text('Thực nhận', style: TextStyle(fontSize: 11.5, color: WebPalette.neutral500)),
                        ],
                      ),
                    ),
                    Text(
                      _formatCurrency(netVal),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WebPalette.success600X059669),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildNotificationsCard(NotificationProvider notifProvider) {
    final unread = notifProvider.unreadCount;
    final list = notifProvider.notifications.take(4).toList();

    return _cardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Thông báo',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
              ),
              if (unread > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: WebPalette.danger400Xef4444,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '$unread',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
                  ),
                ),
              ],
              const Spacer(),
              InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const NotificationCenterScreen()),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Xem tất cả',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
                    ),
                    Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.info500),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            _emptyBox('Chưa có thông báo mới.')
          else
            Column(
              children: list.map((n) {
                return InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const NotificationCenterScreen()),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: n.isRead ? WebPalette.neutral300 : WebPalette.info500,
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            n.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: n.isRead ? FontWeight.w500 : FontWeight.w600,
                              color: WebPalette.neutral900,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _relativeTime(n.createdAt),
                          style: const TextStyle(fontSize: 11.5, color: WebPalette.neutral400),
                        ),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildManagerApprovalsSection() {
    const kinds = <({String key, String label})>[
      (key: 'leave', label: 'Nghỉ phép'),
      (key: 'ot', label: 'Tăng ca'),
      (key: 'business_trip', label: 'Công tác'),
      (key: 'correction', label: 'Giải trình công'),
      (key: 'absence', label: 'Vắng mặt'),
      (key: 'custom', label: 'Đơn tuỳ chỉnh'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Công việc quản lý',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _approvalsLoading ? null : _loadApprovalCounts,
              icon: _approvalsLoading
                  ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(LucideIcons.refreshCw, size: 14),
              label: const Text('Làm mới', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
              style: OutlinedButton.styleFrom(
                foregroundColor: WebPalette.neutral600,
                side: const BorderSide(color: WebPalette.neutral300),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        _cardShell(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: WebPalette.primary50,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(LucideIcons.inbox, size: 16, color: WebPalette.warning600Xd97706),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Cần xử lý',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 14,
                runSpacing: 6,
                children: [
                  InkWell(
                    onTap: widget.onOpenApprovals,
                    child: const Text(
                      'Mở Đơn từ cần xử lý',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
                    ),
                  ),
                  InkWell(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const ProcedureScreen()),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(LucideIcons.network, size: 14, color: WebPalette.info500X4f46e5),
                        SizedBox(width: 4),
                        Text(
                          'Theo dõi quy trình',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info500X4f46e5),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: kinds.length,
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: scaledAspectRatio(context, 2.8),
                ),
                itemBuilder: (context, idx) {
                  final k = kinds[idx];
                  final info = _approvalCounts[k.key];
                  final String valueText;
                  Color valueColor = WebPalette.neutral400;
                  if (info == null) {
                    valueText = '...';
                  } else if (info.status == 'ok') {
                    valueText = '${info.count}';
                    valueColor = info.count > 0 ? WebPalette.warning700Xb45309 : WebPalette.neutral400;
                  } else if (info.status == 'forbidden') {
                    valueText = 'Không có quyền';
                    valueColor = WebPalette.neutral500;
                  } else {
                    valueText = 'Lỗi';
                    valueColor = WebPalette.danger500;
                  }

                  return InkWell(
                    onTap: widget.onOpenApprovals,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: WebPalette.neutral200),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              k.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: WebPalette.neutral800,
                              ),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            valueText,
                            style: TextStyle(
                              fontSize: info?.status == 'ok' ? 17 : 11,
                              fontWeight: FontWeight.w800,
                              color: valueColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildCompOffQuickCard() {
    final availableList = _compOffBalances.where((e) => e.available > 0).toList()
      ..sort((a, b) => b.available.compareTo(a.available));
    final totalAvailableDays = _compOffBalances.fold<double>(0, (sum, e) => sum + e.available);
    final expiringCount = _compOffBalances.where((e) => e.nextExpiry != null).length;
    final depletedCount = _compOffBalances.where((e) => e.available == 0).length;
    final daysStr = totalAvailableDays == totalAvailableDays.roundToDouble()
        ? '${totalAvailableDays.toInt()}'
        : totalAvailableDays.toStringAsFixed(1);

    return _cardShell(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: WebPalette.success50Xecfdf5,
                  borderRadius: BorderRadius.circular(8),
                ),
                alignment: Alignment.center,
                child: const Icon(LucideIcons.calendarCheck, size: 16, color: WebPalette.success600X059669),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Quỹ nghỉ bù',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
                ),
              ),
              InkWell(
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const LeaveBalancesScreen(initialTab: 1)),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Xem chi tiết',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: WebPalette.info500),
                    ),
                    SizedBox(width: 2),
                    Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.info500),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_compOffLoading && _compOffBalances.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))),
            )
          else ...[
            Row(
              children: [
                _compOffKpiBox(
                  label: 'Khả dụng',
                  value: '$daysStr ngày',
                  sub: '${availableList.length} nhân sự',
                  bg: WebPalette.success50Xecfdf5,
                  fg: WebPalette.success600X059669,
                ),
                const SizedBox(width: 8),
                _compOffKpiBox(
                  label: 'Sắp hết hạn',
                  value: '$expiringCount',
                  sub: 'nhân sự',
                  bg: WebPalette.primary50,
                  fg: WebPalette.warning600Xd97706,
                ),
                const SizedBox(width: 8),
                _compOffKpiBox(
                  label: 'Đã dùng hết',
                  value: '$depletedCount',
                  sub: 'nhân sự',
                  bg: WebPalette.neutral50,
                  fg: WebPalette.neutral600,
                ),
              ],
            ),
            if (availableList.isNotEmpty) ...[
              const SizedBox(height: 12),
              const Divider(height: 1, color: WebPalette.neutral100),
              const SizedBox(height: 8),
              ...availableList.take(3).map((e) {
                final avail = e.available == e.available.roundToDouble()
                    ? '${e.available.toInt()}'
                    : e.available.toStringAsFixed(1);
                return Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${e.employeeName}${e.employeeCode.isNotEmpty ? ' (${e.employeeCode})' : ''}',
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.neutral800),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: WebPalette.success50Xecfdf5,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '$avail ngày',
                          style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: WebPalette.success600X059669),
                        ),
                      ),
                    ],
                  ),
                );
              }),
            ] else
              const Padding(
                padding: EdgeInsets.only(top: 10),
                child: Text(
                  'Chưa có nhân viên nào phát sinh quỹ nghỉ bù.',
                  style: TextStyle(fontSize: 12, color: WebPalette.neutral500),
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _compOffKpiBox({
    required String label,
    required String value,
    required String sub,
    required Color bg,
    required Color fg,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: fg)),
            const SizedBox(height: 3),
            Text(value, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: fg)),
            Text(sub, style: const TextStyle(fontSize: 10.5, color: WebPalette.neutral500)),
          ],
        ),
      ),
    );
  }

  Widget _cardShell({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
        boxShadow: const [
          BoxShadow(color: WebPalette.neutral900A06, blurRadius: 6, offset: Offset(0, 2)),
        ],
      ),
      child: child,
    );
  }

  Widget _emptyBox(String msg) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
      decoration: BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(msg, style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
    );
  }

  Widget _sectionHeader({
    Widget? icon,
    required String title,
    required String actionLabel,
    required VoidCallback onAction,
  }) {
    return Row(
      children: [
        if (icon != null) ...[
          icon,
          const SizedBox(width: 6),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WebPalette.neutral900),
          ),
        ),
        InkWell(
          onTap: onAction,
          borderRadius: BorderRadius.circular(6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                actionLabel,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: WebPalette.info500),
              ),
              const Icon(LucideIcons.chevronRight, size: 16, color: WebPalette.info500),
            ],
          ),
        ),
      ],
    );
  }

  String _formatCurrency(dynamic val) {
    if (val == null) return '—';
    final n = (val is num) ? val.toDouble() : double.tryParse(val.toString());
    if (n == null) return '—';
    final s = n.round().toString();
    final formatted = s.replaceAllMapped(RegExp(r'(\d{1,3})(?=(\d{3})+(?!\d))'), (m) => '${m[1]}.');
    return '$formatted ₫';
  }

  String _relativeTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Vừa xong';
    if (diff.inMinutes < 60) return '${diff.inMinutes} phút trước';
    if (diff.inHours < 24) return '${diff.inHours} giờ trước';
    if (diff.inDays < 7) return '${diff.inDays} ngày trước';
    return '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}';
  }
}
