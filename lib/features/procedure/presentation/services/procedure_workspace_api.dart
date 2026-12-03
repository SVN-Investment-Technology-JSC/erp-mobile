import 'package:dio/dio.dart';
import '../../data/models/procedure_models.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../../core/services/module_business_service.dart';

/// Dịch vụ tải dữ liệu Workspace & Danh bạ cho Form Tạo Đơn / Yêu cầu Mới (Quy trình).
/// Đồng bộ 1:1 với Web `workspace-api.ts` & `submitter-options.ts`.
class ProcedureWorkspaceApi {
  static const Set<String> _writerRoles = {'owner', 'manager', 'member'};
  static const Set<String> _assignerRoles = {'owner', 'manager'};
  static const Set<String> _closedStatuses = {'completed', 'cancelled'};

  /// Dự án mà người dùng tham gia và còn quyền tạo việc (Web `loadRelatedProjects`).
  static Future<List<ProcedureRelatedProject>> loadRelatedProjects(Dio dio) async {
    final endpoints = [
      '/api/workspace/v1/projects',
      '/workspace/v1/projects',
    ];
    final rows = <Map<String, dynamic>>[];

    for (int page = 1; page <= 20; page++) {
      bool ok = false;
      for (final ep in endpoints) {
        try {
          final res = await dio.get(ep, queryParameters: {'page': page, 'pageSize': 60});
          if (res.statusCode == 200 && res.data != null) {
            final data = res.data is Map ? res.data : null;
            final items = (data?['items'] as List?)
                    ?.whereType<Map>()
                    .map((e) => Map<String, dynamic>.from(e))
                    .toList() ??
                [];
            rows.addAll(items);
            final total = (data?['total'] as num?)?.toInt() ?? 0;
            if (items.isEmpty || rows.length >= total) {
              ok = true;
              break;
            }
            ok = true;
            break;
          }
        } catch (_) {}
      }
      if (!ok) break;
    }

    final result = <ProcedureRelatedProject>[];
    for (final row in rows) {
      final myRole = (row['myRole'] ?? '').toString();
      final myPerms = (row['myPermissions'] as List?)?.map((e) => e.toString()).toSet() ?? {};
      final status = (row['status'] ?? '').toString();
      if (_closedStatuses.contains(status)) continue;

      bool canWrite;
      if (myPerms.isEmpty) {
        canWrite = _writerRoles.contains(myRole);
      } else {
        canWrite = myPerms.contains('project.update_all') || myPerms.contains('project.update_related');
      }
      if (!canWrite) continue;

      final canAssignOthers = myPerms.isNotEmpty
          ? myPerms.contains('project.update_all')
          : _assignerRoles.contains(myRole);
      final canManageMembers = myPerms.isNotEmpty
          ? myPerms.contains('project.manage_members')
          : _assignerRoles.contains(myRole);

      result.add(ProcedureRelatedProject(
        id: (row['id'] ?? '').toString(),
        code: (row['code'] ?? '').toString(),
        name: (row['name'] ?? '').toString(),
        canAssignOthers: canAssignOthers,
        canManageMembers: canManageMembers,
      ));
    }
    result.sort((a, b) => a.code.compareTo(b.code));
    return result;
  }

  /// Danh sách công việc của dự án cho ô "Công việc cha" (Web `loadProjectWorkItems`).
  static Future<List<ProcedureProjectWorkItemOption>> loadProjectWorkItems(
    Dio dio,
    String projectId,
  ) async {
    final endpoints = [
      '/api/workspace/v1/projects/$projectId/work-items',
      '/workspace/v1/projects/$projectId/work-items',
    ];
    for (final ep in endpoints) {
      try {
        final res = await dio.get(ep);
        if (res.statusCode == 200 && res.data != null) {
          final data = res.data is Map ? res.data : null;
          final items = (data?['items'] as List?)?.whereType<Map>().toList() ?? [];
          return items
              .where((item) => !_closedStatuses.contains((item['status'] ?? '').toString()))
              .map((item) => ProcedureProjectWorkItemOption(
                    id: (item['id'] ?? '').toString(),
                    code: (item['code'] ?? '').toString(),
                    title: (item['title'] ?? '').toString(),
                    depth: (item['depth'] as num?)?.toInt() ?? 0,
                  ))
              .toList();
        }
      } catch (_) {}
    }
    return [];
  }

  /// Thành viên dự án kèm tên hiển thị cho ô "Người phụ trách" (Web `loadProjectPeople`).
  static Future<List<ProcedureProjectPerson>> loadProjectPeople(
    Dio dio,
    String projectId,
  ) async {
    List<String> memberUserIds = [];
    for (final ep in [
      '/api/workspace/v1/projects/$projectId/members',
      '/workspace/v1/projects/$projectId/members',
    ]) {
      try {
        final res = await dio.get(ep);
        if (res.statusCode == 200 && res.data != null) {
          final data = res.data is Map ? res.data : null;
          final items = (data?['items'] as List?)?.whereType<Map>().toList() ?? [];
          memberUserIds = items.map((m) => (m['userId'] ?? '').toString()).where((id) => id.isNotEmpty).toList();
          if (memberUserIds.isNotEmpty) break;
        }
      } catch (_) {}
    }

    final dirMap = <String, String>{};
    for (final ep in ['/api/workspace/v1/directory', '/workspace/v1/directory']) {
      try {
        final res = await dio.get(ep);
        if (res.statusCode == 200 && res.data != null) {
          final data = res.data is Map ? res.data : null;
          final people = (data?['people'] as List?)?.whereType<Map>().toList() ?? [];
          for (final p in people) {
            final uid = (p['userId'] ?? '').toString();
            final name = (p['displayName'] ?? '').toString();
            if (uid.isNotEmpty && name.isNotEmpty) {
              dirMap[uid] = name;
            }
          }
          break;
        }
      } catch (_) {}
    }

    return memberUserIds.map((uid) {
      return ProcedureProjectPerson(
        userId: uid,
        displayName: dirMap[uid] ?? uid,
      );
    }).toList();
  }

  /// Danh sách người submit từ sơ đồ tổ chức hoặc danh bạ (Web `submitterOptionsOf`).
  static Future<List<ProcedureSubmitterOption>> loadSubmitters({
    required ModuleBusinessService service,
    String? actorId,
    String? actorName,
  }) async {
    final curId = actorId ?? AuthProvider.instance?.userId ?? '';
    final curName = actorName ?? AuthProvider.instance?.fullName ?? curId;

    final byUser = <String, _SubmitterAcc>{};
    final org = await service.getProcedureOrganizationContext();
    if (org != null) {
      final units = (org['units'] as List?)?.whereType<Map>().toList() ?? [];
      final unitMap = {for (final u in units) u['id']?.toString(): u['name']?.toString()};

      final members = (org['members'] as List?)?.whereType<Map>().toList() ?? [];
      for (final m in members) {
        final uid = (m['userId'] ?? '').toString();
        if (uid.isEmpty) continue;
        final entry = byUser.putIfAbsent(
          uid,
          () => _SubmitterAcc(userId: uid, name: (m['displayName'] ?? uid).toString()),
        );
        final pos = m['positionName']?.toString();
        if (pos != null && pos.isNotEmpty) entry.positions.add(pos);
        final uName = unitMap[m['unitId']?.toString()];
        if (uName != null && uName.isNotEmpty) entry.units.add(uName);
      }
    }

    // Nếu org rỗng, thử fallback lấy từ directory của workspace
    if (byUser.isEmpty) {
      for (final ep in ['/api/workspace/v1/directory', '/workspace/v1/directory']) {
        try {
          final res = await service.dio.get(ep);
          if (res.statusCode == 200 && res.data != null) {
            final data = res.data is Map ? res.data : null;
            final people = (data?['people'] as List?)?.whereType<Map>().toList() ?? [];
            for (final p in people) {
              final uid = (p['userId'] ?? '').toString();
              final name = (p['displayName'] ?? uid).toString();
              if (uid.isNotEmpty) {
                byUser.putIfAbsent(uid, () => _SubmitterAcc(userId: uid, name: name));
              }
            }
            if (byUser.isNotEmpty) break;
          }
        } catch (_) {}
      }
    }

    final submitters = byUser.values.map((e) {
      final parts = [...e.positions, ...e.units];
      return ProcedureSubmitterOption(
        userId: e.userId,
        name: e.name,
        hint: parts.isNotEmpty ? parts.join(' · ') : null,
      );
    }).toList();

    submitters.sort((a, b) => a.name.compareTo(b.name));

    // Đưa người đăng nhập lên đầu danh sách kèm "(tôi)"
    final selfIdx = submitters.indexWhere((s) => s.userId == curId);
    if (selfIdx >= 0) {
      final self = submitters.removeAt(selfIdx);
      submitters.insert(
        0,
        ProcedureSubmitterOption(
          userId: self.userId,
          name: '${self.name} (tôi)',
          hint: self.hint,
        ),
      );
    } else if (curId.isNotEmpty) {
      submitters.insert(
        0,
        ProcedureSubmitterOption(
          userId: curId,
          name: '$curName (tôi)',
        ),
      );
    }

    return submitters;
  }
}

class _SubmitterAcc {
  final String userId;
  final String name;
  final Set<String> positions = {};
  final Set<String> units = {};

  _SubmitterAcc({required this.userId, required this.name});
}
