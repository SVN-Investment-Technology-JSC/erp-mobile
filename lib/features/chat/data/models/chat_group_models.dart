// Mô hình quản lý nhóm kiểu Zalo, khớp `contracts-chat` của web (ChatGroupSettings, ChatGroupInfo, ChatNoteView, ChatPollView...).

String _s(dynamic v) => v?.toString() ?? '';

/// Thiết lập quản lý nhóm (trưởng/phó nhóm đổi). Mặc định cho phép hết, không duyệt.
class ChatGroupSettings {
  final bool membersEditInfo;
  final bool membersPin;
  final bool membersPost;
  final bool joinApproval;

  const ChatGroupSettings({this.membersEditInfo = true, this.membersPin = true, this.membersPost = true, this.joinApproval = false});

  factory ChatGroupSettings.fromJson(Object? json) {
    if (json is! Map) return const ChatGroupSettings();
    bool pick(String key, bool fallback) => json[key] is bool ? json[key] as bool : fallback;
    return ChatGroupSettings(
      membersEditInfo: pick('membersEditInfo', true),
      membersPin: pick('membersPin', true),
      membersPost: pick('membersPost', true),
      joinApproval: pick('joinApproval', false),
    );
  }

  ChatGroupSettings copyWith({bool? membersEditInfo, bool? membersPin, bool? membersPost, bool? joinApproval}) => ChatGroupSettings(
    membersEditInfo: membersEditInfo ?? this.membersEditInfo,
    membersPin: membersPin ?? this.membersPin,
    membersPost: membersPost ?? this.membersPost,
    joinApproval: joinApproval ?? this.joinApproval,
  );
}

class ChatGroupMember {
  final String userId;
  final String role; // owner | deputy | member
  final String joinedAt;

  const ChatGroupMember({required this.userId, this.role = 'member', this.joinedAt = ''});

  factory ChatGroupMember.fromJson(Map<String, dynamic> json) =>
      ChatGroupMember(userId: _s(json['userId']), role: json['role'] == null ? 'member' : _s(json['role']), joinedAt: _s(json['joinedAt']));
}

class ChatJoinRequest {
  final String userId;
  final String requestedBy;
  final String requestedAt;

  const ChatJoinRequest({required this.userId, this.requestedBy = '', this.requestedAt = ''});

  factory ChatJoinRequest.fromJson(Map<String, dynamic> json) =>
      ChatJoinRequest(userId: _s(json['userId']), requestedBy: _s(json['requestedBy']), requestedAt: _s(json['requestedAt']));
}

/// `GET conversations/:id/group-info`.
class ChatGroupInfo {
  final ChatGroupSettings settings;
  final List<ChatGroupMember> members;
  final String? inviteToken;
  final List<ChatJoinRequest> joinRequests;

  const ChatGroupInfo({this.settings = const ChatGroupSettings(), this.members = const [], this.inviteToken, this.joinRequests = const []});

  factory ChatGroupInfo.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(Object? raw, T Function(Map<String, dynamic>) map) => raw is List
        ? [
            for (final e in raw)
              if (e is Map) map(Map<String, dynamic>.from(e)),
          ]
        : <T>[];
    final token = json['inviteToken'];
    return ChatGroupInfo(
      settings: ChatGroupSettings.fromJson(json['settings']),
      members: list(json['members'], ChatGroupMember.fromJson),
      inviteToken: token is String && token.isNotEmpty ? token : null,
      joinRequests: list(json['joinRequests'], ChatJoinRequest.fromJson),
    );
  }

  String roleOf(String userId) {
    final id = userId.toLowerCase();
    for (final m in members) {
      if (m.userId.toLowerCase() == id) return m.role;
    }
    return 'member';
  }
}

class ChatNote {
  final String id;
  final String title;
  final String body;
  final bool pinned;
  final String createdBy;
  final String createdAt;
  final String updatedBy;
  final String updatedAt;

  const ChatNote({
    required this.id,
    this.title = '',
    this.body = '',
    this.pinned = false,
    this.createdBy = '',
    this.createdAt = '',
    this.updatedBy = '',
    this.updatedAt = '',
  });

  factory ChatNote.fromJson(Map<String, dynamic> json) => ChatNote(
    id: _s(json['id']),
    title: _s(json['title']),
    body: _s(json['body']),
    pinned: json['pinned'] == true,
    createdBy: _s(json['createdBy']),
    createdAt: _s(json['createdAt']),
    updatedBy: _s(json['updatedBy']),
    updatedAt: _s(json['updatedAt']),
  );

  /// Tiêu đề hiển thị: tiêu đề nếu có, không thì dòng đầu nội dung.
  String get heading {
    if (title.trim().isNotEmpty) return title.trim();
    final first = body.trim().split('\n').first.trim();
    return first.length > 60 ? '${first.substring(0, 60)}…' : first;
  }
}

class ChatPollOption {
  final String id;
  final String label;
  final int voteCount;
  final List<String> voterIds;
  final bool voted;

  const ChatPollOption({required this.id, this.label = '', this.voteCount = 0, this.voterIds = const [], this.voted = false});

  factory ChatPollOption.fromJson(Map<String, dynamic> json) => ChatPollOption(
    id: _s(json['id']),
    label: _s(json['label']),
    voteCount: json['voteCount'] is int ? json['voteCount'] as int : 0,
    voterIds: json['voterIds'] is List ? [for (final e in json['voterIds'] as List) e.toString()] : const [],
    voted: json['voted'] == true,
  );
}

class ChatPoll {
  final String id;
  final String question;
  final bool multiple;
  final bool allowAddOptions;
  final bool anonymous;
  final String? endsAt;
  final bool closed;
  final String createdBy;
  final String createdAt;
  final int voterCount;
  final List<ChatPollOption> options;

  const ChatPoll({
    required this.id,
    this.question = '',
    this.multiple = false,
    this.allowAddOptions = false,
    this.anonymous = false,
    this.endsAt,
    this.closed = false,
    this.createdBy = '',
    this.createdAt = '',
    this.voterCount = 0,
    this.options = const [],
  });

  factory ChatPoll.fromJson(Map<String, dynamic> json) {
    final ends = json['endsAt'];
    return ChatPoll(
      id: _s(json['id']),
      question: _s(json['question']),
      multiple: json['multiple'] == true,
      allowAddOptions: json['allowAddOptions'] == true,
      anonymous: json['anonymous'] == true,
      endsAt: ends is String && ends.isNotEmpty ? ends : null,
      closed: json['closed'] == true,
      createdBy: _s(json['createdBy']),
      createdAt: _s(json['createdAt']),
      voterCount: json['voterCount'] is int ? json['voterCount'] as int : 0,
      options: json['options'] is List
          ? [
              for (final e in json['options'] as List)
                if (e is Map) ChatPollOption.fromJson(Map<String, dynamic>.from(e)),
            ]
          : const [],
    );
  }

  Set<String> get myVotes => {
    for (final o in options)
      if (o.voted) o.id,
  };
}

/// Xem trước nhóm của liên kết mời (`GET conversations/join/:token`).
class ChatJoinPreview {
  final String conversationId;
  final String title;
  final int memberCount;
  final bool joined;
  final bool pending;
  final bool requiresApproval;

  const ChatJoinPreview({
    required this.conversationId,
    this.title = '',
    this.memberCount = 0,
    this.joined = false,
    this.pending = false,
    this.requiresApproval = false,
  });

  factory ChatJoinPreview.fromJson(Map<String, dynamic> json) => ChatJoinPreview(
    conversationId: _s(json['conversationId']),
    title: _s(json['title']),
    memberCount: json['memberCount'] is int ? json['memberCount'] as int : 0,
    joined: json['joined'] == true,
    pending: json['pending'] == true,
    requiresApproval: json['requiresApproval'] == true,
  );
}

/// Tách mã mời từ đường dẫn `/dashboard#chat/join/<token>` (hoặc URL đầy đủ chứa nó); null nếu không phải liên kết mời.
String? chatInviteTokenFromLink(String link) {
  final match = RegExp(r'chat/join/([A-Za-z0-9_\-]{16,48})').firstMatch(link);
  return match?.group(1);
}
