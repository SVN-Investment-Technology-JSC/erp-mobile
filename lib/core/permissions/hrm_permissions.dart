import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../features/auth/presentation/providers/auth_provider.dart';
import '../network/api_client_helper.dart';

/// Page -> actions, ported 1:1 from the web (`hrmPagePermissions` in hrm-permissions.tsx).
/// Holding ANY of the actions shows the page.
const List<String> hrmAttendanceMonitorPermissions = [
  'hrm.attendance.read',
  'hrm.timesheet.read',
  'hrm.request.approve',
];

/// Tabs of the pages that group several functions (web `HRM_HUBS`).
const Map<String, Map<String, List<String>>> hrmHubTabs = {
  '/my-work': {
    'timesheet': ['hrm.self.read'],
    'leave': ['hrm.self.leave'],
  },
  '/profile': {
    'profile': ['hrm.self.read'],
    'payslips': ['hrm.self.payslip'],
  },
  '/employees': {
    'employees': ['hrm.employee.read'],
    'decisions': ['hrm.appointment.read', 'hrm.appointment.read.unit'],
  },
  '/leave': {
    'balances': ['hrm.leave.read'],
    'comp-off': ['hrm.comp_off.view'],
    'adjustments': ['hrm.leave.read', 'hrm.comp_off.view'],
  },
  '/timekeeping': {
    'timesheets': ['hrm.timesheet.read'],
    'data': ['hrm.attendance.read'],
  },
  '/payroll': {
    'runs': ['hrm.payroll.read'],
    'advances': ['hrm.advance.read'],
  },
  '/fleet': {
    'schedule': ['hrm.fleet.read'],
    'vehicles': ['hrm.fleet.manage'],
    'drivers': ['hrm.fleet.manage'],
  },
  '/settings': {
    'leave': ['hrm.leave.manage'],
    'overtime-comp': ['hrm.policy.view', 'hrm.policy.manage'],
    'time': ['hrm.time.configure'],
    'schedules': ['hrm.schedule.read'],
    'shifts': ['hrm.shift.read', 'hrm.shift.manage'],
    'standard-work': ['hrm.time.configure'],
    'auto-attendance': ['hrm.time.configure'],
    'payroll': ['hrm.payroll.configure', 'hrm.salary.read', 'hrm.salary.manage'],
    'request-reasons': ['hrm.leave.manage'],
    'request-quota': ['hrm.leave.manage'],
    'request-time-rules': ['hrm.leave.manage'],
    'request-proxy': ['hrm.request.proxy.configure'],
    'approval': ['hrm.automation.manage'],
    'operations': ['hrm.automation.manage', 'hrm.integration.manage', 'hrm.audit.read'],
    'permissions': ['hrm.manage'],
  },
};

List<String> _hubPagePermissions(String path) =>
    {for (final perms in hrmHubTabs[path]!.values) ...perms}.toList();

final Map<String, List<String>> hrmPagePermissions = {
  '/': ['hrm.self.read', 'hrm.dashboard.read'],
  '/attendance-monitor': hrmAttendanceMonitorPermissions,
  '/approvals': [
    'hrm.request.approve',
    'hrm.request.approve.all',
    'hrm.request.read',
    'hrm.request.manage',
    'hrm.advance.read',
  ],
  '/my-work': _hubPagePermissions('/my-work'),
  '/requests': ['hrm.self.read'],
  '/profile': _hubPagePermissions('/profile'),
  '/employees': _hubPagePermissions('/employees'),
  '/secondments': ['hrm.secondment.manage'],
  '/leave': _hubPagePermissions('/leave'),
  '/timekeeping': _hubPagePermissions('/timekeeping'),
  '/payroll': _hubPagePermissions('/payroll'),
  '/fleet': _hubPagePermissions('/fleet'),
  '/settings': _hubPagePermissions('/settings'),
};

/// Phạm vi xem theo nhánh (web `BRANCH_VIEW_ACTIONS`): người có phạm vi được thấy màn hình, tab và danh sách như người
/// có quyền xem tương ứng, còn máy chủ tự giới hạn đúng nhánh. Chỉ dùng để hiện màn/tab XEM, không dùng cho nút thao tác.
const Map<String, List<String>> hrmBranchViewActions = {
  'hrm.request': ['hrm.request.read'],
  'hrm.attendance': ['hrm.timesheet.read'],
  'hrm.employee': ['hrm.employee.read'],
  // Tab Quyết định nhân sự (máy chủ lọc đúng nhánh, che lương/thưởng/phạt). Hợp đồng (`hrm.contract`) nằm trong hồ sơ
  // nhân viên, không mở thêm màn; khoá lạ (`procedure.instance`, `workspace.task`...) bị bỏ qua.
  'hrm.decision': ['hrm.appointment.read.unit'],
};

/// Quyền dùng để hiện màn hình (web `viewActionsOf`): quyền thật cộng quyền xem suy từ phạm vi nhánh.
Set<String> hrmViewActionsOf(Iterable<String> actions, Iterable<String> dataScopes) => {
      ...actions,
      for (final area in dataScopes) ...?hrmBranchViewActions[area],
    };

/// Mobile config-center keys -> tab id of the web `/settings` page.
const Map<String, String> hrmConfigKeyToSettingsTab = {
  'LEAVE': 'leave',
  'POLICY': 'time',
  'HOLIDAYS': 'time',
  'GPS': 'time',
  'DEVICES': 'time',
  'AUTO': 'auto-attendance',
  'SHIFTS_ASSIGN': 'schedules',
  'SHIFTS': 'shifts',
  'STANDARD': 'standard-work',
  'REQUEST_TYPES': 'request-reasons',
  'APPROVAL_FLOWS': 'approval',
  'PAYROLL_CFG': 'payroll',
  'OPERATIONS': 'operations',
  'PERMISSIONS': 'permissions',
};

/// The HRM actions of the signed-in user, from GET /hrm/v1/capabilities (same source as the web).
class HrmCapabilities extends ChangeNotifier {
  HrmCapabilities._() {
    initFromCache();
  }
  static final HrmCapabilities instance = HrmCapabilities._();
  static const String _scopesKey = 'cached_hrm_data_scopes';

  late final Dio _dio = () {
    final dio = Dio(BaseOptions(
      baseUrl: AuthProvider.authBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 15),
    ));
    ApiClientHelper.configureDio(dio);
    return dio;
  }();

  Set<String> _actions = {};
  Set<String> _dataScopes = {};
  Set<String> _viewActions = {};
  String? _userId;
  bool _loaded = false;
  bool _loading = false;

  bool get loaded => _loaded;
  bool get loading => _loading;
  Set<String> get actions => _actions;

  /// Phạm vi xem theo nhánh (`data.dataScopes`): `hrm.employee`, `hrm.contract`, `hrm.decision`, `hrm.request`,
  /// `hrm.attendance`… Giữ dạng tập hợp nên thứ tự máy chủ trả về không quan trọng.
  Set<String> get dataScopes => _dataScopes;
  bool get hasDataScopes => _dataScopes.isNotEmpty;

  /// Quyền dùng để hiện màn/tab xem: quyền thật cộng quyền xem suy từ [dataScopes].
  Set<String> get viewActions => _viewActions;

  void _setActions(Iterable<String> actions, [Iterable<String>? dataScopes]) {
    _actions = actions.toSet();
    if (dataScopes != null) _dataScopes = dataScopes.toSet();
    _viewActions = hrmViewActionsOf(_actions, _dataScopes);
  }
  String? get userId => _userId;

  Future<void> initFromCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final cached = prefs.getStringList('cached_hrm_actions');
      if (cached != null && cached.isNotEmpty && _actions.isEmpty) {
        _setActions(cached, prefs.getStringList(_scopesKey) ?? const []);
        _loaded = true;
        notifyListeners();
      }
    } catch (_) {}
  }

  Future<void> load({bool force = false}) async {
    if (_loading || (_loaded && !force)) return;
    _loading = true;
    try {
      final res = await _dio.get(
        '/hrm/v1/capabilities',
        queryParameters: force ? const {'fresh': '1'} : null,
      );
      final data = res.data is Map ? (res.data['data'] ?? res.data) : null;
      if (data is Map && data['userId'] != null) {
        final uid = data['userId'].toString().trim();
        if (uid.isNotEmpty) _userId = uid;
      }
      final list = data is Map ? data['actions'] : null;
      if (list is List) {
        final scopes = data is Map && data['dataScopes'] is List ? data['dataScopes'] as List : const [];
        _setActions(list.map((e) => e.toString()), scopes.map((e) => e.toString()));
        try {
          final prefs = await SharedPreferences.getInstance();
          await prefs.setStringList('cached_hrm_actions', _actions.toList());
          await prefs.setStringList(_scopesKey, _dataScopes.toList());
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('[HrmCapabilities] load error: $e');
      // On network failure or temporary 401, preserve existing actions instead of clearing
      if (_actions.isEmpty) {
        try {
          final prefs = await SharedPreferences.getInstance();
          final cached = prefs.getStringList('cached_hrm_actions');
          if (cached != null && cached.isNotEmpty) {
            _setActions(cached, prefs.getStringList(_scopesKey) ?? const []);
          }
        } catch (_) {}
      }
    }
    _loaded = true;
    _loading = false;
    notifyListeners();
  }

  @visibleForTesting
  void debugSetActions(Iterable<String> actions, {Iterable<String> dataScopes = const []}) {
    _setActions(actions, dataScopes);
    _loaded = true;
  }

  void clear() {
    _setActions(const [], const []);
    _userId = null;
    _loaded = false;
    SharedPreferences.getInstance().then((prefs) {
      prefs.remove('cached_hrm_actions');
      prefs.remove(_scopesKey);
    });
    notifyListeners();
  }

  /// Quyền thật: dùng cho nút thao tác (duyệt, sửa, xoá, xuất).
  bool can(String action) => _actions.contains(action);
  bool any(Iterable<String> actions) => actions.any(_actions.contains);
  bool canAny(Iterable<String> actions) => any(actions);

  /// Quyền xem (web `anyView`): tính cả phạm vi xem theo nhánh. Chỉ dùng để hiện màn/tab/danh sách xem.
  bool canView(String action) => _viewActions.contains(action);
  bool anyView(Iterable<String> actions) => actions.any(_viewActions.contains);

  /// Whether the web menu item for [path] (e.g. '/payroll') is visible (web: menu dùng `anyView`).
  bool pageAllowed(String path) {
    final perms = hrmPagePermissions[path];
    return perms == null || anyView(perms);
  }

  /// Whether tab [tabId] of the hub page [path] is visible (web `HrmTabHub` dùng `anyView`).
  bool tabAllowed(String path, String tabId) {
    final perms = hrmHubTabs[path]?[tabId];
    return perms == null || anyView(perms);
  }

  /// Hiện ô lọc "Đơn vị" trên danh sách nhiều người: có quyền xem rộng [wideActions] hoặc có phạm vi xem theo nhánh.
  bool showsUnitFilter(Iterable<String> wideActions) => hasDataScopes || any(wideActions);

  /// Punching in/out needs hrm.self.read and hrm.self.attendance.
  bool get canPunch => can('hrm.self.read') && can('hrm.self.attendance');
}

