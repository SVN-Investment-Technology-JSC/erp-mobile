import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/data/models/platform_models.dart';
import 'package:power_quality_analysis/features/user_management/domain/user_security_models.dart';

TenantRole _role(String id, String key, {List<String> actions = const [], List<String> perms = const []}) =>
    TenantRole(id: id, name: 'Vai $id', key: key, actionKeys: actions, permissionIds: perms);

void main() {
  test('lockRemainingLabel làm tròn lên theo phút', () {
    expect(lockRemainingLabel(30), 'dưới 1 phút');
    expect(lockRemainingLabel(60), 'dưới 1 phút');
    expect(lockRemainingLabel(61), 'khoảng 2 phút');
    expect(lockRemainingLabel(900), 'khoảng 15 phút');
  });

  test('LoginLockStatus.fromJson', () {
    final s = LoginLockStatus.fromJson({'enabled': true, 'blocked': true, 'failures': 5, 'maxFailures': 5, 'retryAfterSeconds': 120, 'lastFailureAt': '2026-12-05T01:00:00Z'});
    expect(s.blocked, isTrue);
    expect(s.failures, 5);
    expect(s.lastFailureAt, isNotNull);
  });

  test('diffGrants và toggleGrant', () {
    final d = diffGrants(['a', 'b'], {'b', 'c'});
    expect(d.added, ['c']);
    expect(d.removed, ['a']);
    expect(d.changed, isTrue);
    expect(diffGrants(['a'], ['a']).changed, isFalse);
    expect(toggleGrant({'a'}, 'a'), isEmpty);
    expect(toggleGrant({'a'}, 'b'), {'a', 'b'});
  });

  test('grantableActions bỏ tenant.manage và ký tự đại diện', () {
    final r = grantableActions(const [PermissionActionDef('tenant.manage', 'x', 'g'), PermissionActionDef('a.*', 'x', 'g'), PermissionActionDef('crm.read', 'x', 'g')]);
    expect(r.map((e) => e.key), ['crm.read']);
  });

  test('buildRoleSections và buildUnassignedGroups', () {
    const catalog = [PermissionActionDef('crm.read', 'Xem CRM', 'CRM'), PermissionActionDef('inventory.read', 'Xem kho', 'Kho'), PermissionActionDef('finance.read', 'Xem TC', 'TC')];
    final perms = [TenantPermission(id: 'p1', name: 'P', actionKeys: ['inventory.read'])];
    final roles = [_role('r1', 'sales', actions: ['crm.read']), _role('r2', 'stock', perms: ['p1']), _role('r0', 'tenant-admin', actions: ['crm.read'])];
    final sections = buildRoleSections(roles, perms, catalog);
    expect(sections.map((s) => s.role.id), ['r1', 'r2']);
    expect(sections.last.actionKeys, ['inventory.read']);
    final un = buildUnassignedGroups(roles, perms, catalog);
    expect(un.keys, ['TC']);
    expect(rolesHoldingAction('inventory.read', [roles[1]], perms), ['Vai r2']);
  });

  test('buildHistoryItems mô tả đổi vai trò và quyền bổ sung, mới nhất trước', () {
    final items = buildHistoryItems(
      [
        AuthAuditEntry.fromJson({'id': '1', 'operation': 'user.roles.replace', 'actorName': 'Admin', 'createdAt': '2026-12-01T00:00:00Z', 'before': {'roleIds': ['r1']}, 'after': {'roleIds': ['r2']}}),
        AuthAuditEntry.fromJson({'id': '2', 'operation': 'user.permissions.replace', 'actorName': null, 'createdAt': '2026-12-02T00:00:00Z', 'before': {'actionKeys': []}, 'after': {'actionKeys': ['crm.read']}}),
      ],
      {'r1': 'Kế toán'},
      (k) => k == 'crm.read' ? 'Xem CRM' : k,
    );
    expect(items.first.id, '2');
    expect(items.first.actorName, deletedActorLabel);
    expect(items.first.changes.single.text, 'Thêm quyền bổ sung Xem CRM');
    expect(items.last.changes.map((c) => c.text), ['Thêm vai trò $deletedRoleLabel', 'Gỡ vai trò Kế toán']);
  });
}
