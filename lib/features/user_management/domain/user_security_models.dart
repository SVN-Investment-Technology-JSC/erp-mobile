// Mô hình bảo mật & phân quyền một người dùng (web `users/[id]`, `authorization/permission-grants-model.ts`,
// `history-model.ts`; hợp đồng contracts-identity).

import '../../auth/data/models/platform_models.dart';

String? _str(dynamic v) {
  final s = v?.toString();
  return s == null || s.isEmpty ? null : s;
}

/// `GET tenant-users/:id/login-lock` — người dùng nhập sai mật khẩu quá nhiều lần thì bị chặn tạm thời.
class LoginLockStatus {
  final bool enabled;
  final bool blocked;
  final int failures;
  final int maxFailures;
  final int retryAfterSeconds;
  final DateTime? lastFailureAt;

  const LoginLockStatus({
    required this.enabled,
    required this.blocked,
    required this.failures,
    required this.maxFailures,
    required this.retryAfterSeconds,
    this.lastFailureAt,
  });

  factory LoginLockStatus.fromJson(Map<String, dynamic> j) => LoginLockStatus(
        enabled: j['enabled'] != false,
        blocked: j['blocked'] == true,
        failures: (j['failures'] as num?)?.toInt() ?? 0,
        maxFailures: (j['maxFailures'] as num?)?.toInt() ?? 0,
        retryAfterSeconds: (j['retryAfterSeconds'] as num?)?.toInt() ?? 0,
        lastFailureAt: DateTime.tryParse(j['lastFailureAt']?.toString() ?? '')?.toLocal(),
      );
}

/// Web `lockRemainingLabel`: "còn ~N phút" (làm tròn lên); dưới 1 phút ghi "dưới 1 phút".
String lockRemainingLabel(int retryAfterSeconds) {
  if (retryAfterSeconds <= 60) return 'dưới 1 phút';
  return 'khoảng ${(retryAfterSeconds / 60).ceil()} phút';
}

/// Một action trong danh mục phân quyền (`GET tenant-permission-actions`).
class PermissionActionDef {
  final String key;
  final String label;
  final String group;
  const PermissionActionDef(this.key, this.label, this.group);

  factory PermissionActionDef.fromJson(Map<String, dynamic> j) =>
      PermissionActionDef(j['key']?.toString() ?? '', j['label']?.toString() ?? '', j['group']?.toString() ?? '');
}

/// Danh mục cấp được: bỏ `tenant.manage` và ký tự đại diện (web `GRANTABLE_ACTIONS`).
List<PermissionActionDef> grantableActions(Iterable<PermissionActionDef> all) =>
    all.where((a) => a.key.isNotEmpty && a.key != 'tenant.manage' && !a.key.contains('*')).toList();

class UserGrantInfo {
  final String actionKey;
  final String? grantedBy;
  final DateTime? grantedAt;
  const UserGrantInfo(this.actionKey, this.grantedBy, this.grantedAt);
}

/// `GET tenant-users/:id/permission-grants`.
class UserGrants {
  final List<String> actionKeys;
  final List<UserGrantInfo> grants;
  const UserGrants(this.actionKeys, this.grants);

  factory UserGrants.fromJson(Map<String, dynamic> j) => UserGrants(
        [for (final k in (j['actionKeys'] as List? ?? const [])) k.toString()],
        [
          for (final g in (j['grants'] as List? ?? const []))
            if (g is Map)
              UserGrantInfo(
                g['actionKey']?.toString() ?? '',
                _str(g['grantedBy']),
                DateTime.tryParse(g['grantedAt']?.toString() ?? '')?.toLocal(),
              ),
        ],
      );
}

/// Khác biệt giữa tập đã lưu và tập đang chọn (web `diffGrants`).
class GrantDiff {
  final List<String> added;
  final List<String> removed;
  const GrantDiff(this.added, this.removed);
  bool get changed => added.isNotEmpty || removed.isNotEmpty;
}

GrantDiff diffGrants(Iterable<String> saved, Iterable<String> draft) {
  final savedSet = saved.toSet();
  final draftSet = draft.toSet();
  return GrantDiff(
    draftSet.where((k) => !savedSet.contains(k)).toList(),
    savedSet.where((k) => !draftSet.contains(k)).toList(),
  );
}

Set<String> toggleGrant(Set<String> draft, String key) {
  final next = {...draft};
  if (!next.remove(key)) next.add(key);
  return next;
}

/// Mọi action thô mà vai trò nắm: trực tiếp trên vai trò hoặc qua các permission của vai trò (web `roleHeldKeys`).
Set<String> roleHeldKeys(TenantRole role, List<TenantPermission> permissions) {
  final ids = role.permissionIds.toSet();
  return {
    ...role.actionKeys,
    for (final p in permissions)
      if (ids.contains(p.id)) ...p.actionKeys,
  };
}

/// Vai trò hệ thống không liệt kê trong mục "Theo vai trò" (toàn quyền, không có action riêng).
const _skippedRoleKeys = {'tenant-admin'};

class RoleActionSection {
  final TenantRole role;
  final List<String> actionKeys;
  const RoleActionSection(this.role, this.actionKeys);
}

/// Mọi vai trò có action trong danh mục cấp được, theo thứ tự danh mục (web `buildRoleSections`).
List<RoleActionSection> buildRoleSections(
  List<TenantRole> roles,
  List<TenantPermission> permissions,
  List<PermissionActionDef> catalog,
) {
  final out = <RoleActionSection>[];
  for (final role in roles) {
    if (_skippedRoleKeys.contains(role.key)) continue;
    final held = roleHeldKeys(role, permissions);
    final keys = [for (final a in catalog) if (held.contains(a.key)) a.key];
    if (keys.isNotEmpty) out.add(RoleActionSection(role, keys));
  }
  return out;
}

/// Action trong danh mục mà không vai trò nào có, nhóm theo `group` (web `buildUnassignedGroups`).
Map<String, List<PermissionActionDef>> buildUnassignedGroups(
  List<TenantRole> roles,
  List<TenantPermission> permissions,
  List<PermissionActionDef> catalog,
) {
  final inRole = <String>{for (final r in roles) ...roleHeldKeys(r, permissions)};
  final groups = <String, List<PermissionActionDef>>{};
  for (final a in catalog) {
    if (inRole.contains(a.key)) continue;
    groups.putIfAbsent(a.group, () => []).add(a);
  }
  return groups;
}

/// Tên vai trò (của các vai trò đang chọn) đã nắm action này; rỗng nếu không vai trò nào có (web `actionLock`).
List<String> rolesHoldingAction(String key, List<TenantRole> selectedRoles, List<TenantPermission> permissions) => [
      for (final r in selectedRoles)
        if (roleHeldKeys(r, permissions).contains(key)) r.name,
    ];

// ---------------------------------------------------------------- Lịch sử quyền

/// Một dòng nhật ký đổi vai trò hoặc quyền bổ sung (`GET tenant-users/:id/authorization-history`).
class AuthAuditEntry {
  final String id;
  final String operation;
  final String? actorName;
  final DateTime? createdAt;
  final dynamic before;
  final dynamic after;
  const AuthAuditEntry({
    required this.id,
    required this.operation,
    required this.actorName,
    required this.createdAt,
    required this.before,
    required this.after,
  });

  factory AuthAuditEntry.fromJson(Map<String, dynamic> j) => AuthAuditEntry(
        id: j['id']?.toString() ?? '',
        operation: j['operation']?.toString() ?? '',
        actorName: _str(j['actorName']),
        createdAt: DateTime.tryParse(j['createdAt']?.toString() ?? '')?.toLocal(),
        before: j['before'],
        after: j['after'],
      );
}

class HistoryChange {
  final bool added;
  final String text;
  const HistoryChange(this.added, this.text);
}

class HistoryItem {
  final String id;
  final String title;
  final String actorName;
  final DateTime? createdAt;
  final List<HistoryChange> changes;
  const HistoryItem(this.id, this.title, this.actorName, this.createdAt, this.changes);
}

const deletedRoleLabel = 'Vai trò đã xóa';
const deletedActorLabel = 'Người dùng đã bị xóa';

List<String> _readList(dynamic state, String key) {
  if (state is! Map) return const [];
  final v = state[key];
  return v is List ? {for (final e in v) if (e is String) e}.toList() : const [];
}

({List<String> added, List<String> removed}) diffLists(List<String> before, List<String> after) {
  final b = before.toSet();
  final a = after.toSet();
  return (added: after.where((x) => !b.contains(x)).toList(), removed: before.where((x) => !a.contains(x)).toList());
}

/// Web `describeEntry`. [roleNames] tra tên vai trò theo id, [actionLabel] tra nhãn action theo khoá.
HistoryItem describeAuditEntry(
  AuthAuditEntry e,
  Map<String, String> roleNames,
  String Function(String key) actionLabel,
) {
  final actor = e.actorName ?? deletedActorLabel;
  List<HistoryChange> changes(({List<String> added, List<String> removed}) d, String noun, String Function(String) label) => [
        for (final id in d.added) HistoryChange(true, 'Thêm $noun ${label(id)}'),
        for (final id in d.removed) HistoryChange(false, 'Gỡ $noun ${label(id)}'),
      ];
  if (e.operation == 'user.roles.replace') {
    final d = diffLists(_readList(e.before, 'roleIds'), _readList(e.after, 'roleIds'));
    return HistoryItem(e.id, 'Thay đổi vai trò', actor, e.createdAt, changes(d, 'vai trò', (id) => roleNames[id] ?? deletedRoleLabel));
  }
  if (e.operation == 'user.permissions.replace') {
    final d = diffLists(_readList(e.before, 'actionKeys'), _readList(e.after, 'actionKeys'));
    return HistoryItem(e.id, 'Thay đổi quyền bổ sung', actor, e.createdAt, changes(d, 'quyền bổ sung', actionLabel));
  }
  return HistoryItem(e.id, 'Thay đổi phân quyền', actor, e.createdAt, const []);
}

/// Dòng thời gian: mới nhất trước.
List<HistoryItem> buildHistoryItems(
  List<AuthAuditEntry> entries,
  Map<String, String> roleNames,
  String Function(String key) actionLabel,
) {
  final items = [for (final e in entries) describeAuditEntry(e, roleNames, actionLabel)];
  items.sort((x, y) => (y.createdAt?.millisecondsSinceEpoch ?? 0).compareTo(x.createdAt?.millisecondsSinceEpoch ?? 0));
  return items;
}
