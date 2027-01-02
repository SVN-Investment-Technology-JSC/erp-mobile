import 'package:flutter/foundation.dart';

import 'connect_account.dart';
import 'connect_models.dart';
import 'connect_repositories.dart';

/// NHÂN VIÊN ERP LÀ KHÁCH CỦA DOANH NGHIỆP KHÁC bằng CHÍNH tài khoản ERP (web `docs/connect-tai-khoan-erp.md`, hợp đồng `connect-partner.ts`).
/// Nhân viên công ty A đang đăng nhập app mở link/QR/mã mời Connect của công ty B → vào chat của B ngay bằng phiên ERP: không tài khoản SĐT,
/// không đăng xuất. Mọi lời gọi đi cầu nối `/api/platform/v1/connect/partner/...` bằng `Authorization: Bearer <JWT nhân viên>`; app KHÔNG BAO
/// GIỜ cầm thẻ khách của B. Hội thoại hiện lẫn trong tab Khách hàng, chỉ tên (không nhãn phân biệt).

/// Gốc cầu nối (sau `/api/platform/v1/connect`).
const String kConnectPartnerRoot = 'partner';

/// Mã vùng Cá nhân (tenant hệ thống `ca-nhan`) khi đi qua cầu nối: chat với người ngoài ERP bằng số điện thoại (docs/connect-chat-nhu-zalo.md mục 4).
const String kConnectPersonalTenant = 'ca-nhan';

/// Loại đường dẫn mời ở cổng khách: link cá nhân/đồng nghiệp (`moi`), link/QR chung (`chung`), link nhóm (`nhom`).
const List<String> kConnectInviteKinds = ['moi', 'chung', 'nhom'];

/// Route KHÁCH dùng được qua cầu nối (`CONNECT_PARTNER_ROUTES`): cùng danh sách với máy chủ. Gọi đường ngoài danh sách thì máy chủ trả 404; app
/// chặn trước để lỗi rõ ràng (vd. đơn hàng, vùng Cá nhân). Gọi / vào phòng họp đi realtime-api (`connect-partner/<mã-dn>/calls`).
final List<RegExp> kConnectPartnerRoutes = [
  RegExp(r'^chat(/[A-Za-z0-9._~%-]+)*$'),
  RegExp(r'^me$'),
  RegExp(r'^me/notifications$'),
  RegExp(r'^push/config$'),
  RegExp(r'^devices(/remove)?$'),
  RegExp(r'^colleague-invites(/options|/[0-9a-fA-F-]{36})?$'),
  RegExp(r'^colleague-requests(/mine|/[0-9a-fA-F-]{36}/(approve|reject))?$'),
  RegExp(r'^colleagues$'),
  RegExp(r'^groups(/new-options)?$'),
  // Họp online phía khách (cấu hình, danh sách, tạo, xem, huỷ) và thiết bị mặc định khi gọi (29/12).
  RegExp(r'^meetings(/config|/[0-9a-fA-F-]{36}(/cancel)?)?$'),
  RegExp(r'^me/call-prefs$'),
];

/// Route thêm của vùng Cá nhân (`partner/ca-nhan/personal/...`): danh bạ, nhắn bằng số, chặn, nhóm, sự kiện, sinh nhật, Nhật ký của nhân viên
/// (`personal/social/*`, trang cá nhân, chia sẻ bài; docs/connect-mang-xa-hoi.md mục 13–14; công ty tắt → 404 `feature_disabled`).
final List<RegExp> kConnectPartnerPersonalRoutes = [
  RegExp(r'^personal/(home|friends|contacts/open|contacts/match|groups|events|birthdays)$'),
  RegExp(r'^personal/friends/[A-Za-z0-9._~%-]+(/[A-Za-z0-9._~%-]+)*$'),
  RegExp(r'^personal/blocks/[A-Za-z0-9._~%-]+$'),
  RegExp(r'^personal/diary(/[A-Za-z0-9._~%-]+)*$'),
  RegExp(r'^personal/social(/[A-Za-z0-9._~%-]+)*$'),
  // Trang cá nhân (ảnh bìa, giới thiệu) + chia sẻ bài vào chat (mục 14).
  RegExp(r'^personal/(profile|profile/cover|share-post)$'),
  RegExp(r'^personal/profiles/[A-Za-z0-9._~%-]+$'),
];

/// Đường (sau `partner/<mã-dn>/`, không có `?`) có dùng được qua cầu nối không (`partnerRouteAllowed`). Route `personal/*` chỉ của [kConnectPersonalTenant].
bool connectPartnerRouteAllowed(String path, {String? tenantCode}) {
  final clean = path.split('?').first.replaceAll(RegExp(r'^/+|/+$'), '');
  if (clean.isEmpty || clean.contains('..') || clean.contains('//')) return false;
  if (kConnectPartnerRoutes.any((p) => p.hasMatch(clean))) return true;
  return tenantCode?.toLowerCase() == kConnectPersonalTenant && kConnectPartnerPersonalRoutes.any((p) => p.hasMatch(clean));
}

final RegExp _tenantPattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');
final RegExp _codePattern = RegExp(r'^[A-Za-z0-9_-]{4,128}$');

/// Lời mời đã đọc từ link / QR / mã gõ tay. [tenantCode] null khi là mã gõ tay (ABC-7K2Q): máy chủ tự tra doanh nghiệp.
class ConnectPartnerInvite {
  const ConnectPartnerInvite({this.tenantCode, this.kind, required this.invitationCode, this.via = 'link'});
  final String? tenantCode;

  /// `moi` | `chung` | `nhom`; null với mã gõ tay.
  final String? kind;
  final String invitationCode;

  /// `link` | `qr` | `code` (lưu vết người mời).
  final String via;

  bool get isShortCode => tenantCode == null;

  Map<String, Object?> toJoinBody() => {
    if (tenantCode != null) 'tenantCode': tenantCode,
    'invitationCode': invitationCode,
    'via': via,
  };

  @override
  String toString() => 'ConnectPartnerInvite($tenantCode, $kind, $invitationCode, $via)';
}

/// `#<mã-dn>/<moi|chung|nhom>/<mã>[/qr|/code]` của trang ERP nhận lời mời (`parsePartnerAcceptHash`); sai dạng thì null.
ConnectPartnerInvite? parsePartnerAcceptHash(String hash) {
  final parts = hash.replaceFirst(RegExp(r'^#'), '').split('/').map((p) {
    try {
      return Uri.decodeComponent(p);
    } catch (_) {
      return '';
    }
  }).toList();
  if (parts.length < 3 || parts.length > 4) return null;
  final tenant = parts[0];
  final kind = parts[1];
  final code = parts[2];
  if (!_tenantPattern.hasMatch(tenant) || tenant.length > 63 || !kConnectInviteKinds.contains(kind) || !_codePattern.hasMatch(code)) return null;
  final via = parts.length == 4 ? parts[3] : 'link';
  if (via != 'qr' && via != 'code' && via != 'link') return null;
  return ConnectPartnerInvite(tenantCode: tenant, kind: kind, invitationCode: code, via: via);
}

/// Ô "Nhập link mời" (`parseConnectInviteInput`): link cổng khách `https://connect…/<mã-dn>/<moi|chung|nhom>/<mã>[?v=qr]`, đường tương đối
/// `<mã-dn>/moi/<mã>`, link `savinaerp://connect/...`, link trang ERP nhận lời mời `…/connect/nhan-loi-moi#…`, hoặc mã gõ tay (ABC-7K2Q).
/// Sai dạng thì null.
ConnectPartnerInvite? parseConnectInviteInput(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final short = text.length <= 9 ? normalizeInviteShortCode(text) : null;
  if (short != null) return ConnectPartnerInvite(invitationCode: short, via: 'code');
  final hashAt = text.indexOf('#');
  if (hashAt >= 0 && text.substring(0, hashAt).contains(kConnectPartnerAcceptPath)) return parsePartnerAcceptHash(text.substring(hashAt));
  var path = text;
  var via = 'link';
  if (RegExp(r'^(https?|savinaerp)://', caseSensitive: false).hasMatch(text)) {
    final uri = Uri.tryParse(text);
    if (uri == null) return null;
    path = uri.path;
    if (uri.queryParameters['v'] == 'qr') via = 'qr';
  }
  final parts = path.split(RegExp(r'[?#]')).first.replaceAll(RegExp(r'^/+|/+$'), '').split('/');
  if (parts.length != 3) return null;
  final parsed = parsePartnerAcceptHash('#${parts[0].toLowerCase()}/${parts[1]}/${parts[2]}');
  return parsed == null ? null : ConnectPartnerInvite(tenantCode: parsed.tenantCode, kind: parsed.kind, invitationCode: parsed.invitationCode, via: via);
}

/// Trang ERP nhận lời mời bằng tài khoản ERP (`CONNECT_PARTNER_ACCEPT_PATH`).
const String kConnectPartnerAcceptPath = '/connect/nhan-loi-moi';

/// Mã mục của hội thoại phía khách ở doanh nghiệp khác trong danh sách chat (`partnerItemId`): `p~<mã-dn>~<id>`.
String connectPartnerItemId(String tenantCode, String conversationId) => 'p~$tenantCode~$conversationId';

({String tenantCode, String conversationId})? parseConnectPartnerItemId(String id) {
  final m = RegExp(r'^p~([a-z0-9]+(?:-[a-z0-9]+)*)~(.+)$', caseSensitive: false).firstMatch(id);
  if (m == null || m.group(2)!.isEmpty) return null;
  return (tenantCode: m.group(1)!.toLowerCase(), conversationId: m.group(2)!);
}

/// `GET partner/preview`: "Tham gia (doanh nghiệp)?" trước khi bấm.
class ConnectPartnerPreview {
  const ConnectPartnerPreview({required this.tenantCode, required this.tenantName, this.invitationKind, this.invitationLabel, this.inviterName, this.requireApproval = false, this.hasInvitation = false, this.member = false, this.displayName = ''});
  final String tenantCode;
  final String tenantName;

  /// Lời mời còn hiệu lực (null ở máy chủ = hết hạn / đã dùng).
  final bool hasInvitation;

  /// `tenant` | `group` | `colleague`.
  final String? invitationKind;
  final String? invitationLabel;
  final String? inviterName;
  final bool requireApproval;

  /// Đã là khách của doanh nghiệp này bằng tài khoản ERP (vào lại được kể cả khi lời mời hết hạn).
  final bool member;

  /// Tên sẽ hiện với doanh nghiệp (tên ERP của mình).
  final String displayName;

  /// Còn bấm vào được không.
  bool get canJoin => hasInvitation || member;
}

/// `POST partner/join`.
class ConnectPartnerJoinResult {
  const ConnectPartnerJoinResult({required this.tenantCode, required this.tenantName, this.conversationId, this.directConversationId, this.pending = false, this.pendingKind, required this.customerId, this.created = false});
  final String tenantCode;
  final String tenantName;
  final String? conversationId;
  final String? directConversationId;
  final bool pending;

  /// `colleague` (chờ duyệt, chưa có hội thoại) | `group` (đã có 1-1 ở [directConversationId]).
  final String? pendingKind;
  final String customerId;
  final bool created;

  /// Hội thoại mở ngay sau khi vào (nhóm của link nhóm, hoặc 1-1); null khi phải chờ duyệt mà chưa có hội thoại nào.
  String? get openConversationId => conversationId ?? directConversationId;

  /// Câu ngắn khi phải chờ duyệt; null khi không chờ.
  String? get pendingText => !pending ? null : pendingKind == 'group' ? 'Đã gửi yêu cầu vào nhóm của $tenantName. Chờ duyệt.' : 'Đang chờ $tenantName duyệt.';

  ConnectPartnerTenant get tenant => ConnectPartnerTenant(tenantCode: tenantCode, tenantName: tenantName, customerId: customerId);
}

/// Một doanh nghiệp mình đang là khách (bằng tài khoản ERP), trừ công ty mình.
class ConnectPartnerTenant {
  const ConnectPartnerTenant({required this.tenantCode, required this.tenantName, required this.customerId, this.logoUrl, this.unread = 0});
  final String tenantCode;
  final String tenantName;
  final String? logoUrl;
  final int unread;

  /// Mã tài khoản khách của mình ở doanh nghiệp đó (cùng không gian với `senderId`/`people.id` trong DTO chat).
  final String customerId;

  /// Vùng Cá nhân (`{tenantCode:'ca-nhan', personal:true}`): chat với người ngoài ERP, không có thẻ ERP / đơn hàng / họp doanh nghiệp.
  bool get isPersonal => tenantCode == kConnectPersonalTenant;

  /// Phiên mang thông tin doanh nghiệp cho khung chat phía khách. KHÔNG có thẻ (`accessToken` rỗng): mọi lời gọi đi cầu nối bằng phiên ERP.
  CustomerSession asThreadSession({String displayName = ''}) =>
      CustomerSession(accountId: customerId, displayName: displayName, tenantCode: tenantCode, tenantName: tenantName, accessToken: '', logoUrl: logoUrl, verified: true);
}

/// Hội thoại của mình (phía KHÁCH) ở một doanh nghiệp khác.
class ConnectPartnerConversation {
  const ConnectPartnerConversation({required this.conversation, required this.tenant});
  final ConnectConversation conversation;
  final ConnectPartnerTenant tenant;

  String get tenantCode => tenant.tenantCode;
  String get customerId => tenant.customerId;

  /// Mã dòng trong danh sách chat (không trùng hội thoại khách của công ty mình).
  String get itemId => connectPartnerItemId(tenant.tenantCode, conversation.id);

  /// Vùng Cá nhân (`ca-nhan`): chat người quen / nhóm cá nhân, không phải doanh nghiệp.
  bool get isPersonal => tenant.isPersonal;

  /// Tên thật (trừ tên gợi nhớ): máy chủ đặt sẵn `title` = TÊN NGƯỜI (1-1 doanh nghiệp: người phụ trách → nhân viên nhắn gần nhất → tên doanh nghiệp;
  /// chat người quen: tên người kia), nhóm theo tên nhóm. Không còn "Kênh chính" mang tên doanh nghiệp.
  String get realTitle {
    final t = conversation.title.trim();
    return t.isEmpty ? tenant.tenantName : t;
  }

  /// Tên hiện ở danh sách / đầu khung: tên gợi nhớ (1-1) rồi mới tới tên thật. Không nhãn doanh nghiệp.
  String get title => !conversation.isGroup && conversation.hasAlias ? conversation.alias!.trim() : realTitle;

  ConnectPartnerConversation withConversation(ConnectConversation next) => ConnectPartnerConversation(conversation: next, tenant: tenant);
}

/// `GET partner/conversations`.
class ConnectPartnerConversations {
  const ConnectPartnerConversations({this.items = const [], this.unreadTotal = 0, this.tenants = const []});
  final List<ConnectPartnerConversation> items;
  final int unreadTotal;
  final List<ConnectPartnerTenant> tenants;
}

/// Lỗi đã biết của cầu nối (`CONNECT_PARTNER_ERRORS`).
abstract final class ConnectPartnerErrors {
  static const ownCompany = 'own_company';
  static const personalInvite = 'personal_invite';
  static const notReady = 'partner_not_ready';
  static const accountAlreadyLinked = 'account_already_linked';
  static const companyBlocked = 'company_blocked';
}

/// Cầu nối tài khoản ERP ↔ khách của doanh nghiệp khác. Bản thật gọi `/api/platform/v1/connect/partner` bằng phiên ERP; bản giả cho test / chế độ mock.
/// Mời đồng nghiệp ERP vào NHÓM của doanh nghiệp mình đang là khách (docs/connect-tai-khoan-erp.md mục 3.8): tối đa người mỗi lần.
const int kPartnerGroupInviteMax = 20;

/// Trạng thái một đồng nghiệp với nhóm: mời được / đã mời (vẫn mời lại được) / chờ trưởng nhóm duyệt / đã trong nhóm.
enum ConnectPartnerColleagueStatus { available, invited, pending, member }

ConnectPartnerColleagueStatus parsePartnerColleagueStatus(Object? raw) => switch (raw) {
  'invited' => ConnectPartnerColleagueStatus.invited,
  'pending' => ConnectPartnerColleagueStatus.pending,
  'member' => ConnectPartnerColleagueStatus.member,
  _ => ConnectPartnerColleagueStatus.available,
};

/// Một người trong danh bạ ERP công ty mình (`PartnerColleagueOption`).
class ConnectPartnerColleague {
  const ConnectPartnerColleague({required this.userId, required this.displayName, this.jobTitle, this.unitName, this.status = ConnectPartnerColleagueStatus.available});
  final String userId;
  final String displayName;
  final String? jobTitle;
  final String? unitName;
  final ConnectPartnerColleagueStatus status;

  /// Người đã trong nhóm hoặc đang chờ duyệt thì không chọn được.
  bool get selectable => status == ConnectPartnerColleagueStatus.available || status == ConnectPartnerColleagueStatus.invited;
}

/// `GET partner/group-invite-options`.
class ConnectPartnerGroupInviteOptions {
  const ConnectPartnerGroupInviteOptions({
    required this.canInvite,
    required this.requireApproval,
    required this.groupTitle,
    required this.tenantName,
    required this.companyName,
    this.colleagues = const [],
  });
  final bool canInvite;
  final bool requireApproval;
  final String groupTitle;
  final String tenantName;
  final String companyName;
  final List<ConnectPartnerColleague> colleagues;
}

/// `POST partner/group-invite` → đã gửi / bỏ qua.
class ConnectPartnerGroupInviteResult {
  const ConnectPartnerGroupInviteResult({required this.invited, required this.skipped, required this.requireApproval, this.expiresAt});
  final int invited;
  final int skipped;
  final bool requireApproval;
  final DateTime? expiresAt;
}

/// `GET partner/personal-profile`: số của mình cho người ngoài tìm (số di động trong Hồ sơ cá nhân), công tắc "Cho người khác tìm tôi bằng số",
/// [conflict] = số đó đã là tài khoản ERP Connect khác (gợi ý "Gộp tài khoản").
class ConnectPartnerPersonalProfile {
  const ConnectPartnerPersonalProfile({this.phone, this.phoneSource, this.discoverableByPhone = true, this.conflict = false});

  /// Dạng `0366820736`; null = chưa có số.
  final String? phone;

  /// `profile` | `account` | null.
  final String? phoneSource;
  final bool discoverableByPhone;
  final bool conflict;

  ConnectPartnerPersonalProfile copyWith({bool? discoverableByPhone}) =>
      ConnectPartnerPersonalProfile(phone: phone, phoneSource: phoneSource, discoverableByPhone: discoverableByPhone ?? this.discoverableByPhone, conflict: conflict);
}

abstract class ConnectPartnerRepository {
  Future<ConnectPartnerPreview> preview(String tenantCode, String invitationCode);

  /// Vào doanh nghiệp bằng tài khoản ERP. Xong thì socket nhân viên vào phòng khách mới (`connect.partner.refresh`) và thiết bị đăng ký push với doanh nghiệp đó.
  Future<ConnectPartnerJoinResult> join(ConnectPartnerInvite invite);

  /// Doanh nghiệp mình là khách (nhớ ngắn hạn; [force] đọc lại).
  Future<List<ConnectPartnerTenant>> tenants({bool force = false});

  Future<ConnectPartnerConversations> conversations();

  /// Một hội thoại theo mã (`partner/<mã-dn>/chat/conversations/<id>`).
  Future<ConnectPartnerConversation> conversation(String tenantCode, String conversationId);

  /// Chat phía KHÁCH của doanh nghiệp [tenantCode] qua cầu nối (cùng [ConnectChatRepository] với app khách).
  ConnectChatRepository chatFor(String tenantCode);

  /// Lời gọi route khách tương đối (`groups/new-options`, `colleague-invites`…) của [tenantCode] qua cầu nối.
  Future<dynamic> call(String tenantCode, String method, String path, {Object? data, Map<String, dynamic>? query});

  /// Tín hiệu `connect.customer.changed` của mọi doanh nghiệp mình là khách (socket nhân viên): danh sách tải lại.
  Stream<void> changes();

  /// Đồng nghiệp công ty mình để mời vào nhóm [conversationId] của [tenantCode] (`partner/group-invite-options`), kèm trạng thái với nhóm.
  Future<ConnectPartnerGroupInviteOptions> groupInviteOptions(String tenantCode, String conversationId);

  /// Mời đồng nghiệp vào nhóm (`partner/group-invite`): máy chủ tạo link nhóm và báo chuông từng người ở ERP của mình.
  Future<ConnectPartnerGroupInviteResult> groupInvite(String tenantCode, String conversationId, List<String> userIds);

  /// Số của mình ở vùng Cá nhân + công tắc cho tìm bằng số (`GET partner/personal-profile`).
  Future<ConnectPartnerPersonalProfile> personalProfile();

  /// `PATCH partner/personal-profile { discoverableByPhone }`.
  Future<ConnectPartnerPersonalProfile> setPersonalDiscoverable(bool value);

  /// Đăng ký / gỡ FCM với từng doanh nghiệp (`partner/<mã-dn>/devices`, `devices/remove`).
  Future<void> registerDevice(String tenantCode, {required String token, required String platform});
  Future<void> unregisterDevice(String tenantCode, {required String token});
}

/// Việc phía tài khoản ERP mở từ ngoài app (link mời / QR, trang ERP nhận lời mời, bấm thông báo của doanh nghiệp khác) chờ màn ERP sẵn sàng.
class ConnectPartnerTarget {
  const ConnectPartnerTarget.invite(ConnectPartnerInvite this.invite) : tenantCode = null, conversationId = null;
  const ConnectPartnerTarget.open({required String this.tenantCode, required String this.conversationId}) : invite = null;
  final ConnectPartnerInvite? invite;
  final String? tenantCode;
  final String? conversationId;

  bool get isInvite => invite != null;

  @override
  String toString() => isInvite ? 'ConnectPartnerTarget.invite($invite)' : 'ConnectPartnerTarget.open($tenantCode, $conversationId)';
}

/// Hộp giữ [ConnectPartnerTarget] tới khi phiên nhân viên và màn ERP sẵn sàng (mở nguội bằng link / thông báo).
class ConnectPartnerLinkInbox {
  ConnectPartnerLinkInbox._();

  static final ValueNotifier<ConnectPartnerTarget?> pending = ValueNotifier<ConnectPartnerTarget?>(null);

  static void deliver(ConnectPartnerTarget target) => pending.value = target;

  static ConnectPartnerTarget? take() {
    final t = pending.value;
    pending.value = null;
    return t;
  }
}

/// Link trang ERP nhận lời mời (`https://<erp>/connect/nhan-loi-moi#<mã-dn>/<moi|chung|nhom>/<mã>[/qr]`, hoặc chỉ đường dẫn): null nếu không phải.
ConnectPartnerInvite? parsePartnerAcceptLink(String raw) {
  final text = raw.trim();
  final hashAt = text.indexOf('#');
  if (hashAt < 0) return null;
  final before = text.substring(0, hashAt);
  final path = before.startsWith('/') ? before : (Uri.tryParse(before)?.path ?? '');
  final isHttp = before.startsWith('/') || RegExp(r'^https?://', caseSensitive: false).hasMatch(before);
  if (!isHttp || path.replaceAll(RegExp(r'/+$'), '') != kConnectPartnerAcceptPath) return null;
  return parsePartnerAcceptHash(text.substring(hashAt));
}
