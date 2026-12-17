import '../../../workspace/data/datasources/workspace_chat_inbox_api.dart';

/// Gom hộp thư chat công việc theo DỰ ÁN (cùng logic với web): một dòng cho mỗi dự án, các kênh
/// "Trao đổi chung" và chat từng công việc con nằm TRONG dự án. Toàn bộ là hàm thuần để test.

/// Số chưa đọc của một kênh: số tin chưa đọc, hoặc 1 nếu người dùng tự đánh dấu "chưa đọc".
int workChatUnreadOf(WorkspaceChatInboxItem item) => item.unread > 0 ? item.unread : (item.markedUnread ? 1 : 0);

/// Một dự án trong hộp thư: các kênh của nó (đã sắp xếp để hiển thị bên trong dự án).
class WorkChatProjectGroup {
  const WorkChatProjectGroup({
    required this.projectId,
    required this.projectCode,
    required this.projectName,
    required this.channels,
    required this.latest,
    required this.unread,
    required this.unreadMentions,
    required this.allUnreadMuted,
    required this.hasPinned,
  });

  final String projectId;
  final String projectCode;
  final String projectName;

  /// "Trao đổi chung" của dự án trước, rồi kênh ghim, rồi theo tin mới nhất.
  final List<WorkspaceChatInboxItem> channels;

  /// Kênh có tin mới nhất (dùng cho xem trước ở dòng dự án).
  final WorkspaceChatInboxItem latest;

  /// Tổng chưa đọc của mọi kênh trong dự án.
  final int unread;
  final int unreadMentions;

  /// Mọi kênh đang chưa đọc đều bị tắt tiếng: huy hiệu dự án hiện màu xám thay vì đỏ.
  final bool allUnreadMuted;
  final bool hasPinned;

  bool get hasUnread => unread > 0;

  /// Dựng từ nhóm do máy chủ trả (`chat-inbox/groups`): tổng chưa đọc lấy từ máy chủ (cùng luật chấm đỏ với web).
  static WorkChatProjectGroup? fromServer(WorkspaceChatInboxGroup g) {
    final channels = <WorkspaceChatInboxItem>[if (g.general != null) g.general!, ...g.items];
    if (channels.isEmpty) return null;
    final latest = channels.where((c) => c.workItemId == g.lastChannelId && (g.lastChannelKind.isEmpty || c.kind == g.lastChannelKind)).firstOrNull ??
        channels.reduce((a, b) => _timeKey(b).compareTo(_timeKey(a)) > 0 ? b : a);
    return WorkChatProjectGroup(
      projectId: g.projectId,
      projectCode: g.projectCode,
      projectName: g.projectName,
      channels: channels,
      latest: latest,
      unread: g.unread,
      unreadMentions: g.unreadMentions,
      allUnreadMuted: g.muted,
      hasPinned: g.pinnedAt != null && g.pinnedAt!.isNotEmpty,
    );
  }

  /// Số kênh công việc con (không tính "Trao đổi chung").
  int get workItemCount => channels.where((c) => !c.isProject).length;

  String get title => projectName.isNotEmpty ? projectName : (projectCode.isNotEmpty ? projectCode : 'Dự án');
}

/// Mốc tin cuối đã phân tích (so sánh theo thời điểm thật, không so chuỗi vì múi giờ/độ chính xác có thể khác nhau); không đọc được → xuống cuối.
DateTime _timeKey(WorkspaceChatInboxItem item) => DateTime.tryParse(item.lastMessageAt.trim())?.toUtc() ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

int _byLatest(WorkspaceChatInboxItem a, WorkspaceChatInboxItem b) => _timeKey(b).compareTo(_timeKey(a));

/// Gom các kênh theo dự án. Dự án có kênh ghim đứng đầu, còn lại theo tin mới nhất (mới trên cùng).
List<WorkChatProjectGroup> groupWorkChatByProject(Iterable<WorkspaceChatInboxItem> items) {
  final byProject = <String, List<WorkspaceChatInboxItem>>{};
  for (final item in items) {
    final key = item.projectId.isNotEmpty ? item.projectId : (item.projectCode.isNotEmpty ? item.projectCode : item.workItemId);
    byProject.putIfAbsent(key, () => []).add(item);
  }
  final groups = <WorkChatProjectGroup>[];
  byProject.forEach((key, list) {
    final sorted = [...list]
      ..sort((a, b) {
        if (a.isProject != b.isProject) return a.isProject ? -1 : 1;
        if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
        return _byLatest(a, b);
      });
    final latest = ([...list]..sort(_byLatest)).first;
    final withUnread = list.where((c) => workChatUnreadOf(c) > 0).toList();
    final first = sorted.firstWhere((c) => c.projectName.isNotEmpty, orElse: () => sorted.first);
    groups.add(
      WorkChatProjectGroup(
        projectId: first.projectId.isNotEmpty ? first.projectId : key,
        projectCode: first.projectCode,
        projectName: first.projectName,
        channels: sorted,
        latest: latest,
        unread: withUnread.fold(0, (sum, c) => sum + workChatUnreadOf(c)),
        unreadMentions: list.fold(0, (sum, c) => sum + c.unreadMentions),
        allUnreadMuted: withUnread.isNotEmpty && withUnread.every((c) => c.muted),
        hasPinned: list.any((c) => c.isPinned),
      ),
    );
  });
  groups.sort((a, b) {
    if (a.hasPinned != b.hasPinned) return a.hasPinned ? -1 : 1;
    return _byLatest(a.latest, b.latest);
  });
  return groups;
}

/// Tiêu đề kênh BÊN TRONG dự án: tên gợi nhớ nếu có; "Trao đổi chung" cho kênh dự án; "CV005 · Báo giá" cho công việc.
String workChatChannelTitle(WorkspaceChatInboxItem item) {
  final alias = (item.alias ?? '').trim();
  if (alias.isNotEmpty) return alias;
  if (item.isProject) return 'Trao đổi chung';
  return item.workItemCode.isNotEmpty ? '${item.workItemCode} · ${item.workItemTitle}' : item.workItemTitle;
}

/// Xem trước một tin: "Người gửi: nội dung" hoặc "đã gửi tệp đính kèm"; rỗng nếu kênh chưa có tin.
String workChatMessagePreview(WorkspaceChatInboxItem item, String Function(String senderId) resolveName) {
  final sender = (item.lastMessageSenderId ?? '').isNotEmpty ? resolveName(item.lastMessageSenderId!) : '';
  if (item.lastMessageDeleted) return 'Tin nhắn đã được thu hồi';
  if (item.lastMessageBody.isNotEmpty) return sender.isNotEmpty ? '$sender: ${item.lastMessageBody}' : item.lastMessageBody;
  if (item.lastMessageHasAttachment) return sender.isNotEmpty ? '$sender đã gửi tệp đính kèm' : 'Đã gửi tệp đính kèm';
  return '';
}

/// Xem trước ở dòng dự án: tin mới nhất của dự án kèm mã công việc nó thuộc về ("CV005 · An: ...").
String workChatGroupPreview(WorkChatProjectGroup group, String Function(String senderId) resolveName) {
  final latest = group.latest;
  final text = workChatMessagePreview(latest, resolveName);
  if (text.isEmpty) return 'Mở trao đổi dự án';
  if (latest.isProject || latest.workItemCode.isEmpty) return text;
  return '${latest.workItemCode} · $text';
}

/// Dự án chứa kênh có `workItemId` (kể cả "Trao đổi chung" khi id là của dự án); null nếu không có.
WorkChatProjectGroup? workChatGroupOfChannel(List<WorkChatProjectGroup> groups, String id) {
  final target = id.toLowerCase();
  for (final group in groups) {
    if (group.channels.any((c) => c.workItemId.toLowerCase() == target)) return group;
  }
  return null;
}

/// Các dòng phẳng để dựng bằng ListView.builder: dòng dự án, kèm các kênh con khi dự án đang bung.
sealed class WorkChatRow {
  const WorkChatRow();
}

class WorkChatGroupRow extends WorkChatRow {
  const WorkChatGroupRow(this.group, {required this.expanded});
  final WorkChatProjectGroup group;
  final bool expanded;
}

class WorkChatChannelRow extends WorkChatRow {
  const WorkChatChannelRow(this.group, this.item, {required this.last});
  final WorkChatProjectGroup group;
  final WorkspaceChatInboxItem item;

  /// Kênh cuối của dự án (để vẽ chân đường nối).
  final bool last;
}

List<WorkChatRow> flattenWorkChatRows(List<WorkChatProjectGroup> groups, Set<String> expandedProjectIds) {
  final rows = <WorkChatRow>[];
  for (final group in groups) {
    final open = expandedProjectIds.contains(group.projectId);
    rows.add(WorkChatGroupRow(group, expanded: open));
    if (open) {
      for (var i = 0; i < group.channels.length; i++) {
        rows.add(WorkChatChannelRow(group, group.channels[i], last: i == group.channels.length - 1));
      }
    }
  }
  return rows;
}
