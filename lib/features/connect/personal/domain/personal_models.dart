/// Mô hình dữ liệu VÙNG CÁ NHÂN ("Cá nhân") của ERP Connect trên app.
///
/// Vùng cá nhân sống ở MỘT tenant hệ thống ẩn (`tenantCode = 'ca-nhan'`), tách biệt hoàn toàn với dữ liệu doanh nghiệp.
/// App lấy thẻ cá nhân (`cx1`) bằng thẻ TÀI KHOẢN rồi dùng cho mọi route `personal/*` và `chat/*` dưới vùng này.
///
/// Quy ước an toàn (khớp hợp đồng web W7): DTO cá nhân KHÔNG lộ số điện thoại của người khác, không trường nội bộ.
library;

import '../../../../core/utils/vn_phone.dart';
import '../../data/api/connect_http.dart';
import '../../domain/connect_models.dart';

/// Mã tenant của vùng cá nhân (tenant hệ thống ẩn). Mọi link/đẩy có `tenantCode` này đi vào vùng Cá nhân, KHÔNG coi là doanh nghiệp.
const String kPersonalTenantCode = 'ca-nhan';

/// Tên hiển thị của "doanh nghiệp" cá nhân (chỉ nội bộ app; không hiện như một công ty trong "Công việc").
const String kPersonalTenantName = 'Cá nhân';

/// Trạng thái vùng cá nhân sau khi đổi thẻ.
enum PersonalSpaceState {
  /// Chưa đổi thẻ (chưa mở vùng cá nhân lần nào trong phiên).
  idle,

  /// Đang đổi thẻ / tải dữ liệu.
  loading,

  /// Sẵn sàng (có thẻ cá nhân).
  ready,

  /// Máy chủ chưa dựng tenant cá nhân (503 `personal_not_ready`): hiện "Chưa bật".
  notReady,

  /// Super admin tắt vùng cá nhân (404 `personal_disabled`).
  disabled,

  /// Lỗi khác (mạng, thiếu thẻ tài khoản).
  error,
}

/// Mã lỗi riêng của vùng cá nhân (khớp web): dùng để chọn câu hiển thị.
class PersonalErrorCode {
  PersonalErrorCode._();
  static const wrongSpace = 'personal_wrong_space';
  static const notReady = 'personal_not_ready';
  static const disabled = 'personal_disabled';
  static const friendLimit = 'friend_limit';
  static const relayExpired = 'relay_expired';
  static const notFound = 'personal_not_found';
  static const blockedByMe = 'blocked_by_me';
}

/// Kết quả "Nhắn tin" bằng số (`POST personal/contacts/open`).
enum PersonalOpenStatus { opened, notFound, blockedByMe, invalid, rateLimited }

/// `ConnectPersonalOpenResponse { friend, conversationId }` hoặc lỗi đã biết (xem [PersonalApi.openContact]).
class PersonalOpenResult {
  const PersonalOpenResult({required this.status, this.conversationId, this.friend, this.message});
  final PersonalOpenStatus status;
  final String? conversationId;
  final PersonalFriend? friend;

  /// Câu máy chủ (400 / 409) nếu có.
  final String? message;

  bool get opened => status == PersonalOpenStatus.opened && (conversationId ?? '').isNotEmpty;

  static PersonalOpenResult? tryParse(Object? raw) {
    final j = asMap(raw);
    final friend = PersonalFriend.tryParse(j['friend']);
    final id = str(j['conversationId']) ?? friend?.conversationId;
    if (id == null) return null;
    return PersonalOpenResult(status: PersonalOpenStatus.opened, conversationId: id, friend: friend);
  }
}

/// Cài đặt vùng cá nhân do máy chủ trả trong `settings` của `POST personal/session` (Super admin cấu hình được theo tenant).
class ConnectPersonalSettings {
  const ConnectPersonalSettings({
    this.callsEnabled = false,
    this.callMax = 0,
    this.filesAutoDelete = true,
    this.diaryEnabled = false,
    this.socialEnabled = false,
    this.socialStorageMb = 0,
  });

  /// Bật gọi cá nhân/nhóm trong vùng Cá nhân (ẩn nút gọi nếu tắt).
  final bool callsEnabled;

  /// Trần số người một cuộc gọi nhóm cá nhân (0 = không giới hạn/không nói).
  final int callMax;

  /// Ảnh/tệp có tự xoá khỏi máy chủ sau vài ngày không (01/01/2027: mặc định KHÔNG, lưu vĩnh viễn; Super admin bật được). Vắng = máy chủ cũ
  /// (có tự xoá): chỉ khi đó mới hiện dải "Tệp và ảnh chỉ lưu trên điện thoại…".
  final bool filesAutoDelete;

  /// Mục "Nhật ký" (02/01/2027: bỏ). Mặc định TẮT (vắng cũng coi là tắt): ẩn mọi lối vào Nhật ký.
  final bool diaryEnabled;

  /// Tab "Nhật ký" kiểu Zalo trên nền Mạng nội bộ (`personal/social/*`, docs/connect-mang-xa-hoi.md). Vắng = máy chủ cũ: ẩn.
  final bool socialEnabled;

  /// Dung lượng tệp Nhật ký mỗi người (MB); 0 = máy chủ không nói.
  final int socialStorageMb;

  static ConnectPersonalSettings parse(Object? raw) {
    final j = asMap(raw);
    final files = j['filesAutoDelete'];
    return ConnectPersonalSettings(
      callsEnabled: j['callsEnabled'] == true,
      callMax: (j['callMax'] as num?)?.toInt() ?? 0,
      filesAutoDelete: files is bool ? files : true,
      diaryEnabled: j['diaryEnabled'] == true,
      socialEnabled: j['socialEnabled'] == true,
      socialStorageMb: (j['socialStorageMb'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Phản hồi `POST personal/session`: thẻ cá nhân cho app (được mô hình hoá lại thành [CustomerSession] để dùng chung hạ tầng chat).
class ConnectPersonalSessionResponse {
  const ConnectPersonalSessionResponse({required this.session, this.settings = const ConnectPersonalSettings()});

  /// Thẻ cá nhân dưới dạng [CustomerSession] (`tenantCode = 'ca-nhan'`).
  final CustomerSession session;

  /// Cài đặt vùng cá nhân (gọi bật/tắt, trần nhóm...).
  final ConnectPersonalSettings settings;

  static ConnectPersonalSessionResponse? tryParse(Object? raw) {
    final j = asMap(raw);
    if (j.isEmpty) return null;
    final profile = asMap(j['profile']);
    final token = str(j['accessToken']);
    if (token == null) return null;
    final accountId = str(profile['id']) ?? str(profile['accountId']) ?? str(j['accountId']) ?? '';
    return ConnectPersonalSessionResponse(
      settings: ConnectPersonalSettings.parse(j['settings']),
      session: CustomerSession(
        accountId: accountId,
        displayName: str(profile['displayName']) ?? '',
        tenantCode: str(profile['tenantCode']) ?? kPersonalTenantCode,
        tenantName: str(profile['tenantName']) ?? kPersonalTenantName,
        accessToken: token,
        refreshToken: str(j['refreshToken']),
        expiresAt: date(j['accessExpiresAt']) ?? date(j['expiresAt']),
        verified: true,
      ),
    );
  }
}

/// Một người bạn (chat 1-1 đã kết bạn).
class PersonalFriend {
  const PersonalFriend({required this.id, required this.displayName, this.conversationId, this.lastText, this.lastAt, this.unreadCount = 0, this.online = false, this.avatarUrl, this.phone});

  /// Mã bạn bè (dùng cho `friends/:id/chat`, `DELETE friends/:id`, chặn).
  final String id;
  final String displayName;
  final String? avatarUrl;

  /// Số của người đó nếu máy chủ trả (dạng `0366820736`); thường không có (DTO cá nhân không lộ số người khác).
  final String? phone;

  /// Hội thoại 1-1 với bạn (có thể chưa mở — gọi `friends/:id/chat` để lấy).
  final String? conversationId;
  final String? lastText;
  final DateTime? lastAt;
  final int unreadCount;
  final bool online;

  static PersonalFriend? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']) ?? str(j['friendId']);
    if (id == null) return null;
    return PersonalFriend(
      id: id,
      displayName: str(j['displayName']) ?? str(j['name']) ?? '',
      conversationId: str(j['conversationId']),
      lastText: str(j['lastText']) ?? str(j['preview']),
      lastAt: date(j['lastAt']) ?? date(j['lastMessageAt']),
      unreadCount: (j['unreadCount'] as num?)?.toInt() ?? (j['unread'] as num?)?.toInt() ?? 0,
      online: j['online'] == true,
      avatarUrl: str(j['avatarUrl']),
      phone: str(j['phone']) == null ? null : vnPhoneLabel(str(j['phone'])!),
    );
  }
}

/// Lời mời kết bạn (đến hoặc đã gửi).
class PersonalFriendRequest {
  const PersonalFriendRequest({required this.id, required this.displayName, this.message, this.createdAt});
  final String id;
  final String displayName;
  final String? message;
  final DateTime? createdAt;

  static PersonalFriendRequest? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']) ?? str(j['requestId']);
    if (id == null) return null;
    final person = asMap(j['person']);
    return PersonalFriendRequest(
      id: id,
      displayName: str(j['displayName']) ?? str(j['name']) ?? str(person['displayName']) ?? '',
      message: str(j['message']),
      createdAt: date(j['createdAt']),
    );
  }
}

/// `GET personal/friends` → danh sách bạn, lời mời đến/đi, người đã chặn.
class ConnectPersonalFriends {
  const ConnectPersonalFriends({this.friends = const [], this.incoming = const [], this.outgoing = const [], this.blocked = const []});
  final List<PersonalFriend> friends;
  final List<PersonalFriendRequest> incoming;
  final List<PersonalFriendRequest> outgoing;
  final List<PersonalFriend> blocked;

  static ConnectPersonalFriends parse(Object? raw) {
    final j = asMap(raw);
    return ConnectPersonalFriends(
      friends: [for (final x in asList(j['friends'])) ?PersonalFriend.tryParse(x)],
      incoming: [for (final x in asList(j['incoming'])) ?PersonalFriendRequest.tryParse(x)],
      outgoing: [for (final x in asList(j['outgoing'])) ?PersonalFriendRequest.tryParse(x)],
      blocked: [for (final x in asList(j['blocked'])) ?PersonalFriend.tryParse(x)],
    );
  }
}

/// Kết quả `POST personal/friends/requests`.
enum AddFriendStatus { sent, accepted, alreadyFriends, notFound, blockedByMe }

class AddFriendResponse {
  const AddFriendResponse({required this.status, this.friend, this.requestId});
  final AddFriendStatus status;
  final PersonalFriend? friend;

  /// Mã lời mời vừa gửi (`sent`): huỷ được ngay ở dải "Đã gửi lời mời".
  final String? requestId;

  static AddFriendResponse parse(Object? raw) {
    final j = asMap(raw);
    final s = switch (str(j['status'])) {
      'sent' => AddFriendStatus.sent,
      'accepted' => AddFriendStatus.accepted,
      'already_friends' => AddFriendStatus.alreadyFriends,
      _ => AddFriendStatus.sent,
    };
    return AddFriendResponse(status: s, friend: PersonalFriend.tryParse(j['friend']), requestId: str(j['requestId']));
  }
}

/// Một dòng ở màn Không gian cá nhân (màn 19): nhóm cá nhân hoặc chat bạn bè.
class PersonalHomeItem {
  const PersonalHomeItem({
    required this.conversationId,
    required this.title,
    required this.isGroup,
    this.memberCount = 0,
    this.lastText,
    this.lastSenderName,
    this.lastAt,
    this.unreadCount = 0,
    this.upcomingEvent,
  });

  final String conversationId;
  final String title;
  final bool isGroup;
  final int memberCount;
  final String? lastText;
  final String? lastSenderName;
  final DateTime? lastAt;
  final int unreadCount;

  /// Dòng "🎉 Sự kiện: … 24/02" (sự kiện sắp tới gần nhất của nhóm), nếu có.
  final String? upcomingEvent;

  static PersonalHomeItem? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['conversationId']) ?? str(j['id']);
    if (id == null) return null;
    return PersonalHomeItem(
      conversationId: id,
      title: str(j['title']) ?? '',
      isGroup: j['isGroup'] == true || str(j['kind']) == 'group',
      memberCount: (j['memberCount'] as num?)?.toInt() ?? 0,
      lastText: str(j['lastText']) ?? str(j['preview']),
      lastSenderName: str(j['lastSenderName']),
      lastAt: date(j['lastAt']) ?? date(j['lastMessageAt']),
      unreadCount: (j['unreadCount'] as num?)?.toInt() ?? 0,
      upcomingEvent: str(j['upcomingEvent']),
    );
  }
}

/// `GET personal/home` → nội dung màn 19 + lời mời kết bạn đang chờ (POLL vì không có đẩy).
class ConnectPersonalHome {
  const ConnectPersonalHome({
    this.items = const [],
    this.incomingRequests = const [],
    this.friendCount = 0,
    this.privacyNote,
    this.filesAutoDelete,
    this.diaryEnabled,
    this.socialEnabled,
  });
  final List<PersonalHomeItem> items;
  final List<PersonalFriendRequest> incomingRequests;
  final int friendCount;

  /// `diaryEnabled` của trang chính (null = máy chủ không nói, dùng cài đặt của phiên).
  final bool? diaryEnabled;

  /// `filesAutoDelete` của trang chính (null = máy chủ không nói, dùng cài đặt của phiên).
  final bool? filesAutoDelete;

  /// `socialEnabled` (Nhật ký) của trang chính; null = máy chủ không nói, dùng cài đặt của phiên.
  final bool? socialEnabled;

  /// Câu cam kết (nếu máy chủ trả; mặc định app dùng chữ mẫu).
  final String? privacyNote;

  static ConnectPersonalHome parse(Object? raw) {
    final j = asMap(raw);
    return ConnectPersonalHome(
      items: [for (final x in asList(j['items'].runtimeType == List ? j['items'] : j['conversations'])) ?PersonalHomeItem.tryParse(x)],
      incomingRequests: [for (final x in asList(j['incomingRequests'])) ?PersonalFriendRequest.tryParse(x)],
      friendCount: (j['friendCount'] as num?)?.toInt() ?? 0,
      privacyNote: str(j['privacyNote']),
      filesAutoDelete: j['filesAutoDelete'] is bool ? j['filesAutoDelete'] as bool : null,
      diaryEnabled: j['diaryEnabled'] is bool ? j['diaryEnabled'] as bool : null,
      socialEnabled: j['socialEnabled'] is bool ? j['socialEnabled'] as bool : null,
    );
  }
}

/// Link/QR kết bạn (`POST personal/friends/invite-link`), path `/ca-nhan/moi/<mã>`.
class ConnectFriendInviteLink {
  const ConnectFriendInviteLink({required this.code, required this.path, this.shortCode, this.expiresAt, this.maxUses, this.inviterName, this.shareText});
  final String code;
  final String? shortCode;
  final String path;
  final DateTime? expiresAt;
  final int? maxUses;
  final String? inviterName;

  /// Câu mời máy chủ soạn sẵn (`shareText`), đặt trước link khi gửi SMS / chia sẻ.
  final String? shareText;

  static ConnectFriendInviteLink? tryParse(Object? raw) {
    final j = asMap(raw);
    final code = str(j['code']);
    if (code == null) return null;
    return ConnectFriendInviteLink(
      code: code,
      shortCode: str(j['shortCode']),
      path: str(j['path']) ?? '/ca-nhan/moi/$code',
      expiresAt: date(j['expiresAt']),
      maxUses: (j['maxUses'] as num?)?.toInt(),
      inviterName: str(j['inviterName']),
      shareText: str(j['shareText']),
    );
  }
}

/// Loại lời mời cá nhân (màn 21): kết bạn hoặc vào nhóm.
enum PersonalInviteKind { friend, group }

/// `GET personal/invite-preview?code=` (công khai).
class ConnectPersonalInvitePreview {
  const ConnectPersonalInvitePreview({required this.kind, required this.code, this.title, this.memberCount, this.inviterName, this.inviterTitle});
  final PersonalInviteKind kind;
  final String code;

  /// Nhóm: tên nhóm. Kết bạn: tên người mời.
  final String? title;
  final int? memberCount;
  final String? inviterName;
  final String? inviterTitle;

  static ConnectPersonalInvitePreview? tryParse(Object? raw, {required String code}) {
    final j = asMap(raw);
    if (j.isEmpty) return null;
    final kind = str(j['kind']) == 'group' || str(j['kind']) == 'personal_group' ? PersonalInviteKind.group : PersonalInviteKind.friend;
    return ConnectPersonalInvitePreview(
      kind: kind,
      code: str(j['code']) ?? code,
      title: str(j['title']) ?? str(j['groupTitle']),
      memberCount: (j['memberCount'] as num?)?.toInt(),
      inviterName: str(j['inviterName']),
      inviterTitle: str(j['inviterTitle']),
    );
  }
}

/// `POST personal/invites/accept` → kết quả.
class AcceptPersonalInviteResponse {
  const AcceptPersonalInviteResponse({required this.kind, this.conversationId, this.pending = false, this.friend});
  final PersonalInviteKind kind;
  final String? conversationId;

  /// Nhóm bật "Admin duyệt": đã xin tham gia, chờ duyệt.
  final bool pending;
  final PersonalFriend? friend;

  static AcceptPersonalInviteResponse parse(Object? raw) {
    final j = asMap(raw);
    final kind = str(j['kind']) == 'friend' ? PersonalInviteKind.friend : PersonalInviteKind.group;
    return AcceptPersonalInviteResponse(
      kind: kind,
      conversationId: str(j['conversationId']),
      pending: j['pending'] == true,
      friend: PersonalFriend.tryParse(j['friend']),
    );
  }
}

/// Một sự kiện trong lịch cá nhân (gộp mọi nhóm cá nhân) — `GET personal/events?upcoming=1`.
class PersonalEventItem {
  const PersonalEventItem({
    required this.id,
    required this.conversationId,
    required this.title,
    required this.groupTitle,
    this.startAt,
    this.timeLabel,
    this.location,
    this.emoji,
    this.myRsvp,
    this.goingCount = 0,
  });

  final String id;
  final String conversationId;
  final String title;

  /// Tên nhóm chứa sự kiện.
  final String groupTitle;
  final DateTime? startAt;

  /// Nhãn giờ tự do ("Buổi sáng (8:30)") khi không có giờ chính xác.
  final String? timeLabel;
  final String? location;
  final String? emoji;

  /// 'going' | 'maybe' | 'no' | null.
  final String? myRsvp;
  final int goingCount;

  static PersonalEventItem? tryParse(Object? raw) {
    final j = asMap(raw);
    final ev = j['event'] is Map ? asMap(j['event']) : j;
    final id = str(ev['id']);
    final conv = str(ev['conversationId']) ?? str(j['conversationId']);
    if (id == null || conv == null) return null;
    return PersonalEventItem(
      id: id,
      conversationId: conv,
      title: str(ev['title']) ?? '',
      groupTitle: str(j['groupTitle']) ?? str(ev['groupTitle']) ?? '',
      startAt: date(ev['startAt']) ?? date(ev['date']),
      timeLabel: str(ev['timeLabel']),
      location: str(ev['location']),
      emoji: str(ev['emoji']),
      myRsvp: str(ev['myRsvp']),
      goingCount: (ev['goingCount'] as num?)?.toInt() ?? 0,
    );
  }
}

/// Phạm vi hiển thị bài nhật ký.
enum DiaryVisibility {
  /// 🔒 Riêng tư.
  private,

  /// 👥 Cộng đồng (bạn bè thấy).
  community,

  /// Theo cài đặt riêng tư (dùng `diaryDefaultVisibility` của tài khoản).
  byPrivacy,
}

String diaryVisibilityWire(DiaryVisibility v) => switch (v) {
  DiaryVisibility.private => 'private',
  DiaryVisibility.community => 'community',
  DiaryVisibility.byPrivacy => 'default',
};

DiaryVisibility diaryVisibilityFrom(String? wire) => switch (wire) {
  'private' => DiaryVisibility.private,
  'community' => DiaryVisibility.community,
  _ => DiaryVisibility.community,
};

/// Ảnh của bài nhật ký.
class DiaryMedia {
  const DiaryMedia({required this.id, this.url, this.width, this.height});
  final String id;
  final String? url;
  final int? width;
  final int? height;

  static DiaryMedia? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    if (id == null) return null;
    return DiaryMedia(id: id, url: str(j['url']), width: (j['width'] as num?)?.toInt(), height: (j['height'] as num?)?.toInt());
  }
}

/// Một bình luận của bài nhật ký.
class DiaryComment {
  const DiaryComment({required this.id, required this.authorName, required this.body, this.createdAt, this.mine = false});
  final String id;
  final String authorName;
  final String body;
  final DateTime? createdAt;
  final bool mine;

  static DiaryComment? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    if (id == null) return null;
    return DiaryComment(
      id: id,
      authorName: str(j['authorName']) ?? str(j['author']) ?? '',
      body: str(j['body']) ?? '',
      createdAt: date(j['createdAt']),
      mine: j['mine'] == true,
    );
  }
}

/// Một bài nhật ký cá nhân.
class ConnectDiaryPost {
  const ConnectDiaryPost({
    required this.id,
    required this.authorId,
    required this.authorName,
    required this.body,
    required this.visibility,
    this.media = const [],
    this.createdAt,
    this.likeCount = 0,
    this.liked = false,
    this.commentCount = 0,
    this.mine = false,
  });

  final String id;
  final String authorId;
  final String authorName;
  final String body;
  final DiaryVisibility visibility;
  final List<DiaryMedia> media;
  final DateTime? createdAt;
  final int likeCount;
  final bool liked;
  final int commentCount;
  final bool mine;

  ConnectDiaryPost copyWith({int? likeCount, bool? liked, int? commentCount, String? body}) => ConnectDiaryPost(
    id: id,
    authorId: authorId,
    authorName: authorName,
    body: body ?? this.body,
    visibility: visibility,
    media: media,
    createdAt: createdAt,
    likeCount: likeCount ?? this.likeCount,
    liked: liked ?? this.liked,
    commentCount: commentCount ?? this.commentCount,
    mine: mine,
  );

  static ConnectDiaryPost? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    if (id == null) return null;
    return ConnectDiaryPost(
      id: id,
      authorId: str(j['authorId']) ?? '',
      authorName: str(j['authorName']) ?? str(j['author']) ?? '',
      body: str(j['body']) ?? '',
      visibility: diaryVisibilityFrom(str(j['visibility'])),
      media: [for (final x in asList(j['media'])) ?DiaryMedia.tryParse(x)],
      createdAt: date(j['createdAt']),
      likeCount: (j['likeCount'] as num?)?.toInt() ?? 0,
      liked: j['liked'] == true,
      commentCount: (j['commentCount'] as num?)?.toInt() ?? 0,
      mine: j['mine'] == true,
    );
  }
}

/// Một trang nhật ký (phân trang bằng `before`).
class ConnectDiaryPage {
  const ConnectDiaryPage({this.items = const [], this.nextBefore});
  final List<ConnectDiaryPost> items;
  final String? nextBefore;

  static ConnectDiaryPage parse(Object? raw) {
    final j = asMap(raw);
    return ConnectDiaryPage(
      items: [for (final x in asList(j['items'])) ?ConnectDiaryPost.tryParse(x)],
      nextBefore: str(j['nextBefore']),
    );
  }
}

/// Một người bạn có sinh nhật (`GET personal/birthdays`, docs connect-chat-nhu-zalo.md mục 13): tên (tên gợi nhớ nếu có), ngày / tháng (năm chỉ khi
/// bạn chia sẻ đủ), lần tới [date] `YYYY-MM-DD`, chat 1-1 ([conversationId] null thì mở bằng [id]).
class PersonalBirthday {
  const PersonalBirthday({required this.id, required this.displayName, required this.day, required this.month, required this.date, this.year, this.avatarUrl, this.conversationId});
  final String id;
  final String displayName;
  final int day;
  final int month;
  final int? year;
  final String date;
  final String? avatarUrl;
  final String? conversationId;

  /// `12/03` (kèm năm khi bạn chia sẻ đủ).
  String get label => '${day.toString().padLeft(2, '0')}/${month.toString().padLeft(2, '0')}${year == null ? '' : '/$year'}';

  static PersonalBirthday? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    final day = (j['day'] as num?)?.toInt();
    final month = (j['month'] as num?)?.toInt();
    if (id == null || day == null || month == null) return null;
    return PersonalBirthday(
      id: id,
      displayName: str(j['displayName']) ?? '',
      day: day,
      month: month,
      year: (j['year'] as num?)?.toInt(),
      date: str(j['date']) ?? '',
      avatarUrl: str(j['avatarUrl']),
      conversationId: str(j['conversationId']),
    );
  }
}

/// `GET personal/birthdays`: hôm nay + 30 ngày tới (không gồm hôm nay), sớm trước; chỉ bạn bè đang chia sẻ.
class PersonalBirthdays {
  const PersonalBirthdays({this.today = const [], this.upcoming = const []});
  final List<PersonalBirthday> today;
  final List<PersonalBirthday> upcoming;

  static PersonalBirthdays parse(Object? raw) {
    final j = asMap(raw);
    return PersonalBirthdays(
      today: [for (final x in asList(j['today'])) ?PersonalBirthday.tryParse(x)],
      upcoming: [for (final x in asList(j['upcoming'])) ?PersonalBirthday.tryParse(x)],
    );
  }
}

// ---------------------------------------------------------------- Trang cá nhân (docs/connect-mang-xa-hoi.md mục 14)

/// Giới thiệu ngắn tối đa (`CONNECT_PERSONAL_BIO_MAX`).
const int kPersonalBioMax = 100;

/// Ảnh bìa tối đa (`CONNECT_PERSONAL_COVER_MAX_BYTES`): JPG / PNG / WebP.
const int kPersonalCoverMaxBytes = 8 * 1024 * 1024;

/// Quan hệ của người xem với chủ trang (`relation`): [self] trang của mình; còn lại như `friendship` của chat 1-1.
enum PersonalProfileRelation { self, friend, none, outgoing, incoming }

PersonalProfileRelation _relationOf(Object? raw) => switch (raw?.toString()) {
  'self' => PersonalProfileRelation.self,
  'friend' => PersonalProfileRelation.friend,
  'outgoing' => PersonalProfileRelation.outgoing,
  'incoming' => PersonalProfileRelation.incoming,
  _ => PersonalProfileRelation.none,
};

/// `GET personal/profiles/:id|me` (`ConnectPersonalProfileView`): người lạ chỉ thấy tên + ảnh ([bio], [coverUrl] null); bạn bè / chính chủ thấy thêm.
class PersonalProfile {
  const PersonalProfile({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.relation = PersonalProfileRelation.none,
    this.friendRequestId,
    this.conversationId,
    this.bio,
    this.coverUrl,
    this.coverVersion = 0,
  });

  final String id;
  final String displayName;
  final String? avatarUrl;
  final PersonalProfileRelation relation;
  final String? friendRequestId;

  /// Chat 1-1 đã có (nút Nhắn tin mở thẳng).
  final String? conversationId;
  final String? bio;
  final String? coverUrl;

  /// Tăng mỗi lần đổi ảnh bìa (gắn `?v=`).
  final int coverVersion;

  bool get isSelf => relation == PersonalProfileRelation.self;

  /// Ảnh bìa kèm `v=` để không dùng ảnh cũ trong bộ nhớ đệm; null = ảnh bìa mặc định.
  String? get coverSrc {
    final u = coverUrl;
    if (u == null || u.isEmpty) return null;
    if (coverVersion <= 0) return u;
    return '$u${u.contains('?') ? '&' : '?'}v=$coverVersion';
  }

  static PersonalProfile? tryParse(Object? raw) {
    final j = asMap(raw);
    final id = str(j['id']);
    if (id == null) return null;
    return PersonalProfile(
      id: id,
      displayName: str(j['displayName']) ?? '',
      avatarUrl: str(j['avatarUrl']),
      relation: _relationOf(j['relation']),
      friendRequestId: str(j['friendRequestId']),
      conversationId: str(j['conversationId']),
      bio: str(j['bio']),
      coverUrl: str(j['coverUrl']),
      coverVersion: (j['coverVersion'] as num?)?.toInt() ?? 0,
    );
  }

  PersonalProfile copyWith({PersonalProfileRelation? relation, String? friendRequestId, bool clearFriendRequest = false, String? conversationId}) => PersonalProfile(
    id: id,
    displayName: displayName,
    avatarUrl: avatarUrl,
    relation: relation ?? this.relation,
    friendRequestId: clearFriendRequest ? null : (friendRequestId ?? this.friendRequestId),
    conversationId: conversationId ?? this.conversationId,
    bio: bio,
    coverUrl: coverUrl,
    coverVersion: coverVersion,
  );
}
