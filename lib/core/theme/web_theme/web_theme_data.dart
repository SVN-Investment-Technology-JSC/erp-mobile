import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';

import 'ep_color.dart';
import 'web_theme_defaults.g.dart';

/// Một họ màu của web đã dựng sẵn: màu gốc, 11 bậc, màu chữ đọc được trên nền họ đó.
@immutable
class WebColorFamily {
  const WebColorFamily({required this.base, required this.ramp, required this.overridden, this.contrast});

  final Color base;
  final Map<int, Color> ramp;

  /// Công ty đã đổi họ màu này (chỉ khi đó màu cứng trong mã mới đổi theo, như web).
  final bool overridden;
  final Color? contrast;

  Color operator [](int step) => ramp[step] ?? base;

  /// Màu chữ đặt trên nền [base] (như `--ept-<họ>-contrast` của web): máy chủ gửi thì dùng, không thì tính như `contrastOn`.
  Color get onBase => contrast ?? webContrastOn(base);
}

/// Như `contrastOn` của web (`ui-theme-color.ts`): chữ đen `#18181b` hoặc trắng, bên nào tương phản với [background] cao hơn.
Color webContrastOn(Color background) {
  double channel(double v) => v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  double luminance(Color c) => 0.2126 * channel(c.r) + 0.7152 * channel(c.g) + 0.0722 * channel(c.b);
  const dark = Color(0xFF18181B);
  final light = luminance(background);
  final withDark = (light + 0.05) / (luminance(dark) + 0.05);
  final withWhite = 1.05 / (light + 0.05);
  return withDark >= withWhite ? dark : const Color(0xFFFFFFFF);
}

/// Cỡ chữ và độ đậm của một vai trò chữ (tiêu đề trang, nút bấm, nhãn ô nhập...), như `UI_THEME_ROLES` của web.
@immutable
class WebTextRole {
  const WebTextRole(this.size, this.weight);
  final double size;
  final FontWeight weight;
}

/// Cấu hình giao diện của CÔNG TY đang đăng nhập, lấy nguyên từ web (`GET /api/platform/v1/theme`, phần `native`).
/// Mobile không tự đặt màu, cỡ chữ, font: web cấu hình gì thì đọc đúng cái đó; thiếu mục nào thì dùng mặc định của web
/// (`web_theme_defaults.g.dart`, chép từ `packages/contracts/identity/mobile/web-theme-defaults.json`).
@immutable
class WebThemeData {
  const WebThemeData._({
    required this.signature,
    required this.overridden,
    required this.fontId,
    required this.families,
    required this.colors,
    required this.fontSizes,
    required this.roles,
    required this.icons,
    required this.table,
  });

  /// Chuỗi JSON chuẩn hoá: hai cấu hình trùng chữ ký là như nhau (không cần vẽ lại).
  final String signature;

  /// Các mục công ty đã đổi (khoá token của web).
  final Set<String> overridden;

  /// Font web (`UI_THEME_FONTS`): `default` là Be Vietnam Pro.
  final String fontId;
  final Map<EpFamily, WebColorFamily> families;

  /// `text`, `textSub`, `textMuted`, `bg`, `surface`, `border`, `borderStrong`, `link`.
  final Map<String, Color> colors;

  /// `caption` 12, `small` 13, `body` 14, `title` 16, `heading` 20 (mặc định web).
  final Map<String, double> fontSizes;
  final Map<String, WebTextRole> roles;

  /// `xs` 12, `sm` 14, `md` 16, `lg` 20, `xl` 24.
  final Map<String, double> icons;

  /// Token bảng: `thBg`, `thColor`, `thSize`, `thWeight`, `thTransform`, `thHeight`, `tdSize`, `tdColor`, `rowHeight`, `rowHover`, `border`.
  final Map<String, Object> table;

  static WebThemeData? _defaults;

  /// Mặc định của web (không công ty nào đổi gì).
  static WebThemeData get defaults => _defaults ??= _parse(jsonDecode(kWebThemeDefaultsJson), null)!;

  /// Đọc `native` của API (hoặc bản lưu). Sai định dạng thì `null`; thiếu mục nào lấy mục đó của mặc định.
  static WebThemeData? tryParse(Object? json) => _parse(json, defaults);

  /// Phần `native` của phản hồi `GET /api/platform/v1/theme`, dạng JSON (để lưu và [tryParse]).
  /// Máy chủ chưa có `native` (bản web cũ) nhưng có `css.vars` thì dựng lại từ biến CSS công ty đã đổi, đúng nghĩa như web
  /// (`uiThemeCss`/`nativeUiTheme` trong `contracts-identity`). Không có gì dùng được thì `null`.
  static Object? nativeJsonOf(Object? body) {
    if (body is! Map) return null;
    final native = body['native'];
    if (native is Map) return native;
    final css = body['css'];
    final vars = css is Map ? css['vars'] : null;
    if (vars is! Map) return null;
    return nativeJsonFromCss(vars, body['overrides']);
  }

  /// Dựng `native` từ biến CSS của web (`--ept-<họ>-<bậc>`, `--ept-<họ>-contrast`, `--ept-text`, `--fs-body`, `--ep-th-*`...).
  /// `uiThemeCss` chỉ sinh biến cho mục công ty đã đổi: biến vắng thì [tryParse] lấy mặc định của web; họ màu có đủ 11 bậc là
  /// họ công ty đã đổi. Vai trò chữ chưa chỉnh riêng theo thang cỡ chữ như `followScale` của web.
  @visibleForTesting
  static Map<String, Object?> nativeJsonFromCss(Map<dynamic, dynamic> vars, Object? overrides) {
    String? raw(String name) {
      final v = vars[name];
      return v is String && v.trim().isNotEmpty ? v.trim() : null;
    }

    String? hex(String name) {
      final v = raw(name);
      return v != null && _hexPattern.hasMatch(v) ? v.toLowerCase() : null;
    }

    num? number(String name) {
      var v = raw(name);
      if (v == null) return null;
      if (v.endsWith('px')) v = v.substring(0, v.length - 2).trim();
      return num.tryParse(v);
    }

    Map<String, String>? ramp(String family) {
      final out = <String, String>{};
      for (final step in kEpSteps) {
        final c = hex('--ept-$family-$step');
        if (c == null) return null;
        out['$step'] = c;
      }
      return out;
    }

    final set = <String, String>{
      if (overrides is Map)
        for (final e in overrides.entries)
          if (e.key is String && e.value != null && '${e.value}'.trim().isNotEmpty) e.key as String: '${e.value}'.trim(),
    };

    final families = <String, Object?>{};
    for (final family in EpFamily.values) {
      if (family == EpFamily.neutral) continue;
      final r = ramp(family.name);
      if (r == null) continue;
      final contrast = hex('--ept-${family.name}-contrast') ?? _hexOf(webContrastOn(_hex(r['500']!)!));
      families[family.name] = {'base': r['500'], 'overridden': true, 'contrast': contrast, 'ramp': r};
    }
    final neutralRamp = ramp('neutral');

    const colorVars = {
      'text': '--ept-text',
      'textSub': '--ept-text-sub',
      'textMuted': '--ept-text-muted',
      'bg': '--ept-bg',
      'surface': '--ept-surface',
      'border': '--ept-border',
      'borderStrong': '--ept-border-strong',
      'link': '--ept-link',
    };
    final colors = <String, String>{
      for (final e in colorVars.entries)
        if (hex(e.value) != null) e.key: hex(e.value)!,
    };

    final d = defaults;
    final fontSizes = <String, num>{
      for (final k in const ['caption', 'small', 'body', 'title', 'heading'])
        if (number('--fs-$k') != null) k: number('--fs-$k')!,
    };
    // `followScale` của web: cỡ mặc định của vai trò bám mốc gần nhất của thang (cách đều thì mốc dưới), giữ khoảng chênh.
    final anchors = d.fontSizes.entries.toList()..sort((a, b) => a.value.compareTo(b.value));
    double followScale(double size) {
      if (anchors.isEmpty) return size;
      var anchor = anchors.first;
      for (final a in anchors) {
        if ((a.value - size).abs() < (anchor.value - size).abs()) anchor = a;
      }
      return (fontSizes[anchor.key] ?? anchor.value) + (size - anchor.value);
    }

    final roles = <String, Object?>{
      for (final e in d.roles.entries)
        e.key: {
          'size': number('--ept-role-${e.key}-size') ?? followScale(e.value.size),
          'weight': number('--ept-role-${e.key}-weight') ?? e.value.weight.value,
        },
    };
    final icons = <String, num>{
      for (final k in const ['xs', 'sm', 'md', 'lg', 'xl'])
        if (number('--ept-icon-$k') != null) k: number('--ept-icon-$k')!,
    };

    const tableColors = {'thBg': '--ep-th-bg', 'thColor': '--ep-th-color', 'tdColor': '--ep-td-color', 'rowHover': '--ep-row-hover', 'border': '--ep-table-border'};
    const tableNumbers = {'thSize': '--ep-th-size', 'thWeight': '--ep-th-weight', 'thHeight': '--ep-th-height', 'tdSize': '--ep-td-size', 'rowHeight': '--ep-row-height'};
    final transform = raw('--ep-th-transform');
    final table = <String, Object>{
      for (final e in tableColors.entries)
        if (hex(e.value) != null) e.key: hex(e.value)!,
      for (final e in tableNumbers.entries)
        if (number(e.value) != null) e.key: number(e.value)!,
      if (transform == 'none' || transform == 'uppercase') 'thTransform': transform!,
    };

    final fontId = set['fontFamily'];
    return {
      'version': supportedVersion,
      'overridden': set.keys.toList(),
      if (fontId != null) 'font': {'id': fontId, 'overridden': fontId != 'default'},
      'families': families,
      if (neutralRamp != null)
        'neutral': {'tone': set['neutralTone'] ?? 'custom', 'overridden': true, 'ramp': neutralRamp},
      'colors': colors,
      'fontSizes': fontSizes,
      'roles': roles,
      'icons': icons,
      'table': table,
    };
  }

  static String _hexOf(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

  bool get isDefault => overridden.isEmpty;

  Color color(String key, Color fallback) => colors[key] ?? fallback;
  double fontSize(String key) => fontSizes[key] ?? defaults.fontSizes[key] ?? 14;
  WebTextRole role(String id) => roles[id] ?? defaults.roles[id] ?? const WebTextRole(14, FontWeight.w400);
  double icon(String key) => icons[key] ?? defaults.icons[key] ?? 16;

  /// Họ màu công ty đã đổi → bảng sắc độ (cho [EpColorRuntime]).
  Map<EpFamily, Map<int, Color>> get overriddenRamps => {
        for (final e in families.entries)
          if (e.value.overridden) e.key: e.value.ramp,
      };

  /// Họ font Flutter cho font web. Font web không có sẵn trong app thì chọn font gần nhất đã đóng gói (đủ dấu tiếng Việt).
  String? get mobileFontFamily => mobileFontFamilyFor(fontId);

  static String? mobileFontFamilyFor(String id) {
    switch (id) {
      case 'default':
        return 'BeVietnamPro';
      case 'inter':
        return 'Inter';
      case 'noto-serif':
      case 'merriweather':
      case 'playfair-display':
      case 'times':
      case 'georgia':
        return 'NotoSerif';
      case 'system':
      case 'arial':
      case 'tahoma':
      case 'verdana':
      case 'trebuchet':
      case 'roboto':
      case 'roboto-condensed':
        return null; // font hệ thống của máy (Roboto / San Francisco)
      default:
        return 'BeVietnamPro';
    }
  }

  /// Phiên bản cấu trúc `native` mà bản app này hiểu (web `UI_THEME_NATIVE_VERSION`). Máy chủ gửi bản lớn hơn (đổi cấu trúc) thì
  /// dùng mặc định đóng gói cho tới khi cập nhật app.
  static const int supportedVersion = 1;

  static WebThemeData? _parse(Object? json, WebThemeData? fallback) {
    if (json is! Map) return null;
    final version = json['version'];
    if (version is num && version > supportedVersion) return null;
    final overridden = <String>{
      if (json['overridden'] is List)
        for (final k in json['overridden'] as List)
          if (k is String) k,
    };

    final font = json['font'];
    final fontId = font is Map && font['id'] is String ? font['id'] as String : (fallback?.fontId ?? 'default');

    final families = <EpFamily, WebColorFamily>{};
    final rawFamilies = json['families'];
    for (final family in EpFamily.values) {
      final raw = family == EpFamily.neutral ? json['neutral'] : (rawFamilies is Map ? rawFamilies[family.name] : null);
      final parsed = _family(raw);
      final fb = fallback?.families[family];
      if (parsed != null) {
        families[family] = parsed;
      } else if (fb != null) {
        families[family] = WebColorFamily(base: fb.base, ramp: fb.ramp, contrast: fb.contrast, overridden: false);
      }
    }
    if (families.length != EpFamily.values.length) return null;

    final colors = {...?fallback?.colors, ..._colorMap(json['colors'])};
    final fontSizes = {...?fallback?.fontSizes, ..._numberMap(json['fontSizes'])};
    final icons = {...?fallback?.icons, ..._numberMap(json['icons'])};
    final roles = <String, WebTextRole>{...?fallback?.roles};
    final rawRoles = json['roles'];
    if (rawRoles is Map) {
      rawRoles.forEach((id, value) {
        if (id is! String || value is! Map) return;
        final size = _num(value['size']);
        final weight = _weight(value['weight']);
        if (size != null && weight != null) roles[id] = WebTextRole(size, weight);
      });
    }
    final table = <String, Object>{...?fallback?.table};
    final rawTable = json['table'];
    if (rawTable is Map) {
      rawTable.forEach((key, value) {
        if (key is! String) return;
        final color = value is String ? _hex(value) : null;
        if (color != null) {
          table[key] = color;
        } else if (value is num) {
          table[key] = value.toDouble();
        } else if (value is String && value.isNotEmpty) {
          table[key] = value;
        }
      });
    }
    return WebThemeData._(
      signature: jsonEncode(json),
      overridden: overridden,
      fontId: fontId,
      families: families,
      colors: colors,
      fontSizes: fontSizes,
      roles: roles,
      icons: icons,
      table: table,
    );
  }

  static WebColorFamily? _family(Object? raw) {
    if (raw is! Map) return null;
    final rampRaw = raw['ramp'];
    if (rampRaw is! Map) return null;
    final ramp = <int, Color>{};
    rampRaw.forEach((k, v) {
      final step = int.tryParse('$k');
      final color = v is String ? _hex(v) : null;
      if (step != null && color != null) ramp[step] = color;
    });
    if (ramp.length < kEpSteps.length) return null;
    final base = raw['base'] is String ? _hex(raw['base'] as String) : null;
    return WebColorFamily(
      base: base ?? ramp[500]!,
      ramp: ramp,
      overridden: raw['overridden'] == true,
      contrast: raw['contrast'] is String ? _hex(raw['contrast'] as String) : null,
    );
  }

  static Map<String, Color> _colorMap(Object? raw) {
    final out = <String, Color>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        final c = v is String ? _hex(v) : null;
        if (k is String && c != null) out[k] = c;
      });
    }
    return out;
  }

  static Map<String, double> _numberMap(Object? raw) {
    final out = <String, double>{};
    if (raw is Map) {
      raw.forEach((k, v) {
        final n = _num(v);
        if (k is String && n != null) out[k] = n;
      });
    }
    return out;
  }

  static double? _num(Object? v) {
    final n = v is num ? v.toDouble() : double.tryParse('$v');
    return n != null && n.isFinite && n > 0 && n < 200 ? n : null;
  }

  static FontWeight? _weight(Object? v) {
    final n = v is num ? v.toInt() : int.tryParse('$v');
    if (n == null) return null;
    const weights = {
      100: FontWeight.w100, 200: FontWeight.w200, 300: FontWeight.w300, 400: FontWeight.w400, 500: FontWeight.w500,
      600: FontWeight.w600, 700: FontWeight.w700, 800: FontWeight.w800, 900: FontWeight.w900,
    };
    return weights[n];
  }

  static final RegExp _hexPattern = RegExp(r'^#([0-9a-fA-F]{6})$');

  static Color? _hex(String value) {
    final m = _hexPattern.firstMatch(value.trim());
    return m == null ? null : Color(0xFF000000 | int.parse(m.group(1)!, radix: 16));
  }
}
