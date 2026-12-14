import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_update/in_app_update.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../features/notifications/data/services/notification_router.dart';
import '../i18n/app_i18n.dart';
import 'app_update_checker.dart';
import 'app_update_logic.dart';

/// Báo bản mới từ CH Play / App Store. Gọi [start] khi đã vào màn chính, [stop] khi rời (đăng xuất).
/// Kiểm ngay khi start và mỗi lần app quay lại từ nền (tối đa 1 lần / 6 giờ). Không chạy ở debug/web.
class AppUpdateService with WidgetsBindingObserver {
  AppUpdateService._();

  static final AppUpdateService instance = AppUpdateService._();

  static const iosBundleId = 'com.savina.enterprise.platform';

  AppUpdateChecker? _checker;
  bool _active = false;

  static AppUpdatePlatform get _platform {
    if (kIsWeb || kDebugMode) return AppUpdatePlatform.unsupported;
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => AppUpdatePlatform.android,
      TargetPlatform.iOS => AppUpdatePlatform.ios,
      _ => AppUpdatePlatform.unsupported,
    };
  }

  void start() {
    final platform = _platform;
    if (platform == AppUpdatePlatform.unsupported || _active) return;
    _active = true;
    _checker ??= AppUpdateChecker(
      platform: platform,
      store: _PrefsAppUpdateStore(),
      ui: _NavigatorAppUpdateUi(),
      currentVersion: () async => (await PackageInfo.fromPlatform()).version,
      play: platform == AppUpdatePlatform.android ? _InAppUpdatePlayGateway() : null,
      ios: platform == AppUpdatePlatform.ios ? _ItunesStoreGateway(bundleId: iosBundleId) : null,
    );
    WidgetsBinding.instance.addObserver(this);
    unawaited(_checker!.checkIfDue());
  }

  void stop() {
    if (!_active) return;
    _active = false;
    WidgetsBinding.instance.removeObserver(this);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _active) {
      unawaited(_checker?.checkIfDue());
    }
  }
}

class _PrefsAppUpdateStore implements AppUpdateStore {
  static const _kLastCheck = 'app_update.last_check_ms';
  static const _kSnoozeVersion = 'app_update.ios_snooze_version';
  static const _kSnoozeAt = 'app_update.ios_snooze_at_ms';

  DateTime? _ms(int? v) => v == null ? null : DateTime.fromMillisecondsSinceEpoch(v);

  @override
  Future<DateTime?> readLastCheck() async => _ms((await SharedPreferences.getInstance()).getInt(_kLastCheck));

  @override
  Future<void> writeLastCheck(DateTime at) async =>
      (await SharedPreferences.getInstance()).setInt(_kLastCheck, at.millisecondsSinceEpoch);

  @override
  Future<({String? version, DateTime? at})> readIosSnooze() async {
    final p = await SharedPreferences.getInstance();
    return (version: p.getString(_kSnoozeVersion), at: _ms(p.getInt(_kSnoozeAt)));
  }

  @override
  Future<void> writeIosSnooze(String version, DateTime at) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kSnoozeVersion, version);
    await p.setInt(_kSnoozeAt, at.millisecondsSinceEpoch);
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
    // Lỗi khi app không cài từ Play (APK) hoặc máy không có Play: AppUpdateChecker bắt và bỏ qua.
    final info = await InAppUpdate.checkForUpdate();
    return PlayUpdateState(
      availability: _availability(info.updateAvailability),
      installStatus: _status(info.installStatus),
      immediateAllowed: info.immediateUpdateAllowed,
      flexibleAllowed: info.flexibleUpdateAllowed,
      stalenessDays: info.clientVersionStalenessDays,
      priority: info.updatePriority,
    );
  }

  @override
  Future<bool> startFlexible() async => await InAppUpdate.startFlexibleUpdate() == AppUpdateResult.success;

  @override
  Future<void> performImmediate() async {
    final r = await InAppUpdate.performImmediateUpdate();
    debugPrint('[AppUpdate] Cập nhật immediate: ${r.name}');
  }

  @override
  Future<void> completeFlexible() => InAppUpdate.completeFlexibleUpdate();
}

class _ItunesStoreGateway implements IosStoreGateway {
  _ItunesStoreGateway({required this.bundleId});

  final String bundleId;

  final Dio _dio = Dio(BaseOptions(
    connectTimeout: const Duration(seconds: 5),
    receiveTimeout: const Duration(seconds: 5),
    // iTunes trả về text/javascript nên tự giải mã JSON.
    responseType: ResponseType.plain,
  ));

  @override
  Future<IosStoreRelease?> lookup() async {
    final res = await _dio.get<String>(
      'https://itunes.apple.com/lookup',
      queryParameters: {
        'bundleId': bundleId,
        'country': 'vn',
        // Tránh bản cache cũ của CDN.
        't': DateTime.now().millisecondsSinceEpoch,
      },
    );
    final body = res.data;
    if (body == null || body.isEmpty) return null;
    return parseItunesLookup(jsonDecode(body));
  }
}

class _NavigatorAppUpdateUi implements AppUpdateUi {
  BuildContext? get _ctx => NotificationRouter.navigatorKey.currentContext;

  @override
  void showRestartToUpdate(Future<void> Function() onRestart) {
    final ctx = _ctx;
    final messenger = ctx == null ? null : ScaffoldMessenger.maybeOf(ctx);
    if (messenger == null) return;
    messenger.showSnackBar(SnackBar(
      content: Text('app_update.downloaded'.tr()),
      // Giữ đến khi người dùng bấm (theo hướng dẫn của Google cho cập nhật flexible).
      duration: const Duration(days: 1),
      showCloseIcon: true,
      behavior: SnackBarBehavior.floating,
      action: SnackBarAction(
        label: 'app_update.restart'.tr(),
        onPressed: () => unawaited(onRestart().catchError((Object e) {
          debugPrint('[AppUpdate] completeFlexibleUpdate lỗi: $e');
        })),
      ),
    ));
  }

  @override
  Future<bool> askIosUpdate(IosStoreRelease release) async {
    final ctx = _ctx;
    if (ctx == null || !ctx.mounted) return false;
    final notes = truncateReleaseNotes(release.releaseNotes);
    final result = await showDialog<bool>(
      context: ctx,
      builder: (dialogCtx) => AlertDialog(
        title: Text('app_update.ios_title'.tr(args: {'version': release.version})),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('app_update.ios_body'.tr()),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text('app_update.whats_new'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(notes),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogCtx).pop(false), child: Text('app_update.later'.tr())),
          FilledButton(onPressed: () => Navigator.of(dialogCtx).pop(true), child: Text('app_update.update'.tr())),
        ],
      ),
    );
    return result == true;
  }

  @override
  Future<void> openStore(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}
