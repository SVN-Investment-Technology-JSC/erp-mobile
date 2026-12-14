/// Logic thuần cho tính năng "báo bản cập nhật" (không phụ thuộc plugin/Flutter) để unit test được.
library;

/// Khoảng tối thiểu giữa hai lần kiểm bản mới (mở app / quay lại từ nền).
const Duration kAppUpdateCheckInterval = Duration(hours: 6);

/// "Để sau" trên iOS: không hỏi lại cùng phiên bản trong khoảng này.
const Duration kIosUpdateSnooze = Duration(hours: 24);

/// Android: bản đã chậm từ ngần này ngày trở lên thì dùng cập nhật *immediate* (nếu Play cho phép).
const int kImmediateStalenessDays = 7;

/// Android: mức ưu tiên (đặt qua Play Developer API, 0–5) từ ngần này trở lên thì dùng *immediate*.
const int kImmediatePriority = 4;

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

/// Bản trên cửa hàng [store] mới hơn bản đang chạy [current]? Chuỗi rỗng/không đọc được thì coi như không.
bool isNewerVersion(String store, String current) {
  if (parseVersion(store).isEmpty || parseVersion(current).isEmpty) return false;
  return compareVersions(store, current) > 0;
}

/// Đã đủ [interval] kể từ lần kiểm trước chưa. Mốc ở tương lai (đổi giờ máy) thì cho kiểm lại.
bool shouldCheckNow({
  required DateTime? lastCheck,
  required DateTime now,
  Duration interval = kAppUpdateCheckInterval,
}) {
  if (lastCheck == null) return true;
  if (lastCheck.isAfter(now)) return true;
  return now.difference(lastCheck) >= interval;
}

/// iOS: có hiện hộp thoại cho bản [storeVersion] không.
/// - Bản đang chạy cao hơn hoặc bằng (TestFlight/dev) → không.
/// - Người dùng đã bấm "Để sau" cho đúng bản này trong [snooze] gần đây → không.
bool shouldPromptIos({
  required String storeVersion,
  required String currentVersion,
  required String? snoozedVersion,
  required DateTime? snoozedAt,
  required DateTime now,
  Duration snooze = kIosUpdateSnooze,
}) {
  if (!isNewerVersion(storeVersion, currentVersion)) return false;
  if (snoozedVersion != null &&
      snoozedAt != null &&
      compareVersions(snoozedVersion, storeVersion) == 0 &&
      !snoozedAt.isAfter(now) &&
      now.difference(snoozedAt) < snooze) {
    return false;
  }
  return true;
}

/// Cắt ghi chú phát hành cho gọn trong hộp thoại.
String truncateReleaseNotes(String? notes, {int maxChars = 400}) {
  final s = (notes ?? '').trim();
  if (s.length <= maxChars) return s;
  return '${s.substring(0, maxChars).trimRight()}…';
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
  });

  final PlayUpdateAvailability availability;
  final PlayInstallStatus installStatus;
  final bool immediateAllowed;
  final bool flexibleAllowed;
  final int? stalenessDays;
  final int priority;
}

/// Việc cần làm trên Android sau khi hỏi Play.
enum AndroidUpdateAction {
  /// Không làm gì.
  none,

  /// Tải nền, người dùng vẫn dùng app; tải xong báo khởi động lại.
  flexible,

  /// Màn cập nhật toàn màn hình của Play (bản quá cũ / ưu tiên cao, hoặc tiếp tục bản immediate đang dở).
  immediate,

  /// Bản đã tải xong từ trước nhưng chưa cài → báo khởi động lại.
  completeDownloaded,
}

/// Chọn flexible hay immediate theo thông tin Play.
AndroidUpdateAction chooseAndroidUpdateAction(
  PlayUpdateState s, {
  int immediateStalenessDays = kImmediateStalenessDays,
  int immediatePriority = kImmediatePriority,
}) {
  if (s.installStatus == PlayInstallStatus.downloaded) return AndroidUpdateAction.completeDownloaded;

  if (s.availability == PlayUpdateAvailability.inProgress) {
    // Bản flexible đang tải/cài: để nó chạy tiếp.
    const busy = {PlayInstallStatus.pending, PlayInstallStatus.downloading, PlayInstallStatus.installing};
    if (busy.contains(s.installStatus)) return AndroidUpdateAction.none;
    // Bản immediate bị bỏ dở (người dùng thoát giữa chừng): tiếp tục theo khuyến nghị của Google.
    return s.immediateAllowed ? AndroidUpdateAction.immediate : AndroidUpdateAction.none;
  }

  if (s.availability != PlayUpdateAvailability.available) return AndroidUpdateAction.none;

  final urgent = (s.stalenessDays ?? 0) >= immediateStalenessDays || s.priority >= immediatePriority;
  if (urgent && s.immediateAllowed) return AndroidUpdateAction.immediate;
  if (s.flexibleAllowed) return AndroidUpdateAction.flexible;
  return AndroidUpdateAction.none;
}
