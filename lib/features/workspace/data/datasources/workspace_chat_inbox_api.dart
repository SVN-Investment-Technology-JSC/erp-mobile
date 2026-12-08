import '../models/workspace_models.dart';
import 'workspace_api_base.dart';

/// Một dòng trong Hộp thư trao đổi công việc (`GET /api/workspace/v1/chat-inbox`).
class WorkspaceChatInboxItem {
  final String channelId;
  final String kind; // 'work_item' | 'project'
  final String workItemId;
  final String workItemCode;
  final String workItemTitle;
  final String projectId;
  final String projectCode;
  final String projectName;
  final String? lastMessageId;
  final String? lastMessageSenderId;
  final String lastMessageBody;
  final bool lastMessageDeleted;
  final bool lastMessageHasAttachment;
  final String lastMessageAt;
  final int unread;
  final int unreadMentions;
  final bool mentionsMe;
  final bool muted;
  final String? mutedUntil;
  final String? pinnedAt;
  final bool markedUnread;
  final String? alias;

  const WorkspaceChatInboxItem({
    required this.channelId,
    this.kind = 'work_item',
    required this.workItemId,
    required this.workItemCode,
    required this.workItemTitle,
    required this.projectId,
    required this.projectCode,
    required this.projectName,
    this.lastMessageId,
    this.lastMessageSenderId,
    this.lastMessageBody = '',
    this.lastMessageDeleted = false,
    this.lastMessageHasAttachment = false,
    this.lastMessageAt = '',
    this.unread = 0,
    this.unreadMentions = 0,
    this.mentionsMe = false,
    this.muted = false,
    this.mutedUntil,
    this.pinnedAt,
    this.markedUnread = false,
    this.alias,
  });

  bool get isProject => kind == 'project';
  bool get isPinned => (pinnedAt ?? '').isNotEmpty;
  bool get hasUnread => markedUnread || unread > 0;
  String get displayTitle {
    if (alias != null && alias!.trim().isNotEmpty) return alias!.trim();
    if (isProject) {
      final pName = projectName.isNotEmpty ? projectName : workItemTitle;
      return pName.startsWith('Trao đổi chung') ? pName : 'Trao đổi chung · $pName';
    }
    return workItemCode.isNotEmpty ? '$workItemCode · $workItemTitle' : workItemTitle;
  }

  factory WorkspaceChatInboxItem.fromJson(Map<String, dynamic> json) {
    final lm = json['lastMessage'] is Map ? Map<String, dynamic>.from(json['lastMessage'] as Map) : null;
    final unreadMentions = (json['unreadMentions'] as num?)?.toInt() ?? 0;
    return WorkspaceChatInboxItem(
      channelId: json['channelId']?.toString() ?? '',
      kind: (json['kind']?.toString() ?? '').isNotEmpty ? json['kind'].toString() : 'work_item',
      workItemId: json['workItemId']?.toString() ?? '',
      workItemCode: json['workItemCode']?.toString() ?? '',
      workItemTitle: json['workItemTitle']?.toString() ?? '',
      projectId: json['projectId']?.toString() ?? '',
      projectCode: json['projectCode']?.toString() ?? '',
      projectName: json['projectName']?.toString() ?? '',
      lastMessageId: lm?['id']?.toString(),
      lastMessageSenderId: lm?['senderId']?.toString(),
      lastMessageBody: lm?['body']?.toString() ?? '',
      lastMessageDeleted: lm?['isDeleted'] == true,
      lastMessageHasAttachment: lm?['hasAttachment'] == true,
      lastMessageAt: json['lastMessageAt']?.toString() ?? lm?['createdAt']?.toString() ?? '',
      unread: (json['unread'] as num?)?.toInt() ?? 0,
      unreadMentions: unreadMentions,
      mentionsMe: json['mentionsMe'] == true || unreadMentions > 0,
      muted: json['muted'] == true,
      mutedUntil: json['mutedUntil']?.toString(),
      pinnedAt: json['pinnedAt']?.toString(),
      markedUnread: json['markedUnread'] == true,
      alias: json['alias']?.toString(),
    );
  }
}

class WorkspaceChatInboxProject {
  final String id;
  final String code;
  final String name;

  const WorkspaceChatInboxProject({
    required this.id,
    this.code = '',
    required this.name,
  });

  String get label => code.isNotEmpty ? '$code · $name' : name;

  factory WorkspaceChatInboxProject.fromJson(Map<String, dynamic> json) => WorkspaceChatInboxProject(
        id: (json['id'] ?? json['projectId'] ?? '').toString(),
        code: (json['code'] ?? json['projectCode'] ?? '').toString(),
        name: (json['name'] ?? json['projectName'] ?? json['title'] ?? '').toString(),
      );
}

class WorkspaceChatReminder {
  final String id;
  final String entityType;
  final String entityId;
  final String title;
  final String remindAt;
  final String repeatRule; // 'none' | 'daily' | 'weekly' | 'monthly'
  final String scope; // 'self' | 'channel' | 'conversation'
  final String createdBy;

  const WorkspaceChatReminder({
    required this.id,
    required this.entityType,
    required this.entityId,
    required this.title,
    required this.remindAt,
    this.repeatRule = 'none',
    this.scope = 'self',
    this.createdBy = '',
  });

  factory WorkspaceChatReminder.fromJson(Map<String, dynamic> json) => WorkspaceChatReminder(
        id: json['id']?.toString() ?? '',
        entityType: (json['entityType'] ?? json['entity_type'] ?? 'work_item').toString(),
        entityId: (json['entityId'] ?? json['entity_id'] ?? '').toString(),
        title: json['title']?.toString() ?? '',
        remindAt: (json['remindAt'] ?? json['remind_at'] ?? '').toString(),
        repeatRule: (json['repeatRule'] ?? json['repeat_rule'] ?? 'none').toString(),
        scope: json['scope']?.toString() ?? 'self',
        createdBy: (json['createdBy'] ?? json['created_by'] ?? '').toString(),
      );
}

class WorkspaceChatInboxPage {
  final List<WorkspaceChatInboxItem> items;
  final bool hasMore;
  final String? nextBefore;
  final int total;
  final int page;
  final int pageCount;
  final int pageSize;

  const WorkspaceChatInboxPage({
    this.items = const [],
    this.hasMore = false,
    this.nextBefore,
    this.total = 0,
    this.page = 1,
    this.pageCount = 1,
    this.pageSize = 30,
  });
}

/// Một dự án trong `GET chat-inbox/groups` (máy chủ đã gom: kênh chung + kênh công việc con, kèm tổng chưa đọc).
class WorkspaceChatInboxGroup {
  final String projectId;
  final String projectCode;
  final String projectName;
  final int unread;
  final int unreadMentions;
  final bool markedUnread;
  final bool muted;
  final String? pinnedAt;
  final String lastChannelId;
  final String lastChannelKind;
  final WorkspaceChatInboxItem? general;
  final List<WorkspaceChatInboxItem> items;

  const WorkspaceChatInboxGroup({
    required this.projectId,
    this.projectCode = '',
    this.projectName = '',
    this.unread = 0,
    this.unreadMentions = 0,
    this.markedUnread = false,
    this.muted = false,
    this.pinnedAt,
    this.lastChannelId = '',
    this.lastChannelKind = '',
    this.general,
    this.items = const [],
  });

  factory WorkspaceChatInboxGroup.fromJson(Map<String, dynamic> json) {
    final last = json['lastChannel'] is Map ? Map<String, dynamic>.from(json['lastChannel'] as Map) : const <String, dynamic>{};
    final general = json['general'];
    final rawItems = json['items'];
    return WorkspaceChatInboxGroup(
      projectId: (json['projectId'] ?? '').toString(),
      projectCode: (json['projectCode'] ?? '').toString(),
      projectName: (json['projectName'] ?? '').toString(),
      unread: (json['unread'] as num?)?.toInt() ?? 0,
      unreadMentions: (json['unreadMentions'] as num?)?.toInt() ?? 0,
      markedUnread: json['markedUnread'] == true,
      muted: json['muted'] == true,
      pinnedAt: json['pinnedAt']?.toString(),
      lastChannelId: (last['workItemId'] ?? '').toString(),
      lastChannelKind: (last['kind'] ?? '').toString(),
      general: general is Map ? WorkspaceChatInboxItem.fromJson(Map<String, dynamic>.from(general)) : null,
      items: [
        if (rawItems is List)
          for (final e in rawItems)
            if (e is Map) WorkspaceChatInboxItem.fromJson(Map<String, dynamic>.from(e)),
      ],
    );
  }
}

class WorkspaceChatInboxGroupPage {
  final List<WorkspaceChatInboxGroup> groups;
  final bool hasMore;
  final int page;

  const WorkspaceChatInboxGroupPage({this.groups = const [], this.hasMore = false, this.page = 1});
}

class WorkspaceChatInboxUnread {
  final int total;
  final int mentions;
  final int channels;

  const WorkspaceChatInboxUnread({
    this.total = 0,
    this.mentions = 0,
    this.channels = 0,
  });

  factory WorkspaceChatInboxUnread.fromJson(Map<String, dynamic> json) => WorkspaceChatInboxUnread(
        total: (json['total'] as num?)?.toInt() ?? 0,
        mentions: (json['mentions'] as num?)?.toInt() ?? 0,
        channels: (json['channels'] as num?)?.toInt() ?? 0,
      );
}

/// API Hộp thư trao đổi công việc (`/chat-inbox`) & các API mới của luồng chat công việc (Mục 2).
class WorkspaceChatInboxApi extends WorkspaceApiBase {
  /// GET /api/workspace/v1/chat-inbox (hỗ trợ cả phân trang theo `page` + tìm kiếm/lọc và kiểu cũ `before`)
  Future<WorkspaceApiResult<WorkspaceChatInboxPage>> loadInbox({
    String? before,
    int? page,
    int limit = 25,
    String? q,
    String? filter, // 'all' | 'unread' | 'mentions'
    String? projectId,
  }) =>
      send(
        'GET',
        '${WorkspaceApiBase.root}/chat-inbox',
        query: {
          'limit': '$limit',
          if (page != null && page >= 1) 'page': '$page',
          if (before != null && before.isNotEmpty) 'before': before,
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          if (filter != null && filter.isNotEmpty && filter != 'all') 'filter': filter,
          if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
        },
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] as Map : data;
          final items = WorkspaceApiBase.itemsOf(inner).map(WorkspaceChatInboxItem.fromJson).toList();
          final currentPage = inner is Map && inner['page'] is num ? (inner['page'] as num).toInt() : (page ?? 1);
          final pageCount = inner is Map && inner['pageCount'] is num ? (inner['pageCount'] as num).toInt() : 1;
          final total = inner is Map && inner['total'] is num ? (inner['total'] as num).toInt() : items.length;
          final pageSize = inner is Map && inner['pageSize'] is num ? (inner['pageSize'] as num).toInt() : limit;
          final hasMore = inner is Map && inner['hasMore'] is bool
              ? inner['hasMore'] == true
              : currentPage < pageCount;
          return WorkspaceChatInboxPage(
            items: items,
            hasMore: hasMore,
            nextBefore: inner is Map ? inner['nextBefore']?.toString() : null,
            total: total,
            page: currentPage,
            pageCount: pageCount,
            pageSize: pageSize,
          );
        },
      );

  /// GET /api/workspace/v1/chat-inbox/groups: máy chủ gom theo dự án, phân trang theo DỰ ÁN (kênh của một dự án không bị cắt đôi).
  /// Máy chủ cũ chưa có route này sẽ lỗi 404 → nơi gọi quay về `loadInbox` + gom ở máy.
  Future<WorkspaceApiResult<WorkspaceChatInboxGroupPage>> loadInboxGroups({
    int page = 1,
    int limit = 20,
    String? q,
    String? filter,
    String? projectId,
  }) =>
      send(
        'GET',
        '${WorkspaceApiBase.root}/chat-inbox/groups',
        query: {
          'limit': '$limit',
          'page': '$page',
          if (q != null && q.trim().isNotEmpty) 'q': q.trim(),
          if (filter != null && filter.isNotEmpty && filter != 'all') 'filter': filter,
          if (projectId != null && projectId.isNotEmpty) 'projectId': projectId,
        },
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] as Map : data;
          final raw = inner is Map ? inner['groups'] : null;
          if (raw is! List) throw const FormatException('chat-inbox/groups: thiếu groups');
          return WorkspaceChatInboxGroupPage(
            groups: [
              for (final e in raw)
                if (e is Map) WorkspaceChatInboxGroup.fromJson(Map<String, dynamic>.from(e)),
            ],
            hasMore: inner is Map && inner['hasMore'] == true,
            page: inner is Map && inner['page'] is num ? (inner['page'] as num).toInt() : page,
          );
        },
      );

  /// GET /api/workspace/v1/chat-inbox/projects (danh sách dự án để lọc hộp thư)
  Future<WorkspaceApiResult<List<WorkspaceChatInboxProject>>> loadInboxProjects() => send(
        'GET',
        '${WorkspaceApiBase.root}/chat-inbox/projects',
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] : data;
          final raw = inner is List
              ? inner
              : (inner is Map ? (inner['projects'] ?? inner['items'] ?? inner['data']) : const []);
          if (raw is List) {
            return raw
                .whereType<Map>()
                .map((m) => WorkspaceChatInboxProject.fromJson(Map<String, dynamic>.from(m)))
                .where((p) => p.id.isNotEmpty)
                .toList();
          }
          return const <WorkspaceChatInboxProject>[];
        },
      );

  /// POST /api/workspace/v1/chat-inbox/read-all → `{ count }`
  Future<WorkspaceApiResult<int>> markAllInboxRead() => send(
        'POST',
        '${WorkspaceApiBase.root}/chat-inbox/read-all',
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] : data;
          if (inner is Map && inner['count'] is num) {
            return (inner['count'] as num).toInt();
          }
          return 0;
        },
      );

  /// GET /api/workspace/v1/chat-reminders/:entityType/:entityId
  Future<WorkspaceApiResult<List<WorkspaceChatReminder>>> listReminders(
    String entityType,
    String entityId,
  ) =>
      send(
        'GET',
        '${WorkspaceApiBase.root}/chat-reminders/${Uri.encodeComponent(entityType)}/${Uri.encodeComponent(entityId)}',
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] : data;
          final raw = inner is List
              ? inner
              : (inner is Map ? (inner['reminders'] ?? inner['items'] ?? inner['data']) : const []);
          if (raw is List) {
            return raw
                .whereType<Map>()
                .map((m) => WorkspaceChatReminder.fromJson(Map<String, dynamic>.from(m)))
                .toList();
          }
          return const <WorkspaceChatReminder>[];
        },
      );

  /// POST /api/workspace/v1/chat-reminders/:entityType/:entityId
  Future<WorkspaceApiResult<WorkspaceChatReminder?>> createReminder(
    String entityType,
    String entityId, {
    required String title,
    required String remindAtIso,
    String repeatRule = 'none',
    String scope = 'self',
  }) =>
      send(
        'POST',
        '${WorkspaceApiBase.root}/chat-reminders/${Uri.encodeComponent(entityType)}/${Uri.encodeComponent(entityId)}',
        body: {
          'title': title.trim(),
          'remindAt': remindAtIso,
          'repeatRule': repeatRule,
          'scope': scope,
        },
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] : data;
          final raw = inner is Map ? (inner['reminder'] ?? inner) : null;
          if (raw is Map) {
            return WorkspaceChatReminder.fromJson(Map<String, dynamic>.from(raw));
          }
          return null;
        },
      );

  /// DELETE /api/workspace/v1/chat-reminders/:id
  Future<WorkspaceApiResult<bool>> deleteReminder(String reminderId) => send(
        'DELETE',
        '${WorkspaceApiBase.root}/chat-reminders/${Uri.encodeComponent(reminderId)}',
        parse: (_) => true,
      );

  /// GET /api/workspace/v1/chat-inbox/unread
  Future<WorkspaceApiResult<WorkspaceChatInboxUnread>> loadUnread() => send(
        'GET',
        '${WorkspaceApiBase.root}/chat-inbox/unread',
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] : data;
          return WorkspaceChatInboxUnread.fromJson(inner is Map ? Map<String, dynamic>.from(inner) : const {});
        },
      );

  /// PATCH /api/workspace/v1/chat-inbox/:workItemId/prefs
  Future<WorkspaceApiResult<bool>> updatePrefs(
    String workItemId, {
    bool? pinned,
    bool? muted,
    String? mutedUntil,
    bool clearMutedUntil = false,
    bool? markedUnread,
    bool? hidden,
    String? alias,
    bool clearAlias = false,
  }) {
    final body = <String, dynamic>{};
    if (pinned != null) body['pinned'] = pinned;
    if (muted != null) body['muted'] = muted;
    if (clearMutedUntil) {
      body['mutedUntil'] = null;
    } else if (mutedUntil != null) {
      body['mutedUntil'] = mutedUntil;
    }
    if (markedUnread != null) body['markedUnread'] = markedUnread;
    if (hidden != null) body['hidden'] = hidden;
    if (clearAlias) {
      body['alias'] = null;
    } else if (alias != null) {
      final t = alias.trim();
      body['alias'] = t.isEmpty ? null : t;
    }
    return send(
      'PATCH',
      '${WorkspaceApiBase.root}/chat-inbox/${Uri.encodeComponent(workItemId)}/prefs',
      body: body,
      parse: (_) => true,
    );
  }

  /// POST /api/workspace/v1/chat-inbox/:workItemId/delete (204)
  Future<WorkspaceApiResult<bool>> deleteInboxItem(String workItemId) => send(
        'POST',
        '${WorkspaceApiBase.root}/chat-inbox/${Uri.encodeComponent(workItemId)}/delete',
        parse: (_) => true,
      );

  /// POST /api/workspace/v1/chat-inbox/:workItemId/read (204)
  Future<WorkspaceApiResult<bool>> markInboxRead(String workItemId) => send(
        'POST',
        '${WorkspaceApiBase.root}/chat-inbox/${Uri.encodeComponent(workItemId)}/read',
        parse: (_) => true,
      );

  /// GET /api/workspace/v1/chat/:entityType/:entityId/search?q=
  Future<WorkspaceApiResult<List<ProjectChatMessage>>> searchThread(
    String entityType,
    String entityId,
    String q,
  ) =>
      send(
        'GET',
        '${WorkspaceApiBase.root}/chat/${Uri.encodeComponent(entityType)}/${Uri.encodeComponent(entityId)}/search',
        query: {'q': q.trim()},
        parse: (data) {
          final inner = data is Map && data['data'] is Map ? data['data'] : data;
          final raw = inner is Map ? (inner['messages'] ?? inner['items'] ?? inner['data']) : inner;
          if (raw is List) {
            return raw
                .whereType<Map>()
                .map((m) => ProjectChatMessage.fromJson(Map<String, dynamic>.from(m)))
                .toList();
          }
          return const <ProjectChatMessage>[];
        },
      );

  /// PUT /api/workspace/v1/chat/messages/:id/reaction (`like, love, haha, wow, sad, angry`, null = bỏ)
  Future<WorkspaceApiResult<bool>> reactMessage(String messageId, String? reaction) => send(
        'PUT',
        '${WorkspaceApiBase.root}/chat/messages/${Uri.encodeComponent(messageId)}/reaction',
        body: {'reaction': reaction},
        parse: (_) => true,
      );

  /// PUT /api/workspace/v1/chat/messages/:id/pin (tối đa 5)
  Future<WorkspaceApiResult<bool>> pinMessage(String messageId) => send(
        'PUT',
        '${WorkspaceApiBase.root}/chat/messages/${Uri.encodeComponent(messageId)}/pin',
        parse: (_) => true,
      );

  /// DELETE /api/workspace/v1/chat/messages/:id/pin
  Future<WorkspaceApiResult<bool>> unpinMessage(String messageId) => send(
        'DELETE',
        '${WorkspaceApiBase.root}/chat/messages/${Uri.encodeComponent(messageId)}/pin',
        parse: (_) => true,
      );

  /// DELETE /api/workspace/v1/chat/messages/:id (xoá hẳn tin chat công việc)
  Future<WorkspaceApiResult<bool>> deleteMessage(String messageId) => send(
        'DELETE',
        '${WorkspaceApiBase.root}/chat/messages/${Uri.encodeComponent(messageId)}',
        parse: (_) => true,
      );

  /// POST /api/workspace/v1/documents/:id/discard-chat-upload (204)
  Future<WorkspaceApiResult<bool>> discardChatUpload(String documentId) => send(
        'POST',
        '${WorkspaceApiBase.root}/documents/${Uri.encodeComponent(documentId)}/discard-chat-upload',
        parse: (_) => true,
      );

  /// POST /api/workspace/v1/chat/messages (hỗ trợ `replyToId`, `attachmentDocumentIds`, tin chỉ có tệp)
  Future<WorkspaceApiResult<bool>> sendMessage({
    required String entityType,
    required String entityId,
    required String body,
    List<String> mentions = const [],
    List<String> attachmentDocumentIds = const [],
    String? replyToMessageId,
  }) =>
      send(
        'POST',
        '${WorkspaceApiBase.root}/chat/messages',
        body: {
          'entityType': entityType,
          'entityId': entityId,
          'body': body,
          if (mentions.isNotEmpty) 'mentions': mentions,
          if (attachmentDocumentIds.isNotEmpty) 'attachmentDocumentIds': attachmentDocumentIds,
          if (replyToMessageId != null && replyToMessageId.isNotEmpty) 'replyToId': replyToMessageId,
        },
        parse: (_) => true,
      );
}
