import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/data/models/platform_models.dart';
import '../../../auth/data/services/platform_service.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../role_permission/presentation/widgets/dialogs/assign_role_modal.dart';
import '../../data/user_security_service.dart';
import '../../domain/user_security_models.dart';
import '../widgets/user_grants_sheet.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Chi tiết một người dùng (web `users/[id]`): Tổng quan (tài khoản, chặn đăng nhập, đặt lại mật khẩu),
/// Vai trò và quyền (vai trò, quyền bổ sung ngoài vai trò), Lịch sử quyền. Tab vai trò và lịch sử chỉ dành cho quản trị tenant;
/// mở khoá đăng nhập và đặt lại mật khẩu cần quyền sửa người dùng — máy chủ vẫn kiểm tra lại từng thao tác.
class UserSecurityScreen extends StatefulWidget {
  final TenantUser user;
  const UserSecurityScreen({super.key, required this.user});

  @override
  State<UserSecurityScreen> createState() => _UserSecurityScreenState();
}

class _UserSecurityScreenState extends State<UserSecurityScreen> with SingleTickerProviderStateMixin {
  final _svc = UserSecurityService.instance;
  final _platform = PlatformService();
  late final TabController _tab;
  late final bool _isAdmin;

  // Tổng quan
  LoginLockStatus? _lock;
  String? _lockError;
  bool _unlocking = false;
  final _password = TextEditingController();
  bool _savingPassword = false;
  bool _showPassword = false;

  // Vai trò và quyền
  List<TenantRole> _roles = const [];
  List<TenantPermission> _permissions = const [];
  List<PermissionActionDef> _catalog = const [];
  List<String> _grantKeys = const [];
  Map<String, String> _userNames = const {};
  bool _accessLoading = true;
  String? _accessError;

  // Lịch sử
  List<HistoryItem>? _history;
  String? _historyError;

  TenantUser get _u => widget.user;

  @override
  void initState() {
    super.initState();
    final auth = context.read<AuthProvider>();
    _isAdmin = auth.isTenantAdmin || auth.canManageTenant;
    _tab = TabController(length: _isAdmin ? 3 : 1, vsync: this);
    _tab.addListener(() {
      if (!_tab.indexIsChanging && _tab.index == 2 && _history == null && _historyError == null) _loadHistory();
    });
    if (auth.canUpdateUser) _loadLock();
    if (_isAdmin) _loadAccess();
  }

  @override
  void dispose() {
    _tab.dispose();
    _password.dispose();
    super.dispose();
  }

  void _toast(String m, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(m), backgroundColor: error ? WebPalette.danger500 : null, behavior: SnackBarBehavior.floating));
  }

  // ------------------------------------------------------------------ Tổng quan

  Future<void> _loadLock() async {
    try {
      final s = await _svc.loginLock(_u.id);
      if (!mounted) return;
      setState(() {
        _lock = s;
        _lockError = null;
      });
    } catch (e) {
      if (mounted) setState(() => _lockError = e.toString());
    }
  }

  Future<void> _unlock() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('users.sec.unlock_title'.tr()),
        content: Text('users.sec.unlock_body'.tr(args: {'name': _u.fullName})),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('common.cancel'.tr())),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text('users.sec.unlock_action'.tr())),
        ],
      ),
    );
    if (ok != true || _unlocking) return;
    setState(() => _unlocking = true);
    try {
      await _svc.unlockLogin(_u.id);
      _toast('users.sec.unlocked'.tr(args: {'name': _u.fullName}));
      await _loadLock();
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _unlocking = false);
    }
  }

  bool get _passwordValid => _password.text.length >= 6 && _password.text.length <= 128;

  Future<void> _resetPassword() async {
    if (!_passwordValid || _savingPassword) return;
    setState(() => _savingPassword = true);
    try {
      await _svc.resetPassword(_u.id, _password.text);
      _password.clear();
      _toast('users.sec.password_reset_done'.tr());
    } catch (e) {
      _toast(e.toString(), error: true);
    } finally {
      if (mounted) setState(() => _savingPassword = false);
    }
  }

  // ------------------------------------------------------------------ Vai trò và quyền

  Future<void> _loadAccess() async {
    setState(() {
      _accessLoading = true;
      _accessError = null;
    });
    try {
      final results = await Future.wait<Object>([
        _platform.getTenantRoles(),
        _platform.getTenantPermissions(),
        _svc.actionCatalog().catchError((Object _) => <PermissionActionDef>[]),
        _svc.grants(_u.id),
        _platform.getTenantUsers(),
      ]);
      if (!mounted) return;
      setState(() {
        _roles = results[0] as List<TenantRole>;
        _permissions = results[1] as List<TenantPermission>;
        _catalog = results[2] as List<PermissionActionDef>;
        _grantKeys = (results[3] as UserGrants).actionKeys;
        _userNames = {for (final x in results[4] as List<TenantUser>) x.id: x.fullName};
        _accessLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _accessError = e.toString();
        _accessLoading = false;
      });
    }
  }

  List<TenantRole> get _userRoles => _roles.where((r) => r.userIds.contains(_u.id)).toList();

  String _actionLabel(String key) {
    final found = _catalog.where((a) => a.key == key).firstOrNull;
    return found?.label ?? key;
  }

  Future<void> _assignRoles() async {
    await AssignRoleModal.show(
      context: context,
      user: _u,
      platformService: _platform,
      onSaved: () {
        _history = null;
        _loadAccess();
      },
    );
  }

  Future<void> _editGrants() async {
    if (_catalog.isEmpty) {
      _toast('users.sec.catalog_missing'.tr(), error: true);
      return;
    }
    final saved = await UserGrantsSheet.show(
      context,
      UserGrantsSheet(
        userId: _u.id,
        userName: _u.fullName,
        roles: _roles,
        permissions: _permissions,
        selectedRoles: _userRoles,
        catalog: _catalog,
        userNameById: _userNames,
      ),
    );
    if (saved == true) {
      _history = null;
      await _loadAccess();
    }
  }

  // ------------------------------------------------------------------ Lịch sử

  Future<void> _loadHistory() async {
    setState(() {
      _history = null;
      _historyError = null;
    });
    try {
      final entries = await _svc.history(_u.id);
      if (!mounted) return;
      setState(() => _history = buildHistoryItems(entries, {for (final r in _roles) r.id: r.name}, _actionLabel));
    } catch (e) {
      if (mounted) setState(() => _historyError = e.toString());
    }
  }

  String _dt(DateTime? d) {
    if (d == null) return '—';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}/${d.year} ${two(d.hour)}:${two(d.minute)}';
  }

  // ------------------------------------------------------------------ Giao diện

  Widget _card({required String title, required List<Widget> children, Color? border}) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14), border: Border.all(color: border ?? WebPalette.neutral200)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: WebPalette.neutral900)),
          const SizedBox(height: 10),
          ...children,
        ]),
      );

  Widget _kv(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 118, child: Text(k, style: const TextStyle(fontSize: 13, color: WebPalette.neutral500))),
          Expanded(child: SelectableText(v, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600))),
        ]),
      );

  Widget _lockCard() {
    final s = _lock;
    if (_lockError != null) {
      return _card(title: 'users.sec.login_title'.tr(), children: [Text(_lockError!, style: const TextStyle(color: WebPalette.danger600Xb91c1c))]);
    }
    if (s == null) return const SizedBox.shrink();
    if (!s.blocked) {
      return _card(title: 'users.sec.login_title'.tr(), children: [
        Row(children: [
          const Icon(LucideIcons.lockOpen, size: 18, color: WebPalette.neutral500),
          const SizedBox(width: 8),
          Expanded(child: Text('users.sec.login_clear'.tr(), style: const TextStyle(fontSize: 13))),
        ]),
        const SizedBox(height: 8),
        OutlinedButton(onPressed: _unlocking ? null : _unlock, child: Text('users.sec.unlock_anyway'.tr())),
      ]);
    }
    final lastTime = s.lastFailureAt == null ? '' : ', ${'users.sec.last_failure'.tr(args: {'time': _dt(s.lastFailureAt)})}';
    return _card(title: 'users.sec.login_title'.tr(), border: WebPalette.danger100Xfecaca, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(LucideIcons.shield, size: 18, color: WebPalette.danger600Xb91c1c),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            '${'users.sec.blocked'.tr()} ${'users.sec.blocked_detail'.tr(args: {'n': s.failures, 'remain': lockRemainingLabel(s.retryAfterSeconds)})}$lastTime',
            style: const TextStyle(fontSize: 13, color: WebPalette.danger700X991b1b),
          ),
        ),
      ]),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: _unlocking ? null : _unlock,
        style: FilledButton.styleFrom(backgroundColor: WebPalette.danger500, foregroundColor: Colors.white),
        icon: const Icon(LucideIcons.lockOpen, size: 18),
        label: Text('users.sec.unlock_action'.tr()),
      ),
    ]);
  }

  Widget _overviewTab(AuthProvider auth) {
    final admin = _u.systemRole == 'tenant-admin';
    return ListView(padding: const EdgeInsets.all(14), children: [
      _card(title: 'users.sec.account_title'.tr(), children: [
        _kv('users.sec.full_name'.tr(), _u.fullName),
        _kv('users.sec.email'.tr(), _u.email),
        if ((_u.username ?? '').isNotEmpty) _kv('users.sec.username'.tr(), _u.username!),
        _kv('users.sec.status'.tr(), _u.isActive ? 'users.status_active'.tr() : 'users.status_disabled'.tr()),
        _kv('users.sec.account_type'.tr(), admin ? 'users.sec.type_admin'.tr() : 'users.sec.type_user'.tr()),
        _kv('users.sec.user_id'.tr(), _u.id),
        _kv('users.sec.created'.tr(), _dt(DateTime.tryParse(_u.createdAt)?.toLocal())),
        _kv('users.sec.updated'.tr(), _dt(DateTime.tryParse(_u.updatedAt)?.toLocal())),
      ]),
      if (auth.canUpdateUser) _lockCard(),
      if (auth.canUpdateUser)
        _card(title: 'users.sec.password_title'.tr(), children: [
          TextField(
            controller: _password,
            obscureText: !_showPassword,
            autocorrect: false,
            enableSuggestions: false,
            maxLength: 128,
            enabled: !_savingPassword,
            decoration: InputDecoration(
              labelText: 'users.sec.password_new'.tr(),
              helperText: 'users.sec.password_hint'.tr(),
              border: const OutlineInputBorder(),
              isDense: true,
              suffixIcon: IconButton(icon: Icon(_showPassword ? LucideIcons.eyeOff : LucideIcons.eye, size: 20), onPressed: () => setState(() => _showPassword = !_showPassword)),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 6),
          FilledButton(onPressed: _passwordValid && !_savingPassword ? _resetPassword : null, child: Text('users.sec.password_reset'.tr())),
        ])
      else
        Padding(padding: const EdgeInsets.all(8), child: Text('users.sec.no_edit_permission'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500))),
    ]);
  }

  Widget _accessTab() {
    if (_accessLoading) return const Center(child: CircularProgressIndicator());
    if (_accessError != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_accessError!, textAlign: TextAlign.center, style: const TextStyle(color: WebPalette.danger600Xb91c1c)), TextButton(onPressed: _loadAccess, child: Text('common.retry'.tr()))])));
    }
    final roles = _userRoles;
    return RefreshIndicator(
      onRefresh: _loadAccess,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        _card(title: 'users.sec.roles_title'.tr(), children: [
          if (roles.isEmpty)
            Text('users.sec.roles_none'.tr(), style: const TextStyle(color: WebPalette.neutral500))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final r in roles)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: WebPalette.neutral100Xeff6ff, borderRadius: BorderRadius.circular(20)),
                  child: Text(r.name, style: const TextStyle(fontSize: 12.5, color: WebPalette.info600X1d4ed8, fontWeight: FontWeight.w700)),
                ),
            ]),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _assignRoles, icon: const Icon(LucideIcons.shield, size: 18), label: Text('users.sec.roles_edit'.tr())),
        ]),
        _card(title: 'users.sec.grants_card'.tr(), children: [
          Text('users.sec.grants_card_hint'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
          const SizedBox(height: 8),
          if (_grantKeys.isEmpty)
            Text('users.sec.grants_none'.tr(), style: const TextStyle(color: WebPalette.neutral500))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final k in _grantKeys)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: WebPalette.warning100Xffedd5, borderRadius: BorderRadius.circular(20)),
                  child: Text(_actionLabel(k), style: const TextStyle(fontSize: 12, color: WebPalette.warning700X9a3412, fontWeight: FontWeight.w700)),
                ),
            ]),
          const SizedBox(height: 10),
          OutlinedButton.icon(onPressed: _editGrants, icon: const Icon(LucideIcons.shieldPlus, size: 18), label: Text('users.sec.grants_edit'.tr())),
        ]),
      ]),
    );
  }

  Widget _historyTab() {
    if (_historyError != null) {
      return Center(child: Padding(padding: const EdgeInsets.all(20), child: Column(mainAxisSize: MainAxisSize.min, children: [Text(_historyError!, style: const TextStyle(color: WebPalette.danger600Xb91c1c)), TextButton(onPressed: _loadHistory, child: Text('common.retry'.tr()))])));
    }
    final items = _history;
    if (items == null) return const Center(child: CircularProgressIndicator());
    if (items.isEmpty) return Center(child: Text('users.sec.history_empty'.tr(), style: const TextStyle(color: WebPalette.neutral500)));
    return RefreshIndicator(
      onRefresh: _loadHistory,
      child: ListView(padding: const EdgeInsets.all(14), children: [
        for (final it in items)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(12), border: Border.all(color: WebPalette.neutral200)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(it.title, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${it.actorName} · ${_dt(it.createdAt)}', style: const TextStyle(fontSize: 12, color: WebPalette.neutral500)),
              const SizedBox(height: 6),
              if (it.changes.isEmpty) Text('users.sec.history_no_change'.tr(), style: const TextStyle(fontSize: 12.5, color: WebPalette.neutral500)),
              for (final c in it.changes)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 2),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(c.added ? LucideIcons.circlePlus : LucideIcons.circleMinus, size: 16, color: c.added ? WebPalette.success700X047857 : WebPalette.danger600Xb91c1c),
                    const SizedBox(width: 6),
                    Expanded(child: Text(c.text, style: const TextStyle(fontSize: 13))),
                  ]),
                ),
            ]),
          ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    return Scaffold(
      backgroundColor: WebPalette.neutral50,
      appBar: AppBar(
        backgroundColor: WebPalette.neutral900,
        foregroundColor: Colors.white,
        elevation: 0,
        title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_u.fullName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
          Text(_u.email, style: const TextStyle(fontSize: 11, color: WebPalette.neutral400), overflow: TextOverflow.ellipsis),
        ]),
        bottom: _isAdmin
            ? TabBar(
                controller: _tab,
                labelColor: Colors.white,
                unselectedLabelColor: WebPalette.neutral400,
                indicatorColor: WebPalette.primary500Xfbbf24,
                tabs: [
                  Tab(text: 'users.sec.tab_overview'.tr()),
                  Tab(text: 'users.sec.tab_access'.tr()),
                  Tab(text: 'users.sec.tab_history'.tr()),
                ],
              )
            : null,
      ),
      body: _isAdmin
          ? TabBarView(controller: _tab, children: [_overviewTab(auth), _accessTab(), _historyTab()])
          : _overviewTab(auth),
    );
  }
}
