import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/datasources/workspace_custom_reports_api.dart';
import '../../../data/datasources/workspace_report_center_api.dart';
import '../../../domain/models/report_center_models.dart';
import '../report_center/report_center_view.dart';
import '../../../data/models/workspace_models.dart';
import '../../../data/services/workspace_service.dart';
import '../../../domain/models/custom_report_models.dart';
import '../../../domain/models/workspace_report_models.dart';
import '../reports/workspace_custom_report_view.dart';
import '../reports/workspace_report_charts_section.dart';
import '../reports/workspace_report_filter_bar.dart';
import '../reports/workspace_report_filter_dropdowns.dart';
import '../reports/workspace_report_groups_section.dart';
import '../reports/workspace_report_items_sheet.dart';
import '../sheets/workspace_standalone_task_detail_sheet.dart';
import '../reports/workspace_report_kpi_section.dart';
import '../reports/workspace_report_performance_section.dart';
import '../reports/workspace_report_projects_progress_section.dart';
import '../reports/workspace_report_workload_overdue_section.dart';
import '../../../../../core/theme/text_scale.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Tab Báo cáo Workspace đồng bộ 1:1 với Web React `reports-view.tsx`
/// Phân rã theo chuẩn Senior Flutter Developer Architecture: Orchestrator < 300 lines
class WorkspaceReportsTabView extends StatefulWidget {
  final List<ProjectItem> projects;
  final WorkspaceService? service;
  final VoidCallback? onRefresh;

  /// API Trung tâm báo cáo (truyền vào để kiểm thử bằng máy chủ giả).
  final WorkspaceReportCenterApi? centerApi;

  const WorkspaceReportsTabView({
    super.key,
    required this.projects,
    this.service,
    this.onRefresh,
    this.centerApi,
  });

  @override
  State<WorkspaceReportsTabView> createState() => _WorkspaceReportsTabViewState();
}

class _WorkspaceReportsTabViewState extends State<WorkspaceReportsTabView> {
  late final WorkspaceService _service;

  ReportPeriodPreset _preset = ReportPeriodPreset.week;
  late String _fromDate;
  late String _toDate;

  String? _projectId;
  String? _group;
  String? _tagId;
  String? _userId;

  List<String> _groups = [];
  List<TagItem> _tags = [];
  List<Map<String, String>> _users = [];
  final Map<String, String> _userNames = {};

  bool _isLoading = false;
  String? _error;
  ReportBundle? _bundle;

  /// Báo cáo riêng của công ty mà người này được xem (web `ReportsHub`); rỗng thì chỉ có báo cáo chuẩn, không có dải chọn.
  List<CustomReportListItem> _customReports = const [];

  /// Khoá mục đang xem: [_centerKey] là Trung tâm báo cáo, rỗng là "Báo cáo chuẩn", còn lại là báo cáo riêng.
  /// Null khi người dùng chưa chọn: mặc định mở Trung tâm báo cáo nếu có, không thì báo cáo chuẩn (như web).
  String? _activeReport;

  static const String _centerKey = '__center__';

  late final WorkspaceReportCenterApi _centerApi = widget.centerApi ?? WorkspaceReportCenterApi();
  ReportCenterCatalogResult? _centerResult;
  bool _centerLoading = true;

  @override
  void initState() {
    super.initState();
    _service = widget.service ?? WorkspaceService();
    final range = WorkspaceReportDateHelper.getPresetRange(_preset);
    _fromDate = range.from;
    _toDate = range.to;

    _loadMetadata();
    _loadReport();
    _loadCustomReports();
    _loadCenter();
  }

  /// Tải danh mục Trung tâm báo cáo. API chưa có (404) hoặc không được dùng (403) thì mục tự ẩn; quá 4 giây coi như chưa có
  /// để màn Báo cáo cũ không bị chặn.
  Future<void> _loadCenter() async {
    ReportCenterCatalogResult result;
    try {
      result = await _centerApi.catalog().timeout(const Duration(seconds: 4));
    } catch (_) {
      result = const ReportCenterCatalogResult(ReportCenterAvailability.unavailable);
    }
    if (mounted) {
      setState(() {
        _centerResult = result;
        _centerLoading = false;
      });
    }
  }

  bool get _showCenter {
    final r = _centerResult;
    return r != null && shouldShowReportCenter(r.availability);
  }

  Future<void> _loadCustomReports() async {
    final items = await WorkspaceCustomReportsApi().list();
    if (mounted) setState(() => _customReports = items);
  }

  Future<void> _loadMetadata() async {
    try {
      final grpList = await _service.getProjectGroups();
      final tagList = await _service.getWorkspaceTags();
      final dir = await _service.getDirectory();

      if (mounted) {
        setState(() {
          _groups = grpList;
          _tags = tagList;
          if (dir != null) {
            _users = dir.people.map((p) => {
              'id': p.userId,
              'name': p.displayName,
              'position': p.positionName ?? '',
            }).toList();
            for (final p in dir.people) {
              _userNames[p.userId] = p.displayName;
            }
          }
        });
      }
    } catch (e) {
      debugPrint('[WorkspaceReportsTabView] _loadMetadata error: $e');
    }
  }

  Future<void> _loadReport() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      // Chuẩn hoá tham số ngày
      final fromIso = _dayStartIso(_fromDate);
      final toIso = _dayEndIso(_toDate);

      final res = await _service.getWorkspaceReports(
        from: fromIso,
        to: toIso,
        projectIds: _projectId != null ? [_projectId!] : null,
        groups: _group != null ? [_group!] : null,
        tagIds: _tagId != null ? [_tagId!] : null,
        userId: _userId,
      );

      if (mounted) {
        setState(() {
          _bundle = res;
          _isLoading = false;
          if (res == null) {
            _error = 'Không thể tải báo cáo. Vui lòng thử lại sau.';
          }
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _error = 'Lỗi kết nối khi tải báo cáo: $e';
        });
      }
    }
  }

  void _onPresetChanged(ReportPeriodPreset preset) {
    setState(() {
      _preset = preset;
      if (preset != ReportPeriodPreset.custom) {
        final range = WorkspaceReportDateHelper.getPresetRange(preset);
        _fromDate = range.from;
        _toDate = range.to;
      }
    });
    _loadReport();
  }

  void _onCustomDateChanged(String from, String to) {
    setState(() {
      _fromDate = from;
      _toDate = to;
    });
    _loadReport();
  }

  /// Web: ngày tính theo giờ máy người dùng, đầu ngày tới cuối ngày (`new Date('YYYY-MM-DDT00:00:00').toISOString()`).
  static String? _dayStartIso(String day) =>
      day.isEmpty ? null : DateTime.parse('${day}T00:00:00').toUtc().toIso8601String();
  static String? _dayEndIso(String day) =>
      day.isEmpty ? null : DateTime.parse('${day}T23:59:59').toUtc().toIso8601String();

  /// Web `onOpenItem(projectId, workItemId)`: mở chi tiết công việc. Sheet chi tiết tự tải lại đủ dữ liệu theo id,
  /// nên chỉ cần dựng bản tối thiểu từ dòng báo cáo.
  void _openItem(ReportItemRow row) {
    final task = StandaloneTaskItem.fromJson({
      'id': row.workItemId,
      'projectId': row.projectId,
      'code': row.code,
      'title': row.title,
      'status': row.status,
      'priority': row.priority,
      'assigneeUserId': row.assigneeUserId,
    });
    showWorkspaceStandaloneTaskDetailSheet(context, task: task, service: _service, onRefresh: _loadReport);
  }

  void _drillDown(String title, String kind, {Map<String, String>? extra}) {
    // Ô được bấm có khoảng ngày riêng (cột xu hướng) thì dùng khoảng đó, không thì cả kỳ đang xem (web `open(..., extra)`).
    final fromIso = extra?['from'] ?? _dayStartIso(_fromDate);
    final toIso = extra?['to'] ?? _dayEndIso(_toDate);

    final targetProjectIds = extra?['projectIds'] != null
        ? [extra!['projectIds']!]
        : (_projectId != null ? [_projectId!] : null);

    final targetGroups = extra?['groups'] != null
        ? [extra!['groups']!]
        : (_group != null ? [_group!] : null);

    final targetTagIds = extra?['tagIds'] != null
        ? [extra!['tagIds']!]
        : (_tagId != null ? [_tagId!] : null);

    final targetUserId = _userId;
    final targetAssignee = extra?['assigneeUserId'];
    final targetStatus = extra?['status'];
    final targetPriority = extra?['priority'];
    final isStatusScope = extra?['statusScope'] == 'true';

    WorkspaceReportItemsSheet.show(
      context,
      title: title,
      subtitle: extra?['subtitle'],
      userNames: _userNames,
      onOpenItem: _openItem,
      loader: () => _service.getWorkspaceReportItems(
        kind: kind,
        from: fromIso,
        to: toIso,
        projectIds: targetProjectIds,
        groups: targetGroups,
        tagIds: targetTagIds,
        userId: targetUserId,
        assigneeUserId: targetAssignee,
        status: targetStatus,
        priority: targetPriority,
      ),
      statusBreakdown: isStatusScope ? _bundle?.statusBreakdown : null,
      initialStatus: targetStatus,
      statusLoader: isStatusScope
          ? (status) => _service.getWorkspaceReportItems(
                kind: kind,
                from: fromIso,
                to: toIso,
                projectIds: targetProjectIds,
                groups: targetGroups,
                tagIds: targetTagIds,
                userId: targetUserId,
                assigneeUserId: targetAssignee,
                status: status,
                priority: targetPriority,
              )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Đang hỏi máy chủ có Trung tâm báo cáo không (tối đa vài giây) và người dùng chưa chọn mục nào.
    if (_centerLoading && _activeReport == null) {
      return const Center(child: CircularProgressIndicator(color: WebPalette.info500));
    }
    if (!_showCenter && _customReports.isEmpty) return _buildStandard(context);
    // Mục đang xem bị tắt/ẩn (cài đặt đổi) thì về mục mặc định.
    final requested = _activeReport;
    CustomReportListItem? activeCustom;
    var current = _showCenter ? _centerKey : '';
    if (requested == '') {
      current = '';
    } else if (requested == _centerKey && _showCenter) {
      current = _centerKey;
    } else if (requested != null) {
      for (final r in _customReports) {
        if (r.key == requested) {
          activeCustom = r;
          current = r.key;
        }
      }
    }
    return Column(
      children: [
        Container(
          color: Colors.white,
          height: scaledExtent(context, 48),
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            children: [
              if (_showCenter) _reportTab(_centerKey, 'workspace.report_center.tab'.tr(), current == _centerKey),
              _reportTab('', 'Báo cáo chuẩn', current == ''),
              for (final r in _customReports) _reportTab(r.key, r.name, current == r.key),
            ],
          ),
        ),
        const Divider(height: 1, color: WebPalette.neutral200),
        Expanded(
          child: current == _centerKey
              ? ReportCenterView(
                  key: const ValueKey('report-center'),
                  catalog: _centerResult?.catalog,
                  error: _centerResult?.error,
                  api: _centerApi,
                  projects: widget.projects,
                  service: _service,
                  onReload: _loadCenter,
                )
              : activeCustom == null
                  ? _buildStandard(context)
                  : WorkspaceCustomReportView(
                      key: ValueKey('custom-report-${activeCustom.key}'),
                      report: activeCustom,
                      projects: widget.projects,
                      service: _service,
                    ),
        ),
      ],
    );
  }

  Widget _reportTab(String key, String label, bool selected) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(label, style: TextStyle(fontSize: 12.5, color: selected ? Colors.white : WebPalette.neutral700)),
        selected: selected,
        selectedColor: WebPalette.info500,
        backgroundColor: Colors.white,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        onSelected: (_) => setState(() => _activeReport = key),
      ),
    );
  }

  Widget _buildStandard(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _loadReport,
      color: WebPalette.info500,
      child: ListView(
        padding: const EdgeInsets.only(bottom: 24),
        children: [
          // 1. Thanh chọn kỳ báo cáo
          WorkspaceReportFilterBar(
            selectedPreset: _preset,
            fromDate: _fromDate,
            toDate: _toDate,
            isLoading: _isLoading,
            onPresetChanged: _onPresetChanged,
            onCustomDateChanged: _onCustomDateChanged,
            onRefresh: _loadReport,
          ),
          const Divider(height: 1, color: WebPalette.neutral200),

          // 2. Bộ lọc (Dự án, Nhóm, Nhãn, Người)
          WorkspaceReportFilterDropdowns(
            projects: widget.projects,
            groups: _groups,
            tags: _tags,
            users: _users,
            selectedProjectId: _projectId,
            selectedGroup: _group,
            selectedTagId: _tagId,
            selectedUserId: _userId,
            onProjectChanged: (val) {
              setState(() => _projectId = val);
              _loadReport();
            },
            onGroupChanged: (val) {
              setState(() => _group = val);
              _loadReport();
            },
            onTagChanged: (val) {
              setState(() => _tagId = val);
              _loadReport();
            },
            onUserChanged: (val) {
              setState(() => _userId = val);
              _loadReport();
            },
          ),
          const Divider(height: 1, color: WebPalette.neutral200),

          // 3. Nội dung báo cáo
          if (_isLoading && _bundle == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: CircularProgressIndicator(color: WebPalette.info500),
              ),
            )
          else if (_error != null && _bundle == null)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  children: [
                    const Icon(LucideIcons.circleAlert, size: 40, color: WebPalette.danger500),
                    const SizedBox(height: 10),
                    Text(_error!, style: const TextStyle(color: WebPalette.danger500)),
                    const SizedBox(height: 12),
                    ElevatedButton(onPressed: _loadReport, child: const Text('Thử lại')),
                  ],
                ),
              ),
            )
          else if (_bundle != null) ...[
            // KPI Summary & Cards
            WorkspaceReportKpiSection(
              bundle: _bundle!,
              onDrillDown: _drillDown,
            ),
            const SizedBox(height: 8),

            // Xu hướng & Công việc theo trạng thái / ưu tiên
            WorkspaceReportChartsSection(
              bundle: _bundle!,
              onDrillDown: _drillDown,
              rangeFrom: _fromDate,
              rangeTo: _toDate,
            ),
            const SizedBox(height: 8),

            // Hiệu suất theo người
            WorkspaceReportPerformanceSection(
              performance: _bundle!.performance,
              userNames: _userNames,
              onDrillDown: _drillDown,
            ),
            const SizedBox(height: 8),

            // Theo nhóm dự án & nhãn & tài chính
            WorkspaceReportGroupsSection(
              bundle: _bundle!,
              onDrillDown: _drillDown,
            ),
            const SizedBox(height: 8),

            // Tiến độ dự án
            WorkspaceReportProjectsProgressSection(
              projects: _bundle!.projectProgress,
              onDrillDown: _drillDown,
            ),
            const SizedBox(height: 8),

            // Tải công việc & Công việc quá hạn
            WorkspaceReportWorkloadOverdueSection(
              workload: _bundle!.workload,
              overdue: _bundle!.overdue,
              userNames: _userNames,
              onDrillDown: _drillDown,
            ),
          ],
        ],
      ),
    );
  }
}
