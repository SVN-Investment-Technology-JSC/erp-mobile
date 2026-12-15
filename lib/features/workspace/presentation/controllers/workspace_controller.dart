import 'dart:async';
import 'package:flutter/material.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/datasources/workspace_project_load_api.dart';
import '../../data/models/workspace_models.dart';
import '../../domain/project_involvement.dart';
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

  /// Xoá cache RAM khi đăng xuất / đổi tenant.
  static void clearCache() {
    _cachedCustomers = null;
    _cachedMyWork = null;
    _cachedProjects = null;
    _cachedProjectsArchived = null;
    _cachedTasks = null;
    _cachedAt = null;
  }

  static bool get _hasFreshCache =>
      _cachedAt != null && DateTime.now().difference(_cachedAt!) <= _cacheTtl;

  WorkspaceController({
    IWorkspaceRepository? repository,
    int initialTab = 0,
  })  : _repository = repository ?? WorkspaceRepositoryImpl(),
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
  List<ProjectItem> _projects = [];
  List<ProjectItem> get projects => _projects;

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

  String _archivedFilter = 'exclude'; // 'exclude' (Đang làm - 194 dự án) | 'only' (Lưu trữ - 486 dự án)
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
  final WorkspaceProjectLoadApi _loadApi = WorkspaceProjectLoadApi();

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
    return _projects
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
      if (uid != null && uid.isNotEmpty) _loadApi.loadViewerUnitIds(uid),
    ]);
    if (_disposed) return;
    final load = results[0];
    if (load.ok) _projectLoad = load.data as Map<String, ProjectWorkLoad>?;
    if (results.length > 1 && results[1].ok) _viewerUnits = results[1].data as Set<String>?;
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
      _cachedProjects = List.unmodifiable(pList);
      _cachedProjectsArchived = _archivedFilter;
      _cachedAt = DateTime.now();
      _safeNotify();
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
