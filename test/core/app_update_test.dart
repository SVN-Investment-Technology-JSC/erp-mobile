import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/core/app_update/app_update_checker.dart';
import 'package:power_quality_analysis/core/app_update/app_update_logic.dart';

class FakeStore implements AppUpdateStore {
  DateTime? lastCheck;
  String? snoozeVersion;
  DateTime? snoozeAt;

  @override
  Future<DateTime?> readLastCheck() async => lastCheck;
  @override
  Future<void> writeLastCheck(DateTime at) async => lastCheck = at;
  @override
  Future<({String? version, DateTime? at})> readIosSnooze() async => (version: snoozeVersion, at: snoozeAt);
  @override
  Future<void> writeIosSnooze(String version, DateTime at) async {
    snoozeVersion = version;
    snoozeAt = at;
  }
}

class FakePlay implements PlayUpdateGateway {
  FakePlay(this.state);
  PlayUpdateState state;
  Object? checkError;
  bool flexibleResult = true;
  int checks = 0, flexibleStarts = 0, immediates = 0, completes = 0;

  @override
  Future<PlayUpdateState> check() async {
    checks++;
    if (checkError != null) throw checkError!;
    return state;
  }

  @override
  Future<bool> startFlexible() async {
    flexibleStarts++;
    return flexibleResult;
  }

  @override
  Future<void> performImmediate() async => immediates++;
  @override
  Future<void> completeFlexible() async => completes++;
}

class FakeIos implements IosStoreGateway {
  FakeIos(this.release);
  IosStoreRelease? release;
  int lookups = 0;
  @override
  Future<IosStoreRelease?> lookup() async {
    lookups++;
    return release;
  }
}

class FakeUi implements AppUpdateUi {
  bool answer = false;
  int restartPrompts = 0;
  Future<void> Function()? lastRestart;
  final List<IosStoreRelease> asked = [];
  final List<String> opened = [];

  @override
  void showRestartToUpdate(Future<void> Function() onRestart) {
    restartPrompts++;
    lastRestart = onRestart;
  }

  @override
  Future<bool> askIosUpdate(IosStoreRelease release) async {
    asked.add(release);
    return answer;
  }

  @override
  Future<void> openStore(String url) async => opened.add(url);
}

const release = IosStoreRelease(
  version: '1.3.1',
  trackViewUrl: 'https://apps.apple.com/vn/app/id1',
  releaseNotes: 'Sửa lỗi',
);

void main() {
  group('So phiên bản', () {
    test('so theo từng số, không theo chuỗi', () {
      expect(isNewerVersion('1.2.10', '1.2.9'), isTrue);
      expect(isNewerVersion('1.2.9', '1.2.10'), isFalse);
      expect(isNewerVersion('2.0', '1.99.99'), isTrue);
      expect(isNewerVersion('1.3.0', '1.3.0'), isFalse);
    });

    test('bỏ số build, hậu tố và chữ v; thiếu số coi là 0', () {
      expect(compareVersions('1.3.0+28', '1.3.0'), 0);
      expect(compareVersions('v1.3', '1.3.0'), 0);
      expect(compareVersions('1.4.0-beta', '1.3.9'), greaterThan(0));
      expect(compareVersions('1.2', '1.2.1'), lessThan(0));
    });

    test('chuỗi rỗng/hỏng không bao giờ là bản mới', () {
      expect(isNewerVersion('', '1.0.0'), isFalse);
      expect(isNewerVersion('1.0.0', ''), isFalse);
    });
  });

  group('Mốc 6 giờ', () {
    final now = DateTime(2026, 12, 14, 12);
    test('chưa từng kiểm hoặc đủ 6 giờ thì kiểm', () {
      expect(shouldCheckNow(lastCheck: null, now: now), isTrue);
      expect(shouldCheckNow(lastCheck: now.subtract(const Duration(hours: 6)), now: now), isTrue);
    });
    test('chưa đủ 6 giờ thì không kiểm', () {
      expect(shouldCheckNow(lastCheck: now.subtract(const Duration(hours: 5, minutes: 59)), now: now), isFalse);
    });
    test('mốc ở tương lai (đổi giờ máy) thì kiểm lại', () {
      expect(shouldCheckNow(lastCheck: now.add(const Duration(days: 1)), now: now), isTrue);
    });
  });

  group('iOS: có báo không', () {
    final now = DateTime(2026, 12, 14, 12);
    bool prompt(String store, String current, {String? sv, DateTime? sa}) => shouldPromptIos(
          storeVersion: store,
          currentVersion: current,
          snoozedVersion: sv,
          snoozedAt: sa,
          now: now,
        );

    test('bản đang chạy cao hơn hoặc bằng (TestFlight/dev) thì không báo', () {
      expect(prompt('1.3.0', '1.3.0'), isFalse);
      expect(prompt('1.3.0', '1.4.0'), isFalse);
      expect(prompt('1.3.1', '1.3.0'), isTrue);
    });

    test('"Để sau" chặn cùng phiên bản trong 24 giờ', () {
      expect(prompt('1.3.1', '1.3.0', sv: '1.3.1', sa: now.subtract(const Duration(hours: 23))), isFalse);
      expect(prompt('1.3.1', '1.3.0', sv: '1.3.1', sa: now.subtract(const Duration(hours: 24))), isTrue);
    });

    test('"Để sau" bản cũ không chặn bản mới hơn', () {
      expect(prompt('1.3.2', '1.3.0', sv: '1.3.1', sa: now.subtract(const Duration(hours: 1))), isTrue);
    });
  });

  group('Android: chọn flexible/immediate', () {
    PlayUpdateState s({
      PlayUpdateAvailability a = PlayUpdateAvailability.available,
      PlayInstallStatus st = PlayInstallStatus.unknown,
      bool imm = true,
      bool flex = true,
      int? stale,
      int prio = 0,
    }) =>
        PlayUpdateState(
          availability: a,
          installStatus: st,
          immediateAllowed: imm,
          flexibleAllowed: flex,
          stalenessDays: stale,
          priority: prio,
        );

    test('mặc định là flexible', () {
      expect(chooseAndroidUpdateAction(s()), AndroidUpdateAction.flexible);
      expect(chooseAndroidUpdateAction(s(stale: 6, prio: 3)), AndroidUpdateAction.flexible);
    });

    test('chậm >= 7 ngày hoặc ưu tiên >= 4 thì immediate (nếu Play cho phép)', () {
      expect(chooseAndroidUpdateAction(s(stale: 7)), AndroidUpdateAction.immediate);
      expect(chooseAndroidUpdateAction(s(prio: 4)), AndroidUpdateAction.immediate);
      expect(chooseAndroidUpdateAction(s(prio: 5, imm: false)), AndroidUpdateAction.flexible);
    });

    test('không có bản mới / Play không cho kiểu nào thì không làm gì', () {
      expect(chooseAndroidUpdateAction(s(a: PlayUpdateAvailability.notAvailable)), AndroidUpdateAction.none);
      expect(chooseAndroidUpdateAction(s(a: PlayUpdateAvailability.unknown)), AndroidUpdateAction.none);
      expect(chooseAndroidUpdateAction(s(flex: false, imm: true)), AndroidUpdateAction.none);
    });

    test('đã tải xong từ trước thì báo khởi động lại', () {
      expect(
        chooseAndroidUpdateAction(s(a: PlayUpdateAvailability.notAvailable, st: PlayInstallStatus.downloaded)),
        AndroidUpdateAction.completeDownloaded,
      );
    });

    test('đang tải flexible thì để yên; immediate bỏ dở thì tiếp tục', () {
      expect(
        chooseAndroidUpdateAction(s(a: PlayUpdateAvailability.inProgress, st: PlayInstallStatus.downloading)),
        AndroidUpdateAction.none,
      );
      expect(chooseAndroidUpdateAction(s(a: PlayUpdateAvailability.inProgress)), AndroidUpdateAction.immediate);
    });
  });

  group('Ghi chú & iTunes lookup', () {
    test('cắt ghi chú dài', () {
      expect(truncateReleaseNotes('abc', maxChars: 5), 'abc');
      expect(truncateReleaseNotes('abcdefgh', maxChars: 5), 'abcde…');
      expect(truncateReleaseNotes(null), '');
    });

    test('đọc kết quả iTunes', () {
      final r = parseItunesLookup({
        'resultCount': 1,
        'results': [
          {'version': '1.3.1', 'trackViewUrl': 'https://apps.apple.com/x', 'releaseNotes': 'Mới'},
        ],
      });
      expect(r?.version, '1.3.1');
      expect(r?.trackViewUrl, 'https://apps.apple.com/x');
      expect(r?.releaseNotes, 'Mới');
      expect(parseItunesLookup({'resultCount': 0, 'results': []}), isNull);
      expect(parseItunesLookup('rác'), isNull);
      expect(parseItunesLookup({'results': [{'version': '1.0'}]}), isNull);
    });
  });

  group('AppUpdateChecker', () {
    var now = DateTime(2026, 12, 14, 12);
    late FakeStore store;
    late FakeUi ui;

    setUp(() {
      now = DateTime(2026, 12, 14, 12);
      store = FakeStore();
      ui = FakeUi();
    });

    AppUpdateChecker android(FakePlay play) => AppUpdateChecker(
          platform: AppUpdatePlatform.android,
          store: store,
          ui: ui,
          currentVersion: () async => '1.3.0',
          play: play,
          clock: () => now,
        );

    AppUpdateChecker ios(FakeIos gw, {String current = '1.3.0'}) => AppUpdateChecker(
          platform: AppUpdatePlatform.ios,
          store: store,
          ui: ui,
          currentVersion: () async => current,
          ios: gw,
          clock: () => now,
        );

    test('Android flexible: tải xong thì hiện nút khởi động lại gọi completeFlexible', () async {
      final play = FakePlay(const PlayUpdateState(
        availability: PlayUpdateAvailability.available,
        flexibleAllowed: true,
        immediateAllowed: true,
      ));
      await android(play).checkIfDue();
      await pumpEventQueue();
      expect(play.flexibleStarts, 1);
      expect(ui.restartPrompts, 1);
      await ui.lastRestart!();
      expect(play.completes, 1);
    });

    test('Android immediate khi bản đã chậm nhiều ngày', () async {
      final play = FakePlay(const PlayUpdateState(
        availability: PlayUpdateAvailability.available,
        flexibleAllowed: true,
        immediateAllowed: true,
        stalenessDays: 10,
      ));
      await android(play).checkIfDue();
      expect(play.immediates, 1);
      expect(play.flexibleStarts, 0);
    });

    test('Android: lỗi Play (cài từ APK) thì im lặng, vẫn ghi mốc để không hỏi lại liên tục', () async {
      final play = FakePlay(const PlayUpdateState(availability: PlayUpdateAvailability.unknown))
        ..checkError = Exception('ERROR_APP_NOT_OWNED');
      final c = android(play);
      await c.checkIfDue();
      expect(store.lastCheck, now);
      expect(ui.restartPrompts, 0);
      now = now.add(const Duration(hours: 1));
      await c.checkIfDue();
      expect(play.checks, 1);
      now = now.add(const Duration(hours: 5));
      await c.checkIfDue();
      expect(play.checks, 2);
    });

    test('iOS: bấm "Cập nhật" mở trang App Store', () async {
      ui.answer = true;
      await ios(FakeIos(release)).checkIfDue();
      expect(ui.asked.single.version, '1.3.1');
      expect(ui.opened, ['https://apps.apple.com/vn/app/id1']);
      expect(store.snoozeVersion, isNull);
    });

    test('iOS: "Để sau" không hỏi lại cùng bản trong 24 giờ', () async {
      final gw = FakeIos(release);
      final c = ios(gw);
      await c.checkIfDue();
      expect(ui.asked, hasLength(1));
      expect(store.snoozeVersion, '1.3.1');

      now = now.add(const Duration(hours: 7)); // đủ 6 giờ, nhưng còn trong 24 giờ "Để sau"
      await c.checkIfDue();
      expect(gw.lookups, 2);
      expect(ui.asked, hasLength(1));

      now = now.add(const Duration(hours: 18)); // quá 24 giờ kể từ "Để sau"
      await c.checkIfDue();
      expect(ui.asked, hasLength(2));
    });

    test('iOS: bản TestFlight/dev cao hơn App Store thì không báo', () async {
      await ios(FakeIos(release), current: '1.4.0').checkIfDue();
      expect(ui.asked, isEmpty);
    });

    test('nền tảng không hỗ trợ thì không làm gì', () async {
      await AppUpdateChecker(
        platform: AppUpdatePlatform.unsupported,
        store: store,
        ui: ui,
        currentVersion: () async => '1.0.0',
      ).checkIfDue();
      expect(store.lastCheck, isNull);
    });
  });

  test('Chuỗi hiển thị có đủ ở vi.json và en.json', () {
    final vi = jsonDecode(File('assets/translations/vi.json').readAsStringSync()) as Map<String, dynamic>;
    final en = jsonDecode(File('assets/translations/en.json').readAsStringSync()) as Map<String, dynamic>;
    const keys = [
      'app_update.downloaded',
      'app_update.restart',
      'app_update.ios_title',
      'app_update.ios_body',
      'app_update.whats_new',
      'app_update.update',
      'app_update.later',
    ];
    for (final k in keys) {
      expect(vi[k], isA<String>(), reason: 'vi thiếu $k');
      expect(en[k], isA<String>(), reason: 'en thiếu $k');
    }
    expect(vi['app_update.downloaded'], 'Đã tải bản mới — Khởi động lại để cập nhật');
    expect(vi['app_update.ios_title'], contains('{version}'));
  });
}
