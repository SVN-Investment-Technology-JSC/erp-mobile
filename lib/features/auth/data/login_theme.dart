import 'dart:math' as math;
import 'dart:ui' show Color;

/// Giao diện trang đăng nhập CHUNG của cả nền tảng, cùng cấu hình với web (`/login`): quản trị nền tảng chỉnh ở
/// `/platform/login-theme`, máy chủ trả công khai ở [kLoginThemeEndpoint] (không theo công ty nào, chưa cần đăng nhập).
///
/// Hợp đồng ở web: `packages/contracts/identity/src/lib/login-theme.ts` (`LoginThemeResponse`, `parseLoginThemeResponse`,
/// `defaultLoginTheme`). Màu ở đây là giá trị lúc chạy (đọc từ máy chủ hoặc mặc định dạng chữ `#rrggbb`), không phải màu cứng
/// của app, nên không đi theo họ màu của công ty: trang đăng nhập giống hệt nhau với mọi công ty, như web.
const String kLoginThemeEndpoint = '/api/platform/v1/public/login-theme';

/// Màu mặc định = `defaultLoginTheme().vars` của web (bảng sắc độ `info`, `slate`, `success`, `danger` gốc).
const Map<String, String> kLoginThemeDefaultVars = {
  '--ept-login-bg-from': '#eef3fd',
  '--ept-login-bg-mid': '#dce6fc',
  '--ept-login-bg-to': '#b9cdf9',
  '--ept-login-wave': '#2563eb',
  '--ept-login-accent-from': '#2563eb',
  '--ept-login-accent-to': '#1b47a9',
  '--ept-login-title': '#020617',
  '--ept-login-label': '#1b47a9',
  '--ept-login-text': '#1e293b',
  '--ept-login-muted': '#475569',
  '--ept-login-card': '#ffffff',
  '--ept-login-field-border': '#64748b',
  '--ept-login-icon': '#2157cf',
  '--ept-login-leaf': '#16a34a',
  '--ept-login-error': '#c22121',
  '--ept-login-radius': '28px',
  '--ept-login-title-size': '32px',
  '--ept-login-on-accent': '#ffffff',
};

/// Chữ mặc định = `defaultLoginTheme().texts` của web.
const LoginThemeTexts kLoginThemeDefaultTexts = LoginThemeTexts(
  brandName: 'SVN ERP',
  tagline: 'ENTERPRISE RESOURCE PLANNING',
  eyebrow: 'ĐĂNG NHẬP DOANH NGHIỆP',
  title: 'Không gian làm việc số',
  adminEyebrow: 'QUẢN TRỊ NỀN TẢNG',
  adminTitle: 'Cổng quản trị hệ thống',
  footer: 'Chưa có tài khoản? Liên hệ quản trị viên doanh nghiệp.',
  strengths: [
    LoginStrength(title: 'Triển khai nhanh', sub: 'Sẵn sàng sử dụng'),
    LoginStrength(title: 'An toàn dữ liệu', sub: 'Phân quyền linh hoạt'),
    LoginStrength(title: 'Đa doanh nghiệp', sub: 'Multi-Tenant SaaS'),
  ],
);

class LoginStrength {
  const LoginStrength({required this.title, required this.sub});
  final String title;
  final String sub;
}

class LoginThemeTexts {
  const LoginThemeTexts({
    required this.brandName,
    required this.tagline,
    required this.eyebrow,
    required this.title,
    required this.adminEyebrow,
    required this.adminTitle,
    required this.footer,
    required this.strengths,
  });

  final String brandName;
  final String tagline;
  final String eyebrow;
  final String title;
  final String adminEyebrow;
  final String adminTitle;
  final String footer;
  final List<LoginStrength> strengths;
}

/// Một bộ giao diện đăng nhập đã kiểm, luôn đủ trường.
class LoginThemeData {
  const LoginThemeData._({
    required this.vars,
    required this.texts,
    required this.showModules,
    required this.showIllustration,
    required this.showStrengths,
  });

  /// Biến `--ept-login-*` đã kiểm (màu `#rrggbb` chữ thường, số đo dạng `NNpx`), đủ mọi khoá của [kLoginThemeDefaultVars].
  final Map<String, String> vars;
  final LoginThemeTexts texts;
  final bool showModules;
  final bool showIllustration;
  final bool showStrengths;

  static final LoginThemeData defaults = LoginThemeData._(
    vars: Map.unmodifiable(kLoginThemeDefaultVars),
    texts: kLoginThemeDefaultTexts,
    showModules: true,
    showIllustration: true,
    showStrengths: true,
  );

  Color _color(String name) => parseLoginColor(vars[name]) ?? parseLoginColor(kLoginThemeDefaultVars[name])!;

  Color get bgFrom => _color('--ept-login-bg-from');
  Color get bgMid => _color('--ept-login-bg-mid');
  Color get bgTo => _color('--ept-login-bg-to');
  Color get wave => _color('--ept-login-wave');
  Color get accentFrom => _color('--ept-login-accent-from');
  Color get accentTo => _color('--ept-login-accent-to');
  Color get title => _color('--ept-login-title');
  Color get label => _color('--ept-login-label');
  Color get text => _color('--ept-login-text');
  Color get muted => _color('--ept-login-muted');
  Color get card => _color('--ept-login-card');
  Color get fieldBorder => _color('--ept-login-field-border');
  Color get icon => _color('--ept-login-icon');
  Color get leaf => _color('--ept-login-leaf');
  Color get error => _color('--ept-login-error');
  Color get onAccent => _color('--ept-login-on-accent');

  /// Bo góc thẻ đăng nhập (0–48).
  double get radius => _px('--ept-login-radius', 0, 48);

  /// Cỡ chữ tiêu đề ở khung rộng (22–44); khung hẹp dùng `min(titleSize, 28)` như web.
  double get titleSize => _px('--ept-login-title-size', 22, 44);

  double _px(String name, int min, int max) =>
      (parseLoginPx(vars[name], min: min, max: max) ?? parseLoginPx(kLoginThemeDefaultVars[name], min: min, max: max)!)
          .toDouble();

  /// Hex `#rrggbb` của một biến (dùng khi vẽ SVG).
  String hex(String name) => vars[name] ?? kLoginThemeDefaultVars[name]!;

  /// Chuỗi dùng để so khác/giống và để lưu bộ nhớ đệm.
  Map<String, Object?> toJson() => {
    'vars': vars,
    'texts': {
      'brandName': texts.brandName,
      'tagline': texts.tagline,
      'eyebrow': texts.eyebrow,
      'title': texts.title,
      'adminEyebrow': texts.adminEyebrow,
      'adminTitle': texts.adminTitle,
      'footer': texts.footer,
      'strengths': [
        for (final s in texts.strengths) {'title': s.title, 'sub': s.sub},
      ],
    },
    'show': {'modules': showModules, 'illustration': showIllustration, 'strengths': showStrengths},
  };

  /// Kiểm dữ liệu nhận về (API hoặc bộ nhớ đệm), như `parseLoginThemeResponse` của web nhưng chặt hơn: màu chỉ nhận `#rrggbb`,
  /// số đo chỉ nhận số nguyên px trong khoảng, chữ ngắn không có ký tự điều khiển hay `<` `>`. Sai hình dạng thì về mặc định;
  /// từng mục sai thì mục đó về mặc định.
  static LoginThemeData parse(Object? input) {
    final fallback = defaults;
    if (input is! Map) return fallback;
    final rawVars = input['vars'];
    final rawTexts = input['texts'];
    final rawShow = input['show'];
    if (rawVars is! Map || rawTexts is! Map || rawShow is! Map) return fallback;

    final vars = Map<String, String>.of(kLoginThemeDefaultVars);
    rawVars.forEach((name, value) {
      if (name is! String || value is! String || !kLoginThemeDefaultVars.containsKey(name)) return;
      final clean = _cleanVar(name, value);
      if (clean != null) vars[name] = clean;
    });
    // Máy chủ cũ không gửi màu chữ trên nút: tính lại theo hai đầu gradient như web (`loginOnAccent`).
    if (rawVars['--ept-login-on-accent'] == null) {
      vars['--ept-login-on-accent'] = loginOnAccentHex(vars['--ept-login-accent-from']!, vars['--ept-login-accent-to']!);
    }

    final d = kLoginThemeDefaultTexts;
    String str(Object? value, String back, int max) => cleanLoginText(value, max) ?? back;
    final rawStrengths = rawTexts['strengths'];
    final strengths = <LoginStrength>[
      for (var i = 0; i < d.strengths.length; i++)
        () {
          final item = rawStrengths is List && i < rawStrengths.length ? rawStrengths[i] : null;
          final map = item is Map ? item : const {};
          return LoginStrength(title: str(map['title'], d.strengths[i].title, 30), sub: str(map['sub'], d.strengths[i].sub, 40));
        }(),
    ];
    bool flag(Object? value, bool back) => value is bool ? value : back;

    return LoginThemeData._(
      vars: Map.unmodifiable(vars),
      texts: LoginThemeTexts(
        brandName: str(rawTexts['brandName'], d.brandName, 30),
        tagline: str(rawTexts['tagline'], d.tagline, 60),
        eyebrow: str(rawTexts['eyebrow'], d.eyebrow, 40),
        title: str(rawTexts['title'], d.title, 60),
        adminEyebrow: str(rawTexts['adminEyebrow'], d.adminEyebrow, 40),
        adminTitle: str(rawTexts['adminTitle'], d.adminTitle, 60),
        footer: str(rawTexts['footer'], d.footer, 120),
        strengths: List.unmodifiable(strengths),
      ),
      showModules: flag(rawShow['modules'], fallback.showModules),
      showIllustration: flag(rawShow['illustration'], fallback.showIllustration),
      showStrengths: flag(rawShow['strengths'], fallback.showStrengths),
    );
  }

  static String? _cleanVar(String name, String value) {
    final v = value.trim();
    switch (name) {
      case '--ept-login-radius':
        final n = parseLoginPx(v, min: 0, max: 48);
        return n == null ? null : '${n}px';
      case '--ept-login-title-size':
        final n = parseLoginPx(v, min: 22, max: 44);
        return n == null ? null : '${n}px';
      default:
        return _hexColor.hasMatch(v) ? v.toLowerCase() : null;
    }
  }
}

final RegExp _hexColor = RegExp(r'^#[0-9a-fA-F]{6}$');
final RegExp _pxValue = RegExp(r'^(\d{1,3})(px)?$');

/// `#rrggbb` → màu đục; mọi dạng khác (tên màu, `rgb()`, có alpha...) → null.
Color? parseLoginColor(String? value) {
  final v = value?.trim() ?? '';
  if (!_hexColor.hasMatch(v)) return null;
  return Color(0xFF000000 | int.parse(v.substring(1), radix: 16));
}

/// `28px` hoặc `28` trong khoảng [min]–[max] → 28; sai → null.
int? parseLoginPx(String? value, {required int min, required int max}) {
  final m = _pxValue.firstMatch(value?.trim() ?? '');
  if (m == null) return null;
  final n = int.parse(m.group(1)!);
  return n >= min && n <= max ? n : null;
}

/// Chữ hiển thị: gộp khoảng trắng, 1..[max] ký tự, không ký tự điều khiển, không `<` `>`.
String? cleanLoginText(Object? value, int max) {
  if (value is! String) return null;
  final clean = value.trim().replaceAll(RegExp(r'\s+'), ' ');
  if (clean.isEmpty || clean.length > max) return null;
  if (clean.codeUnits.any((c) => c < 32 || c == 127) || clean.contains(RegExp(r'[<>]'))) return null;
  return clean;
}

double _luminance(String hex) {
  double channel(int value) {
    final v = value / 255;
    return v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  }

  final n = int.parse(hex.substring(1), radix: 16);
  return 0.2126 * channel((n >> 16) & 0xff) + 0.7152 * channel((n >> 8) & 0xff) + 0.0722 * channel(n & 0xff);
}

double _contrast(String a, String b) {
  final la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

/// Màu chữ trên nút gradient, như `loginOnAccent` của web: trắng hoặc tối (#18181b), bên nào có độ tương phản thấp nhất ở hai
/// đầu gradient cao hơn.
String loginOnAccentHex(String from, String to) {
  const surface = '#ffffff';
  const dark = '#18181b';
  double worst(String text) => math.min(_contrast(text, from), _contrast(text, to));
  return worst(surface) >= worst(dark) ? surface : dark;
}
