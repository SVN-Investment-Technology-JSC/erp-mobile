import 'package:power_quality_analysis/shared/widgets/app_bottom_sheet.dart';
import 'package:flutter/material.dart';
import '../../../../../core/i18n/app_i18n.dart';
import '../../../data/datasources/workspace_project_api.dart';
import '../../../data/datasources/workspace_project_delete_api.dart';
import '../../../data/datasources/workspace_remote_datasource.dart';
import '../../../domain/models/workspace_report_models.dart' show TagItem;
import '../../utils/project_access_extension.dart';
import '../../../data/models/workspace_models.dart';
import '../../../../auth/presentation/providers/auth_provider.dart';
import '../../../data/services/workspace_service.dart';
import '../../../../../core/utils/app_toast.dart';
import '../project_detail/project_header.dart';
import '../project_detail/project_delete_sheet.dart';
import '../project_detail/project_menu.dart';
import '../project_detail/project_work_model.dart';
import '../project_detail/project_work_tab.dart';
import '../tabs/workspace_project_calendar_tab.dart';
import '../tabs/workspace_project_finance_tab.dart';
import '../tabs/workspace_project_requests_tab.dart';
import '../task_detail/workspace_activity_list.dart';
import '../task_detail/workspace_related_objects_panel.dart';
import '../../../data/datasources/workspace_related_objects_api.dart';
import 'workspace_create_subtask_sheet.dart';
import '../components/workspace_documents_reports_view.dart';
import '../../screens/workspace_landscape_fullscreen_screen.dart';
import 'workspace_project_members_sheet.dart';
import 'workspace_standalone_task_detail_sheet.dart';
import 'workspace_sheet_registry.dart';
import '../../../data/datasources/workspace_task_detail_api.dart';
import '../components/workspace_tab_chats.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

/// Trang chi tiết dự án (web projects-view.tsx): điều phối tải dữ liệu, tab, menu "⋯" và các lệnh cấp dự án.
/// Phần hiển thị nằm trong `project_detail/` (header, tab Công việc, cây WBS, bộ lọc, menu).
class ProjectDetailSheet extends StatefulWidget {
  final ProjectItem project;
  final WorkspaceService service;

  /// Đã đổi trạng thái, mở lưu trữ hay huỷ dự án: trang cha nạp lại danh sách (web `onProjectsChanged`).
  final VoidCallback? onProjectsChanged;

  /// Mở thẳng tab Trao đổi (và cuộn tới tin) khi vào từ thông báo.
  final bool openChat;

  /// Từ thông báo lịch: mở sẵn tab Lịch và sự kiện này.
  final String? initialCalendarEventId;
  final String? initialMessageId;

  /// Mở sẵn chi tiết công việc này (vào từ khung trao đổi của công việc) ngay khi nạp xong danh sách việc.
  final String? initialTaskId;

  const ProjectDetailSheet({
    super.key,
    required this.project,
    required this.service,
    this.onProjectsChanged,
    this.openChat = false,
    this.initialCalendarEventId,
    this.initialMessageId,
    this.initialTaskId,
  });

  @override
  State<ProjectDetailSheet> createState() => _ProjectDetailSheetState();
}

/// Các tab theo web (projects-view.tsx TABS); "Trao đổi công việc" là nút riêng ở cuối hàng.
const List<String> _kTabs = ['work', 'calendar', 'documents', 'finance', 'requests', 'related', 'activity'];
const String _kChatsTab = 'chats';

class _ProjectDetailSheetState extends State<ProjectDetailSheet> {
  final _projectApi = WorkspaceProjectApi();
  late ProjectItem _project;
  bool _isLoadingTasks = true;
  List<StandaloneTaskItem> _tasks = [];
  List<ProjectMemberItem> _members = [];
  bool _loadFailed = false;
  int? _documentCount;
  ProjectProgressInfo? _progress;
  Map<String, TagItem> _tags = const {};

  String _tab = 'work';
  String _view = 'table';
  WorkFilter _filter = WorkFilter.none;
  bool _headerCollapsed = false;

  String? get _currentUserId => AuthProvider.instance?.userId;

  @override
  void initState() {
    super.initState();
    _project = widget.project;
    if (widget.openChat) _tab = _kChatsTab;
    if ((widget.initialCalendarEventId ?? '').isNotEmpty) _tab = 'calendar';
    if ((widget.initialTaskId ?? '').isNotEmpty) {
      _tab = 'work';
      _pendingTaskId = widget.initialTaskId;
    }
    _tasks = List.from(widget.project.tasks);
    _loadAllData();
    _loadTags();
    _probeRelated();
    _probeDelete();
  }

  /// Công việc chờ mở khi danh sách việc nạp xong.
  String? _pendingTaskId;
  VoidCallback? _unregister;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (_unregister == null && route != null) {
      _unregister = WorkspaceSheetRegistry.registerProject(_project.id, route, focusTask);
    }
  }

  @override
  void dispose() {
    _unregister?.call();
    super.dispose();
  }

  /// Quay lại sheet này từ lối tắt (vd. bấm tiêu đề khung trao đổi): về tab Công việc và mở công việc [taskId];
  /// không có công việc (kênh Trao đổi chung) thì giữ nguyên tab đang xem.
  void focusTask(String? taskId) {
    if (!mounted || taskId == null || taskId.isEmpty) return;
    setState(() => _tab = 'work');
    if (_isLoadingTasks) {
      _pendingTaskId = taskId;
    } else {
      _openTaskById(taskId);
    }
  }

  /// Mở chi tiết công việc theo id: có trong danh sách đã nạp thì dùng luôn, không thì hỏi máy chủ (việc con sâu,
  /// việc bị lọc...). Không tải được thì báo gọn.
  Future<void> _openTaskById(String taskId) async {
    for (final t in _tasks) {
      if (t.id == taskId) return _openItem(t);
    }
    final res = await WorkspaceTaskDetailApi().getWorkItem(taskId);
    if (!mounted) return;
    final data = res.data;
    if (!res.ok || data == null || data.isEmpty) {
      AppToast.error(context, res.error ?? 'Không mở được công việc (không có quyền xem hoặc đã bị xoá).');
      return;
    }
    _openItem(StandaloneTaskItem.fromJson(data));
  }

  /// Máy chủ có API xoá dự án (chỉ hỏi với dự án đã huỷ mình là chủ nhiệm); máy chủ cũ trả 404 thì ẩn "Xoá dự án".
  bool _deleteSupported = false;

  Future<void> _probeDelete() async {
    if (!_project.access.canCancel) return;
    // Dự án chưa huỷ: không cần hỏi server; cờ `myCanCancel` có mặt nghĩa là máy chủ có tính năng xoá dự án.
    if (_project.status != 'cancelled') {
      if (_project.access.serverReportsCancel) setState(() => _deleteSupported = true);
      return;
    }
    final res = await WorkspaceProjectDeleteApi().check(_project.id);
    if (!mounted) return;
    setState(() => _deleteSupported = !WorkspaceProjectDeleteApi.isUnsupported(res));
  }

  Future<void> _deleteProject() async {
    final deleted = await showDeleteProjectSheet(
      context,
      projectId: _project.id,
      code: _project.code,
      name: _project.name,
    );
    if (!deleted || !mounted) return;
    AppToast.success(context, 'workspace.project_delete.done'.tr(args: {'code': _project.code}));
    widget.onProjectsChanged?.call();
    Navigator.pop(context);
  }

  /// Số đối tượng liên quan của dự án; null là chưa biết.
  int? _relatedCount;

  /// Web: tab "Liên quan" ẩn khi công ty không có loại hồ sơ gắn được và dự án chưa có liên kết nào.
  bool get _relatedVisible {
    final kinds = WorkspaceRelatedObjectsApi.cachedKinds;
    return (kinds != null && kinds.isNotEmpty) || (_relatedCount ?? 0) > 0;
  }

  Future<void> _probeRelated() async {
    final api = WorkspaceRelatedObjectsApi();
    final kinds = await api.kinds();
    if (!mounted) return;
    if (kinds.isNotEmpty) {
      setState(() {});
      return;
    }
    final res = await api.listForProject(_project.id);
    if (mounted && res.ok) setState(() => _relatedCount = res.data?.items.length ?? 0);
  }

  Future<void> _loadAllData() async {
    await Future.wait([
      _loadProjectDetail(),
      _loadWorkItems(),
      _loadMembers(),
      _loadDocumentCount(),
      _loadProgressInfo(),
    ]);
  }

  // getProjectWorkItems nuốt lỗi và trả [], nên lỗi tải dự án được nhận biết qua getProjectDetail trả null.
  Future<void> _loadProjectDetail() async {
    ProjectItem? updated;
    try {
      updated = await widget.service.getProjectDetail(_project.id);
    } catch (e) {
      debugPrint('[ProjectDetailSheet] loadProjectDetail error: $e');
    }
    if (!mounted) return;
    setState(() {
      _loadFailed = updated == null;
      if (updated != null) _project = updated;
      // Tab Tài chính chỉ có khi server gửi `finance`; đang đứng ở đó thì lùi về Công việc.
      if (_tab == 'finance' && _project.finance == null) _tab = 'work';
    });
  }

  Future<void> _loadProgressInfo() async {
    final res = await _projectApi.getProgressInfo(_project.id);
    if (!mounted || !res.ok) return;
    setState(() => _progress = res.data);
  }

  // Số tài liệu của dự án như web (project-header: documentCount = tài liệu lọc theo projectId).
  Future<void> _loadDocumentCount() async {
    try {
      final raw = await WorkspaceRemoteDataSource().getDocumentsRaw(projectId: _project.id);
      final data = raw is Map<String, dynamic> ? (raw['data'] ?? raw) : raw;
      final list = data is Map<String, dynamic> ? data['items'] : data;
      if (list is List && mounted) setState(() => _documentCount = list.length);
    } catch (e) {
      debugPrint('[ProjectDetailSheet] loadDocumentCount error: $e');
    }
  }

  Future<void> _loadWorkItems() async {
    setState(() => _isLoadingTasks = true);
    try {
      final items = await widget.service.getProjectWorkItems(_project.id);
      if (!mounted) return;
      setState(() {
        _tasks = items;
        _isLoadingTasks = false;
      });
    } catch (e) {
      debugPrint('[ProjectDetailSheet] loadWorkItems error: $e');
      if (mounted) setState(() => _isLoadingTasks = false);
    }
    final pending = _pendingTaskId;
    if (pending != null && mounted) {
      _pendingTaskId = null;
      // Đợi sheet dựng xong khung rồi mới chồng chi tiết công việc lên.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _openTaskById(pending);
      });
    }
  }

  Future<void> _loadMembers() async {
    try {
      final list = await widget.service.getProjectMembers(_project.id);
      // Chỉ dùng thành viên thật của dự án (GET /projects/{id}/members), không ghép người được giao việc.
      if (!mounted) return;
      setState(() => _members = list.where((m) => m.userId.isNotEmpty).toList());
    } catch (e) {
      debugPrint('[ProjectDetailSheet] loadMembers error: $e');
    }
  }

  Future<void> _loadTags() async {
    try {
      final tags = await widget.service.getWorkspaceTags();
      if (!mounted) return;
      setState(() => _tags = {for (final t in tags) t.id: t});
    } catch (e) {
      debugPrint('[ProjectDetailSheet] loadTags error: $e');
    }
  }

  /* ------------------------------------------------------------ Điều hướng */

  void _openItem(StandaloneTaskItem item) {
    showWorkspaceStandaloneTaskDetailSheet(
      context,
      task: item.copyWith(projectId: _project.id, projectCode: _project.code, projectName: _project.name),
      service: widget.service,
      onRefresh: _loadWorkItems,
    );
  }

  void _openItemById(String itemId) {
    for (final t in _tasks) {
      if (t.id == itemId) return _openItem(t);
    }
  }

  void _addRootItem() {
    showWorkspaceCreateSubtaskSheet(
      context,
      parentTask: null,
      projectId: _project.id,
      projectCode: _project.code,
      projectName: _project.name,
      projectItems: _tasks,
      access: _project.access,
      service: widget.service,
      onCreated: _loadWorkItems,
    );
  }

  void _openLandscape() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => WorkspaceLandscapeFullscreenScreen(
        project: _project,
        tasks: _tasks,
        initialViewMode: _view,
        service: widget.service,
        onRefresh: _loadWorkItems,
        initialFilter: _filter,
        tags: _tags,
        currentUserId: _currentUserId,
      ),
    ));
  }

  void _openMembers() {
    showWorkspaceProjectMembersSheet(
      context,
      project: _project,
      service: widget.service,
      initialMembers: _members,
      onMembersUpdated: _loadMembers,
      access: _project.access,
    );
  }

  /* ------------------------------------------------------ Lệnh cấp dự án */

  Future<void> _changeStatus(String status) async {
    final res = await _projectApi.updateStatus(_project.id, status);
    if (!mounted) return;
    if (!res.ok) {
      AppToast.error(context, res.error ?? 'workspace.work_tab.status_change_failed'.tr());
      return;
    }
    AppToast.success(
      context,
      'workspace.work_tab.status_changed'.tr(args: {'name': _project.name, 'status': projectStatusLabel(status)}),
    );
    widget.onProjectsChanged?.call();
    await _loadAllData();
  }

  Future<String?> _changeReportGroup(String? reportGroupId) async {
    final res = await _projectApi.setReportGroup(_project.id, reportGroupId);
    if (!res.ok) return res.error ?? 'Không đổi được nhóm báo cáo.';
    widget.onProjectsChanged?.call();
    return null;
  }

  Future<void> _unarchive() async {
    final ok = await showProjectConfirmDialog(
      context,
      title: 'workspace.work_tab.unarchive_title'.tr(),
      message: 'workspace.work_tab.unarchive_message'.tr(),
      confirmLabel: 'workspace.work_tab.unarchive'.tr(),
      danger: false,
      onConfirm: () async {
        final res = await _projectApi.unarchive(_project.id);
        return res.ok ? null : (res.error ?? 'workspace.work_tab.unarchive_failed'.tr());
      },
    );
    if (!ok || !mounted) return;
    widget.onProjectsChanged?.call();
    await _loadAllData();
  }

  Future<void> _cancelProject() async {
    final ok = await showProjectConfirmDialog(
      context,
      title: 'workspace.project_menu.cancel_title'.tr(args: {'code': _project.code, 'name': _project.name}),
      message: 'workspace.project_menu.cancel_message'.tr(),
      confirmLabel: 'workspace.project_menu.cancel_project'.tr(),
      danger: true,
      onConfirm: () async {
        final done = await widget.service.deleteProject(_project.id);
        return done ? null : (widget.service.lastError ?? 'workspace.project_menu.cancel_failed'.tr());
      },
    );
    if (!ok || !mounted) return;
    widget.onProjectsChanged?.call();
    Navigator.pop(context);
  }

  Future<void> _openMenu() async {
    final action = await showProjectMenu(
      context,
      project: _project,
      canDeleteProject: _deleteSupported,
    );
    if (!mounted || action == null) return;
    switch (action) {
      case ProjectMenuAction.addRootItem:
        _addRootItem();
      case ProjectMenuAction.editProject:
        break; // Mobile chưa có form sửa dự án: mục luôn tắt (xem showProjectMenu).
      case ProjectMenuAction.openChat:
        setState(() => _tab = _kChatsTab);
      case ProjectMenuAction.refresh:
        await _loadAllData();
      case ProjectMenuAction.cancelProject:
        await _cancelProject();
      case ProjectMenuAction.deleteProject:
        await _deleteProject();
    }
  }

  /* ------------------------------------------------------------------ Dựng */

  bool _onContentScroll(ScrollNotification notification) {
    if (_tab == _kChatsTab || notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollUpdateNotification) {
      final pixels = notification.metrics.pixels;
      final delta = notification.scrollDelta ?? 0;
      if (!_headerCollapsed && pixels > 28 && delta > 2) {
        setState(() => _headerCollapsed = true);
      } else if (_headerCollapsed && pixels <= 2) {
        setState(() => _headerCollapsed = false);
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final access = _project.access;
    final compact = _tab == _kChatsTab || _headerCollapsed;
    return Container(
      height: MediaQuery.of(context).size.height * 0.92,
      decoration: const BoxDecoration(
        color: WebPalette.neutral50,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            _topBar(),
            AnimatedCrossFade(
              duration: const Duration(milliseconds: 200),
              firstCurve: Curves.easeOutCubic,
              secondCurve: Curves.easeOutCubic,
              sizeCurve: Curves.easeOutCubic,
              crossFadeState: compact ? CrossFadeState.showSecond : CrossFadeState.showFirst,
              firstChild: ProjectHeader(
                project: _project,
                members: _members,
                documentCount: _documentCount ?? 0,
                progress: _progress,
                onOpenMembers: _openMembers,
                onChangeStatus: access.canChangeProjectStatus ? _changeStatus : null,
                // Web: ai mở được chi tiết dự án đều đổi được nhóm báo cáo (kể cả dự án đã lưu trữ); máy chủ vẫn kiểm lại.
                onChangeReportGroup: _changeReportGroup,
              ),
              secondChild: _compactHeader(showExpand: _tab != _kChatsTab),
            ),
            if (_project.isArchived)
              ProjectArchivedBanner(canUnarchive: access.canUnarchive, onUnarchive: _unarchive),
            _tabsBar(),
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onContentScroll,
                child: _tabContent(),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compactHeader({required bool showExpand}) {
    final initials = _project.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .take(2)
        .map((w) => w[0].toUpperCase())
        .join();
    return InkWell(
      onTap: showExpand ? () => setState(() => _headerCollapsed = false) : null,
      child: Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(14, 0, 10, 8),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: const BoxDecoration(
                color: Color(0xFF7C3AED),
                shape: BoxShape.circle,
              ),
              alignment: Alignment.center,
              child: Text(
                initials.isNotEmpty ? initials : 'DA',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.white),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _project.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: WebPalette.neutral900),
                  ),
                  Text(
                    '# ${_project.code} • ${_members.length} thành viên',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 11, color: WebPalette.neutral500),
                  ),
                ],
              ),
            ),
            IconButton(
              onPressed: _openMembers,
              icon: const Icon(Icons.group_outlined, size: 18, color: WebPalette.neutral600),
              tooltip: 'Thành viên',
              visualDensity: VisualDensity.compact,
            ),
            if (showExpand)
              IconButton(
                onPressed: () => setState(() => _headerCollapsed = false),
                icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 22, color: WebPalette.neutral500),
                visualDensity: VisualDensity.compact,
              ),
          ],
        ),
      ),
    );
  }

  Widget _topBar() {
    // Phải giãn hết bề ngang: không thì Stack chỉ rộng bằng thanh kéo 40px và nút bị dồn vào giữa.
    return SizedBox(
      width: double.infinity,
      height: 38,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(color: WebPalette.neutral300, borderRadius: BorderRadius.circular(2)),
          ),
          Positioned(
            right: 8,
            top: 0,
            bottom: 0,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_tab != _kChatsTab && !_headerCollapsed)
                  IconButton(
                    icon: const Icon(Icons.keyboard_arrow_up_rounded, size: 22, color: WebPalette.neutral500),
                    onPressed: () => setState(() => _headerCollapsed = true),
                    visualDensity: VisualDensity.compact,
                  ),
                IconButton(
                  icon: const Icon(Icons.more_horiz, size: 20, color: WebPalette.neutral500),
                  tooltip: 'workspace.project_menu.title'.tr(),
                  onPressed: _openMenu,
                  visualDensity: VisualDensity.compact,
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20, color: WebPalette.neutral500),
                  tooltip: 'common.close'.tr(),
                  onPressed: () => Navigator.pop(context),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  int? _tabCount(String id) {
    if (id == 'work') return _tasks.length;
    if (id == 'documents') return _documentCount;
    if (id == 'related') return _relatedCount;
    return null;
  }

  static const Map<String, IconData> _tabIcons = {
    'work': Icons.checklist_rounded,
    'calendar': Icons.calendar_month_outlined,
    'documents': Icons.folder_outlined,
    'finance': Icons.account_balance_wallet_outlined,
    'requests': Icons.description_outlined,
    'related': Icons.link_rounded,
    'activity': Icons.history_rounded,
    _kChatsTab: Icons.chat_bubble_outline_rounded,
  };

  /// Mục luôn hiện trên hàng; các mục còn lại nằm trong ô "Thêm".
  static const List<String> _kPrimaryTabs = ['work', 'documents', _kChatsTab];

  List<String> get _moreTabs => [
        for (final id in _kTabs)
          if (!_kPrimaryTabs.contains(id) &&
              (id != 'finance' || _project.finance != null) &&
              (id != 'related' || _relatedVisible))
            id,
      ];

  String _tabLabel(String id) => id == _kChatsTab
      ? 'workspace.work_tab.tab_chats_short'.tr()
      : (id == 'related' ? 'Liên quan' : 'workspace.work_tab.tab_$id'.tr());

  /// Hàng mục của dự án: Công việc, Tài liệu, Trao đổi và ô "Thêm" (mở danh sách Lịch, Tài chính, Đơn từ, Hoạt động).
  /// Đang mở một mục trong "Thêm" thì ô đó hiện tên mục ấy.
  Widget _tabsBar() {
    final more = _moreTabs;
    final inMore = more.contains(_tab);
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: WebPalette.neutral200)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(children: [
        for (final id in _kPrimaryTabs) Expanded(child: _tabChip(id)),
        if (more.isNotEmpty)
          Expanded(
            child: _tabItem(
              icon: inMore ? _tabIcons[_tab]! : Icons.more_horiz_rounded,
              label: inMore ? _tabLabel(_tab) : 'workspace.work_tab.tab_more'.tr(),
              selected: inMore,
              trailing: const Icon(Icons.arrow_drop_down_rounded, size: 16),
              onTap: _openMoreTabs,
            ),
          ),
      ]),
    );
  }

  Future<void> _openMoreTabs() async {
    final picked = await showAppModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(16))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            for (final id in _moreTabs)
              ListTile(
                leading: Icon(_tabIcons[id], color: _tab == id ? WebPalette.warning700Xb45309 : WebPalette.neutral600),
                title: Text(
                  _tabLabel(id),
                  style: TextStyle(fontWeight: _tab == id ? FontWeight.w700 : FontWeight.w500),
                ),
                trailing: _tab == id ? const Icon(Icons.check_rounded, color: WebPalette.primary600Xeab308) : null,
                onTap: () => Navigator.pop(ctx, id),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _tab = picked;
        _headerCollapsed = false;
      });
    }
  }

  Widget _tabChip(String id) {
    final count = _tabCount(id);
    return _tabItem(
      icon: _tabIcons[id]!,
      label: _tabLabel(id),
      selected: _tab == id,
      count: count,
      onTap: () => setState(() {
        _tab = id;
        _headerCollapsed = false;
      }),
    );
  }

  Widget _tabItem({
    required IconData icon,
    required String label,
    required bool selected,
    required VoidCallback onTap,
    int? count,
    Widget? trailing,
  }) {
    final color = selected ? WebPalette.neutral900 : WebPalette.neutral500;
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(top: 7, bottom: 5),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: selected ? WebPalette.primary600Xeab308 : Colors.transparent, width: 2.5),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(clipBehavior: Clip.none, children: [
              Icon(icon, size: 19, color: color),
              if (count != null && count > 0)
                Positioned(
                  top: -5,
                  right: -12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
                    decoration: BoxDecoration(color: WebPalette.info500, borderRadius: BorderRadius.circular(8)),
                    child: Text(
                      count > 99 ? '99+' : '$count',
                      style: const TextStyle(fontSize: 9, color: Colors.white, fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 2),
            Row(mainAxisSize: MainAxisSize.min, children: [
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: selected ? FontWeight.w700 : FontWeight.w500, color: color),
                ),
              ),
              ?trailing,
            ]),
          ],
        ),
      ),
    );
  }

  Widget _tabContent() {
    final access = _project.access;
    switch (_tab) {
      case 'calendar':
        return WorkspaceProjectCalendarTab(
          project: _project,
          service: widget.service,
          access: access,
          projectItems: _tasks,
          onOpenItem: _openItemById,
          initialEventId: widget.initialCalendarEventId,
        );
      case 'documents':
        return WorkspaceDocumentsView(
          projects: [_project],
          initialProjectId: _project.id,
          scopeProjectId: _project.id,
          access: access,
          onRefresh: _loadWorkItems,
          onCount: (count) {
            if (mounted && count != _documentCount) setState(() => _documentCount = count);
          },
        );
      case 'finance':
        return WorkspaceProjectFinanceTab(project: _project, service: widget.service, access: access);
      case 'requests':
        return WorkspaceProjectRequestsTab(project: _project, service: widget.service, access: access);
      case 'related':
        return WorkspaceRelatedObjectsPanel(
          key: ValueKey('related-${_project.id}'),
          projectId: _project.id,
          projectItems: _tasks,
          scrollable: true,
          onCount: (n) {
            if (mounted && n != _relatedCount) setState(() => _relatedCount = n);
          },
        );
      case 'activity':
        return WorkspaceActivityList(
          projectId: _project.id,
          service: widget.service,
          projectItems: _tasks,
          itemIds: null,
          onOpenItem: _openItemById,
          embedded: false,
          projectCreatedBy: _project.createdBy,
          projectCreatedAt: _progress?.createdAt,
        );
      case _kChatsTab:
        return WorkspaceTabChatsView(
          projectId: _project.id,
          service: widget.service,
          items: _tasks,
          members: _members,
          canWrite: !_project.isArchived,
          onOpenTaskDetail: _openItem,
          initialMessageId: widget.initialMessageId,
        );
      default:
        return ProjectWorkTab(
          project: _project,
          items: _tasks,
          tags: _tags,
          service: widget.service,
          view: _view,
          filter: _filter,
          currentUserId: _currentUserId,
          loading: _isLoadingTasks,
          loadFailed: _loadFailed,
          onViewChanged: (v) => setState(() => _view = v),
          onFilterChanged: (f) => setState(() => _filter = f),
          onOpenItem: _openItem,
          onAddRoot: _addRootItem,
          onOpenLandscape: _openLandscape,
          onRefresh: _loadWorkItems,
          onRetry: _loadAllData,
        );
    }
  }
}
