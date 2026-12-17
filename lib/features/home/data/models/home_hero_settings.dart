import 'dart:math' as math;
import 'dart:ui' show Color;

/// Tuỳ chỉnh khối chào ở Trang chủ, khớp web (`packages/contracts/identity/src/lib/home-hero.ts`):
/// máy chủ lưu theo người dùng, app chỉ đọc `effective` (đã ghép mặc định công ty và tuỳ chỉnh, đã ép tương phản).
class HomeHeroSettings {
  final bool gradient;
  final String bgFrom;
  final String bgTo;
  final int bgAngle;
  final String textPrimary;
  final String textSecondary;
  final String accent;
  final int titleSize;
  final int bodySize;
  final int buttonSize;
  final String fontFamily;

  const HomeHeroSettings({
    this.gradient = true,
    this.bgFrom = '#072144',
    this.bgTo = '#0a5a96',
    this.bgAngle = 135,
    this.textPrimary = '#ffffff',
    this.textSecondary = '#e6eef8',
    this.accent = '#8be1ff',
    this.titleSize = 26,
    this.bodySize = 14,
    this.buttonSize = 14,
    this.fontFamily = 'default',
  });

  static const defaults = HomeHeroSettings();
  static const minContrast = 4.5;
  static const titleRange = (min: 18, max: 40);
  static const bodyRange = (min: 12, max: 20);
  static const buttonRange = (min: 11, max: 18);

  HomeHeroSettings copyWith({
    bool? gradient,
    String? bgFrom,
    String? bgTo,
    int? bgAngle,
    String? textPrimary,
    String? textSecondary,
    String? accent,
    int? titleSize,
    int? bodySize,
    int? buttonSize,
    String? fontFamily,
  }) =>
      HomeHeroSettings(
        gradient: gradient ?? this.gradient,
        bgFrom: bgFrom ?? this.bgFrom,
        bgTo: bgTo ?? this.bgTo,
        bgAngle: bgAngle ?? this.bgAngle,
        textPrimary: textPrimary ?? this.textPrimary,
        textSecondary: textSecondary ?? this.textSecondary,
        accent: accent ?? this.accent,
        titleSize: titleSize ?? this.titleSize,
        bodySize: bodySize ?? this.bodySize,
        buttonSize: buttonSize ?? this.buttonSize,
        fontFamily: fontFamily ?? this.fontFamily,
      );

  /// Chỉ giữ những mục khác mặc định hệ thống (thân gửi lên máy chủ; `{}` là về mặc định).
  Map<String, dynamic> toOverrides() {
    final d = defaults;
    return {
      if (gradient != d.gradient) 'bgMode': gradient ? 'gradient' : 'solid',
      if (bgFrom != d.bgFrom) 'bgFrom': bgFrom,
      if (bgTo != d.bgTo) 'bgTo': bgTo,
      if (bgAngle != d.bgAngle) 'bgAngle': bgAngle,
      if (textPrimary != d.textPrimary) 'textPrimary': textPrimary,
      if (textSecondary != d.textSecondary) 'textSecondary': textSecondary,
      if (accent != d.accent) 'accent': accent,
      if (titleSize != d.titleSize) 'titleSize': titleSize,
      if (bodySize != d.bodySize) 'bodySize': bodySize,
      if (buttonSize != d.buttonSize) 'buttonSize': buttonSize,
      if (fontFamily != d.fontFamily) 'fontFamily': fontFamily,
    };
  }

  /// Đọc phòng thủ: giá trị sai hoặc thiếu thì dùng mặc định, không bao giờ ném lỗi.
  factory HomeHeroSettings.fromJson(Object? json) {
    if (json is! Map) return defaults;
    final d = defaults;
    String color(String key, String fallback) {
      final v = json[key];
      return v is String && _hex.hasMatch(v) ? v.toLowerCase() : fallback;
    }

    int number(String key, int fallback, int min, int max) {
      final v = json[key];
      final n = v is num ? v.round() : (v is String ? int.tryParse(v) : null);
      return n == null ? fallback : n.clamp(min, max);
    }

    final font = json['fontFamily'];
    return HomeHeroSettings(
      gradient: json['bgMode'] != 'solid',
      bgFrom: color('bgFrom', d.bgFrom),
      bgTo: color('bgTo', d.bgTo),
      bgAngle: number('bgAngle', d.bgAngle, 0, 360),
      textPrimary: color('textPrimary', d.textPrimary),
      textSecondary: color('textSecondary', d.textSecondary),
      accent: color('accent', d.accent),
      titleSize: number('titleSize', d.titleSize, titleRange.min, titleRange.max),
      bodySize: number('bodySize', d.bodySize, bodyRange.min, bodyRange.max),
      buttonSize: number('buttonSize', d.buttonSize, buttonRange.min, buttonRange.max),
      fontFamily: font is String && font.isNotEmpty ? font : d.fontFamily,
    );
  }

  static final _hex = RegExp(r'^#[0-9a-fA-F]{6}$');

  List<String> get backgroundStops => gradient ? [bgFrom, bgTo] : [bgFrom];

  /// Màu chữ nào chưa đạt tương phản tối thiểu (tên trường khớp web: textPrimary, textSecondary, accent).
  Map<String, double> contrastIssues() {
    final out = <String, double>{};
    for (final entry in {'textPrimary': textPrimary, 'textSecondary': textSecondary, 'accent': accent}.entries) {
      final ratio = backgroundStops.map((s) => contrastRatio(entry.value, s)).reduce(math.min);
      if (ratio < minContrast) out[entry.key] = ratio;
    }
    return out;
  }

  /// Font của Flutter cho mã font của web. App không đóng gói font riêng nên chỉ dùng họ font hệ thống:
  /// font có chân thành `serif`, cô đặc thành `sans-serif-condensed`, còn lại theo font của app.
  String? get platformFontFamily => fontFamilyFor(fontFamily);

  static const _serif = {'times', 'georgia', 'merriweather', 'playfair-display', 'noto-serif'};

  static String? fontFamilyFor(String id) {
    if (_serif.contains(id)) return 'serif';
    if (id == 'roboto-condensed') return 'sans-serif-condensed';
    return null;
  }

  @override
  bool operator ==(Object other) =>
      other is HomeHeroSettings && _stringify() == other._stringify();

  @override
  int get hashCode => _stringify().hashCode;

  String _stringify() => '$gradient|$bgFrom|$bgTo|$bgAngle|$textPrimary|$textSecondary|$accent|$titleSize|$bodySize|$buttonSize|$fontFamily';
}

/// Phản hồi của `GET /api/platform/v1/home-hero`.
class HomeHeroPrefs {
  final HomeHeroSettings effective;

  /// Người dùng hoặc công ty đã tuỳ chỉnh: false thì app giữ giao diện khối chào cũ của mobile.
  final bool customized;
  final bool userCustomized;

  const HomeHeroPrefs({this.effective = HomeHeroSettings.defaults, this.customized = false, this.userCustomized = false});

  factory HomeHeroPrefs.fromJson(Object? json) {
    if (json is! Map) return const HomeHeroPrefs();
    bool filled(Object? v) => v is Map && v.isNotEmpty;
    final user = filled(json['user']);
    final company = filled(json['company']);
    return HomeHeroPrefs(
      effective: HomeHeroSettings.fromJson(json['effective']),
      customized: user || company,
      userCustomized: user,
    );
  }
}

/// Bộ màu dựng sẵn, cùng bộ với web.
class HomeHeroPreset {
  final String id;
  final String labelKey;
  final HomeHeroSettings values;
  const HomeHeroPreset(this.id, this.labelKey, this.values);
}

const homeHeroPresets = <HomeHeroPreset>[
  HomeHeroPreset('ocean', 'home_hero.preset.ocean', HomeHeroSettings()),
  HomeHeroPreset('forest', 'home_hero.preset.forest', HomeHeroSettings(bgFrom: '#052e16', bgTo: '#166534', textSecondary: '#e7f5ec', accent: '#bbf7d0')),
  HomeHeroPreset('sunset', 'home_hero.preset.sunset', HomeHeroSettings(bgFrom: '#4c1d95', bgTo: '#9a3412', bgAngle: 120, textSecondary: '#fdf2e9', accent: '#fde68a')),
  HomeHeroPreset('graphite', 'home_hero.preset.graphite', HomeHeroSettings(bgFrom: '#0f172a', bgTo: '#334155', textSecondary: '#e2e8f0', accent: '#fcd34d')),
  HomeHeroPreset('wine', 'home_hero.preset.wine', HomeHeroSettings(bgFrom: '#4a0d1c', bgTo: '#9f1239', textSecondary: '#ffe4ea', accent: '#fecdd3')),
  HomeHeroPreset('paper', 'home_hero.preset.paper', HomeHeroSettings(gradient: false, bgFrom: '#eef4fb', bgTo: '#eef4fb', textPrimary: '#0f172a', textSecondary: '#334155', accent: '#1d4ed8')),
  HomeHeroPreset('solid-navy', 'home_hero.preset.solid_navy', HomeHeroSettings(gradient: false, bgFrom: '#0b2a55', bgTo: '#0b2a55', textSecondary: '#e6eef8', accent: '#93e0ff')),
];

/// Font cho chọn trên mobile (mã giống web): chỉ những họ font hệ thống mà app thật sự vẽ được.
const homeHeroFontChoices = <(String id, String labelKey)>[
  ('default', 'home_hero.font.default'),
  ('georgia', 'home_hero.font.serif'),
  ('roboto-condensed', 'home_hero.font.condensed'),
];

Color colorFromHex(String hex) {
  final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16) ?? 0;
  return Color(0xFF000000 | v);
}

String hexFromColor(Color c) {
  String two(double v) => (v * 255).round().clamp(0, 255).toRadixString(16).padLeft(2, '0');
  return '#${two(c.r)}${two(c.g)}${two(c.b)}';
}

double _channel(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();

double relativeLuminance(String hex) {
  final c = colorFromHex(hex);
  return 0.2126 * _channel(c.r) + 0.7152 * _channel(c.g) + 0.0722 * _channel(c.b);
}

/// Tỉ lệ tương phản WCAG (1 đến 21), cùng công thức với web.
double contrastRatio(String a, String b) {
  final la = relativeLuminance(a);
  final lb = relativeLuminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}
