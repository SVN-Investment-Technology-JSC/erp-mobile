/// Logic thuần của họp bằng link (không phụ thuộc widget/mạng nên thử nghiệm được): phân tích link/mã cuộc họp, dựng link
/// chia sẻ, mô hình cuộc họp, trạng thái hiển thị, câu báo lỗi.
///
/// Link họp: `https://erp.svndts.com/meet/<mã>`. Mã ngẫu nhiên ~10-12 ký tự chữ-số; ở đây nhận 6-32 ký tự chữ-số (có thể
/// kèm `-`/`_`) để không phụ thuộc độ dài chính xác của máy chủ.
library;

const String kMeetingWebHost = 'erp.svndts.com';
const String kMeetingPathPrefix = '/meet/';

final RegExp _codeRegex = RegExp(r'^[A-Za-z0-9][A-Za-z0-9_-]{5,31}$');

/// Mã hợp lệ về mặt hình thức (chưa chắc tồn tại).
bool isValidMeetingCode(String code) => _codeRegex.hasMatch(code.trim());

/// Link chia sẻ của một cuộc họp.
String meetingLink(String code) => 'https://$kMeetingWebHost$kMeetingPathPrefix${Uri.encodeComponent(code.trim())}';

/// Lấy mã cuộc họp từ: link đầy đủ (`https://erp.svndts.com/meet/abc123XYZ9`, `http`, `savinaerp://meet/<mã>`), đường
/// dẫn (`/meet/<mã>`, kể cả kèm `?query`/`#...`) hoặc chính mã (người dùng gõ/dán). Trả `null` nếu không phải link họp của
/// hệ thống hay mã không hợp lệ. Link tới host khác bị từ chối (không mở link lạ trong app).
String? parseMeetingCode(String? input) {
  var raw = (input ?? '').trim();
  if (raw.isEmpty) return null;
  // Dán cả đoạn có chữ: lấy link họp đầu tiên.
  final embedded = RegExp(r'(?:https?://[^\s<>"]+|savinaerp://[^\s<>"]+)', caseSensitive: false).firstMatch(raw);
  if (embedded != null) raw = embedded.group(0)!;
  // Bỏ dấu câu cuối khi dán từ câu chữ.
  raw = raw.replaceAll(RegExp(r'[.,;:!?)\]]+$'), '');

  String path;
  if (raw.startsWith('/')) {
    path = raw;
  } else if (raw.contains('://')) {
    final uri = Uri.tryParse(raw);
    if (uri == null) return null;
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https' || scheme == 'http') {
      if (uri.host.toLowerCase() != kMeetingWebHost) return null;
      path = uri.path;
    } else if (scheme == 'savinaerp') {
      // savinaerp://meet/<mã> (host = meet) hoặc savinaerp:///meet/<mã>.
      path = uri.host.isNotEmpty ? '/${uri.host}${uri.path}' : uri.path;
    } else {
      return null;
    }
  } else if (raw.toLowerCase().startsWith('$kMeetingWebHost/')) {
    // Dán thiếu "https://".
    path = raw.substring(kMeetingWebHost.length);
  } else {
    return isValidMeetingCode(raw) ? raw : null;
  }
  return _codeFromPath(path);
}

String? _codeFromPath(String path) {
  var p = path;
  final cut = p.indexOf(RegExp(r'[?#]'));
  if (cut >= 0) p = p.substring(0, cut);
  final segments = p.split('/').where((s) => s.isNotEmpty).toList();
  if (segments.length != 2 || segments.first.toLowerCase() != 'meet') return null;
  final code = Uri.decodeComponent(segments[1]).trim();
  return isValidMeetingCode(code) ? code : null;
}

/// Đường dẫn web `/meet/<mã>` (đã chuẩn hoá bởi `DeepLinkService`) → mã, hoặc `null`.
String? meetingCodeFromWebPath(String? webPath) {
  if (webPath == null || !webPath.startsWith('/')) return null;
  return _codeFromPath(webPath);
}

/// Trạng thái hiển thị một cuộc họp trong danh sách.
enum MeetingStatus { revoked, expired, now, upcoming, open }

/// Vai của người xem với cuộc họp (máy chủ `role`): chủ phòng (người tạo), người được mời, hay chỉ biết link.
enum MeetingRole { owner, invited, link }

MeetingRole? _roleOf(Object? raw) => switch (raw?.toString().trim().toLowerCase()) {
  'owner' => MeetingRole.owner,
  'invited' => MeetingRole.invited,
  'link' || 'guest-link' => MeetingRole.link,
  _ => null,
};

/// Có giờ bắt đầu mà chưa đặt giờ kết thúc: gợi ý kết thúc sau chừng này phút (máy chủ `MEETING_DEFAULT_DURATION_MINUTES`).
const int kMeetingDefaultDurationMinutes = 60;

/// Số người được mời tối đa của một cuộc họp (không tính người tạo; máy chủ `MEETING_PARTICIPANTS_MAX`).
const int kMeetingParticipantsMax = 200;

/// Giờ kết thúc sau khi chọn giờ bắt đầu: giữ giờ đã chọn, chưa có thì bắt đầu + [kMeetingDefaultDurationMinutes] phút.
DateTime meetingEndAfterStartPicked(DateTime start, DateTime? end) => end ?? start.add(const Duration(minutes: kMeetingDefaultDurationMinutes));

/// Kiểm tra giờ bắt đầu/kết thúc: kết thúc cần có bắt đầu và phải sau bắt đầu. Trả câu lỗi hoặc `null` nếu hợp lệ.
String? validateMeetingRange(DateTime? start, DateTime? end) {
  if (end == null) return null;
  if (start == null) return 'Vui lòng chọn giờ bắt đầu trước giờ kết thúc.';
  if (!end.isAfter(start)) return 'Giờ kết thúc phải sau giờ bắt đầu.';
  return null;
}

/// Người được mời vào cuộc họp (máy chủ `MeetingParticipantView`).
class MeetingParticipant {
  const MeetingParticipant({required this.userId, required this.name, this.positionName, this.unitName});

  final String userId;
  final String name;
  final String? positionName;
  final String? unitName;

  /// Chức danh · phòng ban (bỏ phần trống); rỗng nếu không có cả hai.
  String get detail => [positionName, unitName].map((e) => (e ?? '').trim()).where((e) => e.isNotEmpty).join(' · ');

  static String? _opt(Object? v) {
    final t = v?.toString().trim() ?? '';
    return t.isEmpty ? null : t;
  }

  static MeetingParticipant? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final id = (raw['userId'] ?? raw['id'])?.toString().trim() ?? '';
    if (id.isEmpty) return null;
    final name = (raw['name'] ?? raw['fullName'] ?? raw['displayName'])?.toString().trim() ?? '';
    return MeetingParticipant(userId: id, name: name.isEmpty ? id : name, positionName: _opt(raw['positionName']), unitName: _opt(raw['unitName']));
  }
}

/// Cuộc họp (`POST /meetings`, `GET /meetings/mine`, `GET /meetings/by-code/:code`).
class MeetingInfo {
  const MeetingInfo({
    required this.id,
    required this.code,
    required this.title,
    required this.createdBy,
    this.url = '',
    this.description = '',
    this.scheduledAt,
    this.endAt,
    this.createdAt,
    this.revokedAt,
    this.expiresAt,
    this.canManage,
    this.creatorName = '',
    this.lastUsedAt,
    this.allowGuests = false,
    this.guestUrl = '',
    this.role,
    this.participants = const [],
  });

  final String id;
  final String code;
  final String title;
  final String createdBy;
  final String url;
  final String description;
  final DateTime? scheduledAt;

  /// Giờ kết thúc dự kiến (sau [scheduledAt]); chỉ để hiển thị/thông báo.
  final DateTime? endAt;
  final DateTime? createdAt;
  final DateTime? revokedAt;
  final DateTime? expiresAt;

  /// Máy chủ nói rõ mình có quản lý được không; thiếu thì suy từ `createdBy`.
  final bool? canManage;
  final String creatorName;
  final DateTime? lastUsedAt;

  /// Khách (người ngoài, không tài khoản) được vào bằng [guestUrl] trên trình duyệt.
  final bool allowGuests;

  /// Link cho khách (`/meet/<mã>?org=<id công ty>`); máy chủ chỉ trả cho người tạo khi đang bật cho khách.
  final String guestUrl;

  /// Vai của người xem (máy chủ `role`); máy chủ cũ không gửi thì suy từ `isOwner`/`canManage`, thiếu cả hai thì `null`.
  final MeetingRole? role;

  /// Người được mời (không gồm người tạo).
  final List<MeetingParticipant> participants;

  /// Link chia sẻ: ưu tiên link máy chủ trả (đúng tên miền), không có thì dựng từ mã.
  String get link => url.trim().isNotEmpty ? url.trim() : meetingLink(code);

  bool isMine(String me) => canManage ?? (role != null ? role == MeetingRole.owner : createdBy.toLowerCase() == me.toLowerCase());

  /// Vai để hiển thị: [role] của máy chủ, không có thì chủ phòng nếu [isMine], còn lại là người được mời.
  MeetingRole roleFor(String me) => role ?? (isMine(me) ? MeetingRole.owner : MeetingRole.invited);

  static DateTime? _date(Object? v) => v is String && v.isNotEmpty ? DateTime.tryParse(v)?.toLocal() : null;

  static MeetingInfo? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final m = raw['meeting'] is Map ? raw['meeting'] as Map : raw;
    final code = (m['code'] ?? m['meetingCode'])?.toString().trim() ?? '';
    final id = m['id']?.toString().trim() ?? '';
    if (code.isEmpty && id.isEmpty) return null;
    final owner = m['isOwner'] is bool ? m['isOwner'] as bool : (m['canManage'] is bool ? m['canManage'] as bool : null);
    final rawParticipants = m['participants'];
    return MeetingInfo(
      id: id.isEmpty ? code : id,
      code: code,
      title: (m['title'] ?? m['name'])?.toString().trim() ?? '',
      createdBy: (m['createdBy'] ?? m['hostId'] ?? m['ownerId'])?.toString() ?? '',
      url: m['url']?.toString() ?? '',
      description: m['description']?.toString() ?? '',
      scheduledAt: _date(m['scheduledAt']),
      endAt: _date(m['endAt']),
      createdAt: _date(m['createdAt']),
      revokedAt: _date(m['revokedAt']),
      expiresAt: _date(m['expiresAt']),
      canManage: owner,
      lastUsedAt: _date(m['lastUsedAt']),
      creatorName: (m['createdByName'] ?? m['creatorName'])?.toString() ?? '',
      allowGuests: m['allowGuests'] == true,
      guestUrl: m['guestUrl']?.toString().trim() ?? '',
      role: _roleOf(m['role']) ?? (owner == null ? null : (owner ? MeetingRole.owner : MeetingRole.invited)),
      participants: rawParticipants is List ? rawParticipants.map(MeetingParticipant.tryParse).whereType<MeetingParticipant>().toList() : const [],
    );
  }

  /// Trạng thái: thu hồi/hết hạn trước; có giờ dự kiến thì "đang diễn ra" trong khoảng [nowWindow] quanh giờ đó (mặc định
  /// từ 15 phút trước đến 3 giờ sau), "sắp tới" khi còn sớm hơn, quá hạn thì coi như phòng mở (cuộc họp mở bất kỳ lúc nào).
  MeetingStatus statusAt(DateTime now, {Duration before = const Duration(minutes: 15), Duration after = const Duration(hours: 3)}) {
    if (revokedAt != null) return MeetingStatus.revoked;
    if (expiresAt != null && !expiresAt!.isAfter(now)) return MeetingStatus.expired;
    final at = scheduledAt;
    if (at == null) return MeetingStatus.open;
    if (now.isBefore(at.subtract(before))) return MeetingStatus.upcoming;
    final end = endAt != null && endAt!.isAfter(at) ? endAt! : at.add(after);
    if (now.isBefore(end)) return MeetingStatus.now;
    return MeetingStatus.open;
  }
}

/// Thứ tự "Cuộc họp của tôi": sắp tới theo giờ gần nhất trước, rồi cuộc không có giờ / đã qua theo ngày tạo mới nhất trước;
/// cuộc đã thu hồi/hết hạn xuống cuối. [revoked] ẩn hẳn khi [hideRevoked].
List<MeetingInfo> sortMeetings(Iterable<MeetingInfo> items, DateTime now, {bool hideRevoked = true}) {
  int rank(MeetingInfo m) {
    switch (m.statusAt(now)) {
      case MeetingStatus.now:
        return 0;
      case MeetingStatus.upcoming:
        return 1;
      case MeetingStatus.open:
        return 2;
      case MeetingStatus.expired:
      case MeetingStatus.revoked:
        return 3;
    }
  }

  final list = items.where((m) => !hideRevoked || m.revokedAt == null).toList();
  list.sort((a, b) {
    final ra = rank(a), rb = rank(b);
    if (ra != rb) return ra.compareTo(rb);
    if (ra == 1 || ra == 0) {
      final ta = a.scheduledAt ?? now, tb = b.scheduledAt ?? now;
      return ta.compareTo(tb);
    }
    final ca = a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    final cb = b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
    return cb.compareTo(ca);
  });
  return list;
}

/// Giờ dự kiến hiển thị `HH:mm dd/MM/yyyy` (giờ máy).
String formatMeetingTime(DateTime at) {
  String p(int v) => v.toString().padLeft(2, '0');
  return '${p(at.hour)}:${p(at.minute)} ${p(at.day)}/${p(at.month)}/${at.year}';
}

/// Khoảng giờ họp: `09:00 – 10:00 02/01/2030` (cùng ngày) hoặc đủ ngày giờ hai đầu; không có kết thúc thì chỉ giờ bắt đầu.
String formatMeetingRange(DateTime start, DateTime? end) {
  if (end == null) return formatMeetingTime(start);
  String p(int v) => v.toString().padLeft(2, '0');
  if (start.year == end.year && start.month == end.month && start.day == end.day) {
    return '${p(start.hour)}:${p(start.minute)} – ${formatMeetingTime(end)}';
  }
  return '${formatMeetingTime(start)} – ${formatMeetingTime(end)}';
}

/// Kiểm tra tên cuộc họp: bắt buộc, tối đa 200 ký tự. Trả câu lỗi hoặc `null` nếu hợp lệ.
String? validateMeetingTitle(String? title) {
  final t = (title ?? '').trim();
  if (t.isEmpty) return 'Vui lòng nhập tên cuộc họp.';
  if (t.length > 120) return 'Tên cuộc họp tối đa 120 ký tự.';
  return null;
}

/// Câu báo khi không vào được cuộc họp (không lộ khác biệt giữa "không tồn tại" và "khác công ty").
String meetingErrorText(String? code, {String? serverMessage}) {
  switch (code) {
    case 'not_found':
      return 'Cuộc họp không tồn tại hoặc bạn không có quyền.';
    case 'forbidden':
      // Máy chủ: đã bị chủ phòng mời ra khỏi phiên họp này (tới khi phòng đóng).
      return 'Bạn đã bị chủ phòng mời ra khỏi cuộc họp này.';
    case 'revoked':
    case 'gone':
      return 'Link cuộc họp đã bị thu hồi hoặc hết hạn.';
    case 'rate_limited':
      return 'Bạn thao tác quá nhanh, vui lòng thử lại sau ít phút.';
    case 'not_supported':
      return 'Tính năng họp chưa được bật cho công ty của bạn.';
    case 'too_many':
      return 'Cuộc họp đã đủ số người tối đa.';
    case 'busy':
      return 'Bạn đang trong một cuộc gọi khác.';
    case 'unavailable':
      return 'Chưa kết nối máy chủ, vui lòng kiểm tra mạng rồi thử lại.';
  }
  final msg = serverMessage?.trim() ?? '';
  return msg.isNotEmpty ? msg : 'Không vào được cuộc họp, vui lòng thử lại.';
}

/// Nội dung chia sẻ qua share sheet.
/// Lời mời cho KHÁCH: link khách, nhắc là không cần tài khoản hay cài app.
String meetingGuestShareText(MeetingInfo m) {
  final b = StringBuffer('Mời bạn tham gia cuộc họp: ${m.title}');
  final at = m.scheduledAt;
  if (at != null) b.write('\nThời gian: ${formatMeetingRange(at, m.endAt)}');
  b.write('\nMở link, nhập tên rồi vào họp ngay trên trình duyệt (không cần tài khoản hay cài ứng dụng):');
  b.write('\n${m.guestUrl}');
  return b.toString();
}

/// Link họp dành cho KHÁCH (`/meet/<mã>?org=<uuid>`, đường dẫn web hoặc link đầy đủ). Máy chưa đăng nhập bấm link này thì mở trình duyệt để
/// vào như khách, không đòi đăng nhập app.
bool isGuestMeetingLink(String? input) {
  final raw = (input ?? '').trim();
  if (raw.isEmpty) return false;
  final uri = Uri.tryParse(raw.startsWith('/') ? 'https://$kMeetingWebHost$raw' : raw);
  if (uri == null) return false;
  if (uri.host.isNotEmpty && uri.host.toLowerCase() != kMeetingWebHost) return false;
  final org = uri.queryParameters['org'] ?? '';
  final uuid = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$', caseSensitive: false);
  return parseMeetingCode(uri.path) != null && uuid.hasMatch(org);
}

String meetingShareText(MeetingInfo m) {
  final b = StringBuffer('Mời bạn tham gia cuộc họp: ${m.title}');
  final at = m.scheduledAt;
  if (at != null) b.write('\nThời gian: ${formatMeetingRange(at, m.endAt)}');
  b.write('\n${m.link}');
  return b.toString();
}
