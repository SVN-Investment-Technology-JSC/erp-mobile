import 'dart:async';
import 'package:flutter/material.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/datasources/workspace_project_load_api.dart';
import '../../data/datasources/workspace_user_settings_api.dart';
import '../../data/models/workspace_models.dart';
import '../../domain/project_involvement.dart';
import '../../domain/models/workspace_report_models.dart' show TagItem;
import '../../domain/project_tabs.dart';
import '../../../../core/utils/user_resolver.dart';
import '../../domain/repositories/i_workspace_repository.dart';
import '../../data/repositories/workspace_repository_impl.dart';

/// Controller quản lý toàn bộ State & Logic cho phân hệ Workspace
/// Tuân thủ nguyên tắc SRP, tách biệt hoàn toàn UI khỏi data fetching
class WorkspaceController extends ChangeNotifier {
  final IWorkspaceRepository _repository;

  static const Duration _cacheTtl = Duration(minutes: 3);
  static List<CustomerItem>? _cachedCustomers;
  static List<ProjectItem>? _cachedMyWork;
  static List<ProjectItem>? _cachedProjects;
  static String? _cachedProjectsArchived;
  static List<StandaloneTaskItem>? _cachedTasks;
  static DateTime? _cachedAt;
  /// Cấu hình tab Danh sách dự án của người dùng (server) và tab đang xem, giữ trong phiên.
  static ProjectTabConfig? _cachedTabConfig;
  static String? _lastProjectTabId;
  /// Bản tab đã sửa trên app mà chưa lên được máy chủ (lỗi mạng): lần đọc sau gửi lại thay vì lấy bản máy chủ đè lên.
  static bool _tabConfigPending = false;
  /// Dự án lưu trữ (chỉ tải khi mở tab cần tới) và tổng lưu trữ theo trạng thái của máy chủ (để đếm tab).
  static List<ProjectItem>? _cachedArchivedProjects;
  static Map<String, int>? _cachedArchivedTotals;

  /// Xoá cache RAM khi đăng xuất / đổi tenant.
  static void clearCache() {
    _cachedCustomers = null;
    _cachedMyWork = null;
    _cachedProjects = null;
    _cachedProjectsArchived = null;
    _cachedTasks = null;
    _cachedAt = null;
    _cachedTabConfig = null;
    _lastProjectTabId = null;
    _tabConfigPending = false;
    _cachedArchivedProjects = null;
    _cachedArchivedTotals = null;
  }

  static bool get _hasFreshCache =>
      _cachedAt != null && DateTime.now().difference(_cachedAt!) <= _cacheTtl;

  WorkspaceController({
    IWorkspaceRepository? repository,
    int initialTab = 0,
    WorkspaceProjectLoadApi? loadApi,
    WorkspaceUserSettingsApi? settingsApi,
  })  : _repository = repository ?? WorkspaceRepositoryImpl(),
        _loadApi = loadApi ?? WorkspaceProjectLoadApi(),
        _settingsApi = settingsApi ?? WorkspaceUserSettingsApi(),
        _activeTab = initialTab {
    if (_hasFreshCache) {
      if (_cachedCustomers != null) {
        _customers = List.of(_cachedCustomers!);
        for (final c in _customers) {
          _customerMap[c.id] = c.name;
        }
      }
      if (_cachedMyWork != null) _myWorkProjects = List.of(_cachedMyWork!);
      if (_cachedProjects != null && _cachedProjectsArchived == _archivedFilter) {
        _projects = List.of(_cachedProjects!);
        for (final p in _projects) {
          _projectMap[p.id] = p.name;
        }
        if (_cachedArchivedProjects != null) _archivedProjects = List.of(_cachedArchivedProjects!);
        if (_cachedArchivedTotals != null) _archivedTotals = Map.of(_cachedArchivedTotals!);
      }
      if (_cachedTasks != null) _tasks = List.of(_cachedTasks!);
      final activeHasData = (_activeTab == 0 && _myWorkProjects.isNotEmpty) ||
          (_activeTab == 1 && _tasks.isNotEmpty) ||
          (_activeTab == 2 && _projects.isNotEmpty) ||
          (_activeTab == 3 && _customers.isNotEmpty);
      if (activeHasData) _isLoading = false;
    }
  }

  int _activeTab;
  int get activeTab => _activeTab;

  bool _isLoading = true;
  bool get isLoading => _isLoading;

  // Dữ liệu hiển thị (100% dữ liệu thật từ Server)
  /// Dự án đang làm (chưa lưu trữ), tải đủ theo trang khi mở Dự án.
  List<ProjectItem> _projects = [];

  /// Dự án lưu trữ: `null` khi chưa tải. Chỉ tải khi mở tab có thể chứa dự án lưu trữ (khác "Đang làm"), không tải sẵn
  /// vài trăm dự án chỉ để đếm; số của tab chỉ theo trạng thái lấy từ tổng của máy chủ.
  List<ProjectItem>? _archivedProjects;
  bool _archivedLoading = false;
  Map<String, int> _archivedTotals = {};
  final Set<String> _archivedTotalsAsked = {};
  List<ProjectItem>? _allProjects;

  /// Mọi dự án đã tải: đang làm, kèm lưu trữ nếu đã tải.
  List<ProjectItem> get projects =>
      _archivedProjects == null ? _projects : (_allProjects ??= [..._projects, ..._archivedProjects!]);

  bool get archivedProjectsLoaded => _archivedProjects != null;

  List<ProjectItem> _myWorkProjects = [];
  List<ProjectItem> get myWorkProjects => _myWorkProjects;

  List<StandaloneTaskItem> _myWorkStandaloneTasks = [];
  List<StandaloneTaskItem> get myWorkStandaloneTasks => _myWorkStandaloneTasks;

  List<Map<String, dynamic>> _myWorkMentions = [];
  List<Map<String, dynamic>> get myWorkMentions => _myWorkMentions;

  List<Map<String, dynamic>> _myWorkExternalCards = [];
  List<Map<String, dynamic>> get myWorkExternalCards => _myWorkExternalCards;

  String? _myWorkFocus; // null | 'open' | 'overdue' | 'completed_week'
  String? get myWorkFocus => _myWorkFocus;

  bool _myWorkLoaded = false;
  bool get myWorkLoaded => _myWorkLoaded;

  bool _myWorkLoadingFocus = false;
  bool get myWorkLoadingFocus => _myWorkLoadingFocus;

  int _myWorkOpenCount = 0;
  int get myWorkOpenCount => _myWorkOpenCount;

  int _myWorkOverdueCount = 0;
  int get myWorkOverdueCount => _myWorkOverdueCount;

  int _myWorkCompletedWeekCount = 0;
  int get myWorkCompletedWeekCount => _myWorkCompletedWeekCount;

  /// Bấm vào 1 trong 3 ô số liệu đầu trang Công việc của tôi (bấm lại ô đang chọn để bỏ lọc).
  Future<void> setMyWorkFocus(String? focus) async {
    final next = (_myWorkFocus == focus) ? null : focus;
    _myWorkFocus = next;
    _myWorkLoadingFocus = true;
    _safeNotify();
    await _fetchMyWork();
    if (_disposed) return;
    _myWorkLoadingFocus = false;
    _safeNotify();
  }

  List<CustomerItem> _customers = [];
  List<CustomerItem> get customers => _customers;

  List<StandaloneTaskItem> _tasks = [];
  List<StandaloneTaskItem> get tasks => _tasks;

  final Map<String, String> _customerMap = {};
  Map<String, String> get customerMap => _customerMap;

  final Map<String, String> _projectMap = {};
  Map<String, String> get projectMap => _projectMap;

  // Bộ lọc Dự án (Đồng bộ 1:1 với Web)
  String _projectSearch = '';
  String get projectSearch => _projectSearch;

  String _projectStatusFilter = 'ALL';
  String get projectStatusFilter => _projectStatusFilter;

  /// Danh sách chính chỉ tải dự án đang làm ('exclude'); dự án lưu trữ tải riêng khi cần (xem `_archivedProjects`).
  String _archivedFilter = 'exclude';
  String get archivedFilter => _archivedFilter;

  String _projectGroupFilter = 'ALL';
  String get projectGroupFilter => _projectGroupFilter;

  String _projectSort = 'name'; // 'name' | 'code' | 'recent'
  String get projectSort => _projectSort;

  // Lọc theo vai trò của người xem (web: các tab "Bạn quản trị / thực hiện / theo dõi", "Phòng ban bạn", "Chờ bạn thực hiện").
  String _projectRoleFilter = 'any';
  String get projectRoleFilter => _projectRoleFilter;
  Map<String, ProjectWorkLoad>? _projectLoad;
  Set<String>? _viewerUnits;
  List<OrgNode> _orgNodes = const [];
  final WorkspaceProjectLoadApi _loadApi;
  final WorkspaceUserSettingsApi _settingsApi;

  // Tab Danh sách dự án theo cấu hình của người dùng trên server (tuỳ chỉnh ở web), cùng thứ tự và luật lọc với web.
  List<ProjectTab> _projectTabs = resolveProjectTabs(_cachedTabConfig);
  String _projectTabId = _lastProjectTabId ?? kDefaultProjectTabId;

  /// Mọi tab theo thứ tự của người dùng (cả tab đang tắt).
  List<ProjectTab> get projectTabs => _projectTabs;

  /// Tab đang xem; không còn (tab tự tạo vừa xoá ở web) thì về "Đang làm".
  ProjectTab get activeProjectTab =>
      _projectTabs.where((t) => t.id == _projectTabId).firstOrNull ??
      _projectTabs.where((t) => t.id == kDefaultProjectTabId).firstOrNull ??
      _projectTabs.first;

  /// Tab trên thanh: tab đang bật (ghim) theo thứ tự, kèm tab đang xem nếu nó đang tắt (như web).
  List<ProjectTab> get visibleProjectTabs {
    final activeId = activeProjectTab.id;
    return _projectTabs.where((t) => t.enabled || t.id == activeId).toList();
  }

  /// Dữ liệu về người xem để lọc / đếm theo tab.
  ProjectTabViewer get projectTabViewer => ProjectTabViewer(
        userId: viewerUserId,
        load: _projectLoad,
        unitIds: _viewerUnits,
        expandUnits: _orgNodes.isEmpty ? null : (ids) => withDescendantUnits(_orgNodes, ids),
      );

  /// Tab đang xem cần dữ liệu người xem chưa về (danh bạ, việc được giao) hoặc dự án lưu trữ chưa tải xong: chưa kết luận
  /// "không có dự án".
  bool get activeProjectTabReady =>
      projectTabReady(activeProjectTab.role, projectTabViewer) && !activeProjectTabWaitsArchived;

  /// Tab đang xem có thể chứa dự án lưu trữ mà danh sách lưu trữ chưa về.
  bool get activeProjectTabWaitsArchived => projectTabNeedsArchived(activeProjectTab) && _archivedProjects == null;

  /// Số dự án của từng tab: đủ dữ liệu thì đếm trên máy như web; chưa tải dự án lưu trữ thì tab "Đang làm" đếm trên danh
  /// sách đang làm, tab chỉ theo trạng thái cộng tổng lưu trữ của máy chủ, tab còn lại chưa có số.
  Map<String, int> projectTabCounts(List<ProjectTab> tabs) {
    if (_isLoading) return const {};
    final viewer = projectTabViewer.memoized();
    if (_archivedProjects != null) return countProjectTabs(tabs, projects, viewer);
    return countProjectTabsWithoutArchived(tabs, _projects, viewer, _archivedTotals);
  }

  /// Chỉ cho kiểm thử: đặt sẵn danh sách dự án đã tải (đang làm và, nếu có, lưu trữ).
  @visibleForTesting
  void debugSetProjects(List<ProjectItem> items, {List<ProjectItem>? archived, Map<String, int>? archivedTotals}) {
    _projects = items;
    _archivedProjects = archived;
    _allProjects = null;
    if (archivedTotals != null) _archivedTotals = Map.of(archivedTotals);
    _isLoading = false;
    notifyListeners();
  }

  void setProjectTab(String id) {
    if (_projectTabId == id) return;
    _projectTabId = id;
    _lastProjectTabId = id;
    notifyListeners();
    if (activeProjectTabWaitsArchived) unawaited(_fetchArchivedProjects());
  }

  /// Bản đang dùng có số lần sửa; kết quả đọc máy chủ về sau một lần lưu thì bỏ (bản vừa lưu mới hơn).
  int _tabRevision = 0;

  /// Đọc cấu hình tab của người dùng; server cũ (chưa có kho tuỳ chọn) hay lỗi mạng thì giữ bộ đang có (mặc định).
  /// Còn bản sửa trên app chưa lên máy chủ thì gửi lại bản đó.
  Future<void> loadProjectTabs() async {
    if (_tabConfigPending && _cachedTabConfig != null) {
      final config = _cachedTabConfig!;
      final res = await _settingsApi.saveProjectTabs(config);
      if (res.ok) _tabConfigPending = false;
      return;
    }
    final startedAt = _tabRevision;
    final result = await _settingsApi.loadProjectTabs();
    if (_disposed) return;
    if (!result.ok || startedAt != _tabRevision) {
      unawaited(_ensureArchivedTotals());
      return;
    }
    _cachedTabConfig = result.data;
    _projectTabs = resolveProjectTabs(result.data);
    _safeNotify();
    unawaited(_ensureArchivedTotals());
    if (activeProjectTabWaitsArchived && _projects.isNotEmpty) unawaited(_fetchArchivedProjects());
  }

  /// Lưu bộ tab (thêm / ghim / đổi tên / xoá / thứ tự) lên máy chủ cùng khoá với web; trên app đổi ngay. [selectId]: tab
  /// chọn làm tab đang xem (tab vừa thêm). Trả lời nhắn lỗi khi chưa lưu được lên máy chủ, null khi xong.
  Future<String?> saveProjectTabs(List<ProjectTab> tabs, {String? selectId}) async {
    final config = configFromTabs(tabs);
    _tabRevision += 1;
    _cachedTabConfig = config;
    _projectTabs = resolveProjectTabs(config);
    if (selectId != null) {
      _projectTabId = selectId;
      _lastProjectTabId = selectId;
    }
    _safeNotify();
    unawaited(_ensureArchivedTotals());
    if (activeProjectTabWaitsArchived) unawaited(_fetchArchivedProjects());
    final res = await _settingsApi.saveProjectTabs(config);
    if (res.ok) {
      _tabConfigPending = false;
      return null;
    }
    if (res.statusCode == 404) return 'Máy chủ chưa hỗ trợ lưu tab: tab chỉ giữ trong phiên này.';
    _tabConfigPending = true;
    return res.error ?? 'Chưa lưu được tab lên máy chủ. Tab vẫn giữ trên máy và sẽ gửi lại sau.';
  }

  /// Tổng dự án lưu trữ (mọi trạng thái, và theo trạng thái của tab chỉ theo trạng thái đang hiện) từ máy chủ.
  Future<void> _ensureArchivedTotals() async {
    if (_archivedProjects != null) return;
    final keys = <String>{''};
    for (final t in visibleProjectTabs) {
      if (projectTabCountableByServer(t) && t.status != 'any' && t.status != 'archived') keys.add(t.status);
    }
    final missing = keys.where(_archivedTotalsAsked.add).toList();
    if (missing.isEmpty) return;
    List<int?> totals;
    try {
      totals = await Future.wait([
        for (final k in missing) _repository.countProjects(archived: 'only', status: k.isEmpty ? null : k),
      ]);
    } catch (e) {
      debugPrint('[WorkspaceController] count archived projects error: $e');
      totals = List.filled(missing.length, null);
    }
    if (_disposed) return;
    for (var i = 0; i < missing.length; i++) {
      final v = totals[i];
      if (v != null) {
        _archivedTotals[missing[i]] = v;
      } else {
        _archivedTotalsAsked.remove(missing[i]);
      }
    }
    _cachedArchivedTotals = Map.of(_archivedTotals);
    _safeNotify();
  }

  /// Tải dự án lưu trữ (theo trang, như danh sách chính) khi mở tab cần tới.
  Future<void> _fetchArchivedProjects() async {
    if (_archivedLoading) return;
    _archivedLoading = true;
    try {
      final list = await _repository.getProjects(customerMap: _customerMap, archived: 'only');
      if (_disposed) return;
      for (final p in list) {
        _projectMap[p.id] = p.name;
      }
      _archivedProjects = list;
      _allProjects = null;
      _cachedArchivedProjects = List.unmodifiable(list);
      _safeNotify();
    } catch (e) {
      debugPrint('[WorkspaceController] load archived projects error: $e');
    } finally {
      _archivedLoading = false;
    }
  }

  /// Lựa chọn cho điều kiện "thuộc" của tab tự tạo (trạng thái, nhóm, nhãn, khách hàng, phòng ban, người), như web.
  Future<Map<String, List<ProjectTabOption>>> loadTabConditionOptions() async {
    final results = await Future.wait<Object?>([
      _repository.getProjectGroups().catchError((_) => <String>[]),
      _repository.getWorkspaceTags().catchError((_) => <TagItem>[]),
      _repository.getDirectory().catchError((_) => null),
    ]);
    final groups = (results[0] as List<String>?) ?? const <String>[];
    final tags = (results[1] as List<TagItem>?) ?? const <TagItem>[];
    final directory = results[2] as WorkspaceDirectoryResponse?;
    final types = <String>{...groups};
    for (final p in projects) {
      final t = p.projectType?.trim();
      if (t != null && t.isNotEmpty) types.add(t);
    }
    return {
      'status': [
        for (final s in const ['planning', 'active', 'on_hold', 'completed', 'cancelled'])
          ProjectTabOption(s, kProjectTabStatusLabels[s] ?? s),
      ],
      'type': [for (final t in types) ProjectTabOption(t, t)],
      'tag': [for (final t in tags) ProjectTabOption(t.id, t.name)],
      'customer': [
        for (final c in _customers) ProjectTabOption(c.id, c.code.isNotEmpty ? '${c.code} · ${c.name}' : c.name),
      ],
      'unit': [
        for (final n in _orgNodes)
          if (n.isUnit) ProjectTabOption(n.id, (n.name ?? '').isNotEmpty ? n.name! : n.id),
      ],
      'person': [for (final u in directory?.people ?? const <WorkspaceDirectoryPerson>[]) ProjectTabOption(u.userId, u.displayName)],
    };
  }

  /// Id người xem, để xét chủ nhiệm dự án.
  String? get viewerUserId => AuthProvider.instance?.userId;

  /// Dự án có thoả vai trò đang chọn không; vai phụ thuộc dữ liệu chưa tải thì không khớp (như web).
  bool matchesProjectRoleFilter(ProjectItem p) => matchesProjectRole(
        p,
        _projectRoleFilter,
        userId: viewerUserId,
        load: _projectLoad,
        unitIds: _viewerUnits,
      );

  /// Số dự án của một vai trò trong danh sách đang tải; `null` khi dữ liệu của vai đó chưa về.
  int? projectRoleCount(String role) {
    if (role == 'dept' && _viewerUnits == null) return null;
    if (role == 'pending' && _projectLoad == null) return null;
    return projects
        .where((p) => matchesProjectRole(p, role, userId: viewerUserId, load: _projectLoad, unitIds: _viewerUnits))
        .length;
  }

  void setProjectRoleFilter(String role) {
    _projectRoleFilter = kProjectRoleFilters.contains(role) ? role : 'any';
    notifyListeners();
  }

  /// Nạp số việc theo dự án và đơn vị của người xem, song song với danh sách và không chặn nó; lỗi thì giữ bản cũ.
  Future<void> _loadViewerContext() async {
    final uid = viewerUserId;
    final results = await Future.wait([
      _loadApi.loadMine(),
      if (uid != null && uid.isNotEmpty) _loadApi.loadViewerDirectory(uid),
    ]);
    if (_disposed) return;
    final load = results[0];
    if (load.ok) _projectLoad = load.data as Map<String, ProjectWorkLoad>?;
    if (results.length > 1 && results[1].ok) {
      final directory = results[1].data as ViewerDirectory?;
      _viewerUnits = directory?.unitIds;
      _orgNodes = directory?.nodes ?? const [];
    }
    _safeNotify();
  }

  // Bộ lọc Khách hàng
  String _customerSearch = '';
  String get customerSearch => _customerSearch;

  // Bộ lọc Công việc khác (Đồng bộ 1:1 với Web)
  String _taskScope = 'assigned_to_me';
  String get taskScope => _taskScope;

  /// Máy chủ báo người xem có phạm vi xem Công việc ngoài dự án theo nhánh: hiện ngăn "Trong nhánh" (chỉ xem).
  bool _taskBranchAvailable = false;
  bool get taskBranchAvailable => _taskBranchAvailable;

  String _taskStatusFilter = 'open'; // Mặc định Web là 'Đang mở'
  String get taskStatusFilter => _taskStatusFilter;

  String _taskSearch = '';
  String get taskSearch => _taskSearch;

  String _taskSort = 'recent'; // 'recent' | 'dueDate' | 'priority' | 'title'
  String get taskSort => _taskSort;

  void setTaskSort(String sort) {
    _taskSort = sort;
    notifyListeners();
  }

  void setTab(int tabIndex) {
    if (_activeTab != tabIndex) {
      _activeTab = tabIndex;
      notifyListeners();
      reloadTab();
    }
  }

  void setArchivedFilter(String filter) {
    if (_archivedFilter != filter) {
      _archivedFilter = filter;
      _projectSearch = '';
      _projectStatusFilter = 'ALL';
      _projectGroupFilter = 'ALL';
      _projectRoleFilter = 'any';
      notifyListeners();
      reloadTab();
    }
  }

  void setProjectGroupFilter(String group) {
    _projectGroupFilter = group;
    notifyListeners();
  }

  void setProjectSort(String sort) {
    _projectSort = sort;
    notifyListeners();
  }

  void setProjectSearch(String query) {
    _projectSearch = query;
    notifyListeners();
  }

  void setProjectStatusFilter(String status) {
    _projectStatusFilter = status;
    notifyListeners();
  }

  void setCustomerSearch(String query) {
    _customerSearch = query;
    notifyListeners();
  }

  void setTaskScope(String scope) {
    _taskScope = scope;
    notifyListeners();
    reloadTab();
  }

  void setTaskStatusFilter(String status) {
    _taskStatusFilter = status;
    notifyListeners();
  }

  void setTaskSearch(String query) {
    _taskSearch = query;
    notifyListeners();
  }

  bool _disposed = false;

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }

  void _safeNotify() {
    if (!_disposed) notifyListeners();
  }

  Future<void> _fetchCustomers({String? query}) async {
    try {
      final custList = await _repository.getCustomers(query: query);
      if (_disposed) return;
      if (query == null || query.isEmpty) {
        _customerMap.clear();
        for (final c in custList) {
          _customerMap[c.id] = c.name;
        }
        _cachedCustomers = List.unmodifiable(custList);
        _cachedAt = DateTime.now();
      }
      _customers = custList;
      _safeNotify();
    } catch (e) {
      debugPrint('[WorkspaceController] load customers error: $e');
    }
  }

  Future<void> _fetchMyWork() async {
    try {
      final requestedFocus = _myWorkFocus;
      final myWork = await _repository.getMyWork(customerMap: _customerMap, focus: requestedFocus);
      if (_disposed || requestedFocus != _myWorkFocus) return;
      final myWorkList = myWork['projects'] as List<ProjectItem>?;
      if (myWorkList != null) {
        _myWorkProjects = myWorkList;
        if (requestedFocus == null) {
          _cachedMyWork = List.unmodifiable(myWorkList);
        }
      }
      final standalone = myWork['standaloneTasks'] as List<StandaloneTaskItem>?;
      if (standalone != null) {
        _myWorkStandaloneTasks = standalone;
        if (_tasks.isEmpty && requestedFocus == null) {
          _tasks = standalone;
        }
      }
      final mentions = myWork['mentions'] as List<Map<String, dynamic>>?;
      if (mentions != null) {
        _myWorkMentions = mentions;
      }
      final externalCards = myWork['externalCards'] as List<Map<String, dynamic>>?;
      if (externalCards != null) {
        _myWorkExternalCards = externalCards;
      }
      _myWorkOpenCount = (myWork['openTasks'] as int?) ?? 0;
      _myWorkOverdueCount = (myWork['overdueTasks'] as int?) ?? 0;
      _myWorkCompletedWeekCount = (myWork['completedThisWeek'] as int?) ?? 0;
      _myWorkLoaded = true;
      _cachedAt = DateTime.now();
      _safeNotify();
    } catch (e) {
      debugPrint('[WorkspaceController] load my-work error: $e');
    }
  }

  Future<void> _fetchProjects() async {
    unawaited(_loadViewerContext());
    unawaited(loadProjectTabs());
    try {
      final pList = await _repository.getProjects(
        customerMap: _customerMap,
        archived: _archivedFilter,
      );
      if (_disposed) return;
      for (final p in pList) {
        _projectMap[p.id] = p.name;
      }
      _projects = pList;
      _allProjects = null;
      _cachedProjects = List.unmodifiable(pList);
      _cachedProjectsArchived = _archivedFilter;
      _cachedAt = DateTime.now();
      _safeNotify();
      // Tải lại: số lưu trữ hỏi lại; danh sách lưu trữ đã có (hoặc tab đang xem cần) thì tải lại luôn.
      _archivedTotalsAsked.clear();
      unawaited(_ensureArchivedTotals());
      if (_archivedProjects != null || activeProjectTabWaitsArchived) unawaited(_fetchArchivedProjects());
    } catch (e) {
      debugPrint('[WorkspaceController] load projects catalog error: $e');
    }
  }

  Future<void> _fetchStandaloneTasks() async {
    try {
      final res = await _repository.getStandaloneTaskList(scope: _taskScope);
      if (_disposed) return;
      final sTasks = res.items;
      _taskBranchAvailable = res.branchAvailable;
      // Mất phạm vi nhánh khi đang đứng ở ngăn "Trong nhánh": về "Giao cho tôi".
      if (!_taskBranchAvailable && _taskScope == 'branch') {
        _taskScope = 'assigned_to_me';
        return _fetchStandaloneTasks();
      }
      _tasks = sTasks;
      _cachedTasks = List.unmodifiable(sTasks);
      _cachedAt = DateTime.now();
      _safeNotify();
    } catch (e) {
      debugPrint('[WorkspaceController] load tasks error: $e');
    }
  }

  bool get _activeTabHasData => switch (_activeTab) {
        0 => _myWorkProjects.isNotEmpty,
        1 => _tasks.isNotEmpty,
        2 => _projects.isNotEmpty,
        3 => _customers.isNotEmpty,
        _ => true,
      };

  Future<void> loadAllData() async {
    if (!_activeTabHasData) {
      _isLoading = true;
      _safeNotify();
    }

    // 1. Chạy song song tên người dùng + đúng API của tab đang mở (bỏ hoàn toàn chuỗi 5 bước tuần tự!)
    final activeFuture = switch (_activeTab) {
      0 => _fetchMyWork(),
      1 => _fetchStandaloneTasks(),
      2 => _fetchProjects(),
      3 => _fetchCustomers(query: _customerSearch.isEmpty ? null : _customerSearch),
      _ => Future<void>.value(),
    };
    await Future.wait([
      if (!UserResolver.hasLoaded) UserResolver.ensureLoaded().catchError((_) {}),
      activeFuture,
    ]);

    _isLoading = false;
    _safeNotify();

    // 2. Các tab còn lại chạy ngầm song song, xong tab nào cập nhật tab đó
    Future.wait([
      if (_activeTab != 3) _fetchCustomers(),
      if (_activeTab != 0) _fetchMyWork(),
      if (_activeTab != 2) _fetchProjects(),
      if (_activeTab != 1) _fetchStandaloneTasks(),
    ]).ignore();
  }

  Future<void> reloadTab() async {
    if (!_activeTabHasData) {
      _isLoading = true;
      _safeNotify();
    }

    if (!UserResolver.hasLoaded) {
      await UserResolver.ensureLoaded().catchError((_) {});
    }

    if (_activeTab == 0) {
      await _fetchMyWork();
    } else if (_activeTab == 1) {
      await _fetchStandaloneTasks();
    } else if (_activeTab == 2) {
      await _fetchProjects();
    } else if (_activeTab == 3) {
      await _fetchCustomers(query: _customerSearch);
    }

    _isLoading = false;
    _safeNotify();
  }
}
