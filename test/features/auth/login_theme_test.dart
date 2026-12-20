import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:power_quality_analysis/features/auth/data/login_theme.dart';
import 'package:power_quality_analysis/features/auth/data/services/login_theme_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'login_theme_fixture.dart';

void main() {
  group('LoginThemeData.parse', () {
    test('mặc định trùng defaultLoginTheme() của web', () {
      final d = LoginThemeData.defaults;
      expect(d.accentFrom, parseLoginColor('#2563eb'));
      expect(d.accentTo, parseLoginColor('#1b47a9'));
      expect(d.bgFrom, parseLoginColor('#eef3fd'));
      expect(d.fieldBorder, parseLoginColor('#64748b'));
      expect(d.error, parseLoginColor('#c22121'));
      expect(d.onAccent, parseLoginColor('#ffffff'));
      expect(d.radius, 28);
      expect(d.titleSize, 32);
      expect(d.texts.brandName, 'SVN ERP');
      expect(d.texts.title, 'Không gian làm việc số');
      expect(d.texts.strengths.map((s) => s.title), ['Triển khai nhanh', 'An toàn dữ liệu', 'Đa doanh nghiệp']);
      expect([d.showModules, d.showIllustration, d.showStrengths], [true, true, true]);
    });

    test('đọc đúng phản hồi thật của máy chủ', () {
      final t = LoginThemeData.parse(liveSample());
      expect(t.accentFrom, parseLoginColor('#0b86e3'));
      expect(t.accentTo, parseLoginColor('#024b83'));
      expect(t.label, parseLoginColor('#045795'));
      expect(t.fieldBorder, parseLoginColor('#5793c0'));
      expect(t.texts.footer, 'Chưa có tài khoản? Liên hệ quản trị viên doanh nghiệp.');
    });

    test('dữ liệu không đúng hình dạng → mặc định', () {
      for (final bad in <Object?>[
        null,
        'x',
        42,
        [],
        {},
        {'vars': {}, 'texts': {}},
        {'vars': [], 'texts': {}, 'show': {}},
      ]) {
        final t = LoginThemeData.parse(bad);
        expect(jsonEncode(t.toJson()), jsonEncode(LoginThemeData.defaults.toJson()), reason: '$bad');
      }
    });

    test('chỉ nhận màu #rrggbb; mục sai về mặc định của mục đó', () {
      final raw = liveSample();
      final vars = raw['vars']! as Map<String, Object?>;
      vars['--ept-login-accent-from'] = 'red';
      vars['--ept-login-accent-to'] = '#fff';
      vars['--ept-login-title'] = 'rgb(1,2,3)';
      vars['--ept-login-label'] = '#11223344';
      vars['--ept-login-text'] = '#12345g';
      vars['--ept-login-muted'] = 12;
      vars['--ept-login-card'] = '#ABCDEF';
      vars['--unknown'] = '#000000';
      final t = LoginThemeData.parse(raw);
      expect(t.accentFrom, LoginThemeData.defaults.accentFrom);
      expect(t.accentTo, LoginThemeData.defaults.accentTo);
      expect(t.title, LoginThemeData.defaults.title);
      expect(t.label, LoginThemeData.defaults.label);
      expect(t.text, LoginThemeData.defaults.text);
      expect(t.muted, LoginThemeData.defaults.muted);
      expect(t.card, parseLoginColor('#abcdef'));
      expect(t.vars.containsKey('--unknown'), isFalse);
    });

    test('số đo px trong khoảng, ngoài khoảng hoặc sai dạng → mặc định', () {
      Map<String, Object?> withPx(String radius, String size) {
        final raw = liveSample();
        (raw['vars']! as Map<String, Object?>)
          ..['--ept-login-radius'] = radius
          ..['--ept-login-title-size'] = size;
        return raw;
      }

      expect(LoginThemeData.parse(withPx('12px', '40px')).radius, 12);
      expect(LoginThemeData.parse(withPx('12px', '40px')).titleSize, 40);
      expect(LoginThemeData.parse(withPx('0', '22')).radius, 0);
      expect(LoginThemeData.parse(withPx('49px', '45px')).radius, 28);
      expect(LoginThemeData.parse(withPx('49px', '45px')).titleSize, 32);
      expect(LoginThemeData.parse(withPx('-1px', '10px')).radius, 28);
      expect(LoginThemeData.parse(withPx('1e2px', '21px')).titleSize, 32);
      expect(LoginThemeData.parse(withPx('12.5px', 'calc(1px)')).radius, 28);
    });

    test('chữ ngắn, không ký tự điều khiển hay < >', () {
      final raw = liveSample();
      final texts = raw['texts']! as Map<String, Object?>;
      texts['brandName'] = '  ACME   Cloud  ';
      texts['title'] = 'x' * 61;
      texts['eyebrow'] = '<script>';
      texts['footer'] = 'a\u0000b';
      texts['tagline'] = 7;
      texts['strengths'] = [
        {'title': 'Nhanh', 'sub': 'y' * 41},
      ];
      final t = LoginThemeData.parse(raw);
      final d = kLoginThemeDefaultTexts;
      expect(t.texts.brandName, 'ACME Cloud');
      expect(t.texts.title, d.title);
      expect(t.texts.eyebrow, d.eyebrow);
      expect(t.texts.footer, d.footer);
      expect(t.texts.tagline, d.tagline);
      expect(t.texts.strengths[0].title, 'Nhanh');
      expect(t.texts.strengths[0].sub, d.strengths[0].sub);
      expect(t.texts.strengths[2].title, d.strengths[2].title);
    });

    test('bật/tắt khối chỉ nhận bool', () {
      final raw = liveSample();
      raw['show'] = {'modules': false, 'illustration': 'no', 'strengths': 0};
      final t = LoginThemeData.parse(raw);
      expect(t.showModules, isFalse);
      expect(t.showIllustration, isTrue);
      expect(t.showStrengths, isTrue);
    });

    test('thiếu màu chữ trên nút: tính theo hai đầu gradient như loginOnAccent của web', () {
      final raw = liveSample();
      final vars = raw['vars']! as Map<String, Object?>;
      vars.remove('--ept-login-on-accent');
      vars['--ept-login-accent-from'] = '#fde68a';
      vars['--ept-login-accent-to'] = '#fcd34d';
      expect(LoginThemeData.parse(raw).onAccent, parseLoginColor('#18181b'));
      vars['--ept-login-accent-from'] = '#1e3a8a';
      vars['--ept-login-accent-to'] = '#172554';
      expect(LoginThemeData.parse(raw).onAccent, parseLoginColor('#ffffff'));
    });

    test('toJson → parse giữ nguyên (dùng cho bộ nhớ đệm)', () {
      final t = LoginThemeData.parse(liveSample());
      expect(jsonEncode(LoginThemeData.parse(jsonDecode(jsonEncode(t.toJson()))).toJson()), jsonEncode(t.toJson()));
    });
  });

  group('LoginThemeService', () {
    Map<String, Object?> custom() {
      final raw = liveSample();
      (raw['vars']! as Map<String, Object?>)['--ept-login-accent-from'] = '#7c3aed';
      (raw['texts']! as Map<String, Object?>)['brandName'] = 'ACME Cloud';
      return raw;
    }

    test('chưa có bản lưu, máy chủ lỗi → mặc định', () async {
      SharedPreferences.setMockInitialValues({});
      final s = LoginThemeService.forTest(fetcher: () async => null);
      await s.load();
      expect(s.cacheRead, isTrue);
      expect(s.data.accentFrom, LoginThemeData.defaults.accentFrom);
    });

    test('máy chủ trả cấu hình → dùng ngay và lưu; lần mở sau dùng bản lưu dù máy chủ lỗi', () async {
      SharedPreferences.setMockInitialValues({});
      final s = LoginThemeService.forTest(fetcher: () async => custom());
      var notified = 0;
      s.addListener(() => notified++);
      await s.load();
      expect(s.data.accentFrom, parseLoginColor('#7c3aed'));
      expect(s.data.texts.brandName, 'ACME Cloud');
      expect(notified, greaterThan(0));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LoginThemeService.cacheKey), contains('#7c3aed'));

      // "Mở lại app": bộ điều khiển mới, cùng bộ nhớ máy.
      final next = LoginThemeService.forTest(fetcher: () async => null);
      await next.init();
      expect(next.data.accentFrom, parseLoginColor('#7c3aed'), reason: 'dùng bản lưu ngay, trước khi hỏi máy chủ');
      await next.load();
      expect(next.data.texts.brandName, 'ACME Cloud', reason: 'máy chủ lỗi: giữ bản lưu');
    });

    test('máy chủ trả thân sai hình dạng → giữ bản đang dùng, không ghi đè bản lưu', () async {
      SharedPreferences.setMockInitialValues({LoginThemeService.cacheKey: jsonEncode(LoginThemeData.parse(custom()).toJson())});
      final s = LoginThemeService.forTest(fetcher: () async => {'error': 'oops'});
      await s.load();
      expect(s.data.texts.brandName, 'ACME Cloud');
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(LoginThemeService.cacheKey), contains('ACME Cloud'));
    });

    test('bản lưu hỏng → mặc định, không ném lỗi', () async {
      SharedPreferences.setMockInitialValues({LoginThemeService.cacheKey: '{not json'});
      final s = LoginThemeService.forTest(fetcher: () async => null);
      await s.load();
      expect(s.data.accentFrom, LoginThemeData.defaults.accentFrom);
    });

    test('không hỏi lại máy chủ trong 2 phút trừ khi force', () async {
      SharedPreferences.setMockInitialValues({});
      var calls = 0;
      final s = LoginThemeService.forTest(
        fetcher: () async {
          calls++;
          return custom();
        },
      );
      await s.load();
      await s.load();
      expect(calls, 1);
      await s.load(force: true);
      expect(calls, 2);
    });
  });
}
