import 'package:flutter/foundation.dart';

import 'app_update_logic.dart';

/// Lưu mốc lần kiểm và "Để sau" (bản thật dùng SharedPreferences).
abstract class AppUpdateStore {
  Future<DateTime?> readLastCheck();
  Future<void> writeLastCheck(DateTime at);
  Future<({String? version, DateTime? at})> readIosSnooze();
  Future<void> writeIosSnooze(String version, DateTime at);
}

/// Google Play In-App Updates (bản thật bọc gói `in_app_update`).
abstract class PlayUpdateGateway {
  Future<PlayUpdateState> check();

  /// Mở hộp thoại đồng ý của Play rồi tải nền. Trả về true khi đã tải xong (sẵn sàng cài).
  Future<bool> startFlexible();

  Future<void> performImmediate();

  /// Cài bản đã tải (app sẽ khởi động lại).
  Future<void> completeFlexible();
}

/// Tra bản trên App Store (bản thật gọi iTunes lookup).
abstract class IosStoreGateway {
  Future<IosStoreRelease?> lookup();
}

/// Phần hiển thị (bản thật dùng navigator toàn cục).
abstract class AppUpdateUi {
  /// Android: snackbar "Đã tải bản mới — Khởi động lại để cập nhật" kèm nút gọi [onRestart].
  void showRestartToUpdate(Future<void> Function() onRestart);

  /// iOS: hộp thoại có bản mới. true = "Cập nhật", false/null = "Để sau".
  Future<bool> askIosUpdate(IosStoreRelease release);

  Future<void> openStore(String url);
}

enum AppUpdatePlatform { android, ios, unsupported }

/// Điều phối việc kiểm bản mới: tối đa 1 lần / [kAppUpdateCheckInterval], mọi lỗi đều im lặng.
class AppUpdateChecker {
  AppUpdateChecker({
    required this.platform,
    required this.store,
    required this.ui,
    required this.currentVersion,
    this.play,
    this.ios,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final AppUpdatePlatform platform;
  final AppUpdateStore store;
  final AppUpdateUi ui;
  final Future<String> Function() currentVersion;
  final PlayUpdateGateway? play;
  final IosStoreGateway? ios;
  final DateTime Function() _clock;

  bool _running = false;
  bool _flexibleRunning = false;

  /// Kiểm nếu đã đến hạn. Không bao giờ ném lỗi.
  Future<void> checkIfDue() async {
    if (platform == AppUpdatePlatform.unsupported || _running || _flexibleRunning) return;
    _running = true;
    try {
      final now = _clock();
      if (!shouldCheckNow(lastCheck: await store.readLastCheck(), now: now)) return;
      // Ghi mốc ngay khi thử để máy không có Play / mất mạng không bị hỏi lại liên tục mỗi lần quay lại app.
      await store.writeLastCheck(now);
      if (platform == AppUpdatePlatform.android) {
        await _checkAndroid();
      } else {
        await _checkIos();
      }
    } catch (e) {
      debugPrint('[AppUpdate] Bỏ qua kiểm bản mới: $e');
    } finally {
      _running = false;
    }
  }

  Future<void> _checkAndroid() async {
    final gw = play;
    if (gw == null) return;
    final state = await gw.check();
    final action = chooseAndroidUpdateAction(state);
    debugPrint('[AppUpdate] Play: ${state.availability.name}/${state.installStatus.name} → ${action.name}');
    switch (action) {
      case AndroidUpdateAction.none:
        return;
      case AndroidUpdateAction.completeDownloaded:
        ui.showRestartToUpdate(gw.completeFlexible);
      case AndroidUpdateAction.immediate:
        await gw.performImmediate();
      case AndroidUpdateAction.flexible:
        // Không chờ ở đây: tải nền có thể lâu, kết quả báo qua snackbar.
        _flexibleRunning = true;
        () async {
          try {
            if (await gw.startFlexible()) ui.showRestartToUpdate(gw.completeFlexible);
          } catch (e) {
            debugPrint('[AppUpdate] Tải bản mới (flexible) lỗi: $e');
          } finally {
            _flexibleRunning = false;
          }
        }();
    }
  }

  Future<void> _checkIos() async {
    final gw = ios;
    if (gw == null) return;
    final release = await gw.lookup();
    if (release == null) return;
    final current = await currentVersion();
    final snooze = await store.readIosSnooze();
    final now = _clock();
    if (!shouldPromptIos(
      storeVersion: release.version,
      currentVersion: current,
      snoozedVersion: snooze.version,
      snoozedAt: snooze.at,
      now: now,
    )) {
      return;
    }
    final update = await ui.askIosUpdate(release);
    if (update) {
      await ui.openStore(release.trackViewUrl);
    } else {
      await store.writeIosSnooze(release.version, _clock());
    }
  }
}
