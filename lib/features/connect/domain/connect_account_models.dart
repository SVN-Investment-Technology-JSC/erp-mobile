import '../../../core/utils/vn_phone.dart';
import '../data/api/connect_http.dart';

/// Mô hình CÀI ĐẶT phía khách (phần M1, theo web W1 `connect-settings.ts` + W0 `connect-account.ts` / `connect-account-auth.ts`).
/// Hai loại phiên: TÀI KHOẢN (thẻ `cid1`, route `account/*`, dùng chung mọi doanh nghiệp) và DOANH NGHIỆP (thẻ `cx1`, khách vãng lai
/// chưa có tài khoản: `me/privacy`, `PATCH me`, phiên thiết bị theo doanh nghiệp).

enum ConnectHistoryRetention { forever, y1, m6, m3, m1 }

enum ConnectAutoDelete { off, h24, d7, d30 }

const Map<ConnectHistoryRetention, String> kConnectHistoryRetentionWire = {
  ConnectHistoryRetention.forever: 'forever',
  ConnectHistoryRetention.y1: '1y',
  ConnectHistoryRetention.m6: '6m',
  ConnectHistoryRetention.m3: '3m',
  ConnectHistoryRetention.m1: '1m',
};

const Map<ConnectAutoDelete, String> kConnectAutoDeleteWire = {
  ConnectAutoDelete.off: 'off',
  ConnectAutoDelete.h24: '24h',
  ConnectAutoDelete.d7: '7d',
  ConnectAutoDelete.d30: '30d',
};

/// Khoá dịch của nhãn (đúng chữ web `CONNECT_HISTORY_RETENTION_LABELS` / `CONNECT_AUTO_DELETE_LABELS`).
const Map<ConnectHistoryRetention, String> kConnectHistoryRetentionLabel = {
  ConnectHistoryRetention.forever: 'connect.account.retention.forever',
  ConnectHistoryRetention.y1: 'connect.account.retention.1y',
  ConnectHistoryRetention.m6: 'connect.account.retention.6m',
  ConnectHistoryRetention.m3: 'connect.account.retention.3m',
  ConnectHistoryRetention.m1: 'connect.account.retention.1m',
};

const Map<ConnectAutoDelete, String> kConnectAutoDeleteLabel = {
  ConnectAutoDelete.off: 'connect.account.autodelete.off',
  ConnectAutoDelete.h24: 'connect.account.autodelete.24h',
  ConnectAutoDelete.d7: 'connect.account.autodelete.7d',
  ConnectAutoDelete.d30: 'connect.account.autodelete.30d',
};

T _oneOf<T>(Object? raw, Map<T, String> wire, T fallback) {
  for (final e in wire.entries) {
    if (e.value == raw) return e.key;
  }
  return fallback;
}

bool _bool(Object? v, bool fallback) => v is bool ? v : fallback;

/// "Tin nhắn & quyền riêng tư" (màn 11) + riêng tư vùng Cá nhân (`ConnectAccountPrivacy`).
class ConnectAccountPrivacy {
  const ConnectAccountPrivacy({
    this.readReceipts = true,
    this.typingIndicator = true,
    this.historyRetention = ConnectHistoryRetention.forever,
    this.autoDelete = ConnectAutoDelete.off,
    this.autoSaveMedia = false,
    this.discoverableByPhone = true,
    this.friendRequestsEveryone = true,
    this.diaryCommunity = false,
    this.showOnlineStatus = true,
    this.allowStrangerMessages = true,
    this.allowStrangerCalls = true,
    this.birthdayVisibility = ConnectBirthdayVisibility.dayMonth,
  });

  /// Vùng Cá nhân (như Zalo): người lạ nhắn tin / gọi được cho mình (mặc định bật; tắt → máy chủ 403 `stranger_messages_off`, gọi `stranger_calls_off`).
  final bool allowStrangerMessages;
  final bool allowStrangerCalls;

  /// Bạn bè thấy ngày sinh của mình tới đâu (`hidden` / `day_month` mặc định / `full`); người lạ không bao giờ thấy.
  final ConnectBirthdayVisibility birthdayVisibility;

  final bool readReceipts;
  final bool typingIndicator;
  final ConnectHistoryRetention historyRetention;
  final ConnectAutoDelete autoDelete;

  /// App: tự lưu ảnh/tệp NHẬN được vào máy (làm ở máy, xem `ConnectMediaAutoSave`).
  final bool autoSaveMedia;
  final bool discoverableByPhone;

  /// `friendRequests`: 'everyone' | 'nobody'.
  final bool friendRequestsEveryone;

  /// `diaryDefaultVisibility`: 'community' | 'private'.
  final bool diaryCommunity;
  final bool showOnlineStatus;

  /// Như web `normalizeAccountPrivacy`: thiếu khoá / sai kiểu thì về mặc định.
  factory ConnectAccountPrivacy.fromJson(Object? raw) {
    final j = asMap(raw);
    const d = ConnectAccountPrivacy();
    return ConnectAccountPrivacy(
      readReceipts: _bool(j['readReceipts'], d.readReceipts),
      typingIndicator: _bool(j['typingIndicator'], d.typingIndicator),
      historyRetention: _oneOf(j['historyRetention'], kConnectHistoryRetentionWire, d.historyRetention),
      autoDelete: _oneOf(j['autoDelete'], kConnectAutoDeleteWire, d.autoDelete),
      autoSaveMedia: _bool(j['autoSaveMedia'], d.autoSaveMedia),
      discoverableByPhone: _bool(j['discoverableByPhone'], d.discoverableByPhone),
      friendRequestsEveryone: j['friendRequests'] == 'nobody' ? false : true,
      diaryCommunity: j['diaryDefaultVisibility'] == 'community',
      showOnlineStatus: _bool(j['showOnlineStatus'], d.showOnlineStatus),
      allowStrangerMessages: _bool(j['allowStrangerMessages'], d.allowStrangerMessages),
      allowStrangerCalls: _bool(j['allowStrangerCalls'], d.allowStrangerCalls),
      birthdayVisibility: ConnectBirthdayVisibility.parse(j['birthdayVisibility']),
    );
  }

  Map<String, Object> toJson() => {
    'readReceipts': readReceipts,
    'typingIndicator': typingIndicator,
    'historyRetention': kConnectHistoryRetentionWire[historyRetention]!,
    'autoDelete': kConnectAutoDeleteWire[autoDelete]!,
    'autoSaveMedia': autoSaveMedia,
    'discoverableByPhone': discoverableByPhone,
    'friendRequests': friendRequestsEveryone ? 'everyone' : 'nobody',
    'diaryDefaultVisibility': diaryCommunity ? 'community' : 'private',
    'showOnlineStatus': showOnlineStatus,
    'allowStrangerMessages': allowStrangerMessages,
    'allowStrangerCalls': allowStrangerCalls,
    'birthdayVisibility': birthdayVisibility.wire,
  };

  /// Áp một bản sửa một phần (cùng khoá với máy chủ) — để giao diện đổi ngay trước khi máy chủ trả lời.
  ConnectAccountPrivacy apply(Map<String, Object> patch) => ConnectAccountPrivacy.fromJson({...toJson(), ...patch});
}

/// Mức chia sẻ ngày sinh với bạn bè (`ConnectBirthdayVisibility` của web, nhãn `CONNECT_BIRTHDAY_LABELS`).
enum ConnectBirthdayVisibility {
  hidden('hidden', 'Không chia sẻ'),
  dayMonth('day_month', 'Ngày và tháng'),
  full('full', 'Ngày, tháng và năm');

  const ConnectBirthdayVisibility(this.wire, this.label);
  final String wire;
  final String label;

  static ConnectBirthdayVisibility parse(Object? raw) => switch (raw) {
    'hidden' => ConnectBirthdayVisibility.hidden,
    'full' => ConnectBirthdayVisibility.full,
    _ => ConnectBirthdayVisibility.dayMonth,
  };
}

/// GET/PUT `me/privacy` (thẻ doanh nghiệp): quyền riêng tư + công ty có cho tự xoá / xuất PDF không.
class ConnectPrivacyState {
  const ConnectPrivacyState({required this.privacy, this.autoDeleteAllowed = true, this.exportAllowed = true, this.ready = true});
  final ConnectAccountPrivacy privacy;
  final bool autoDeleteAllowed;
  final bool exportAllowed;

  /// DB doanh nghiệp đã có cột quyền riêng tư (false: chỉ xem mặc định, lưu báo "chưa sẵn sàng").
  final bool ready;

  factory ConnectPrivacyState.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectPrivacyState(
      privacy: ConnectAccountPrivacy.fromJson(j['privacy']),
      autoDeleteAllowed: j['autoDeleteAllowed'] != false,
      exportAllowed: j['exportAllowed'] != false,
      ready: j['ready'] != false,
    );
  }
}

/// `ConnectAccountProfile` (chính chủ xem). [phone] dạng +84….
/// Cờ `emailVerificationRequired` đầu tiên có trong [maps] (theo thứ tự); null = không có (máy chủ cũ).
bool? emailVerificationFlagOf(List<Map<String, dynamic>> maps) {
  for (final m in maps) {
    final v = m['emailVerificationRequired'];
    if (v is bool) return v;
  }
  return null;
}

/// Cờ nhắc xác thực email đọc từ phản hồi PHIÊN tài khoản (đăng nhập / đăng ký / làm mới), dùng khi `account/me` không có trường này.
abstract final class ConnectEmailVerificationHint {
  static bool? session;

  /// Đọc từ thân phản hồi phiên (gốc hoặc `account`); không có thì giữ giá trị cũ.
  static void readSession(Map<String, dynamic> body) {
    final v = emailVerificationFlagOf([body, asMap(body['account'])]);
    if (v != null) session = v;
  }
}

class ConnectAccountProfile {
  const ConnectAccountProfile({
    required this.id,
    required this.displayName,
    this.avatarUrl,
    this.jobTitle,
    this.phone,
    this.phoneVerified = false,
    this.language = 'vi',
    this.hasPassword = true,
    this.email,
    this.emailVerified = false,
    this.emailSupported = false,
    this.emailVerificationRequired,
    this.fullName,
    this.dateOfBirth,
  });

  final String id;
  final String displayName;

  /// Họ tên đầy đủ và ngày sinh `YYYY-MM-DD` (chỉ chính chủ xem, sửa bằng `PATCH account/me`); tài khoản cũ có thể null.
  final String? fullName;
  final String? dateOfBirth;
  final String? avatarUrl;
  final String? jobTitle;
  final String? phone;
  final bool phoneVerified;
  final String language;
  final bool hasPassword;

  /// Email khôi phục (quên mật khẩu bằng email, docs/connect-chat-nhu-zalo.md mục 6); null = chưa có.
  final String? email;
  final bool emailVerified;

  /// Máy chủ đã có email khôi phục (trả `email` / `emailVerified` trong `account/me`); máy chủ cũ thì không hỏi email.
  final bool emailSupported;

  /// Máy chủ muốn NHẮC xác thực email (Super admin bật + có thư hệ thống; `emailVerificationRequired` trong hồ sơ). null = hồ sơ không có trường
  /// (máy chủ cũ: không nhắc; có thể lấy cờ từ phản hồi phiên, [ConnectEmailVerificationHint]). Chỉ để nhắc: không chặn tin nhắn, cuộc gọi, thông báo.
  final bool? emailVerificationRequired;

  /// Có email khôi phục đã xác nhận.
  bool get hasRecoveryEmail => (email ?? '').trim().isNotEmpty && emailVerified;

  /// Cần màn "Cập nhật email" (tài khoản cũ chưa có email đã xác nhận, máy chủ bật nhắc).
  bool get needsRecoveryEmail => emailSupported && (emailVerificationRequired ?? ConnectEmailVerificationHint.session ?? false) && !hasRecoveryEmail;

  factory ConnectAccountProfile.fromJson(Object? raw) {
    // Máy chủ có thể bọc `{ account }` hoặc trả thẳng (như web `unwrap`).
    final outer = asMap(raw);
    final j = outer['account'] is Map ? asMap(outer['account']) : outer;
    return ConnectAccountProfile(
      id: str(j['id']) ?? '',
      displayName: str(j['displayName']) ?? '',
      avatarUrl: str(j['avatarUrl']),
      jobTitle: str(j['jobTitle']),
      phone: str(j['phone']),
      phoneVerified: j['phoneVerified'] == true,
      language: j['language'] == 'en' ? 'en' : 'vi',
      hasPassword: j['hasPassword'] != false,
      email: str(j['email']) ?? str(asMap(outer['profile'])['email']),
      emailVerified: j['emailVerified'] == true || asMap(outer['profile'])['emailVerified'] == true,
      emailSupported: j['emailSupported'] == true || j.containsKey('emailVerified') || asMap(outer['profile']).containsKey('emailVerified'),
      emailVerificationRequired: emailVerificationFlagOf([j, asMap(outer['profile'])]),
      fullName: str(j['fullName']),
      dateOfBirth: str(j['dateOfBirth']),
    );
  }

  ConnectAccountProfile copyWith({
    String? displayName,
    String? avatarUrl,
    bool clearAvatar = false,
    String? jobTitle,
    String? phone,
    String? language,
    String? email,
    bool? emailVerified,
    String? fullName,
    String? dateOfBirth,
  }) => ConnectAccountProfile(
    id: id,
    displayName: displayName ?? this.displayName,
    avatarUrl: clearAvatar ? null : (avatarUrl ?? this.avatarUrl),
    jobTitle: jobTitle ?? this.jobTitle,
    phone: phone ?? this.phone,
    phoneVerified: phoneVerified,
    language: language ?? this.language,
    hasPassword: hasPassword,
    email: email ?? this.email,
    emailVerified: emailVerified ?? this.emailVerified,
    emailSupported: emailSupported,
    emailVerificationRequired: emailVerificationRequired,
    fullName: fullName ?? this.fullName,
    dateOfBirth: dateOfBirth ?? this.dateOfBirth,
  );
}

/// Một dòng vùng "Công việc" (`ConnectAccountCompany`): một doanh nghiệp khách đang làm việc cùng.
class ConnectAccountCompany {
  const ConnectAccountCompany({
    required this.tenantCode,
    required this.tenantName,
    this.logoUrl,
    this.unread = 0,
    this.lastMessagePreview,
    this.lastMessageAt,
    this.status = 'active',
    this.myCompanyName,
    this.accent,
  });

  final String tenantCode;
  final String tenantName;
  final String? logoUrl;

  /// Màu nhấn `--ept-accent` của doanh nghiệp (`#rrggbb`) để tô ô logo; null = mặc định ERP (công ty chưa chỉnh / máy chủ cũ).
  final String? accent;
  final int unread;
  final String? lastMessagePreview;
  final DateTime? lastMessageAt;

  /// 'active' | 'blocked' | 'left'.
  final String status;

  /// Tên công ty của CHÍNH khách theo CRM của doanh nghiệp (vd. "Cty Minh Phát").
  final String? myCompanyName;

  factory ConnectAccountCompany.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectAccountCompany(
      tenantCode: (str(j['tenantCode']) ?? '').toLowerCase(),
      tenantName: str(j['tenantName']) ?? str(j['tenantCode']) ?? '',
      logoUrl: str(j['logoUrl']),
      unread: j['unread'] is num ? (j['unread'] as num).toInt() : 0,
      lastMessagePreview: str(j['lastMessagePreview']),
      lastMessageAt: date(j['lastMessageAt']),
      status: str(j['status']) ?? 'active',
      myCompanyName: str(j['myCompanyName']),
      accent: str(j['accent']),
    );
  }

  static List<ConnectAccountCompany> listFrom(Object? raw) {
    final list = raw is Map ? raw['companies'] : raw;
    return [
      for (final c in asList(list))
        if ((str(asMap(c)['tenantCode']) ?? '').isNotEmpty) ConnectAccountCompany.fromJson(c),
    ];
  }
}

/// `ConnectAccountTerms`.
class ConnectAccountTerms {
  const ConnectAccountTerms({required this.version, required this.title, required this.body, this.acceptedVersion, this.acceptedAt});
  final String version;
  final String title;

  /// Markdown đơn giản.
  final String body;
  final String? acceptedVersion;
  final DateTime? acceptedAt;

  bool get accepted => acceptedVersion == version;

  factory ConnectAccountTerms.fromJson(Object? raw) {
    final outer = asMap(raw);
    final j = outer['terms'] is Map ? asMap(outer['terms']) : outer;
    return ConnectAccountTerms(
      version: str(j['version']) ?? '',
      title: str(j['title']) ?? '',
      body: str(j['body']) ?? '',
      acceptedVersion: str(j['acceptedVersion']),
      acceptedAt: date(j['acceptedAt']),
    );
  }
}

/// GET `account/me` (`ConnectAccountMeResponse`).
class ConnectAccountMe {
  const ConnectAccountMe({required this.account, this.companies = const [], this.privacy = const ConnectAccountPrivacy(), this.terms, this.canResetPasswordWithoutCurrent = false, this.personalEnabled = false});
  final ConnectAccountProfile account;
  final List<ConnectAccountCompany> companies;
  final ConnectAccountPrivacy privacy;
  final ConnectAccountTerms? terms;
  final bool canResetPasswordWithoutCurrent;
  final bool personalEnabled;

  /// Có phiên bản thoả thuận mới chưa đồng ý (dấu "!" ở Cài đặt).
  bool get termsOutdated => terms != null && terms!.version.isNotEmpty && !terms!.accepted;

  /// Phải nhập mật khẩu hiện tại khi đổi mật khẩu.
  bool get needsCurrentPassword => account.hasPassword && !canResetPasswordWithoutCurrent;

  factory ConnectAccountMe.fromJson(Object? raw) {
    final j = asMap(raw);
    // Email khôi phục: trong `account`, `profile` hoặc ngay gốc (máy chủ mới, platform 0045).
    final profile = asMap(j['profile']);
    final acc = asMap(j['account']);
    final email = str(acc['email']) ?? str(profile['email']) ?? str(j['email']);
    final emailVerified = acc['emailVerified'] == true || profile['emailVerified'] == true || j['emailVerified'] == true;
    final emailSupported = acc.containsKey('emailVerified') || profile.containsKey('emailVerified') || j.containsKey('emailVerified');
    // Nhắc xác thực email: cờ ở hồ sơ tài khoản (hoặc `profile` / gốc); vắng = máy chủ cũ (không nhắc).
    final verificationRequired = emailVerificationFlagOf([acc, profile, j]);
    return ConnectAccountMe(
      account: ConnectAccountProfile.fromJson({
        ...acc,
        'email': ?email,
        'emailVerified': emailVerified,
        'emailSupported': emailSupported,
        'emailVerificationRequired': ?verificationRequired,
      }),
      companies: ConnectAccountCompany.listFrom(j['companies']),
      privacy: ConnectAccountPrivacy.fromJson(j['privacy']),
      terms: j['terms'] is Map ? ConnectAccountTerms.fromJson(j['terms']) : null,
      canResetPasswordWithoutCurrent: j['canResetPasswordWithoutCurrent'] == true,
      personalEnabled: j['personalEnabled'] == true,
    );
  }

  ConnectAccountMe copyWith({ConnectAccountProfile? account, ConnectAccountPrivacy? privacy, ConnectAccountTerms? terms, List<ConnectAccountCompany>? companies}) => ConnectAccountMe(
    account: account ?? this.account,
    companies: companies ?? this.companies,
    privacy: privacy ?? this.privacy,
    terms: terms ?? this.terms,
    canResetPasswordWithoutCurrent: canResetPasswordWithoutCurrent,
    personalEnabled: personalEnabled,
  );
}

/// Một phiên đăng nhập (`ConnectAccountSessionView` của tài khoản; khách vãng lai: phiên thiết bị theo doanh nghiệp).
class ConnectAccountSessionView {
  const ConnectAccountSessionView({required this.id, required this.platform, required this.deviceLabel, this.lastUsedAt, this.current = false, this.biometric = false});
  final String id;
  final String platform;
  final String deviceLabel;
  final DateTime? lastUsedAt;
  final bool current;
  final bool biometric;

  factory ConnectAccountSessionView.fromJson(Object? raw) {
    final j = asMap(raw);
    final platform = str(j['platform']) ?? '';
    return ConnectAccountSessionView(
      id: str(j['id']) ?? '',
      platform: platform,
      deviceLabel: str(j['deviceLabel']) ?? (platform.isEmpty ? (str(j['userAgent']) ?? '') : platform),
      lastUsedAt: date(j['lastUsedAt']),
      current: j['current'] == true,
      biometric: j['biometric'] == true,
    );
  }

  static List<ConnectAccountSessionView> listFrom(Object? raw) {
    final list = raw is Map ? raw['sessions'] : raw;
    return [for (final s in asList(list)) if ((str(asMap(s)['id']) ?? '').isNotEmpty) ConnectAccountSessionView.fromJson(s)];
  }
}

/// `ConnectAccountLoginMethods`.
class ConnectAccountLoginMethods {
  const ConnectAccountLoginMethods({this.password = false, this.otpAvailable = false, this.qrPairing = false, this.biometricDevices = const []});
  final bool password;
  final bool otpAvailable;
  final bool qrPairing;
  final List<({String sessionId, String deviceLabel, DateTime? enabledAt})> biometricDevices;

  factory ConnectAccountLoginMethods.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectAccountLoginMethods(
      password: j['password'] == true,
      otpAvailable: j['otpAvailable'] == true,
      qrPairing: j['qrPairing'] == true,
      biometricDevices: [
        for (final d in asList(j['biometricDevices']))
          (sessionId: str(asMap(d)['sessionId']) ?? '', deviceLabel: str(asMap(d)['deviceLabel']) ?? '', enabledAt: date(asMap(d)['enabledAt'])),
      ],
    );
  }
}

/// Một ảnh/tệp trong "Dung lượng & lưu trữ" (`ConnectStorageItem`).
class ConnectStorageItem {
  const ConnectStorageItem({required this.attachmentId, required this.conversationId, required this.conversationTitle, required this.fileName, required this.sizeBytes, this.isImage = false, this.sent = false, this.createdAt});
  final String attachmentId;
  final String conversationId;
  final String conversationTitle;
  final String fileName;
  final int sizeBytes;
  final bool isImage;
  final bool sent;
  final DateTime? createdAt;

  factory ConnectStorageItem.fromJson(Object? raw) {
    final j = asMap(raw);
    return ConnectStorageItem(
      attachmentId: str(j['attachmentId']) ?? '',
      conversationId: str(j['conversationId']) ?? '',
      conversationTitle: str(j['conversationTitle']) ?? '',
      fileName: str(j['fileName']) ?? '',
      sizeBytes: j['sizeBytes'] is num ? (j['sizeBytes'] as num).toInt() : 0,
      isImage: j['isImage'] == true,
      sent: j['direction'] == 'sent',
      createdAt: date(j['createdAt']),
    );
  }
}

/// GET `chat/storage` (`ConnectStorageSummary`).
class ConnectStorageSummary {
  const ConnectStorageSummary({this.sentBytes = 0, this.receivedBytes = 0, this.sentCount = 0, this.receivedCount = 0, this.items = const [], this.truncated = false});
  final int sentBytes;
  final int receivedBytes;
  final int sentCount;
  final int receivedCount;
  final List<ConnectStorageItem> items;
  final bool truncated;

  factory ConnectStorageSummary.fromJson(Object? raw) {
    final j = asMap(raw);
    int n(Object? v) => v is num ? v.toInt() : 0;
    return ConnectStorageSummary(
      sentBytes: n(j['sentBytes']),
      receivedBytes: n(j['receivedBytes']),
      sentCount: n(j['sentCount']),
      receivedCount: n(j['receivedCount']),
      items: [for (final i in asList(j['items'])) ConnectStorageItem.fromJson(i)],
      truncated: j['truncated'] == true,
    );
  }
}

/// "Cuộc gọi & họp online": tuỳ chọn THEO MÁY (`ConnectCallDevicePrefs`), không gửi máy chủ.
class ConnectCallDevicePrefs {
  const ConnectCallDevicePrefs({this.micOnJoin = true, this.cameraOnJoin = false, this.ringtone = true});
  final bool micOnJoin;
  final bool cameraOnJoin;
  final bool ringtone;

  factory ConnectCallDevicePrefs.fromJson(Object? raw) {
    final j = asMap(raw);
    const d = ConnectCallDevicePrefs();
    return ConnectCallDevicePrefs(micOnJoin: _bool(j['micOnJoin'], d.micOnJoin), cameraOnJoin: _bool(j['cameraOnJoin'], d.cameraOnJoin), ringtone: _bool(j['ringtone'], d.ringtone));
  }

  Map<String, bool> toJson() => {'micOnJoin': micOnJoin, 'cameraOnJoin': cameraOnJoin, 'ringtone': ringtone};

  ConnectCallDevicePrefs copyWith({bool? micOnJoin, bool? cameraOnJoin, bool? ringtone}) =>
      ConnectCallDevicePrefs(micOnJoin: micOnJoin ?? this.micOnJoin, cameraOnJoin: cameraOnJoin ?? this.cameraOnJoin, ringtone: ringtone ?? this.ringtone);
}

/// Độ mạnh mật khẩu (màn 10), cùng luật web `connectPasswordStrength`: [score] 0–4, [ok] = đủ 8 ký tự.
({int score, String labelKey, bool ok}) connectPasswordStrength(String password) {
  const minLength = 8;
  final long = password.length >= minLength;
  final kinds = [
    RegExp(r'[a-zà-ỹđ]').hasMatch(password),
    RegExp(r'[A-ZÀ-ỸĐ]').hasMatch(password),
    RegExp(r'\d').hasMatch(password),
    RegExp(r'[^\p{L}\d]', unicode: true).hasMatch(password),
  ].where((k) => k).length;
  var score = (long ? 1 : 0) + (kinds - 1 < 0 ? 0 : kinds - 1);
  if (password.length >= 12 && score >= 3) score += 1;
  final clamped = password.isEmpty ? 0 : (score > 4 ? 4 : (score < 0 ? 0 : score));
  final labelKey = clamped >= 4
      ? 'connect.account.security.strength_strong'
      : (clamped == 3 ? 'connect.account.security.strength_good' : (clamped == 2 ? 'connect.account.security.strength_fair' : 'connect.account.security.strength_weak'));
  return (score: clamped, labelKey: labelKey, ok: long);
}

/// "XOÁ" (hoặc "XÓA", "XOA", không phân biệt hoa thường) — xác nhận xoá tài khoản, như web `isAccountDeleteConfirm`.
bool isConnectAccountDeleteConfirm(String value) => const ['XOÁ', 'XÓA', 'XOA'].contains(value.trim().toUpperCase());

/// Số đăng nhập hiện MỘT kiểu `0903123456` (10 số, liền; web `localPhoneLabel`); số không hợp lệ (dữ liệu cũ) giữ nguyên.
String connectDisplayPhone(String? phone) {
  if (phone == null || phone.isEmpty) return '';
  return vnPhoneLabel(phone);
}

/// Dung lượng dễ đọc (web `formatSize`).
String connectFormatSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(bytes < 10 * 1024 ? 1 : 0)} KB';
  if (bytes < 1024 * 1024 * 1024) return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
  return '${(bytes / 1024 / 1024 / 1024).toStringAsFixed(2)} GB';
}
