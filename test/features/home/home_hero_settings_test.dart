import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/home/data/models/home_hero_settings.dart';

void main() {
  group('contrastRatio', () {
    test('trắng trên đen là 21, cùng màu là 1', () {
      expect(contrastRatio('#ffffff', '#000000'), closeTo(21, 0.01));
      expect(contrastRatio('#336699', '#336699'), closeTo(1, 1e-6));
    });
    test('khớp web: trắng trên #0a5a96 khoảng 7,2', () {
      expect(contrastRatio('#ffffff', '#0a5a96'), closeTo(7.2, 0.05));
    });
  });

  group('mặc định và bộ màu', () {
    test('mặc định đạt tương phản AA trên cả hai đầu dải màu', () {
      expect(HomeHeroSettings.defaults.contrastIssues(), isEmpty);
    });
    test('mọi bộ màu dựng sẵn đạt tương phản', () {
      for (final p in homeHeroPresets) {
        expect(p.values.contrastIssues(), isEmpty, reason: p.id);
      }
    });
  });

  group('fromJson', () {
    test('đọc đủ trường, màu về chữ thường', () {
      final s = HomeHeroSettings.fromJson({
        'bgMode': 'solid',
        'bgFrom': '#0A5A96',
        'titleSize': 30,
        'bodySize': '16',
        'fontFamily': 'georgia',
      });
      expect(s.gradient, isFalse);
      expect(s.bgFrom, '#0a5a96');
      expect(s.titleSize, 30);
      expect(s.bodySize, 16);
      expect(s.platformFontFamily, 'serif');
    });
    test('giá trị sai hoặc ngoài khoảng thì dùng mặc định hoặc kẹp lại, không ném lỗi', () {
      final s = HomeHeroSettings.fromJson({'bgFrom': 'red', 'titleSize': 999, 'buttonSize': -3, 'accent': null});
      expect(s.bgFrom, HomeHeroSettings.defaults.bgFrom);
      expect(s.titleSize, HomeHeroSettings.titleRange.max);
      expect(s.buttonSize, HomeHeroSettings.buttonRange.min);
      expect(s.accent, HomeHeroSettings.defaults.accent);
      expect(HomeHeroSettings.fromJson('x'), HomeHeroSettings.defaults);
      expect(HomeHeroSettings.fromJson(null), HomeHeroSettings.defaults);
    });
  });

  group('toOverrides', () {
    test('chỉ gửi mục khác mặc định; mặc định ra thân rỗng', () {
      expect(HomeHeroSettings.defaults.toOverrides(), isEmpty);
      final o = HomeHeroSettings.defaults.copyWith(titleSize: 30, gradient: false, accent: '#ffffff').toOverrides();
      expect(o, {'bgMode': 'solid', 'accent': '#ffffff', 'titleSize': 30});
    });
  });

  group('contrastIssues', () {
    test('chữ trắng trên nền trắng bị báo cả ba màu chữ', () {
      final s = HomeHeroSettings.defaults.copyWith(gradient: false, bgFrom: '#ffffff', accent: '#ffffff');
      expect(s.contrastIssues().keys, containsAll(['textPrimary', 'textSecondary', 'accent']));
    });
    test('dải màu: phải đọc được trên cả hai đầu', () {
      final s = HomeHeroSettings.defaults.copyWith(bgFrom: '#000000', bgTo: '#ffffff');
      expect(s.contrastIssues().containsKey('textPrimary'), isTrue);
    });
  });

  group('HomeHeroPrefs', () {
    test('chưa ai chỉnh thì không customized (mobile giữ khối chào cũ)', () {
      final p = HomeHeroPrefs.fromJson({'user': {}, 'company': {}, 'effective': {'titleSize': 26}});
      expect(p.customized, isFalse);
    });
    test('người dùng hoặc công ty đã chỉnh thì customized', () {
      expect(HomeHeroPrefs.fromJson({'user': {'titleSize': 30}, 'company': {}, 'effective': {'titleSize': 30}}).userCustomized, isTrue);
      expect(HomeHeroPrefs.fromJson({'user': {}, 'company': {'bodySize': 16}, 'effective': {'bodySize': 16}}).customized, isTrue);
      expect(HomeHeroPrefs.fromJson('lỗi').customized, isFalse);
    });
  });
}
