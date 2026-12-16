import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/app_update/app_update_checker.dart';
import 'package:power_quality_analysis/core/app_update/app_update_logic.dart';

class FakeStore implements AppUpdateStore {
  DateTime? lastCheck;
  String? snoozeKey;
  DateTime? snoozeAt;
  int writes = 0;

  @override
  Future<DateTime?> readLastCheck() async => lastCheck;
  @override
  Future<void> writeLastCheck(DateTime at) async {
    writes++;
    lastCheck = at;
  }

  @override
  Future<({String? key, DateTime? at})> readSnooze() async => (key: snoozeKey, at: snoozeAt);
  @override
  Future<void> writeSnooze(String key, DateTime at) async {
    snoozeKey = key;
    snoozeAt = at;
  }
}

class FakeConfig implements ReleaseConfigGateway {
  FakeConfig([this.channel]);
  AppReleaseChannel? channel;
  Object? error;
  int calls = 0;

  @override
  Future<AppReleaseChannel?> fetch(String platform) async {
    calls++;
    if (error != null) throw error!;
    return channel;
  }
}

class FakePlay implements PlayUpdateGateway {
  FakePlay(this.state);
  PlayUpdateState state;
  Object? checkError;
  FlexibleResult flexibleResult = FlexibleResult.downloaded;
  bool immediateResult = true;
  int checks = 0, flexibleStarts = 0, immediates = 0, completes = 0;

  @override
  Future<PlayUpdateState> check() async {
    checks++;
    if (checkError != null) throw checkError!;
    return state;
  }

  @override
  Future<FlexibleResult> startFlexible() async {
    flexibleStarts++;
    return flexibleResult;
  }

  @override
  Future<bool> performImmediate() async {
    immediates++;
    return immediateResult;
  }

  @override
  Future<void> completeFlexible() async => completes++;
}

class FakeIos implements IosStoreGateway {
  FakeIos(this.release);
  IosStoreRelease? release;
  Object? error;
  int calls = 0;

  @override
  Future<IosStoreRelease?> lookup() async {
    calls++;
    if (error != null) throw error!;
    return release;
  }
}

class FakeLauncher implements StoreLauncher {
  final opened = <String>[];
  @override
  Future<bool> open(String url) async {
    opened.add(url);
    return true;
  }
}

const playUrl = 'https://play.google.com/store/apps/details?id=com.savina.enterprise.platform';
const iosUrl = 'https://apps.apple.com/vn/app/svn-erp/id6833822060';

void main() {
  final t0 = DateTime(2026, 12, 16, 9);

  group('So phiên bản + build', () {
    test('so theo từng số, không theo chuỗi', () {
      expect(compareVersions('1.2.10', '1.2.9'), 1);
      expect(compareVersions('1.2', '1.2.0'), 0);
      expect(isNewerVersion('1.4.0', '1.3.2'), isTrue);
      expect(isNewerVersion('', '1.0.0'), isFalse);
    });

    test('cùng phiên bản thì so build (Android versionCode); thiếu build một bên thì coi như bằng', () {
      expect(isOlderThan(const AppBuild('1.4.0', 31), const AppBuild('1.4.0', 32)), isTrue);
      expect(isOlderThan(const AppBuild('1.4.0', 32), const AppBuild('1.4.0', 31)), isFalse);
      expect(isOlderThan(const AppBuild('1.4.0', 31), const AppBuild('1.4.0')), isFalse);
      expect(isOlderThan(const AppBuild('1.3.2', 99), const AppBuild('1.4.0', 1)), isTrue);
      expect(isOlderThan(const AppBuild(''), const AppBuild('1.4.0')), isFalse);
      expect(const AppBuild('1.4.0', 31).label, '1.4.0 (31)');
    });
  });

  group('Chống gọi dồn + hoãn', () {
    test('5 phút', () {
      expect(shouldCheckNow(lastCheck: null, now: t0), isTrue);
      expect(shouldCheckNow(lastCheck: t0.subtract(const Duration(minutes: 4)), now: t0), isFalse);
      expect(shouldCheckNow(lastCheck: t0.subtract(const Duration(minutes: 5)), now: t0), isTrue);
      expect(shouldCheckNow(lastCheck: t0.add(const Duration(hours: 1)), now: t0), isTrue);
    });

    test('"Để sau" theo đúng bản, hết hạn theo cấu hình', () {
      bool snoozed(String key, Duration ago, {Duration snooze = const Duration(hours: 24)}) =>
          isSnoozed(offerKey: '1.4.1+32', snoozedKey: key, snoozedAt: t0.subtract(ago), now: t0, snooze: snooze);
      expect(snoozed('1.4.1+32', const Duration(hours: 1)), isTrue);
      expect(snoozed('1.4.1+32', const Duration(hours: 25)), isFalse);
      expect(snoozed('1.4.1+32', const Duration(hours: 3), snooze: const Duration(hours: 2)), isFalse);
      expect(snoozed('1.4.0+31', const Duration(hours: 1)), isFalse, reason: 'hoãn bản cũ không chặn bản mới hơn');
    });
  });

  group('Đọc cấu hình công khai', () {
    test('đủ trường; giá trị sai bị bỏ', () {
      final json = jsonDecode('''{"android":{"latestVersion":"1.4.1","latestBuild":32,"minVersion":"1.3.0","minBuild":null,
        "storeUrl":"$playUrl","releaseNotes":"Sửa lỗi","promptEnabled":true,"snoozeHours":12},
        "ios":{"latestVersion":null,"storeUrl":"javascript:alert(1)","promptEnabled":false,"snoozeHours":0},"updatedAt":null}''');
      final a = parseReleaseChannel(json, 'android')!;
      expect(a.latest, const AppBuild('1.4.1', 32));
      expect(a.minimum, const AppBuild('1.3.0'));
      expect(a.snooze, const Duration(hours: 12));
      final i = parseReleaseChannel(json, 'ios')!;
      expect(i.latest, isNull);
      expect(i.storeUrl, isNull);
      expect(i.promptEnabled, isFalse);
      expect(i.snoozeHours, 24);
      expect(parseReleaseChannel({'android': 1}, 'android'), isNull);
    });

    test('iTunes lookup', () {
      final r = parseItunesLookup({
        'resultCount': 1,
        'results': [
          {'version': '1.4.0', 'trackViewUrl': iosUrl, 'releaseNotes': 'Mới'}
        ]
      })!;
      expect(r.version, '1.4.0');
      expect(parseItunesLookup({'results': []}), isNull);
    });
  });

  group('Quyết định báo / bắt buộc', () {
    const current = AppBuild('1.4.0', 31);
    test('dưới bản mới nhất → đề nghị; bằng → không', () {
      final o = decideUpdate(current: current, channel: const AppReleaseChannel(latestVersion: '1.4.1', latestBuild: 32))!;
      expect(o.required, isFalse);
      expect(o.target.label, '1.4.1 (32)');
      expect(decideUpdate(current: current, channel: const AppReleaseChannel(latestVersion: '1.4.0', latestBuild: 31)), isNull);
    });

    test('dưới bản tối thiểu → bắt buộc, kể cả khi tắt nhắc', () {
      final o = decideUpdate(
        current: current,
        channel: const AppReleaseChannel(latestVersion: '1.5.0', minVersion: '1.4.0', minBuild: 32, promptEnabled: false),
      )!;
      expect(o.required, isTrue);
      expect(o.target.version, '1.5.0');
    });

    test('tắt nhắc thì không đề nghị', () {
      expect(decideUpdate(current: current, channel: const AppReleaseChannel(latestVersion: '1.5.0', promptEnabled: false)), isNull);
    });

    test('iOS: lấy bản cao nhất giữa cấu hình và App Store', () {
      final o = decideUpdate(
        current: const AppBuild('1.3.2', 30),
        channel: const AppReleaseChannel(latestVersion: '1.3.2'),
        iosStore: const IosStoreRelease(version: '1.4.0', trackViewUrl: iosUrl, releaseNotes: 'Store'),
      )!;
      expect(o.target.version, '1.4.0');
      expect(o.releaseNotes, 'Store');
      expect(o.storeUrl, iosUrl);
    });

    test('Android: cấu hình chưa có số nhưng Play báo có bản → đề nghị không rõ số', () {
      final o = decideUpdate(
        current: current,
        play: const PlayUpdateState(availability: PlayUpdateAvailability.available),
        fallbackStoreUrl: playUrl,
      )!;
      expect(o.versionKnown, isFalse);
      expect(o.storeUrl, playUrl);
    });
  });

  group('Android: cách cập nhật khi bấm', () {
    const avail = PlayUpdateState(
      availability: PlayUpdateAvailability.available,
      flexibleAllowed: true,
      immediateAllowed: true,
    );
    test('đề nghị → flexible; bắt buộc → immediate; không có Play → CH Play', () {
      expect(chooseAndroidUpdateAction(avail, required: false), AndroidUpdateAction.flexible);
      expect(chooseAndroidUpdateAction(avail, required: true), AndroidUpdateAction.immediate);
      expect(chooseAndroidUpdateAction(null, required: true), AndroidUpdateAction.openStore);
      expect(
        chooseAndroidUpdateAction(const PlayUpdateState(availability: PlayUpdateAvailability.notAvailable), required: false),
        AndroidUpdateAction.openStore,
        reason: 'Play chưa thấy bản mới (rollout/cache) → mở CH Play',
      );
    });
    test('đã tải xong → khởi động lại; đang tải → chờ', () {
      expect(
        chooseAndroidUpdateAction(
            const PlayUpdateState(availability: PlayUpdateAvailability.available, installStatus: PlayInstallStatus.downloaded),
            required: false),
        AndroidUpdateAction.completeDownloaded,
      );
      expect(
        chooseAndroidUpdateAction(
            const PlayUpdateState(availability: PlayUpdateAvailability.inProgress, installStatus: PlayInstallStatus.downloading),
            required: false),
        AndroidUpdateAction.wait,
      );
    });
  });

  group('AppUpdateController', () {
    late FakeStore store;
    late FakeConfig config;
    late FakeLauncher launcher;
    var now = t0;

    AppUpdateController make({
      AppUpdatePlatform platform = AppUpdatePlatform.android,
      PlayUpdateGateway? play,
      IosStoreGateway? ios,
      AppBuild current = const AppBuild('1.4.0', 31),
      bool auto = true,
    }) =>
        AppUpdateController(
          platform: platform,
          store: store,
          config: config,
          launcher: launcher,
          currentBuild: () async => current,
          play: play,
          ios: ios,
          autoEnabled: auto,
          fallbackStoreUrl: platform == AppUpdatePlatform.ios ? iosUrl : playUrl,
          clock: () => now,
        );

    setUp(() {
      store = FakeStore();
      config = FakeConfig(const AppReleaseChannel(latestVersion: '1.4.1', latestBuild: 32, storeUrl: playUrl));
      launcher = FakeLauncher();
      now = t0;
    });

    test('mở app: có bản mới → banner; ghi mốc; quay lại trong 5 phút không gọi lại', () async {
      final c = make();
      await c.checkIfDue();
      expect(c.phase, AppUpdatePhase.available);
      expect(c.bannerVisible, isTrue);
      expect(c.hasUpdate, isTrue);
      expect(store.lastCheck, t0);
      now = t0.add(const Duration(minutes: 3));
      await c.checkIfDue();
      expect(config.calls, 1);
      now = t0.add(const Duration(minutes: 6));
      await c.checkIfDue();
      expect(config.calls, 2);
    });

    test('lỗi mạng (và không có Play) → KHÔNG ghi mốc, lần mở sau kiểm lại ngay', () async {
      config.error = Exception('offline');
      final c = make(play: FakePlay(const PlayUpdateState(availability: PlayUpdateAvailability.unknown))..checkError = Exception('-10'));
      await c.checkIfDue();
      expect(c.phase, AppUpdatePhase.error);
      expect(store.lastCheck, isNull);
      config.error = null;
      await c.checkIfDue();
      expect(config.calls, 2);
      expect(c.phase, AppUpdatePhase.available);
    });

    test('cài ngoài Play (APK): Play lỗi nhưng cấu hình vẫn báo, bấm Cập nhật mở CH Play', () async {
      final play = FakePlay(const PlayUpdateState(availability: PlayUpdateAvailability.unknown))..checkError = Exception('Install Error(-10)');
      final c = make(play: play);
      await c.checkIfDue();
      expect(c.phase, AppUpdatePhase.available);
      await c.startUpdate();
      expect(launcher.opened, [playUrl]);
      expect(play.flexibleStarts, 0);
    });

    test('cài từ Play: bấm Cập nhật → tải nền flexible, xong hiện "Khởi động lại" → completeFlexible', () async {
      final play = FakePlay(const PlayUpdateState(
        availability: PlayUpdateAvailability.available,
        flexibleAllowed: true,
        immediateAllowed: true,
      ));
      final c = make(play: play);
      await c.checkIfDue();
      await c.startUpdate();
      expect(play.flexibleStarts, 1);
      expect(c.download, AppUpdateDownload.downloaded);
      expect(c.bannerVisible, isTrue);
      play.state = const PlayUpdateState(availability: PlayUpdateAvailability.available, installStatus: PlayInstallStatus.downloaded);
      await c.checkNow();
      await c.startUpdate();
      expect(play.completes, 1);
    });

    test('người dùng từ chối ở hộp của Play thì không mở CH Play', () async {
      final play = FakePlay(const PlayUpdateState(availability: PlayUpdateAvailability.available, flexibleAllowed: true))
        ..flexibleResult = FlexibleResult.denied;
      final c = make(play: play);
      await c.checkIfDue();
      await c.startUpdate();
      expect(launcher.opened, isEmpty);
      expect(c.download, AppUpdateDownload.none);
    });

    test('bắt buộc: mustUpdate, không có banner; Android dùng immediate', () async {
      config.channel = const AppReleaseChannel(latestVersion: '1.4.1', latestBuild: 32, minVersion: '1.4.1', minBuild: 32);
      final play = FakePlay(const PlayUpdateState(
        availability: PlayUpdateAvailability.available,
        flexibleAllowed: true,
        immediateAllowed: true,
      ));
      final c = make(play: play);
      await c.checkIfDue();
      expect(c.mustUpdate, isTrue);
      expect(c.phase, AppUpdatePhase.required);
      expect(c.bannerVisible, isFalse);
      await c.startUpdate();
      expect(play.immediates, 1);
    });

    test('"Để sau" ẩn banner, mở lại trong thời gian hoãn không hiện; bản mới hơn thì hiện lại', () async {
      config.channel = const AppReleaseChannel(latestVersion: '1.4.1', latestBuild: 32, snoozeHours: 24);
      final c = make();
      await c.checkIfDue();
      await c.later();
      expect(c.bannerVisible, isFalse);
      expect(store.snoozeKey, '1.4.1+32');
      now = t0.add(const Duration(hours: 1));
      await c.checkIfDue();
      expect(c.bannerVisible, isFalse);
      expect(c.hasUpdate, isTrue, reason: 'chấm đỏ vẫn còn');
      config.channel = const AppReleaseChannel(latestVersion: '1.4.2', latestBuild: 33);
      now = t0.add(const Duration(hours: 2));
      await c.checkIfDue();
      expect(c.bannerVisible, isTrue);
    });

    test('đã ở bản mới nhất → "Đang dùng bản mới nhất"', () async {
      config.channel = const AppReleaseChannel(latestVersion: '1.4.0', latestBuild: 31);
      final c = make();
      await c.checkNow();
      expect(c.phase, AppUpdatePhase.upToDate);
      expect(c.hasUpdate, isFalse);
    });

    test('debug (tự kiểm tắt): không tự kiểm, nút Kiểm tra vẫn chạy', () async {
      final c = make(auto: false);
      await c.checkIfDue();
      expect(config.calls, 0);
      await c.checkNow();
      expect(config.calls, 1);
    });

    test('iOS: cấu hình chưa có số → iTunes làm nguồn phụ, bấm Cập nhật mở App Store', () async {
      config.channel = const AppReleaseChannel();
      final ios = FakeIos(const IosStoreRelease(version: '1.4.1', trackViewUrl: iosUrl));
      final c = make(platform: AppUpdatePlatform.ios, ios: ios, current: const AppBuild('1.4.0', 31));
      await c.checkIfDue();
      expect(ios.calls, 1);
      expect(c.offer!.target.version, '1.4.1');
      await c.startUpdate();
      expect(launcher.opened, [iosUrl]);
    });

    test('iOS: cấu hình có số thì không cần iTunes (TestFlight không có trên lookup)', () async {
      final ios = FakeIos(null);
      final c = make(platform: AppUpdatePlatform.ios, ios: ios);
      await c.checkIfDue();
      expect(ios.calls, 0);
      expect(c.phase, AppUpdatePhase.available);
    });

    test('nhận push khi đang mở: hiện banner ngay kể cả đã "Để sau"; máy chủ còn cache cũ thì tin gói đẩy', () async {
      config.channel = const AppReleaseChannel(latestVersion: '1.4.0', latestBuild: 31);
      final c = make();
      await c.checkIfDue();
      expect(c.phase, AppUpdatePhase.upToDate);
      final handled = await c.handlePush(
        {'type': 'app.update', 'platform': 'android', 'version': '1.4.1', 'build': '32', 'storeUrl': playUrl, 'required': 'false'},
        tapped: false,
      );
      expect(handled, isTrue);
      expect(c.bannerVisible, isTrue);
      expect(c.offer!.target.label, '1.4.1 (32)');
      expect(launcher.opened, isEmpty);
    });

    test('bấm push: vào luồng cập nhật (không có Play → mở CH Play)', () async {
      final c = make();
      await c.handlePush({'type': 'app.update', 'platform': 'android', 'version': '1.4.1', 'build': '32', 'storeUrl': playUrl},
          tapped: true);
      expect(launcher.opened, [playUrl]);
    });

    test('push sai nền tảng hoặc máy đã ở bản đó: không báo; push khác loại để luồng thường xử lý', () async {
      config.channel = const AppReleaseChannel(latestVersion: '1.4.0', latestBuild: 31);
      final c = make();
      expect(await c.handlePush({'type': 'app.update', 'platform': 'ios', 'version': '9.0.0'}, tapped: true), isTrue);
      expect(await c.handlePush({'type': 'app.update', 'platform': 'android', 'version': '1.4.0', 'build': '31'}, tapped: true),
          isTrue);
      expect(c.bannerVisible, isFalse);
      expect(launcher.opened, isEmpty);
      expect(await c.handlePush({'type': 'notification.created'}, tapped: true), isFalse);
    });

    test('nền tảng không hỗ trợ thì không làm gì', () async {
      final c = make(platform: AppUpdatePlatform.unsupported);
      await c.checkIfDue();
      await c.checkNow();
      expect(config.calls, 0);
    });
  });

  test('Chuỗi hiển thị có đủ ở vi.json và en.json, nhãn ngắn', () {
    final vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
    final en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
    const keys = [
      'app_update.available',
      'app_update.available_unknown',
      'app_update.update',
      'app_update.later',
      'app_update.required_title',
      'app_update.required_help',
      'app_update.current',
      'app_update.downloading',
      'app_update.downloaded',
      'app_update.restart',
      'app_update.checking',
      'app_update.up_to_date',
      'app_update.error',
      'app_update.retry',
      'app_update.check',
      'app_update.more',
      'app_update.less',
      'app_update.version_value',
    ];
    for (final k in keys) {
      expect(vi[k], isA<String>(), reason: 'vi thiếu $k');
      expect(en[k], isA<String>(), reason: 'en thiếu $k');
      if (k != 'app_update.required_help') expect((vi[k] as String).length, lessThanOrEqualTo(26), reason: 'nhãn $k phải ngắn');
    }
    expect(vi['app_update.available'], 'Có bản {version}');
  });
}
