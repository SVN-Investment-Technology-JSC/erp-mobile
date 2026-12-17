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

  /// Dự án mà người dùng tham gia và tạo được việc, KHÔNG xét trạng thái dự án (web `loadRelatedProjects`:
  /// dự án đã lưu trữ thì `project-options` không trả, Workspace cũng từ chối). Không nhớ kết quả: form
  /// tạo đơn và hộp đổi dự án gọi lại mỗi lần mở để dự án vừa đổi trạng thái bên Workspace hiện đúng ngay.
  static Future<List<ProcedureRelatedProject>> loadRelatedProjects(Dio dio) async {
    var rows = await _fetchProjectOptions(dio);
    rows ??= await _fetchProjectPages(dio);
    return relatedProjectsFromRows(rows);
  }

  /// Lọc và dựng danh sách dự án từ các dòng `project-options` / `projects` (tách ra để kiểm thử).
  static List<ProcedureRelatedProject> relatedProjectsFromRows(List<Map<String, dynamic>> rows) {
    final result = <ProcedureRelatedProject>[];
    for (final row in rows) {
      final myRole = (row['myRole'] ?? '').toString();
      if (myRole.isEmpty) continue;
      final perms = row['myPermissions'];
      final myPerms = perms is List ? perms.map((e) => e.toString()).toSet() : null;

      final canWrite = myPerms == null
          ? _writerRoles.contains(myRole)
          : myPerms.contains('project.update_all') || myPerms.contains('project.update_related');
      if (!canWrite) continue;

      final canAssignOthers = myPerms != null ? myPerms.contains('project.update_all') : _assignerRoles.contains(myRole);
      final canManageMembers = myPerms != null ? myPerms.contains('project.manage_members') : _assignerRoles.contains(myRole);
      final status = (row['status'] ?? '').toString();
      // Ô "Dự án liên quan" chỉ chào mời dự án ĐANG THỰC HIỆN (như web).
      if (status != 'active') continue;

      result.add(ProcedureRelatedProject(
        id: (row['id'] ?? '').toString(),
        code: (row['code'] ?? '').toString(),
        name: (row['name'] ?? '').toString(),
        status: status.isEmpty ? null : status,
        canAssignOthers: canAssignOthers,
        canManageMembers: canManageMembers,
      ));
    }
    result.sort((a, b) => a.code.compareTo(b.code));
    return result;
  }

  /// Một lượt `project-options` (mã, tên, vai, quyền; không thống kê). Null khi máy chủ chưa có đường này.
  static Future<List<Map<String, dynamic>>?> _fetchProjectOptions(Dio dio) async {
    for (final ep in const ['/api/workspace/v1/project-options', '/workspace/v1/project-options']) {
      try {
        final res = await dio.get(ep);
        if (res.statusCode == 200 && res.data is Map) {
          final items = (res.data['items'] as List?) ?? const [];
          return items.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        }
      } catch (_) {}
    }
    return null;
  }

  /// Đường cũ khi Workspace chưa có `project-options`: lật từng trang danh sách dự án. Lỗi thì rỗng.
  static Future<List<Map<String, dynamic>>> _fetchProjectPages(Dio dio) async {
    final rows = <Map<String, dynamic>>[];
    for (var page = 1; page <= 20; page++) {
      var ok = false;
      for (final ep in const ['/api/workspace/v1/projects', '/workspace/v1/projects']) {
        try {
          final res = await dio.get(ep, queryParameters: {'page': page, 'pageSize': 60});
          if (res.statusCode == 200 && res.data is Map) {
            final items = ((res.data['items'] as List?) ?? const [])
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList();
            rows.addAll(items);
            final total = (res.data['total'] as num?)?.toInt() ?? 0;
            ok = true;
            if (items.isEmpty || rows.length >= total) return rows;
            break;
          }
        } catch (_) {}
      }
      if (!ok) break;
    }
    return rows;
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
