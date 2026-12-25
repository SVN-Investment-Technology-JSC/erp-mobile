import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'dart:async';
import 'dart:convert';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/permissions/hrm_permissions.dart';
import 'package:flutter/material.dart';
import '../../../../shared/widgets/app_create_fab.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../attendance/data/models/hrm_attendance_models.dart';
import '../../../attendance/data/services/hrm_attendance_service.dart';
import '../../../hrm/data/services/hrm_service.dart';
import '../../../../core/utils/error_handler.dart';
import '../../../../core/utils/app_toast.dart';
import '../utils/request_adjustment.dart';
import '../widgets/components/request_cards.dart';
import '../widgets/components/request_filter_bar.dart';
import '../widgets/dialogs/request_detail_dialog.dart';
import '../widgets/dialogs/request_form_dialog.dart';
import '../../../hrm/requests/presentation/widgets/hrm_custom_request_sheet.dart';
import '../../../hrm/absence/presentation/absence_request_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MyRequestsScreen extends StatefulWidget {
  final int initialSubTab; // 0: Tạo đơn mới (Catalog), 1: Tất cả, 2: Chờ duyệt, 3: Đã duyệt, 4: Từ chối
  final String? initialRequestType;
  final String? initialRequestId;
  final String? initialStatus;
  final bool autoOpenDetail;

  /// `?adjust=<loại>:<id>` của thông báo "Cần gửi đơn điều chỉnh": nạp xong mở form điều chỉnh điền sẵn từ đơn gốc.
  final String? initialAdjust;

  const MyRequestsScreen({
    super.key,
    this.initialSubTab = 2,
    this.initialRequestType,
    this.initialRequestId,
    this.initialStatus,
    this.autoOpenDetail = false,
    this.initialAdjust,
  });

  @override
  State<MyRequestsScreen> createState() => _MyRequestsScreenState();
}

class _MyRequestsScreenState extends State<MyRequestsScreen> {
  final HrmAttendanceService _service = HrmAttendanceService();

  AttendanceContext? _context;
  List<AttendanceCorrection> _corrections = [];
  List<AttendanceCorrection> _drafts = [];
  List<LeaveType> _leaveTypes = [];
  List<String> _proxyKinds = const [];
  List<Map<String, dynamic>> _customRequestTypes = const [];
  final Set<String> _cancelledRequestIds = {};

  bool _isLoading = true;
  late int _requestsSubTab;
  bool _hasAutoOpenedDetail = false;

  // Search & Filter State
  String _requestSearchKeyword = '';
  String _requestTypeFilter = 'ALL';
  String _requestStatusFilter = 'ALL';
  DateTime? _requestFromDate;
  DateTime? _requestToDate;
  bool _showAdvancedFilters = false;
  DateTime _selectedMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  bool _filterByMonth = true;

  final TextEditingController _requestSearchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _requestsSubTab = widget.initialSubTab;
    _loadAllRequestsData();
    if (widget.initialRequestType != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (widget.initialRequestType == 'absence') {
          _openAbsenceSheet();
        } else {
          _openCorrectionFormDialog(initialType: widget.initialRequestType);
        }
      });
    }
  }

  @override
  void dispose() {
    _requestSearchController.dispose();
    super.dispose();
  }

  void _openCorrectionFormDialog({String? initialType, AttendanceCorrection? draftItem}) {
    _showCorrectionDialog(null, initialType: initialType, draftItem: draftItem);
  }
  /// Đơn vắng mặt có biểu mẫu riêng (ngày, từ giờ, đến giờ, lý do); gửi xong nạp lại danh sách.
  Future<void> _openAbsenceSheet({AbsenceProxyTarget? proxy}) async {
    final created = await showAbsenceRequestSheet(context, proxy: proxy);
    if (created == null || !mounted) return;
    AppToast.success(context, 'hrm_absence.created'.tr());
    _loadAllRequestsData();
  }

  Future<List<AttendanceCorrection>> _loadLocalDrafts() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final raw = sp.getString('hrm_attendance_drafts');
      if (raw != null && raw.isNotEmpty) {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          return decoded.map((e) => AttendanceCorrection.fromJson(e as Map<String, dynamic>)).toList();
        }
      }
    } catch (e) {
      debugPrint('[MyRequestsScreen] _loadLocalDrafts error: $e');
    }
    return [];
  }

  Future<void> _saveLocalDrafts() async {
    try {
      final sp = await SharedPreferences.getInstance();
      final encoded = jsonEncode(_drafts.map((d) => d.toJson()).toList());
      await sp.setString('hrm_attendance_drafts', encoded);
    } catch (e) {
      debugPrint('[MyRequestsScreen] _saveLocalDrafts error: $e');
    }
  }

  Future<void> _loadAllRequestsData() async {
    setState(() => _isLoading = true);
    final localDrafts = await _loadLocalDrafts();
    final ctx = await _service.getAttendanceContext();
    final myEmployeeId = ctx?.employeeId.trim();
    final results = await Future.wait([
      _service.getCorrections(selfOnly: true, employeeId: myEmployeeId),
      _service.getLeaveTypes(),
      _service.getDrafts(),
      HrmService().getRequestProxyCapabilities(),
      HrmService().getCustomRequestTypes(),
    ]);

    if (mounted) {
      _proxyKinds = (results[3] as List<String>?) ?? const [];
      _customRequestTypes = (results[4] as List<Map<String, dynamic>>?) ?? const [];
      final allRemote = ((results[0] as List<AttendanceCorrection>?) ?? [])
          .where((c) => !_cancelledRequestIds.contains(c.id))
          .where((c) => myEmployeeId == null || myEmployeeId.isEmpty || c.employeeId.trim() == myEmployeeId)
          .toList();
      final explicitDrafts = (results[2] as List<AttendanceCorrection>?) ?? [];
      final combinedDrafts = <AttendanceCorrection>[
        ...explicitDrafts,
        ...allRemote.where((c) => c.status == 'DRAFT'),
        ...localDrafts.where((ld) => !explicitDrafts.any((ed) => ed.id == ld.id)),
      ];

      final uniqueDrafts = <String, AttendanceCorrection>{};
      for (final d in combinedDrafts) {
        uniqueDrafts[d.id] = d;
      }

      final nonDrafts = allRemote.where((c) => c.status != 'DRAFT').toList();
      nonDrafts.sort((a, b) {
        final timeA = DateTime.tryParse(a.createdAt)?.millisecondsSinceEpoch ?? 0;
        final timeB = DateTime.tryParse(b.createdAt)?.millisecondsSinceEpoch ?? 0;
        return timeB.compareTo(timeA);
      });

      setState(() {
        _context = ctx;
        _corrections = nonDrafts;
        _leaveTypes = results[1] as List<LeaveType>? ?? [];
        _drafts = uniqueDrafts.values.toList();
        _isLoading = false;
      });

      if (!_hasAutoOpenedDetail && widget.initialAdjust != null) {
        _hasAutoOpenedDetail = true;
        _openInitialAdjustment();
      }

      if (!_hasAutoOpenedDetail && (widget.autoOpenDetail || widget.initialRequestId != null || widget.initialStatus != null)) {
        AttendanceCorrection? target;
        final targetId = widget.initialRequestId?.trim();
        if (targetId != null && targetId.isNotEmpty) {
          target = _corrections.cast<AttendanceCorrection?>().firstWhere(
            (c) => c != null && (c.id == targetId || c.id.endsWith(targetId) || targetId.contains(c.id)),
            orElse: () => null,
          );
        }
        if (target == null && widget.initialStatus != null && widget.initialStatus!.isNotEmpty) {
          final s = widget.initialStatus!.toUpperCase();
          target = _corrections.cast<AttendanceCorrection?>().firstWhere(
            (c) => c != null && c.status == s,
            orElse: () => null,
          );
        }
        if (target == null && widget.autoOpenDetail && _corrections.isNotEmpty) {
          target = _corrections.first;
        }

        if (target != null) {
          _hasAutoOpenedDetail = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              _showCorrectionDetailDialog(target!);
            }
          });
        }
      }
    }
  }

  List<AttendanceCorrection> _filterCorrectionsList(List<AttendanceCorrection> source) {
    return source.where((c) {
      if (_requestSearchKeyword.isNotEmpty) {
        final kw = _requestSearchKeyword.toLowerCase();
        final matchReason = c.reason.toLowerCase().contains(kw);
        final matchType = (c.typeName ?? c.leaveTypeName ?? '').toLowerCase().contains(kw);
        final matchId = c.id.toLowerCase().contains(kw);
        final matchCode = (c.code ?? '').toLowerCase().contains(kw);
        final matchDesc = c.description.toLowerCase().contains(kw);
        if (!matchReason && !matchType && !matchId && !matchCode && !matchDesc) return false;
      }

      if (_requestTypeFilter != 'ALL') {
        final itemType = c.leaveTypeName ?? c.reason;
        if (!itemType.toLowerCase().contains(_requestTypeFilter.toLowerCase())) {
          return false;
        }
      }

      if (_requestStatusFilter != 'ALL') {
        if (c.status != _requestStatusFilter) return false;
      }

      if (_requestFromDate != null) {
        final itemDate = DateTime.tryParse(c.fromDate ?? c.requestDate);
        if (itemDate != null && itemDate.isBefore(_requestFromDate!)) return false;
      }
      if (_requestToDate != null) {
        final itemDate = DateTime.tryParse(c.toDate ?? c.requestDate);
        if (itemDate != null && itemDate.isAfter(_requestToDate!.add(const Duration(days: 1)))) return false;
      }

      return true;
    }).toList();
  }

  /// Mục 3.8: Chỉ hiện nút/ô "Tạo đơn hộ" khi `GET /request-proxy/capabilities` trả `kinds` khác rỗng.
  bool get _canCreateBehalf => _proxyKinds.isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final canCreateAny = HrmCapabilities.instance.can('hrm.self.request') || _canCreateBehalf;
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      floatingActionButton: (!_isLoading && canCreateAny)
          ? AppCreateFab(
              heroTag: 'my_requests_create_fab',
              label: 'requests.form.create_new'.tr(),
              onPressed: () => _openCorrectionFormDialog(),
            )
          : null,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral900, // Slate 900
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'my_requests.app_title'.tr(),
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              'my_requests.app_subtitle'.tr(),
              style: TextStyle(fontSize: 11, color: WebPalette.neutral400),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw, size: 20),
            tooltip: 'my_requests.refresh_tooltip'.tr(),
            onPressed: _loadAllRequestsData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _loadAllRequestsData,
              child: _buildRequestsContent(),
            ),
    );
  }

  List<AttendanceCorrection> get _monthScopedCorrections {
    if (!_filterByMonth) return _corrections;
    final monthStart = DateTime(_selectedMonth.year, _selectedMonth.month, 1);
    final monthEnd = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 0, 23, 59, 59);
    return _corrections.where((c) {
      final fromD = DateTime.tryParse(c.fromDate ?? '') ?? DateTime.tryParse(c.requestDate);
      final toD = DateTime.tryParse(c.toDate ?? '') ?? fromD;
      if (fromD != null && toD != null) {
        final s = DateTime(fromD.year, fromD.month, fromD.day);
        final e = DateTime(toD.year, toD.month, toD.day, 23, 59, 59);
        return !e.isBefore(monthStart) && !s.isAfter(monthEnd);
      }
      final created = DateTime.tryParse(c.createdAt)?.toLocal();
      if (created != null) {
        return created.year == _selectedMonth.year && created.month == _selectedMonth.month;
      }
      return true;
    }).toList();
  }

  Widget _buildMonthSelectorBar() {
    final now = DateTime.now();
    final isCurrentMonth = _selectedMonth.year == now.year && _selectedMonth.month == now.month;
    final monthLabel = 'Tháng ${_selectedMonth.month.toString().padLeft(2, '0')}/${_selectedMonth.year}';
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Row(
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(LucideIcons.chevronLeft, size: 22, color: WebPalette.neutral700),
            onPressed: () {
              setState(() {
                _filterByMonth = true;
                _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
              });
            },
          ),
          Expanded(
            child: GestureDetector(
              onTap: () {
                if (!_filterByMonth) {
                  setState(() => _filterByMonth = true);
                }
              },
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(LucideIcons.calendarDays, size: 15, color: WebPalette.info500),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      _filterByMonth ? monthLabel : 'Tất cả các tháng',
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
            ),
          ),
          IconButton(
            visualDensity: VisualDensity.compact,
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            icon: const Icon(LucideIcons.chevronRight, size: 22, color: WebPalette.neutral700),
            onPressed: () {
              setState(() {
                _filterByMonth = true;
                _selectedMonth = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
              });
            },
          ),
          const SizedBox(width: 4),
          if (_filterByMonth && !isCurrentMonth)
            TextButton(
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              ),
              onPressed: () => setState(() {
                _selectedMonth = DateTime(now.year, now.month, 1);
                _filterByMonth = true;
              }),
              child: const Text('Tháng này', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
            ),
          InkWell(
            borderRadius: BorderRadius.circular(8),
            onTap: () => setState(() => _filterByMonth = !_filterByMonth),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: !_filterByMonth ? WebPalette.neutral900 : WebPalette.neutral100,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Tất cả',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: !_filterByMonth ? Colors.white : WebPalette.neutral600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRequestsContent() {
    final scoped = _monthScopedCorrections;
    final pendingList = scoped.where((c) => c.status == 'PENDING').toList();
    final approvedList = scoped.where((c) => c.status == 'APPROVED').toList();
    final rejectedList = scoped.where((c) => c.status == 'REJECTED' || c.status == 'CANCELLED').toList();
    final pendingCount = pendingList.length;
    final approvedCount = approvedList.length;
    final rejectedCount = rejectedList.length;
    final allCount = scoped.length;
    final activeList = switch (_requestsSubTab) {
      1 => scoped,
      2 => pendingList,
      3 => approvedList,
      4 => rejectedList,
      _ => const <dynamic>[],
    };
    final activeFiltered = _requestsSubTab == 0 ? const <dynamic>[] : _filterCorrectionsList(activeList.cast());

    return Column(
      children: [
        if (_requestsSubTab != 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
            child: _buildRequestFilterBar(activeList.length, activeFiltered.length),
          ),
        Expanded(
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 88),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
          // 1. Header
          Text(
            'my_requests.header_title'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: WebPalette.neutral900),
          ),
          const SizedBox(height: 10),

          // 2. Month Selector Bar (lọc theo tháng, mặc định tháng hiện tại)
          _buildMonthSelectorBar(),

          // 3. Sub-Navigation Tabs Bar (Tạo đơn nhanh | Tất cả | Chờ duyệt | Đã duyệt | Từ chối)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                _buildRequestSubTabButton(
                  index: 0,
                  label: 'my_requests.tab_catalog'.tr(),
                  badge: 'my_requests.tab_catalog_badge'.tr(),
                ),
                const SizedBox(width: 6),
                _buildRequestSubTabButton(
                  index: 1,
                  label: 'my_requests.tab_all'.tr(),
                  count: allCount,
                ),
                const SizedBox(width: 6),
                _buildRequestSubTabButton(
                  index: 2,
                  label: 'my_requests.tab_pending_short'.tr(),
                  count: pendingCount,
                ),
                const SizedBox(width: 6),
                _buildRequestSubTabButton(
                  index: 3,
                  label: 'my_requests.tab_approved'.tr(),
                  count: approvedCount,
                ),
                const SizedBox(width: 6),
                _buildRequestSubTabButton(
                  index: 4,
                  label: 'my_requests.tab_rejected'.tr(),
                  count: rejectedCount,
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // 4. Sub-tab Content
          if (_requestsSubTab == 0) ...[
            // ====================================================
            // SUB-TAB 0: 4 REQUEST CATALOG CARDS (COMPACT UI)
            // ====================================================
            _buildCatalogCard(
              icon: LucideIcons.calendar,
              iconBgColor: WebPalette.success50Xecfdf5,
              iconColor: WebPalette.success600X059669,
              title: 'requests.type.leave'.tr(),
              buttonText: 'my_requests.start_request'.tr(),
              onTap: () => _showCorrectionDialog(null, initialType: 'Đơn xin nghỉ'),
            ),
            const SizedBox(height: 10),

            _buildCatalogCard(
              icon: LucideIcons.clock,
              iconBgColor: WebPalette.neutral100Xf5f3ff,
              iconColor: const Color(0xFF7C3AED),
              title: 'requests.type.ot'.tr(),
              buttonText: 'my_requests.start_request'.tr(),
              onTap: () => _showCorrectionDialog(null, initialType: 'Đơn tăng ca'),
            ),
            const SizedBox(height: 10),

            _buildCatalogCard(
              icon: LucideIcons.briefcase,
              iconBgColor: WebPalette.warning50Xfff7ed,
              iconColor: WebPalette.warning500Xea580c,
              title: 'requests.type.trip'.tr(),
              buttonText: 'my_requests.start_request'.tr(),
              onTap: () => _showCorrectionDialog(null, initialType: 'Đơn công tác'),
            ),
            const SizedBox(height: 10),

            _buildCatalogCard(
              icon: LucideIcons.fileText,
              iconBgColor: WebPalette.danger50Xfff1f2,
              iconColor: WebPalette.danger500Xe11d48,
              title: 'my_requests.explain_title'.tr(),
              buttonText: 'my_requests.start_request'.tr(),
              onTap: () => _showCorrectionDialog(null, initialType: 'Đơn giải trình chấm công'),
            ),
            const SizedBox(height: 10),
            _buildCatalogCard(
              icon: LucideIcons.userX,
              iconBgColor: WebPalette.danger50Xfff1f2,
              iconColor: WebPalette.danger500Xe11d48,
              title: 'hrm_absence.catalog.title'.tr(),
              buttonText: 'my_requests.start_request'.tr(),
              onTap: _openAbsenceSheet,
            ),
            ..._customRequestTypes.map((ct) {
              final isRemote = ct['isRemote'] == true ||
                  ct['is_remote'] == true ||
                  ct['code']?.toString().toUpperCase() == 'REMOTE';
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: _buildCatalogCard(
                  icon: isRemote ? LucideIcons.house : LucideIcons.fileText,
                  iconBgColor: isRemote ? WebPalette.info100Xe0f2fe : WebPalette.neutral100,
                  iconColor: isRemote ? WebPalette.info700X0284c7 : WebPalette.neutral600,
                  title: (ct['name'] ?? 'Đơn tuỳ chỉnh').toString(),
                  buttonText: 'my_requests.start_request'.tr(),
                  onTap: () => showAppModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => HrmCustomRequestSheet(
                      hrmService: HrmService(),
                      requestType: ct,
                      onSuccess: _loadAllRequestsData,
                    ),
                  ),
                ),
              );
            }),
          ] else if (_requestsSubTab == 1) ...[
            // ====================================================
            // SUB-TAB 1: TẤT CẢ (ALL REQUESTS)
            // ====================================================
            () {
              final allList = scoped;
              final filtered = _filterCorrectionsList(allList);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (filtered.isEmpty)
                    _buildEmptyState(
                      icon: LucideIcons.folderOpen,
                      title: 'my_requests.all_empty_title'.tr(),
                      desc: 'my_requests.all_empty_desc'.tr(),
                    )
                  else
                    ...filtered.map((c) => _buildCorrectionCard(c)),
                ],
              );
            }(),
          ] else if (_requestsSubTab == 2) ...[
            // ====================================================
            // SUB-TAB 2: CHỜ DUYỆT (PENDING REQUESTS)
            // ====================================================
            () {
              final pendingList = scoped.where((c) => c.status == 'PENDING').toList();
              final filtered = _filterCorrectionsList(pendingList);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (filtered.isEmpty)
                    _buildEmptyState(
                      icon: LucideIcons.inbox,
                      title: 'my_requests.pending_empty_title'.tr(),
                      desc: 'my_requests.pending_empty_desc'.tr(),
                    )
                  else
                    ...filtered.map((c) => _buildCorrectionCard(c)),
                ],
              );
            }(),
          ] else if (_requestsSubTab == 3) ...[
            // ====================================================
            // SUB-TAB 3: ĐÃ DUYỆT (APPROVED REQUESTS)
            // ====================================================
            () {
              final approvedList = scoped.where((c) => c.status == 'APPROVED').toList();
              final filtered = _filterCorrectionsList(approvedList);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (filtered.isEmpty)
                    _buildEmptyState(
                      icon: LucideIcons.circleCheck,
                      title: 'my_requests.approved_empty_title'.tr(),
                      desc: 'my_requests.approved_empty_desc'.tr(),
                    )
                  else
                    ...filtered.map((c) => _buildCorrectionCard(c)),
                ],
              );
            }(),
          ] else if (_requestsSubTab == 4) ...[
            // ====================================================
            // SUB-TAB 4: TỪ CHỐI / HỦY (REJECTED / CANCELLED REQUESTS)
            // ====================================================
            () {
              final rejectedList = scoped.where((c) => c.status == 'REJECTED' || c.status == 'CANCELLED').toList();
              final filtered = _filterCorrectionsList(rejectedList);

              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (filtered.isEmpty)
                    _buildEmptyState(
                      icon: LucideIcons.circleX,
                      title: 'my_requests.rejected_empty_title'.tr(),
                      desc: 'my_requests.rejected_empty_desc'.tr(),
                    )
                  else
                    ...filtered.map((c) => _buildCorrectionCard(c)),
                ],
              );
            }(),
          ],
          const SizedBox(height: 80),
        ],
      ),
    ),
        ),
      ],
    );
  }

  Widget _buildEmptyState({
    required IconData icon,
    required String title,
    required String desc,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: WebPalette.neutral200),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              color: WebPalette.neutral100,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 36, color: WebPalette.neutral400),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.bold, color: WebPalette.neutral800),
          ),
          const SizedBox(height: 4),
          Text(
            desc,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12, color: WebPalette.neutral500),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // REQUEST FILTER BAR & SEARCH (MATCHING WEB)
  // ==========================================
  Widget _buildRequestFilterBar(int totalCount, int filteredCount) {
    return RequestFilterBar(
      searchController: _requestSearchController,
      searchKeyword: _requestSearchKeyword,
      onSearchChanged: (val) {
        setState(() => _requestSearchKeyword = val);
      },
      showAdvancedFilters: _showAdvancedFilters,
      onToggleAdvancedFilters: () {
        setState(() => _showAdvancedFilters = !_showAdvancedFilters);
      },
      requestTypeFilter: _requestTypeFilter,
      onRequestTypeFilterChanged: (val) {
        setState(() => _requestTypeFilter = val);
      },
      requestStatusFilter: _requestStatusFilter,
      onRequestStatusFilterChanged: (val) {
        setState(() => _requestStatusFilter = val);
      },
      requestFromDate: _requestFromDate,
      requestToDate: _requestToDate,
      onFromDateChanged: (val) {
        setState(() => _requestFromDate = val);
      },
      onToDateChanged: (val) {
        setState(() => _requestToDate = val);
      },
      onResetFilters: () {
        setState(() {
          _requestSearchController.clear();
          _requestSearchKeyword = '';
          _requestTypeFilter = 'ALL';
          _requestStatusFilter = 'ALL';
          _requestFromDate = null;
          _requestToDate = null;
        });
      },
      totalCount: totalCount,
      filteredCount: filteredCount,
      showStatusDropdown: _requestsSubTab == 1,
    );
  }

  // ==========================================
  // SUB-TAB BUTTON (MATCHING WEB PILL BUTTONS)
  // ==========================================
  Widget _buildRequestSubTabButton({
    required int index,
    required String label,
    String? badge,
    int? count,
  }) {
    return RequestSubTabButton(
      index: index,
      currentIndex: _requestsSubTab,
      label: label,
      badge: badge,
      count: count,
      onSelected: (idx) {
        setState(() => _requestsSubTab = idx);
      },
    );
  }

  // ==========================================
  // CATALOG CARD (100% MATCHING WEB UI)
  // ==========================================
  Widget _buildCatalogCard({
    required IconData icon,
    required Color iconBgColor,
    required Color iconColor,
    String? badgeText,
    Color? badgeBgColor,
    Color? badgeTextColor,
    required String title,
    String? description,
    String? infoBoxText,
    required String buttonText,
    required VoidCallback onTap,
  }) {
    return RequestCatalogCard(
      icon: icon,
      iconBgColor: iconBgColor,
      iconColor: iconColor,
      badgeText: badgeText,
      badgeBgColor: badgeBgColor,
      badgeTextColor: badgeTextColor,
      title: title,
      description: description,
      infoBoxText: infoBoxText,
      buttonText: buttonText,
      onTap: onTap,
    );
  }

  // ==========================================
  // CORRECTION CARD (MATCHING WEB UI)
  // ==========================================
  Widget _buildCorrectionCard(AttendanceCorrection c) {
    return RequestCorrectionCard(
      c: c,
      onTap: () => _showCorrectionDetailDialog(c),
    );
  }

  // ==========================================
  // MODAL CHI TIET DON (100% THEO WEB)
  // ==========================================
  void _showCorrectionDetailDialog(AttendanceCorrection c) {
    showCorrectionDetailDialog(
      context: context,
      c: c,
      attendanceContext: _context,
      onCancelRequest: _handleCancelRequest,
    );
  }

  Future<void> _handleCancelRequest(AttendanceCorrection c) async {
    final displayCode = (c.code != null && c.code!.isNotEmpty)
        ? c.code!
        : (c.id.length >= 8 ? c.id.substring(0, 8).toUpperCase() : c.id.toUpperCase());

    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('my_requests.cancel_confirm_title'.tr()),
        content: Text('my_requests.cancel_confirm_msg'.tr(args: {'code': displayCode})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.no'.tr())),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('my_requests.cancel_request'.tr(), style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm == true) {
      try {
        final ok = await _service.cancelCorrection(c.id, kind: c.kind);
        if (!ok) {
          throw Exception('Thu hồi đơn không thành công. Vui lòng kiểm tra lại quyền hạn.');
        }
        setState(() {
          _cancelledRequestIds.add(c.id);
          _corrections.removeWhere((item) => item.id == c.id);
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('my_requests.cancel_success'.tr()), behavior: SnackBarBehavior.floating),
          );
        }
      } catch (e) {
        if (mounted) {
          final msg = ApiErrorHandler.parse(e, defaultMessage: 'my_requests.cancel_failed'.tr());
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(msg), backgroundColor: Colors.red, behavior: SnackBarBehavior.floating),
          );
        }
      }
    }
  }

  /// Web `?adjust=`: tìm đơn gốc trong danh sách đơn của mình rồi mở form cùng loại điền sẵn. Loại đơn form chưa hỗ trợ
  /// thì mở chi tiết đơn gốc; không thấy đơn thì báo.
  void _openInitialAdjustment() {
    final param = parseAdjustParam(widget.initialAdjust);
    final original = param == null
        ? null
        : _corrections.where((c) => c.id == param.id && (c.kind == null || c.kind == param.kind)).firstOrNull;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (original == null || param == null) {
        AppToast.error(context, 'requests.adjust.not_found'.tr());
        return;
      }
      if (!kAdjustableRequestKinds.contains(param.kind)) {
        _showCorrectionDetailDialog(original);
        return;
      }
      _showCorrectionDialog(null, initialType: param.kind, prefill: buildAdjustmentPrefill(original));
    });
  }

  void _showCorrectionDialog(
    AttendanceRecord? item, {
    String? initialType,
    AttendanceCorrection? draftItem,
    RequestFormPrefill? prefill,
  }) {
    final canSelf = HrmCapabilities.instance.can('hrm.self.request');
    showCorrectionFormDialog(
      context: context,
      service: _service,
      item: item,
      initialType: initialType,
      draftItem: draftItem,
      prefill: prefill,
      attendanceContext: _context,
      availableLeaveTypes: _leaveTypes,
      allowProxyTab: item == null && draftItem == null && initialType == null && _canCreateBehalf,
      allowedProxyKinds: _proxyKinds,
      customRequestTypes: _customRequestTypes,
      onOpenAbsence: ({proxy}) {
        if (mounted) _openAbsenceSheet(proxy: proxy);
      },
      onSelectCustomRequestType: (ct) {
        if (!mounted) return;
        showAppModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (_) => HrmCustomRequestSheet(
            hrmService: HrmService(),
            requestType: ct,
            onSuccess: _loadAllRequestsData,
          ),
        );
      },
      initialFormTab: canSelf ? 0 : 1,
      onProxySuccess: () => _loadAllRequestsData(),
      onSaveDraft: (draft) async {
        setState(() {
          if (draftItem != null) {
            _drafts.removeWhere((d) => d.id == draftItem.id);
          }
          _drafts.insert(0, draft);
        });
        await _saveLocalDrafts();
      },
      onSubmitSuccess: (deletedDraft) async {
        if (deletedDraft != null) {
          setState(() {
            _drafts.removeWhere((d) => d.id == deletedDraft.id);
          });
          await _saveLocalDrafts();
        }
        _loadAllRequestsData();
      },
    );
  }
}
