/// Logic thuần cho tính năng "báo / bắt buộc cập nhật" (không phụ thuộc plugin/Flutter) để unit test được.
///
/// Nguồn chính là cấu hình do Super admin đặt (`GET /api/platform/v1/public/mobile-app-version`); Google Play In-App
/// Updates (Android, chỉ khi cài từ Play) và iTunes lookup (iOS) là nguồn phụ. Xem `docs/cap-nhat-phien-ban.md`.
library;

/// Khoảng tối thiểu giữa hai lần TỰ kiểm (mở app / quay lại từ nền), chỉ để chống gọi dồn. Kiểm lỗi thì không tính.
const Duration kAppUpdateCheckInterval = Duration(minutes: 5);

/// "Để sau" mặc định khi cấu hình không nói (Super admin chỉnh `snoozeHours`).
const Duration kDefaultUpdateSnooze = Duration(hours: 24);

/// Android: bản đã chậm từ ngần này ngày trở lên thì dùng cập nhật *immediate* (nếu Play cho phép).
const int kImmediateStalenessDays = 7;

/// Android: mức ưu tiên (đặt qua Play Developer API, 0–5) từ ngần này trở lên thì dùng *immediate*.
const int kImmediatePriority = 4;

/// Loại gói đẩy "có bản mới" do máy chủ gửi (data `type`).
const String kAppUpdatePushType = 'app.update';

/// Tách "1.2.10+28" / "v1.2.10-beta" thành [1, 2, 10]. Phần không phải số bị bỏ qua.
List<int> parseVersion(String raw) {
  var s = raw.trim();
  if (s.startsWith('v') || s.startsWith('V')) s = s.substring(1);
  // Bỏ số build (+28) và hậu tố pre-release (-beta).
  s = s.split('+').first.split('-').first.trim();
  if (s.isEmpty) return const [];
  return s.split('.').map((p) {
    final m = RegExp(r'^\d+').firstMatch(p.trim());
    return m == null ? 0 : int.parse(m.group(0)!);
  }).toList();
}

/// So sánh hai phiên bản theo từng số: âm nếu [a] < [b], 0 nếu bằng, dương nếu [a] > [b].
/// "1.2" == "1.2.0"; "1.2.10" > "1.2.9".
int compareVersions(String a, String b) {
  final pa = parseVersion(a);
  final pb = parseVersion(b);
  final n = pa.length > pb.length ? pa.length : pb.length;
  for (var i = 0; i < n; i++) {
    final x = i < pa.length ? pa[i] : 0;
    final y = i < pb.length ? pb[i] : 0;
    if (x != y) return x < y ? -1 : 1;
  }
  return 0;
}

/// Bản [store] mới hơn bản đang chạy [current]? Chuỗi rỗng/không đọc được thì coi như không.
bool isNewerVersion(String store, String current) {
  if (parseVersion(store).isEmpty || parseVersion(current).isEmpty) return false;
  return compareVersions(store, current) > 0;
}

/// Một bản cụ thể: phiên bản marketing + số build (Android = versionCode, iOS = CFBundleVersion). Build `null` = không biết.
class AppBuild {
  const AppBuild(this.version, [this.build]);

  final String version;
  final int? build;

  bool get isValid => parseVersion(version).isNotEmpty;

  /// "1.4.0 (31)" / "1.4.0".
  String get label => build == null ? version : '$version ($build)';

  /// Khoá dùng cho "Để sau" theo phiên bản.
  String get key => build == null ? version : '$version+$build';

  @override
  bool operator ==(Object other) => other is AppBuild && other.version == version && other.build == build;

  @override
  int get hashCode => Object.hash(version, build);

  @override
  String toString() => 'AppBuild($label)';
}

/// So theo phiên bản rồi theo build. Build chỉ được so khi CẢ HAI đều biết (iOS store thường không có build).
int compareBuilds(AppBuild a, AppBuild b) {
  final byVersion = compareVersions(a.version, b.version);
  if (byVersion != 0) return byVersion;
  if (a.build == null || b.build == null) return 0;
  return a.build!.compareTo(b.build!);
}

/// Bản đang chạy [current] cũ hơn [target]? Một trong hai không hợp lệ → không.
bool isOlderThan(AppBuild current, AppBuild target) {
  if (!current.isValid || !target.isValid) return false;
  return compareBuilds(current, target) < 0;
}

/// Đã đủ [interval] kể từ lần kiểm THÀNH CÔNG trước chưa. Mốc ở tương lai (đổi giờ máy) thì cho kiểm lại.
bool shouldCheckNow({
  required DateTime? lastCheck,
  required DateTime now,
  Duration interval = kAppUpdateCheckInterval,
}) {
  if (lastCheck == null) return true;
  if (lastCheck.isAfter(now)) return true;
  return now.difference(lastCheck) >= interval;
}

/// Người dùng đã bấm "Để sau" cho đúng bản [offerKey] trong [snooze] gần đây?
bool isSnoozed({
  required String offerKey,
  required String? snoozedKey,
  required DateTime? snoozedAt,
  required DateTime now,
  Duration snooze = kDefaultUpdateSnooze,
}) {
  if (snoozedKey == null || snoozedAt == null || snoozedKey != offerKey) return false;
  if (snoozedAt.isAfter(now)) return false;
  return now.difference(snoozedAt) < snooze;
}

/// Cắt ghi chú phát hành cho gọn.
String truncateReleaseNotes(String? notes, {int maxChars = 1200}) {
  final s = (notes ?? '').trim();
  if (s.length <= maxChars) return s;
  return '${s.substring(0, maxChars).trimRight()}…';
}

/// Cấu hình một nền tảng từ endpoint của mình (Super admin đặt).
class AppReleaseChannel {
  const AppReleaseChannel({
    this.latestVersion,
    this.latestBuild,
    this.minVersion,
    this.minBuild,
    this.storeUrl,
    this.releaseNotes,
    this.promptEnabled = true,
    this.snoozeHours = 24,
  });

  final String? latestVersion;
  final int? latestBuild;
  final String? minVersion;
  final int? minBuild;
  final String? storeUrl;
  final String? releaseNotes;
  final bool promptEnabled;
  final int snoozeHours;

  AppBuild? get latest {
    final v = latestVersion;
    if (v == null || parseVersion(v).isEmpty) return null;
    return AppBuild(v, latestBuild);
  }

  AppBuild? get minimum {
    final v = minVersion;
    if (v == null || parseVersion(v).isEmpty) return null;
    return AppBuild(v, minBuild);
  }

  Duration get snooze => Duration(hours: snoozeHours.clamp(1, 720));
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

int? _int(Object? v) {
  if (v is int) return v >= 0 ? v : null;
  if (v is num) return v >= 0 ? v.toInt() : null;
  if (v is String) return int.tryParse(v.trim());
  return null;
}

/// Đọc khối [platform] (`android` / `ios`) từ JSON công khai. Thiếu khối → null. Giá trị sai bị bỏ qua từng trường.
AppReleaseChannel? parseReleaseChannel(Object? json, String platform) {
  if (json is! Map) return null;
  final block = json[platform];
  if (block is! Map) return null;
  final url = _str(block['storeUrl']);
  final hours = _int(block['snoozeHours']);
  return AppReleaseChannel(
    latestVersion: _str(block['latestVersion']),
    latestBuild: _int(block['latestBuild']),
    minVersion: _str(block['minVersion']),
    minBuild: _int(block['minBuild']),
    storeUrl: url != null && url.startsWith('https://') ? url : null,
    releaseNotes: _str(block['releaseNotes']),
    promptEnabled: block['promptEnabled'] is bool ? block['promptEnabled'] as bool : true,
    snoozeHours: hours == null || hours < 1 ? 24 : hours,
  );
}

/// Thông tin bản trên App Store lấy từ iTunes lookup.
class IosStoreRelease {
  const IosStoreRelease({required this.version, required this.trackViewUrl, this.releaseNotes});

  final String version;
  final String trackViewUrl;
  final String? releaseNotes;
}

/// Đọc kết quả `https://itunes.apple.com/lookup?bundleId=...`. Không có bản ghi hợp lệ → null.
IosStoreRelease? parseItunesLookup(Object? json) {
  if (json is! Map) return null;
  final results = json['results'];
  if (results is! List || results.isEmpty) return null;
  final first = results.first;
  if (first is! Map) return null;
  final version = first['version'];
  final url = first['trackViewUrl'];
  if (version is! String || version.trim().isEmpty) return null;
  if (url is! String || url.trim().isEmpty) return null;
  final notes = first['releaseNotes'];
  return IosStoreRelease(
    version: version.trim(),
    trackViewUrl: url.trim(),
    releaseNotes: notes is String ? notes : null,
  );
}

/// Trạng thái có bản mới theo Play (ánh xạ từ plugin để test không cần plugin thật).
enum PlayUpdateAvailability { unknown, notAvailable, available, inProgress }

/// Trạng thái tải/cài theo Play.
enum PlayInstallStatus { unknown, pending, downloading, downloaded, installing, installed, failed, canceled }

/// Ảnh chụp thông tin cập nhật từ Google Play.
class PlayUpdateState {
  const PlayUpdateState({
    required this.availability,
    this.installStatus = PlayInstallStatus.unknown,
    this.immediateAllowed = false,
    this.flexibleAllowed = false,
    this.stalenessDays,
    this.priority = 0,
    this.availableVersionCode,
  });

  final PlayUpdateAvailability availability;
  final PlayInstallStatus installStatus;
  final bool immediateAllowed;
  final bool flexibleAllowed;
  final int? stalenessDays;
  final int priority;
  final int? availableVersionCode;
}

/// Việc cần làm trên Android khi người dùng bấm "Cập nhật".
enum AndroidUpdateAction {
  /// Không cập nhật trong app được (cài ngoài Play, Play chưa thấy bản mới...): mở CH Play.
  openStore,

  /// Tải nền, người dùng vẫn dùng app; tải xong báo khởi động lại.
  flexible,

  /// Màn cập nhật toàn màn hình của Play.
  immediate,

  /// Bản đã tải xong từ trước nhưng chưa cài → khởi động lại để cài.
  completeDownloaded,

  /// Đang tải (flexible) — để yên.
  wait,
}

/// Chọn cách cập nhật trên Android theo Play. [required] = bản đang chạy dưới mức tối thiểu (ưu tiên immediate).
AndroidUpdateAction chooseAndroidUpdateAction(
  PlayUpdateState? s, {
  required bool required,
  int immediateStalenessDays = kImmediateStalenessDays,
  int immediatePriority = kImmediatePriority,
}) {
  if (s == null) return AndroidUpdateAction.openStore;
  if (s.installStatus == PlayInstallStatus.downloaded) return AndroidUpdateAction.completeDownloaded;
  const busy = {PlayInstallStatus.pending, PlayInstallStatus.downloading, PlayInstallStatus.installing};
  if (s.availability == PlayUpdateAvailability.inProgress) {
    if (busy.contains(s.installStatus)) return AndroidUpdateAction.wait;
    // Bản immediate bị bỏ dở: tiếp tục theo khuyến nghị của Google.
    return s.immediateAllowed ? AndroidUpdateAction.immediate : AndroidUpdateAction.openStore;
  }
  if (s.availability != PlayUpdateAvailability.available) return AndroidUpdateAction.openStore;
  final urgent = required || (s.stalenessDays ?? 0) >= immediateStalenessDays || s.priority >= immediatePriority;
  if (urgent && s.immediateAllowed) return AndroidUpdateAction.immediate;
  if (!required && s.flexibleAllowed) return AndroidUpdateAction.flexible;
  if (s.immediateAllowed) return AndroidUpdateAction.immediate;
  return AndroidUpdateAction.openStore;
}

/// Bản mới được đề nghị cho người dùng.
class UpdateOffer {
  const UpdateOffer({
    required this.target,
    required this.required,
    this.storeUrl,
    this.releaseNotes,
    this.snooze = kDefaultUpdateSnooze,
  });

  /// Bản đích; `version` rỗng khi chỉ Play báo "có bản mới" mà không biết số.
  final AppBuild target;
  final bool required;
  final String? storeUrl;
  final String? releaseNotes;
  final Duration snooze;

  bool get versionKnown => target.isValid;
}

/// Quyết định có báo / bắt buộc không.
/// - [current] dưới `minimum` của [channel] → bắt buộc (kể cả khi tắt nhắc).
/// - Dưới bản mới nhất (bản cao nhất giữa [channel] và [iosStore]) và đang bật nhắc → đề nghị.
/// - Cấu hình chưa có số nhưng Play báo có bản cho máy này → đề nghị không rõ số.
UpdateOffer? decideUpdate({
  required AppBuild current,
  AppReleaseChannel? channel,
  IosStoreRelease? iosStore,
  PlayUpdateState? play,
  String? fallbackStoreUrl,
}) {
  if (!current.isValid) return null;
  final storeUrl = channel?.storeUrl ?? iosStore?.trackViewUrl ?? fallbackStoreUrl;
  final snooze = channel?.snooze ?? kDefaultUpdateSnooze;

  final minimum = channel?.minimum;
  var latest = channel?.latest;
  var notes = channel?.releaseNotes;
  final store = iosStore == null ? null : AppBuild(iosStore.version);
  if (store != null && store.isValid && (latest == null || compareBuilds(store, latest) > 0)) {
    latest = store;
    notes = iosStore!.releaseNotes ?? notes;
  }

  if (minimum != null && isOlderThan(current, minimum)) {
    final target = latest != null && compareBuilds(latest, minimum) >= 0 ? latest : minimum;
    return UpdateOffer(target: target, required: true, storeUrl: storeUrl, releaseNotes: notes, snooze: snooze);
  }
  if (!(channel?.promptEnabled ?? true)) return null;
  if (latest != null && isOlderThan(current, latest)) {
    return UpdateOffer(target: latest, required: false, storeUrl: storeUrl, releaseNotes: notes, snooze: snooze);
  }
  if (latest == null && play != null && play.availability == PlayUpdateAvailability.available) {
    return UpdateOffer(target: const AppBuild(''), required: false, storeUrl: storeUrl, snooze: snooze);
  }
  return null;
}

/// Gói đẩy "có bản mới" (`type: app.update`) do máy chủ gửi khi phát hành.
class AppUpdatePush {
  const AppUpdatePush({required this.platform, required this.target, this.storeUrl, this.required = false});

  final String platform;
  final AppBuild target;
  final String? storeUrl;
  final bool required;

  static bool isUpdatePush(Map<String, dynamic> data) => data['type']?.toString() == kAppUpdatePushType;

  static AppUpdatePush? parse(Map<String, dynamic> data) {
    if (!isUpdatePush(data)) return null;
    final version = data['version']?.toString().trim() ?? '';
    if (parseVersion(version).isEmpty) return null;
    final url = _str(data['storeUrl']);
    return AppUpdatePush(
      platform: data['platform']?.toString() ?? '',
      target: AppBuild(version, int.tryParse(data['build']?.toString() ?? '')),
      storeUrl: url != null && url.startsWith('https://') ? url : null,
      required: data['required']?.toString() == 'true',
    );
  }
}
