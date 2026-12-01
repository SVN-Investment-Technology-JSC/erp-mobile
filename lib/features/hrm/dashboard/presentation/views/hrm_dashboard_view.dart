import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../../core/permissions/hrm_permissions.dart';
import '../../../../../models/hrm_attendance_models.dart';
import '../../../../../providers/auth_provider.dart';
import '../../../../../providers/notification_provider.dart';
import '../../../../../screens/notification_center_screen.dart';
import '../../../../../screens/procedure_screen.dart';
import '../../../../../services/hrm_attendance_service.dart';
import '../../../../../services/hrm_service.dart';
import '../widgets/hrm_dashboard_personal_cards.dart';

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
  Timer? _clockTimer;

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
    _clockTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() => _vnNow = nowVietnamTime());
    });
    _loadAll();
  }

  @override
  void dispose() {
    _clockTimer?.cancel();
    super.dispose();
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
  bool get _canSeeApprovals => HrmCapabilities.instance.canAny(const [
        'hrm.request.approve',
        'hrm.request.approve.all',
        'hrm.request.read',
        'hrm.request.manage',
      ]);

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
    await Future.wait(jobs);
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
        _attendanceService.getAttendanceContext().catchError((_) => null),
        _attendanceService.getLeaveTypes().catchError((_) => <LeaveType>[]),
      ]);
      final ctx = results[0] as AttendanceContext?;
      final types = results[1] as List<LeaveType>;
      final empId = ctx?.employeeId ?? '';
      if (empId.isEmpty) return null;

      LeaveType? annualType;
      for (final t in types) {
        if (t.isAnnual || t.code.toUpperCase() == 'AL' || t.name.toLowerCase().contains('phép năm')) {
          annualType = t;
          break;
        }
      }
      if (annualType == null) return null;

      final balances = await _attendanceService.getEmployeeLeaveBalances(empId, year: _vnNow.year);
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
    final counts = await _hrmService.getDashboardApprovalPendingCounts();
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
                  color: const Color(0xFFFEF2F2),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFECACA)),
                ),
                child: Text(
                  _boardError!,
                  style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFFB91C1C)),
                ),
              ),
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
                color: const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              alignment: Alignment.center,
              child: const Text(
                'Chưa có đơn từ nào trong tháng này.',
                style: TextStyle(fontSize: 12.5, color: Color(0xFF64748B)),
              ),
            )
          else
            Column(
              children: items.take(4).map((e) {
                final req = e.req;
                final stColor = req.status == 'APPROVED'
                    ? const Color(0xFF059669)
                    : req.status == 'REJECTED'
                        ? const Color(0xFFDC2626)
                        : const Color(0xFFD97706);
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
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                e.date,
                                style: const TextStyle(fontSize: 11.5, color: Color(0xFF64748B)),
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
            icon: const Icon(Icons.payments_outlined, size: 17, color: Color(0xFF059669)),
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
                  color: const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            periodTitle ?? 'Kỳ lương',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: Color(0xFF0F172A)),
                          ),
                          const SizedBox(height: 2),
                          const Text('Thực nhận', style: TextStyle(fontSize: 11.5, color: Color(0xFF64748B))),
                        ],
                      ),
                    ),
                    Text(
                      _formatCurrency(netVal),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF059669)),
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
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
              ),
              if (unread > 0) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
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
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
                    ),
                    Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF2563EB)),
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
                            color: n.isRead ? const Color(0xFFCBD5E1) : const Color(0xFF2563EB),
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
                              color: const Color(0xFF0F172A),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          _relativeTime(n.createdAt),
                          style: const TextStyle(fontSize: 11.5, color: Color(0xFF94A3B8)),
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
      (key: 'custom', label: 'Đơn tuỳ chỉnh'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'Công việc quản lý',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
            ),
            const Spacer(),
            OutlinedButton.icon(
              onPressed: _approvalsLoading ? null : _loadApprovalCounts,
              icon: _approvalsLoading
                  ? const SizedBox(width: 13, height: 13, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.refresh_rounded, size: 14),
              label: const Text('Làm mới', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF475569),
                side: const BorderSide(color: Color(0xFFCBD5E1)),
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
                      color: const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    alignment: Alignment.center,
                    child: const Icon(Icons.inbox_outlined, size: 16, color: Color(0xFFD97706)),
                  ),
                  const SizedBox(width: 8),
                  const Text(
                    'Cần xử lý',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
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
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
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
                        Icon(Icons.account_tree_outlined, size: 14, color: Color(0xFF4F46E5)),
                        SizedBox(width: 4),
                        Text(
                          'Theo dõi quy trình',
                          style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF4F46E5)),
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
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 8,
                  childAspectRatio: 2.8,
                ),
                itemBuilder: (context, idx) {
                  final k = kinds[idx];
                  final info = _approvalCounts[k.key];
                  final String valueText;
                  Color valueColor = const Color(0xFF94A3B8);
                  if (info == null) {
                    valueText = '...';
                  } else if (info.status == 'ok') {
                    valueText = '${info.count}';
                    valueColor = info.count > 0 ? const Color(0xFFB45309) : const Color(0xFF94A3B8);
                  } else if (info.status == 'forbidden') {
                    valueText = 'Không có quyền';
                    valueColor = const Color(0xFF64748B);
                  } else {
                    valueText = 'Lỗi';
                    valueColor = const Color(0xFFDC2626);
                  }

                  return InkWell(
                    onTap: widget.onOpenApprovals,
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: const Color(0xFFE2E8F0)),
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
                                color: Color(0xFF1E293B),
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

  Widget _cardShell({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(color: Color(0x060F172A), blurRadius: 6, offset: Offset(0, 2)),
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
        color: const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
      ),
      alignment: Alignment.center,
      child: Text(msg, style: const TextStyle(fontSize: 12.5, color: Color(0xFF64748B))),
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
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: Color(0xFF0F172A)),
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
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: Color(0xFF2563EB)),
              ),
              const Icon(Icons.chevron_right_rounded, size: 16, color: Color(0xFF2563EB)),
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
