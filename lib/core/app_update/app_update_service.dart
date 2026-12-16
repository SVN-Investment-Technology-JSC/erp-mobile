import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config/app_environment.dart';
import 'app_update_checker.dart';
import 'app_update_logic.dart';

/// Báo / bắt buộc cập nhật. [start] gọi một lần khi app chạy (KHÔNG cần đăng nhập — màn đăng nhập cũng được báo).
/// Tự kiểm khi mở app và mỗi lần quay lại từ nền (chống gọi dồn 5 phút, lỗi thì không tính). Không tự kiểm ở debug trừ khi
/// build với `--dart-define=APP_UPDATE_DEBUG=true`. Giao diện: `AppUpdateHost` (banner + màn chặn), `AppUpdateVersionTile`.
class AppUpdateService with WidgetsBindingObserver {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const bundleId = 'com.savina.enterprise.platform';
  static const playStoreUrl = 'https://play.google.com/store/apps/details?id=$bundleId';
  static const appStoreUrl = 'https://apps.apple.com/vn/app/svn-erp/id6833822060';
  static const _debugFlag = bool.fromEnvironment('APP_UPDATE_DEBUG');

  static AppUpdatePlatform get _platform {
    if (kIsWeb) return AppUpdatePlatform.unsupported;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AppUpdatePlatform.android,
      TargetPlatform.iOS => AppUpdatePlatform.ios,
      _ => AppUpdatePlatform.unsupported,
    };
  }

  late final AppUpdateController controller = _build();
  bool _started = false;

  AppUpdateController _build() {
    final platform = _platform;
    return AppUpdateController(
      platform: platform,
      store: _PrefsAppUpdateStore(),
      config: _HttpReleaseConfigGateway(),
      launcher: _UrlStoreLauncher(),
      currentBuild: () async {
        final info = await PackageInfo.fromPlatform();
        return AppBuild(info.version, int.tryParse(info.buildNumber));
      },
      play: platform == AppUpdatePlatform.android ? _InAppUpdatePlayGateway() : null,
      ios: platform == AppUpdatePlatform.ios ? _ItunesStoreGateway() : null,
      autoEnabled: !kDebugMode || _debugFlag,
      fallbackStoreUrl: platform == AppUpdatePlatform.ios ? appStoreUrl : playStoreUrl,
    );
  }

  void start() {
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addObserver(this);
    unawaited(controller.loadCurrent());
    unawaited(controller.checkIfDue());
  }

  /// Gói đẩy `app.update`. Trả true nếu đã xử lý (không đi luồng thông báo thường).
  Future<bool> handlePush(Map<String, dynamic> data, {required bool tapped}) =>
      controller.handlePush(data, tapped: tapped);

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(controller.checkIfDue());
  }
}

class _PrefsAppUpdateStore implements AppUpdateStore {
  static const _kLastCheck = 'app_update.last_ok_ms';
  static const _kSnoozeKey = 'app_update.snooze_key';
  static const _kSnoozeAt = 'app_update.snooze_at_ms';

  DateTime? _ms(int? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);

  @override
  Future<DateTime?> readLastCheck() async => _ms((await SharedPreferences.getInstance()).getInt(_kLastCheck));

  @override
  Future<void> writeLastCheck(DateTime at) async =>
      (await SharedPreferences.getInstance()).setInt(_kLastCheck, at.millisecondsSinceEpoch);

  @override
  Future<({String? key, DateTime? at})> readSnooze() async {
    final p = await SharedPreferences.getInstance();
    return (key: p.getString(_kSnoozeKey), at: _ms(p.getInt(_kSnoozeAt)));
  }

  @override
  Future<void> writeSnooze(String key, DateTime at) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kSnoozeKey, key);
    await p.setInt(_kSnoozeAt, at.millisecondsSinceEpoch);
  }
}

/// `GET {API}/api/platform/v1/public/mobile-app-version` — công khai, không cần đăng nhập.
class _HttpReleaseConfigGateway implements ReleaseConfigGateway {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 6),
    receiveTimeout: const Duration(seconds: 6),
    responseType: ResponseType.json,
  ));

  @override
  Future<AppReleaseChannel?> fetch(String platform) async {
    final res = await _dio.get<Object?>('${AppEnvironment.apiBaseUrl}/api/platform/v1/public/mobile-app-version');
    final data = res.data is String ? jsonDecode(res.data! as String) : res.data;
    return parseReleaseChannel(data, platform);
  }
}

class _InAppUpdatePlayGateway implements PlayUpdateGateway {
  static PlayUpdateAvailability _availability(UpdateAvailability a) => switch (a) {
        UpdateAvailability.updateAvailable => PlayUpdateAvailability.available,
        UpdateAvailability.updateNotAvailable => PlayUpdateAvailability.notAvailable,
        UpdateAvailability.developerTriggeredUpdateInProgress => PlayUpdateAvailability.inProgress,
        UpdateAvailability.unknown => PlayUpdateAvailability.unknown,
      };

  static PlayInstallStatus _status(InstallStatus s) => switch (s) {
        InstallStatus.pending => PlayInstallStatus.pending,
        InstallStatus.downloading => PlayInstallStatus.downloading,
        InstallStatus.downloaded => PlayInstallStatus.downloaded,
        InstallStatus.installing => PlayInstallStatus.installing,
        InstallStatus.installed => PlayInstallStatus.installed,
        InstallStatus.failed => PlayInstallStatus.failed,
        InstallStatus.canceled => PlayInstallStatus.canceled,
        InstallStatus.unknown => PlayInstallStatus.unknown,
      };

  @override
  Future<PlayUpdateState> check() async {
    // Ném lỗi khi app không cài từ Play (APK, "Install Error(-10)") hoặc máy không có Play: bộ điều khiển bắt và dùng cấu hình.
    final info = await InAppUpdate.checkForUpdate();
    return PlayUpdateState(
      availability: _availability(info.updateAvailability),
      installStatus: _status(info.installStatus),
      immediateAllowed: info.immediateUpdateAllowed,
      flexibleAllowed: info.flexibleUpdateAllowed,
      stalenessDays: info.clientVersionStalenessDays,
      priority: info.updatePriority,
      availableVersionCode: info.availableVersionCode,
    );
  }

  @override
  Future<FlexibleResult> startFlexible() async => switch (await InAppUpdate.startFlexibleUpdate()) {
        AppUpdateResult.success => FlexibleResult.downloaded,
        AppUpdateResult.userDeniedUpdate => FlexibleResult.denied,
        AppUpdateResult.inAppUpdateFailed => FlexibleResult.failed,
      };

  @override
  Future<bool> performImmediate() async {
    final r = await InAppUpdate.performImmediateUpdate();
    debugPrint('[AppUpdate] Cập nhật immediate: ${r.name}');
    return r == AppUpdateResult.success;
  }

  @override
  Future<void> completeFlexible() => InAppUpdate.completeFlexibleUpdate();
}

class _ItunesStoreGateway implements IosStoreGateway {
  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 5),
    // iTunes trả text/javascript nên tự giải mã JSON.
    responseType: ResponseType.plain,
  ));

  @override
  Future<IosStoreRelease?> lookup() async {
    final res = await _dio.get<String>(
      'https://itunes.apple.com/lookup',
      queryParameters: {'bundleId': AppUpdateService.bundleId, 'country': 'vn', 't': DateTime.now().millisecondsSinceEpoch},
    );
    final body = res.data;
    if (body == null || body.isEmpty) return null;
    return parseItunesLookup(jsonDecode(body));
  }
}

class _UrlStoreLauncher implements StoreLauncher {
  @override
  Future<bool> open(String url) async {
    // Android: mở thẳng app CH Play nếu có, không thì trình duyệt.
    if (defaultTargetPlatform == TargetPlatform.android && url.contains('play.google.com/store/apps/details')) {
      final id = Uri.tryParse(url)?.queryParameters['id'];
      if (id != null && id.isNotEmpty) {
        try {
          if (await launchUrl(Uri.parse('market://details?id=$id'), mode: LaunchMode.externalApplication)) return true;
        } catch (_) {}
      }
    }
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
