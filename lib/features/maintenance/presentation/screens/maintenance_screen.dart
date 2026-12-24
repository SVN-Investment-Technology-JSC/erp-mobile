import 'package:flutter/material.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../data/models/maintenance_models.dart';
import '../../data/services/maintenance_incident_api.dart';
import '../../data/services/maintenance_occurrence_api.dart';
import '../../domain/maintenance_occurrence.dart';
import '../../domain/maintenance_plan.dart';
import 'maintenance_occurrence_detail_screen.dart';
import '../../../../core/services/module_business_service.dart';
import '../../../../core/theme/colors.dart';
import '../widgets/maintenance_ui.dart';
import '../widgets/tabs/maintenance_history_tab_view.dart';
import '../widgets/tabs/maintenance_matrix_tab_view.dart';
import '../widgets/tabs/maintenance_occurrences_tab_view.dart';
import '../widgets/tabs/maintenance_overview_tab_view.dart';
import '../widgets/tabs/maintenance_schedules_tab_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

class MaintenanceScreen extends StatefulWidget {
  final int initialTab;
  final String view; // 'dashboard' | 'matrix' | 'schedules' | 'occurrences' | 'history' | 'settings'

  /// Phiếu mở từ liên kết `/modules/maintenance#history/<id>` (thông báo, web `navigate('history', id)`): mở màn Lịch
  /// sử và mở sẵn chi tiết phiếu đó.
  final String? initialHistoryId;

  /// Lọc sẵn lịch sử theo thiết bị (từ chi tiết thiết bị trên ma trận, web `onOpenHistory(assetCode)`).
  final String? initialAssetCode;

  const MaintenanceScreen({
    super.key,
    this.initialTab = 0,
    this.view = 'dashboard',
    this.initialHistoryId,
    this.initialAssetCode,
  });

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  final ModuleBusinessService _service = ModuleBusinessService();
  final MaintenanceOccurrenceApi _api = MaintenanceOccurrenceApi.instance;
  final MaintenanceIncidentApi _incidentApi = MaintenanceIncidentApi();

  Map<String, dynamic>? _workspace;
  MaintWorkspace _plan = const MaintWorkspace();
  MaintMatrix? _matrix;
  List<MaintFrequency> _catalog = const [];
  List<MaintenanceMember> _members = const [];
  Map<String, String> _unitNames = const {};
  List<MaintenanceIncident> _incidents = [];
  List<Map<String, dynamic>> _occurrences = [];
  bool _isLoading = true;

  /// Đợt nạp thứ hai (ma trận, cấu hình, nhân sự...) đã xong; để phân biệt "đang nạp" với "nạp lỗi".
  bool _secondWaveDone = false;

  /// Tăng lên để màn Lịch sử nạp lại từ đầu.
  final ValueNotifier<int> _historyTick = ValueNotifier<int>(0);

  String get _currentView {
    if ((widget.initialHistoryId ?? '').trim().isNotEmpty) return 'history';
    if (widget.view != 'dashboard') return widget.view;
    switch (widget.initialTab) {
      case 1:
        return 'matrix';
      case 2:
        return 'schedules';
      case 3:
        return 'occurrences';
      case 4:
        return 'history';
      case 5:
        return 'settings';
      default:
        return widget.view;
    }
  }

  String get _title {
    switch (_currentView) {
      case 'matrix':
        return 'Ma trận bảo trì';
      case 'schedules':
        return 'Lịch bảo trì';
      case 'occurrences':
        return 'Phiếu phát sinh';
      case 'history':
        return 'Lịch sử bảo trì';
      case 'settings':
        return 'Cài đặt bảo trì';
      default:
        return 'Bảo trì phòng ngừa';
    }
  }

  String get _subtitle {
    switch (_currentView) {
      case 'matrix':
        return 'Ma trận chu kỳ bảo trì theo thiết bị';
      case 'schedules':
        return 'Kế hoạch bảo dưỡng định kỳ thiết bị';
      case 'occurrences':
        return 'Phiếu công tác & sự cố phát sinh';
      case 'history':
        return 'Nhật ký thực hiện bảo trì';
      case 'settings':
        return 'Cấu hình tần suất & tích hợp module';
      default:
        return 'Quản lý lịch bảo trì, ma trận chu kỳ & phiếu công tác';
    }
  }

  MaintPermissions get _perm => MaintPermissions.fromWorkspace(_workspace);

  /// Danh mục tần suất để chọn/hiện: đọc từ Cài đặt, chưa đọc được thì dùng năm tần suất dựng sẵn.
  List<MaintFrequency> get _frequencies => _catalog.isNotEmpty ? _catalog : defaultMaintFrequencies;

  @override
  void initState() {
    super.initState();
    _loadData();
    final historyId = widget.initialHistoryId?.trim() ?? '';
    if (historyId.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openOccurrenceId(historyId);
      });
    }
  }

  @override
  void dispose() {
    _historyTick.dispose();
    super.dispose();
  }

  /// Mở chi tiết phiếu (web `OccurrenceDetail`); phiếu đổi thì nạp lại các danh sách.
  void _openOccurrenceId(String id) {
    if (id.isEmpty) return;
    MaintenanceOccurrenceDetailScreen.open(
      context,
      id,
      permissions: _workspace == null ? null : MaintPermissions.fromWorkspace(_workspace),
      onChanged: () => _loadData(),
    );
  }

  void _openOccurrence(Map<String, dynamic> item) => _openOccurrenceId(item['id']?.toString() ?? '');

  /// Mở lịch sử bảo trì của riêng một thiết bị.
  void _openAssetHistory(String assetCode) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MaintenanceScreen(view: 'history', initialAssetCode: assetCode)),
    );
  }

  Future<void> _loadData() async {
    if (_workspace == null && _incidents.isEmpty) {
      setState(() => _isLoading = true);
    }
    _historyTick.value++;
    // 1. Chờ 2 API chính (tổng quan + sự cố) xong là tắt spinner ngay
    await Future.wait([
      _api.workspace().then((v) {
        if (mounted) {
          setState(() {
            _workspace = v;
            _plan = MaintWorkspace.fromJson(v);
          });
        }
      }).catchError((_) {}),
      _service.getMaintenanceIncidents().then((v) {
        if (mounted) setState(() => _incidents = v);
      }).catchError((_) {}),
    ]);
    if (mounted) setState(() => _isLoading = false);

    // 2. Ma trận, cấu hình tần suất, nhân sự, đơn vị, phiếu: cập nhật song song
    await Future.wait([
      _api.matrix().then((v) {
        if (mounted) setState(() => _matrix = v);
      }).catchError((_) {}),
      _api.settings().then((v) {
        if (mounted) setState(() => _catalog = parseFrequencyCatalog(v));
      }).catchError((_) {}),
      _incidentApi.members().then((v) {
        if (mounted) setState(() => _members = v);
      }).catchError((_) {}),
      _api.orgUnitNames().then((v) {
        if (mounted) setState(() => _unitNames = v);
      }).catchError((_) {}),
      _service.getMaintenanceOccurrences().then((v) {
        if (mounted) setState(() => _occurrences = v);
      }).catchError((_) {}),
    ]);
    if (mounted) setState(() => _secondWaveDone = true);
  }

  Map<String, dynamic> get _metrics {
    if (_workspace != null && _workspace!['metrics'] is Map) {
      return Map<String, dynamic>.from(_workspace!['metrics'] as Map);
    }
    return {
      'activeSchedules': _plan.schedules.where((s) => s.isActive).length,
      'upcomingOccurrences': _plan.schedules.where((s) => scheduleDueState(s, DateTime.now()) != 'SCHEDULED').length,
      'generatedOccurrences': _occurrences.length,
      'completedOccurrences': _occurrences.where((o) => o['status'] == 'completed').length,
      'openIncidents': _incidents.where((i) => i.status != 'RESOLVED').length,
    };
  }

  /// Lịch sắp tới cho thẻ tổng quan: lịch đang chạy, hạn gần nhất trước (mô hình thẻ cũ của màn Tổng quan).
  List<MaintenanceSchedule> get _overviewSchedules {
    final now = DateTime.now();
    final active = _plan.schedules.where((s) => s.isActive).toList()
      ..sort((a, b) => (a.nextDueAt ?? '9').compareTo(b.nextDueAt ?? '9'));
    final names = _matrix?.assetNames ?? const <String, String>{};
    return [
      for (final s in active)
        MaintenanceSchedule(
          id: s.id,
          assetCode: s.assetCode,
          assetName: names[s.assetCode] ?? s.assetCode,
          frequency: s.frequency,
          nextDueDate: formatMaintenanceDate(s.nextDueAt, withTime: false),
          status: scheduleDueState(s, now),
          priority: s.priority,
        ),
    ];
  }

  /// Sự cố đang mở cho thẻ tổng quan, lấy từ các phiếu sự cố chưa hoàn thành.
  List<MaintenanceIncident> get _overviewIncidents {
    if (_incidents.isNotEmpty) return _incidents;
    return [
      for (final o in _occurrences)
        if (o['kind'] == 'incident' && o['status'] != 'completed')
          MaintenanceIncident(
            id: o['id']?.toString() ?? '',
            assetCode: o['assetCode']?.toString() ?? '',
            assetName: o['assetName']?.toString() ?? o['assetCode']?.toString() ?? '',
            title: o['title']?.toString() ?? '',
            severity: const {'Emergency', 'High'}.contains(o['priority']?.toString()) ? 'CRITICAL' : 'MEDIUM',
            reportedAt: o['createdAt']?.toString() ?? '',
            status: 'OPEN',
            reportedBy: o['createdByName']?.toString(),
          ),
    ];
  }

  void _navigateToView(String targetView) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => MaintenanceScreen(view: targetView)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: AppColors.slate900,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _title,
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
            ),
            Text(
              _subtitle,
              style: const TextStyle(fontSize: 11, color: AppColors.slate400),
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: const Icon(LucideIcons.refreshCw),
            tooltip: 'Làm mới dữ liệu',
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          // Lịch sử tự nạp theo trang từ máy chủ và có thanh kéo làm mới riêng.
          : _currentView == 'history'
              ? _buildBody()
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: _buildBody(),
                ),
    );
  }

  Widget _buildBody() {
    switch (_currentView) {
      case 'matrix':
        if (_matrix == null && _secondWaveDone) {
          return ListView(padding: const EdgeInsets.all(16), children: [
            MaintEmpty(
              icon: LucideIcons.circleAlert,
              text: 'maintenance.plan.mx_load_fail'.tr(),
              action: OutlinedButton(onPressed: _loadData, child: Text('maintenance.occ.retry'.tr())),
            ),
          ]);
        }
        return MaintenanceMatrixTabView(
          matrix: _matrix,
          frequencies: _frequencies,
          members: _members,
          unitNames: _unitNames,
          canManage: _perm.canManageSchedules,
          canDelete: _perm.canDeleteSchedules,
          onRefresh: _loadData,
          onOpenAssetHistory: _openAssetHistory,
          onOpenOccurrence: (o) => _openOccurrenceId(o.id),
        );
      case 'schedules':
        return MaintenanceSchedulesTabView(
          schedules: _plan.schedules,
          matrix: _matrix,
          frequencies: _frequencies,
          procedureCatalog: _plan.procedureCatalog,
          members: _members,
          canManage: _perm.canManageSchedules,
          canDelete: _perm.canDeleteSchedules,
          onRefresh: _loadData,
        );
      case 'occurrences':
        return MaintenanceOccurrencesTabView(
          incidents: _incidents,
          occurrences: _occurrences,
          onRefresh: _loadData,
          onOpen: _openOccurrence,
        );
      case 'history':
        return MaintenanceHistoryTabView(
          onOpen: _openOccurrence,
          initialAssetCode: widget.initialAssetCode,
          reload: _historyTick,
        );
      case 'settings':
        return _buildSettingsView();
      default:
        return MaintenanceOverviewTabView(
          metrics: _metrics,
          schedules: _overviewSchedules,
          incidents: _overviewIncidents,
          occurrences: _occurrences,
          onNavigate: _navigateToView,
        );
    }
  }

  /// Cài đặt (web màn Cài đặt, mục Tần suất): danh mục tần suất của module và số lịch đang dùng từng tần suất.
  /// Chỉ xem; thêm, sửa, tắt tần suất làm trên web bằng tài khoản quản trị.
  Widget _buildSettingsView() {
    final lookup = makeFrequencyLookup(_frequencies);
    final usage = <String, int>{};
    for (final s in _plan.schedules) {
      usage[s.frequency] = (usage[s.frequency] ?? 0) + 1;
    }
    final options = [..._frequencies]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
    final published = publishedProcedures(_plan.procedureCatalog).length;
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        MaintCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('maintenance.plan.set_title'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            const SizedBox(height: 6),
            Text('maintenance.plan.set_intro'.tr(), style: const TextStyle(fontSize: 12.5, color: AppColors.slate500, height: 1.4)),
            const SizedBox(height: 12),
            if (_catalog.isEmpty)
              Text('maintenance.plan.set_default'.tr(), style: const TextStyle(fontSize: 12.5, color: maintAmber)),
            for (final o in options)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(o.label, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600, color: WebPalette.neutral900)),
                      Text(
                        [
                          if (lookup(o.code).cycle != null) maintTx(lookup(o.code).cycle!),
                          'maintenance.plan.set_usage'.tr(args: {'n': usage[o.code] ?? 0}),
                        ].join(' · '),
                        style: const TextStyle(fontSize: 12, color: AppColors.slate500),
                      ),
                    ]),
                  ),
                  MaintPill(o.isActive ? 'maintenance.plan.set_on'.tr() : 'maintenance.plan.set_off'.tr(), o.isActive ? maintGreen : AppColors.slate500),
                ]),
              ),
          ]),
        ),
        MaintCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('maintenance.plan.set_procedures'.tr(), style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: WebPalette.neutral900)),
            const SizedBox(height: 6),
            Text('maintenance.plan.set_procedures_n'.tr(args: {'n': published}), style: const TextStyle(fontSize: 12.5, color: AppColors.slate500)),
          ]),
        ),
        Text('maintenance.plan.set_web_note'.tr(), style: const TextStyle(fontSize: 12, color: AppColors.slate500, height: 1.4)),
      ],
    );
  }
}
