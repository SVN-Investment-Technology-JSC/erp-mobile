import '../../../workspace/data/datasources/workspace_chat_inbox_api.dart';
import 'work_chat_thread_backend.dart';

/// Đọc một bản ghi Workspace theo id; null là không có / không có quyền (403, 404, lỗi mạng).
typedef WorkChatRecordLoader = Future<Map<String, dynamic>?> Function(String id);

/// Kênh trao đổi mở được từ một id trong đường dẫn / thông báo (`#chat/work/<id>`).
class ResolvedWorkChat {
  final WorkChatChannel channel;
  final String title;
  final String subtitle;

  const ResolvedWorkChat({required this.channel, required this.title, this.subtitle = ''});
}

/// Kênh trao đổi của một dòng hộp thư (web `WorkThreadView`: tên gợi nhớ là tiêu đề, công việc thật xuống dòng phụ).
ResolvedWorkChat workChatOfInboxItem(WorkspaceChatInboxItem item) {
  final hasAlias = (item.alias ?? '').trim().isNotEmpty;
  final projectLine = [item.projectCode, item.projectName].where((e) => e.isNotEmpty).join(' · ');
  final workLine = item.workItemCode.isNotEmpty ? '${item.workItemCode} · ${item.workItemTitle}' : item.workItemTitle;
  return ResolvedWorkChat(
    channel: WorkChatChannel(
      entityType: item.isProject ? 'project' : 'work_item',
      entityId: item.workItemId,
      projectId: item.isProject ? item.workItemId : item.projectId,
      code: item.isProject ? '' : item.workItemCode,
      title: item.isProject ? item.displayTitle : item.workItemTitle,
      projectLabel: projectLine,
    ),
    title: item.displayTitle,
    subtitle: hasAlias && !item.isProject ? '$workLine · $projectLine' : projectLine,
  );
}

/// Tra loại kênh của một id như web (`work-inbox.find` + `WorkThreadView`): trước hết trong MỌI kênh hộp thư đã tải (không chỉ
/// trang đầu); không có thì hỏi máy chủ id đó là công việc (`GET /work-items/:id`), không phải thì thử là dự án
/// (`GET /projects/:id`) — id dự án và id công việc không bao giờ trùng nhau. Kênh chung của dự án luôn là `project`,
/// không bao giờ bị coi là `work_item`. Trả null khi không tra được cả hai.
Future<ResolvedWorkChat?> resolveWorkChatChannel(
  String id, {
  required List<WorkspaceChatInboxItem> known,
  required WorkChatRecordLoader loadWorkItem,
  required WorkChatRecordLoader loadProject,
}) async {
  final key = id.trim().toLowerCase();
  if (key.isEmpty) return null;
  for (final item in known) {
    if (item.workItemId.toLowerCase() == key) return workChatOfInboxItem(item);
  }

  final work = await loadWorkItem(id);
  if (work != null && _idOf(work).toLowerCase() == key) {
    final code = _str(work, 'code');
    final title = _str(work, 'title').isNotEmpty ? _str(work, 'title') : _str(work, 'name');
    final projectId = _str(work, 'projectId');
    final projectLine = [_str(work, 'projectCode'), _str(work, 'projectName')].where((e) => e.isNotEmpty).join(' · ');
    final shown = title.isNotEmpty ? title : 'Trao đổi công việc';
    return ResolvedWorkChat(
      channel: WorkChatChannel(
        entityType: 'work_item',
        entityId: id,
        projectId: projectId,
        code: code,
        title: shown,
        projectLabel: projectLine,
      ),
      title: code.isNotEmpty ? '$code · $shown' : shown,
      subtitle: projectLine,
    );
  }

  final project = await loadProject(id);
  if (project != null && _idOf(project).toLowerCase() == key) {
    final code = _str(project, 'code');
    final name = _str(project, 'name');
    final projectLine = [code, name].where((e) => e.isNotEmpty).join(' · ');
    final title = name.isNotEmpty ? 'Trao đổi chung · $name' : 'Trao đổi chung';
    return ResolvedWorkChat(
      channel: WorkChatChannel(
        entityType: 'project',
        entityId: id,
        projectId: id,
        title: title,
        projectLabel: projectLine,
      ),
      title: title,
      subtitle: projectLine,
    );
  }
  return null;
}

/// Bản ghi có thể bọc trong `data` / `item` / `project`.
Map<String, dynamic> unwrapWorkspaceRecord(dynamic raw) {
  if (raw is! Map) return const {};
  for (final k in const ['data', 'item', 'project', 'workItem']) {
    final inner = raw[k];
    if (inner is Map && inner['id'] != null) return Map<String, dynamic>.from(inner);
  }
  return Map<String, dynamic>.from(raw);
}

String _idOf(Map<String, dynamic> m) => _str(m, 'id');

String _str(Map<String, dynamic> m, String key) => (m[key]?.toString() ?? '').trim();
