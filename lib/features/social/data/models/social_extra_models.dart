import 'social_models.dart';

/// Mô hình dữ liệu phần Mạng nội bộ bổ sung cho khớp web (nhóm, thành viên, yêu cầu tham gia, sinh nhật, tìm kiếm,
/// cài đặt, báo cáo vi phạm). Tên và trường theo contracts `@enterprise-platform/contracts-social`.

String? _text(Object? value) {
  final text = value?.toString().trim() ?? '';
  return text.isEmpty ? null : text;
}

int _int(Object? value) => value is num ? value.toInt() : 0;

DateTime? _date(Object? value) => DateTime.tryParse(value?.toString() ?? '')?.toLocal();

SocialUserRef _user(Object? value) => value is Map
    ? SocialUserRef.fromJson(Map<String, dynamic>.from(value))
    : const SocialUserRef(id: '', name: 'Nhân sự');

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) => value is List
    ? value.whereType<Map>().map((e) => parse(Map<String, dynamic>.from(e))).toList()
    : <T>[];

// ------------------------------------------------------------------------------------------ Báo cáo vi phạm

/// Độ dài lý do báo cáo (contracts `SOCIAL_REPORT_REASON_MIN` / `SOCIAL_REPORT_REASON_MAX`).
const int socialReportReasonMin = 5;
const int socialReportReasonMax = 500;

/// Ghi chú xử lý báo cáo, lý do từ chối bài (contracts `SOCIAL_REPORT_NOTE_MAX`, `SOCIAL_REJECT_REASON_MAX`).
const int socialNoteMax = 500;

/// Lý do gợi ý (contracts `SOCIAL_REPORT_SUGGESTED_REASONS`).
const List<String> socialReportSuggestedReasons = [
  'Nội dung không phù hợp',
  'Spam hoặc quảng cáo',
  'Thông tin sai sự thật',
  'Xúc phạm hoặc quấy rối',
  'Lộ thông tin nội bộ',
];

/// Ghép lý do gợi ý (nếu chọn) và ghi chú tự viết thành lý do gửi lên máy chủ (một chuỗi tự do).
String socialComposeReportReason(String? suggested, String note) {
  final chip = suggested?.trim() ?? '';
  final extra = note.trim();
  if (chip.isEmpty) return extra;
  if (extra.isEmpty) return chip;
  return '$chip: $extra';
}

/// Câu lỗi kiểm tra lý do báo cáo (web `reportReasonError`); null khi hợp lệ.
String? socialReportReasonError(String reason) {
  final text = reason.trim();
  if (text.isEmpty) return 'Hãy chọn hoặc nhập lý do báo cáo.';
  if (text.length < socialReportReasonMin) return 'Lý do cần tối thiểu $socialReportReasonMin ký tự.';
  if (text.length > socialReportReasonMax) return 'Lý do tối đa $socialReportReasonMax ký tự.';
  return null;
}

// -------------------------------------------------------------------------------------------------- Cài đặt

/// Cài đặt Mạng nội bộ (contracts `SocialSettings`).
class SocialSettings {
  /// Bài trên Tường công ty của người không phải kiểm duyệt viên cần duyệt.
  final bool wallRequireApproval;

  const SocialSettings({this.wallRequireApproval = false});

  factory SocialSettings.fromJson(Map<String, dynamic> json) =>
      SocialSettings(wallRequireApproval: json['wallRequireApproval'] == true);
}

// ----------------------------------------------------------------------------------------------------- Nhóm

/// Quyền của người xem với nhóm (contracts `SocialGroupCapabilities`).
class SocialGroupCapabilities {
  final bool canPost;
  final bool canManage;
  final bool canDelete;
  final bool canJoin;
  final bool canRequestJoin;
  final bool canLeave;
  final bool canReport;
  final bool canPrioritize;

  const SocialGroupCapabilities({
    this.canPost = false,
    this.canManage = false,
    this.canDelete = false,
    this.canJoin = false,
    this.canRequestJoin = false,
    this.canLeave = false,
    this.canReport = false,
    this.canPrioritize = false,
  });

  factory SocialGroupCapabilities.fromJson(Map<String, dynamic> json) => SocialGroupCapabilities(
        canPost: json['canPost'] == true,
        canManage: json['canManage'] == true,
        canDelete: json['canDelete'] == true,
        canJoin: json['canJoin'] == true,
        canRequestJoin: json['canRequestJoin'] == true,
        canLeave: json['canLeave'] == true,
        canReport: json['canReport'] == true,
        canPrioritize: json['canPrioritize'] == true,
      );
}

/// Chi tiết nhóm (contracts `SocialGroupDetail`). [access] `preview`: nhóm riêng tư, chỉ có tên và quyền.
class SocialGroupDetail {
  final String id;
  final String name;
  final String? description;
  final String privacy;
  final int memberCount;
  final String access;
  final String? myRole;
  final String? myJoinRequestId;
  final int adminCount;
  final int pendingJoinRequestCount;
  final String postPermission;
  final SocialGroupCapabilities capabilities;
  final List<SocialUserRef> memberPreview;

  const SocialGroupDetail({
    required this.id,
    required this.name,
    this.description,
    this.privacy = 'public',
    this.memberCount = 0,
    this.access = 'full',
    this.myRole,
    this.myJoinRequestId,
    this.adminCount = 0,
    this.pendingJoinRequestCount = 0,
    this.postPermission = 'all',
    this.capabilities = const SocialGroupCapabilities(),
    this.memberPreview = const [],
  });

  bool get isFull => access == 'full';
  bool get isMember => myRole != null;
  bool get isPrivate => privacy == 'private';

  factory SocialGroupDetail.fromJson(Map<String, dynamic> json) {
    final membership = json['myMembership'];
    final caps = json['capabilities'];
    return SocialGroupDetail(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      description: _text(json['description']),
      privacy: json['privacy']?.toString() ?? 'public',
      memberCount: _int(json['memberCount']),
      access: json['access']?.toString() ?? 'full',
      myRole: membership is Map ? _text(membership['role']) : null,
      myJoinRequestId: _text(json['myJoinRequestId']),
      adminCount: _int(json['adminCount']),
      pendingJoinRequestCount: _int(json['pendingJoinRequestCount']),
      postPermission: json['postPermission']?.toString() ?? 'all',
      capabilities: caps is Map
          ? SocialGroupCapabilities.fromJson(Map<String, dynamic>.from(caps))
          : const SocialGroupCapabilities(),
      memberPreview: _list(json['memberPreview'], SocialUserRef.fromJson),
    );
  }
}

/// Trả lời `POST /groups/:id/join` (contracts `JoinSocialGroupResponse`).
class SocialJoinResult {
  /// `joined` (nhóm công khai, đã vào) hoặc `requested` (nhóm riêng tư, chờ quản trị duyệt).
  final String result;
  final SocialGroupDetail group;

  const SocialJoinResult({required this.result, required this.group});

  bool get joined => result == 'joined';

  factory SocialJoinResult.fromJson(Map<String, dynamic> json) => SocialJoinResult(
        result: json['result']?.toString() ?? 'joined',
        group: SocialGroupDetail.fromJson(
          json['group'] is Map ? Map<String, dynamic>.from(json['group'] as Map) : const <String, dynamic>{},
        ),
      );
}

/// Một thành viên nhóm (contracts `SocialGroupMember`).
class SocialGroupMember {
  final SocialUserRef user;

  /// `admin` | `member`.
  final String role;
  final DateTime? joinedAt;

  const SocialGroupMember({required this.user, required this.role, this.joinedAt});

  bool get isAdmin => role == 'admin';

  factory SocialGroupMember.fromJson(Map<String, dynamic> json) => SocialGroupMember(
        user: _user(json['user']),
        role: json['role']?.toString() == 'admin' ? 'admin' : 'member',
        joinedAt: _date(json['joinedAt']),
      );
}

class SocialGroupMemberPage {
  final List<SocialGroupMember> items;
  final String? nextCursor;

  const SocialGroupMemberPage({this.items = const [], this.nextCursor});

  factory SocialGroupMemberPage.fromJson(Map<String, dynamic> json) => SocialGroupMemberPage(
        items: _list(json['items'], SocialGroupMember.fromJson),
        nextCursor: _text(json['nextCursor']),
      );
}

/// Yêu cầu tham gia nhóm (contracts `SocialJoinRequest`).
class SocialJoinRequest {
  final String id;
  final SocialUserRef user;
  final String? message;
  final DateTime? createdAt;

  const SocialJoinRequest({required this.id, required this.user, this.message, this.createdAt});

  factory SocialJoinRequest.fromJson(Map<String, dynamic> json) => SocialJoinRequest(
        id: json['id']?.toString() ?? '',
        user: _user(json['user']),
        message: _text(json['message']),
        createdAt: _date(json['createdAt']),
      );
}

class SocialJoinRequestPage {
  final List<SocialJoinRequest> items;
  final String? nextCursor;

  const SocialJoinRequestPage({this.items = const [], this.nextCursor});

  factory SocialJoinRequestPage.fromJson(Map<String, dynamic> json) => SocialJoinRequestPage(
        items: _list(json['items'], SocialJoinRequest.fromJson),
        nextCursor: _text(json['nextCursor']),
      );
}

// ------------------------------------------------------------------------------------------------ Sinh nhật

/// Một người có sinh nhật sắp tới (contracts `SocialBirthdayEntry`).
class SocialBirthdayEntry {
  final SocialUserRef user;
  final int day;
  final int month;

  /// Ngày sinh nhật sắp tới `YYYY-MM-DD`.
  final String date;

  /// 0 là hôm nay.
  final int daysUntil;
  final bool isToday;

  /// Tuổi tròn ở lần sinh nhật này; null khi HRM chưa có năm sinh.
  final int? age;

  const SocialBirthdayEntry({
    required this.user,
    required this.day,
    required this.month,
    required this.date,
    required this.daysUntil,
    required this.isToday,
    this.age,
  });

  factory SocialBirthdayEntry.fromJson(Map<String, dynamic> json) {
    final birthday = json['birthday'];
    final daysUntil = _int(json['daysUntil']);
    return SocialBirthdayEntry(
      user: _user(json['user']),
      day: birthday is Map ? _int(birthday['day']) : 0,
      month: birthday is Map ? _int(birthday['month']) : 0,
      date: json['date']?.toString() ?? '',
      daysUntil: daysUntil,
      isToday: json['isToday'] == true || daysUntil == 0,
      age: json['age'] is num ? (json['age'] as num).toInt() : null,
    );
  }
}

class SocialBirthdayMonth {
  final int year;
  final int month;
  final List<SocialBirthdayEntry> items;

  const SocialBirthdayMonth({required this.year, required this.month, this.items = const []});

  factory SocialBirthdayMonth.fromJson(Map<String, dynamic> json) => SocialBirthdayMonth(
        year: _int(json['year']),
        month: _int(json['month']),
        items: _list(json['items'], SocialBirthdayEntry.fromJson),
      );
}

/// Danh sách sinh nhật sắp tới theo tháng (contracts `SocialBirthdaysUpcoming`).
class SocialBirthdaysUpcoming {
  final String today;
  final List<SocialBirthdayMonth> groups;
  final int total;

  const SocialBirthdaysUpcoming({this.today = '', this.groups = const [], this.total = 0});

  factory SocialBirthdaysUpcoming.fromJson(Map<String, dynamic> json) => SocialBirthdaysUpcoming(
        today: json['today']?.toString() ?? '',
        groups: _list(json['groups'], SocialBirthdayMonth.fromJson),
        total: _int(json['total']),
      );
}

/// Nhãn ngày sinh nhật: "Hôm nay", "Ngày mai", "Còn N ngày".
String socialBirthdayWhen(SocialBirthdayEntry entry) {
  if (entry.isToday || entry.daysUntil <= 0) return 'Hôm nay';
  if (entry.daysUntil == 1) return 'Ngày mai';
  return 'Còn ${entry.daysUntil} ngày';
}

// ------------------------------------------------------------------------------------------------- Tìm kiếm

/// Độ dài truy vấn tìm kiếm (contracts `SOCIAL_SEARCH_QUERY_MIN` / `SOCIAL_SEARCH_QUERY_MAX`).
const int socialSearchQueryMin = 2;
const int socialSearchQueryMax = 100;

/// Truy vấn tìm kiếm đã cắt gọn và giới hạn độ dài; chuỗi rỗng khi chưa đủ ký tự để tìm.
String socialNormalizeSearchQuery(String raw) {
  var text = raw.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (text.length > socialSearchQueryMax) text = text.substring(0, socialSearchQueryMax).trim();
  return text.length < socialSearchQueryMin ? '' : text;
}

/// Kết quả tìm kiếm tổng hợp (contracts `SocialSearchOverview`): bài, người, nhóm.
class SocialSearchOverview {
  final String query;
  final List<SocialPost> posts;
  final List<SocialUserRef> people;
  final List<SocialGroupSummary> groups;

  const SocialSearchOverview({this.query = '', this.posts = const [], this.people = const [], this.groups = const []});

  bool get isEmpty => posts.isEmpty && people.isEmpty && groups.isEmpty;

  factory SocialSearchOverview.fromJson(Map<String, dynamic> json) => SocialSearchOverview(
        query: json['query']?.toString() ?? '',
        posts: _list(json['posts'], SocialPost.fromJson),
        people: _list(json['people'], SocialUserRef.fromJson),
        groups: _list(json['groups'], SocialGroupSummary.fromJson),
      );
}

// ------------------------------------------------------------------------------------------------ Nội dung

/// Chuyển HTML bài viết về chữ thuần để đưa vào ô sửa (giữ xuống dòng giữa đoạn).
String socialHtmlToPlain(String html) {
  return html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'</p>\s*<p[^>]*>', caseSensitive: false), '\n\n')
      .replaceAll(RegExp(r'</p>', caseSensitive: false), '\n')
      .replaceAll(RegExp(r'<[^>]*>', multiLine: true, caseSensitive: false), '')
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'")
      .replaceAll('&amp;', '&')
      .trim();
}

/// Chữ thuần thành HTML đoạn văn an toàn: escape ký tự đặc biệt, hai dòng trống tách đoạn, một xuống dòng là `<br>`.
String socialPlainToHtml(String text) {
  String escape(String s) => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;');
  final paragraphs = text.trim().split(RegExp(r'\n{2,}')).where((p) => p.trim().isNotEmpty);
  return paragraphs.map((p) => '<p>${escape(p.trim()).replaceAll('\n', '<br>')}</p>').join();
}
