import 'dart:async';

import 'package:flutter/foundation.dart';

import 'app_update_logic.dart';

/// Lưu mốc lần kiểm thành công và "Để sau" (bản thật dùng SharedPreferences).
abstract class AppUpdateStore {
  Future<DateTime?> readLastCheck();
  Future<void> writeLastCheck(DateTime at);
  Future<({String? key, DateTime? at})> readSnooze();
  Future<void> writeSnooze(String key, DateTime at);
}

/// Cấu hình phiên bản do Super admin đặt (bản thật gọi endpoint công khai). Lỗi mạng thì ném.
abstract class ReleaseConfigGateway {
  Future<AppReleaseChannel?> fetch(String platform);
}

/// Google Play In-App Updates (bản thật bọc gói `in_app_update`). Chỉ chạy khi app cài từ Play.
abstract class PlayUpdateGateway {
  Future<PlayUpdateState> check();

  /// Mở hộp đồng ý của Play rồi tải nền.
  Future<FlexibleResult> startFlexible();

  /// Màn cập nhật toàn màn của Play. true = đã bắt đầu cài.
  Future<bool> performImmediate();

  /// Cài bản đã tải (app sẽ khởi động lại).
  Future<void> completeFlexible();
}

/// Tra bản trên App Store (bản thật gọi iTunes lookup).
abstract class IosStoreGateway {
  Future<IosStoreRelease?> lookup();
}

/// Mở trang cửa hàng.
abstract class StoreLauncher {
  Future<bool> open(String url);
}

/// Kết quả tải nền (flexible): đã tải xong / người dùng từ chối ở hộp của Play / lỗi.
enum FlexibleResult { downloaded, denied, failed }

enum AppUpdatePlatform { android, ios, unsupported }

/// Kết quả lần kiểm gần nhất (để màn Tài khoản hiện).
enum AppUpdatePhase { idle, checking, upToDate, available, required, error }

/// Tải bản mới bằng Play (Android flexible).
enum AppUpdateDownload { none, downloading, downloaded }

/// Điều phối kiểm bản mới + trạng thái cho UI (banner, màn chặn, dòng Phiên bản, chấm đỏ).
///
/// - Tự kiểm khi mở app / quay lại từ nền, tối đa 1 lần / [kAppUpdateCheckInterval] (chỉ để chống gọi dồn);
///   chỉ ghi mốc khi kiểm THÀNH CÔNG, lỗi mạng thì lần sau kiểm lại ngay.
/// - Nguồn chính: cấu hình Super admin; nguồn phụ: Play (Android) / iTunes (iOS, khi cấu hình không có số hoặc lỗi).
/// - Không bao giờ ném lỗi ra ngoài.
class AppUpdateController extends ChangeNotifier {
  AppUpdateController({
    required this.platform,
    required this.store,
    required this.config,
    required this.launcher,
    required this.currentBuild,
    this.play,
    this.ios,
    this.autoEnabled = true,
    this.fallbackStoreUrl,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppUpdatePlatform platform;
  final AppUpdateStore store;
  final ReleaseConfigGateway config;
  final StoreLauncher launcher;
  final Future<AppBuild> Function() currentBuild;
  final PlayUpdateGateway? play;
  final IosStoreGateway? ios;

  /// Tự kiểm (mở app/quay lại). Tắt ở debug trừ khi bật cờ thử; nút "Kiểm tra cập nhật" vẫn chạy.
  final bool autoEnabled;
  final String? fallbackStoreUrl;
  final DateTime Function() _clock;

  AppUpdatePhase _phase = AppUpdatePhase.idle;
  AppUpdateDownload _download = AppUpdateDownload.none;
  UpdateOffer? _offer;
  AppBuild? _current;
  PlayUpdateState? _play;
  DateTime? _checkedAt;
  bool _bannerVisible = false;
  Future<void>? _inflight;

  AppUpdatePhase get phase => _phase;
  AppUpdateDownload get download => _download;
  UpdateOffer? get offer => _offer;
  AppBuild? get current => _current;
  DateTime? get checkedAt => _checkedAt;

  /// Có bản mới (đề nghị hoặc bắt buộc) — chấm đỏ.
  bool get hasUpdate => _offer != null || _download == AppUpdateDownload.downloaded;

  /// Banner không chặn đang hiện (bản đề nghị chưa bị "Để sau", hoặc đã tải xong chờ khởi động lại).
  bool get bannerVisible => _bannerVisible && _phase != AppUpdatePhase.required;

  /// Bắt buộc cập nhật (màn chặn).
  bool get mustUpdate => _offer?.required == true;

  bool get _supported => platform != AppUpdatePlatform.unsupported;

  String get _platformKey => platform == AppUpdatePlatform.ios ? 'ios' : 'android';

  /// Đọc phiên bản đang chạy (để dòng Phiên bản hiện ngay, kể cả khi không tự kiểm).
  Future<AppBuild?> loadCurrent() async {
    if (_current != null) return _current;
    try {
      _current = await currentBuild();
      notifyListeners();
    } catch (e) {
      debugPrint('[AppUpdate] Không đọc được phiên bản đang chạy: $e');
    }
    return _current;
  }

  /// Tự kiểm (mở app / quay lại từ nền).
  Future<void> checkIfDue() async {
    if (!autoEnabled || !_supported) return;
    try {
      if (!shouldCheckNow(lastCheck: await store.readLastCheck(), now: _clock())) return;
    } catch (_) {}
    await _run(manual: false);
  }

  /// Nút "Kiểm tra cập nhật" / nhận push: kiểm ngay, bỏ qua mốc.
  Future<void> checkNow() => _run(manual: true);

  Future<void> _run({required bool manual}) {
    if (!_supported) return Future.value();
    final pending = _inflight;
    if (pending != null) return pending;
    final f = _doCheck(manual: manual).whenComplete(() => _inflight = null);
    _inflight = f;
    return f;
  }

  Future<void> _doCheck({required bool manual}) async {
    if (manual) {
      _phase = AppUpdatePhase.checking;
      notifyListeners();
    }
    try {
      final current = await loadCurrent();
      if (current == null) {
        _phase = AppUpdatePhase.error;
        return;
      }
      AppReleaseChannel? channel;
      var configOk = false;
      try {
        channel = await config.fetch(_platformKey);
        configOk = true;
      } catch (e) {
        debugPrint('[AppUpdate] Lỗi đọc cấu hình phiên bản: $e');
      }

      PlayUpdateState? playState;
      var playOk = false;
      IosStoreRelease? iosRelease;
      var iosOk = false;
      if (platform == AppUpdatePlatform.android && play != null) {
        try {
          playState = await play!.check();
          playOk = true;
        } catch (e) {
          // Cài ngoài Play (APK), máy không có Play, chưa đăng nhập Play...: bình thường, chỉ dùng cấu hình.
          debugPrint('[AppUpdate] Play In-App Updates không dùng được: $e');
        }
      } else if (platform == AppUpdatePlatform.ios && ios != null && (!configOk || channel?.latest == null)) {
        try {
          iosRelease = await ios!.lookup();
          iosOk = true;
        } catch (e) {
          debugPrint('[AppUpdate] iTunes lookup lỗi: $e');
        }
      }
      _play = playState;

      if (!configOk && !playOk && !iosOk) {
        _phase = AppUpdatePhase.error;
        return;
      }

      final now = _clock();
      _checkedAt = now;
      try {
        await store.writeLastCheck(now);
      } catch (_) {}

      if (playState?.installStatus == PlayInstallStatus.downloaded) {
        _download = AppUpdateDownload.downloaded;
        _bannerVisible = true;
      }

      final offer = decideUpdate(
        current: current,
        channel: channel,
        iosStore: iosRelease,
        play: playState,
        fallbackStoreUrl: fallbackStoreUrl,
      );
      debugPrint('[AppUpdate] Đang chạy ${current.label}; cấu hình ${channel?.latest?.label ?? '-'}'
          ' (tối thiểu ${channel?.minimum?.label ?? '-'}); Play ${playState?.availability.name ?? '-'};'
          ' iTunes ${iosRelease?.version ?? '-'} → ${offer == null ? 'không có bản mới' : offer.required ? 'BẮT BUỘC ${offer.target.label}' : 'có ${offer.target.label}'}');
      await _apply(offer, forceBanner: false);
    } catch (e) {
      debugPrint('[AppUpdate] Bỏ qua kiểm bản mới: $e');
      _phase = AppUpdatePhase.error;
    } finally {
      notifyListeners();
    }
  }

  Future<void> _apply(UpdateOffer? offer, {required bool forceBanner}) async {
    _offer = offer;
    if (offer == null) {
      _phase = AppUpdatePhase.upToDate;
      if (_download != AppUpdateDownload.downloaded) _bannerVisible = false;
      return;
    }
    _phase = offer.required ? AppUpdatePhase.required : AppUpdatePhase.available;
    if (offer.required) return;
    if (forceBanner) {
      _bannerVisible = true;
      return;
    }
    try {
      final s = await store.readSnooze();
      _bannerVisible = !isSnoozed(
        offerKey: offer.target.key,
        snoozedKey: s.key,
        snoozedAt: s.at,
        now: _clock(),
        snooze: offer.snooze,
      );
    } catch (_) {
      _bannerVisible = true;
    }
    if (_download == AppUpdateDownload.downloaded) _bannerVisible = true;
  }

  /// "Để sau": ẩn banner, không nhắc lại đúng bản này trong thời gian hoãn (Super admin đặt).
  Future<void> later() async {
    _bannerVisible = false;
    notifyListeners();
    final offer = _offer;
    if (offer == null) return;
    try {
      await store.writeSnooze(offer.target.key, _clock());
    } catch (_) {}
  }

  /// "Cập nhật": Android ưu tiên cập nhật trong app (Play), không được thì mở CH Play; iOS mở App Store.
  Future<void> startUpdate() async {
    final offer = _offer;
    final url = offer?.storeUrl ?? fallbackStoreUrl;
    try {
      if (platform == AppUpdatePlatform.android) {
        final gw = play;
        final action = gw == null
            ? AndroidUpdateAction.openStore
            : chooseAndroidUpdateAction(_play, required: offer?.required ?? false);
        debugPrint('[AppUpdate] Cập nhật Android: ${action.name}');
        switch (action) {
          case AndroidUpdateAction.wait:
            return;
          case AndroidUpdateAction.completeDownloaded:
            await gw!.completeFlexible();
            return;
          case AndroidUpdateAction.immediate:
            if (await gw!.performImmediate()) return;
            if (url != null) await launcher.open(url);
            return;
          case AndroidUpdateAction.flexible:
            _download = AppUpdateDownload.downloading;
            notifyListeners();
            var result = FlexibleResult.failed;
            try {
              result = await gw!.startFlexible();
            } catch (e) {
              debugPrint('[AppUpdate] Tải bản mới (flexible) lỗi: $e');
            }
            _download = result == FlexibleResult.downloaded ? AppUpdateDownload.downloaded : AppUpdateDownload.none;
            _bannerVisible = true;
            notifyListeners();
            // Lỗi tải trong app thì mở CH Play; người dùng tự từ chối thì thôi.
            if (result == FlexibleResult.failed && url != null) await launcher.open(url);
            return;
          case AndroidUpdateAction.openStore:
            if (url != null) await launcher.open(url);
            return;
        }
      }
      if (url != null) await launcher.open(url);
    } catch (e) {
      debugPrint('[AppUpdate] Mở cập nhật lỗi: $e');
      if (url != null) {
        try {
          await launcher.open(url);
        } catch (_) {}
      }
    }
  }

  /// Gói đẩy "có bản mới". [tapped] = người dùng bấm thông báo → vào luồng cập nhật luôn.
  /// Trả true nếu đây là gói cập nhật (đã xử lý), false để luồng thông báo thường xử lý.
  Future<bool> handlePush(Map<String, dynamic> data, {required bool tapped}) async {
    if (!AppUpdatePush.isUpdatePush(data)) return false;
    final push = AppUpdatePush.parse(data);
    if (push == null || !_supported || (push.platform.isNotEmpty && push.platform != _platformKey)) return true;
    final current = await loadCurrent();
    if (current == null || !isOlderThan(current, push.target)) {
      // Đã ở bản này rồi (push đến muộn): chỉ làm mới trạng thái.
      unawaited(checkNow());
      return true;
    }
    await checkNow();
    // Máy chủ còn cache vài chục giây / lỗi mạng: tin vào gói đẩy.
    final known = _offer;
    if (known == null || compareBuilds(known.target, push.target) < 0) {
      await _apply(
        UpdateOffer(
          target: push.target,
          required: push.required || (known?.required ?? false),
          storeUrl: push.storeUrl ?? known?.storeUrl ?? fallbackStoreUrl,
          releaseNotes: known?.releaseNotes,
          snooze: known?.snooze ?? kDefaultUpdateSnooze,
        ),
        forceBanner: true,
      );
    } else if (!known.required) {
      _bannerVisible = true;
    }
    notifyListeners();
    if (tapped) await startUpdate();
    return true;
  }

  /// Bỏ trạng thái (test).
  @visibleForTesting
  void debugSetOffer(UpdateOffer? offer, {AppUpdatePhase? phase, bool banner = true, AppBuild? current}) {
    _offer = offer;
    _current = current ?? _current;
    _phase = phase ?? (offer == null ? AppUpdatePhase.upToDate : offer.required ? AppUpdatePhase.required : AppUpdatePhase.available);
    _bannerVisible = banner;
    notifyListeners();
  }

  @visibleForTesting
  void debugSetPhase(AppUpdatePhase phase, {AppBuild? current}) {
    _phase = phase;
    _current = current ?? _current;
    notifyListeners();
  }

  @visibleForTesting
  void debugSetDownload(AppUpdateDownload d) {
    _download = d;
    _bannerVisible = true;
    notifyListeners();
  }
}
