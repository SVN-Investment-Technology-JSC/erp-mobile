import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/home/data/models/home_hero_settings.dart';
import 'package:power_quality_analysis/features/home/data/services/home_hero_service.dart';
import 'package:power_quality_analysis/features/home/presentation/providers/home_hero_controller.dart';

class _FakeService implements HomeHeroService {
  HomeHeroPrefs? next;
  Map<String, dynamic>? saved;
  bool fail = false;

  @override
  Future<HomeHeroPrefs?> fetch() async => next;

  @override
  Future<HomeHeroPrefs> save(Map<String, dynamic> overrides) async {
    if (fail) throw HomeHeroSaveException('Máy chủ từ chối.');
    saved = overrides;
    return HomeHeroPrefs(
      effective: HomeHeroSettings.fromJson(overrides),
      customized: overrides.isNotEmpty,
      userCustomized: overrides.isNotEmpty,
    );
  }
}

void main() {
  test('lỗi mạng khi tải thì giữ giao diện cũ (không customized)', () async {
    final c = HomeHeroController.forTest(_FakeService());
    await c.load();
    expect(c.prefs.customized, isFalse);
    expect(c.loaded, isFalse);
  });

  test('tải được thì cập nhật và báo người nghe', () async {
    final service = _FakeService()..next = HomeHeroPrefs.fromJson({'user': {'titleSize': 30}, 'company': {}, 'effective': {'titleSize': 30}});
    final c = HomeHeroController.forTest(service);
    var notified = 0;
    c.addListener(() => notified++);
    await c.load();
    expect(c.prefs.effective.titleSize, 30);
    expect(c.prefs.customized, isTrue);
    expect(notified, 1);
  });

  test('lưu gửi đúng phần khác mặc định; khôi phục gửi thân rỗng', () async {
    final service = _FakeService();
    final c = HomeHeroController.forTest(service);
    await c.save(HomeHeroSettings.defaults.copyWith(bodySize: 16));
    expect(service.saved, {'bodySize': 16});
    expect(c.prefs.effective.bodySize, 16);
    await c.reset();
    expect(service.saved, isEmpty);
    expect(c.prefs.customized, isFalse);
  });

  test('máy chủ từ chối thì ném lỗi và giữ nguyên giá trị cũ', () async {
    final service = _FakeService();
    final c = HomeHeroController.forTest(service);
    service.fail = true;
    await expectLater(c.save(HomeHeroSettings.defaults.copyWith(titleSize: 30)), throwsA(isA<HomeHeroSaveException>()));
    expect(c.prefs.effective.titleSize, 26);
  });
}
