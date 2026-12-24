import 'dart:convert';
import 'dart:ui' show Color;

import 'package:flutter/foundation.dart';

import 'ep_color.dart';
import 'web_theme_data.dart' show webContrastOn;

/// Vai trò màu của phía KHÁCH ERP Connect, đúng token ERP (`--ept-*`) của web. Mỗi vai trò lấy từ CẤU HÌNH GIAO DIỆN của công ty đang
/// mở (`GET /api/connect/v1/portal/:mã` → `theme.vars`, cùng nguồn với ERP nhân viên); biến công ty không chỉnh thì dùng mặc định ERP.
enum CxRole {
  accent,
  accentStrong,
  onAccent,
  primary50,
  primary100,
  primary200,
  primary700,
  primary900,
  info50,
  info500,
  info600,
  info700,
  link,
  bg,
  surface,
  border,
  borderStrong,
  text,
  textSub,
  textMuted,
  neutral50,
  neutral100,
  neutral200,
  neutral300,
  neutral400,
  neutral500,
  neutral600,
  danger,
  success,

  /// Nền tối màn đang gọi của khách (cố định, không có biến web: màn gọi toàn màn hình luôn tối).
  callBg,
}

/// Bảng màu (giá trị) của MỘT doanh nghiệp ở phía khách. [erpDefault] = ERP mặc định (công ty chưa chỉnh, vùng Cá nhân, màn mời/đăng nhập).
@immutable
class CxPalette {
  const CxPalette._(this._colors, this.signature);

  final List<Color> _colors;

  /// Chuỗi so sánh: hai bảng trùng chữ ký là như nhau (không cần vẽ lại). Cũng là dạng lưu đĩa ([fromSignature]).
  final String signature;

  Color operator [](CxRole role) => _colors[role.index];

  Color get accent => this[CxRole.accent];
  Color get onAccent => this[CxRole.onAccent];

  /// Ô logo doanh nghiệp: nền `--ept-primary-100`, chữ `--ept-primary-900`.
  Color get tileBg => this[CxRole.primary100];
  Color get tileInk => this[CxRole.primary900];

  bool get isDefault => signature == erpDefault.signature;

  /// Mặc định ERP (đúng `.app` của mẫu `erp-connect-khung-chat.html`, = web khi công ty chưa chỉnh giao diện).
  static const Map<CxRole, int> _defaults = {
    CxRole.accent: 0xFFFFC90A,
    CxRole.accentStrong: 0xFFE0B109,
    CxRole.onAccent: 0xFF18181B,
    CxRole.primary50: 0xFFFFFBEB,
    CxRole.primary100: 0xFFFFF6D8,
    CxRole.primary200: 0xFFFFEEB1,
    CxRole.primary700: 0xFFB89107,
    CxRole.primary900: 0xFF665004,
    CxRole.info50: 0xFFEEF3FD,
    CxRole.info500: 0xFF2563EB,
    CxRole.info600: 0xFF2157CF,
    CxRole.info700: 0xFF1B47A9,
    CxRole.link: 0xFF1B47A9,
    CxRole.bg: 0xFFF6F7F9,
    CxRole.surface: 0xFFFFFFFF,
    CxRole.border: 0xFFEEF0F3,
    CxRole.borderStrong: 0xFFE5E7EB,
    CxRole.text: 0xFF18181B,
    CxRole.textSub: 0xFF4B5563,
    CxRole.textMuted: 0xFF6B7280,
    CxRole.neutral50: 0xFFF8FAFC,
    CxRole.neutral100: 0xFFF1F3F6,
    CxRole.neutral200: 0xFFE5E7EB,
    CxRole.neutral300: 0xFFCBD5E1,
    CxRole.neutral400: 0xFF94A3B8,
    CxRole.neutral500: 0xFF64748B,
    CxRole.neutral600: 0xFF475569,
    CxRole.danger: 0xFFDC2626,
    CxRole.success: 0xFF059669,
    CxRole.callBg: 0xFF1B1E24,
  };

  /// Biến CSS của web cho từng vai trò (biến đầu tiên có trong `theme.vars` thắng).
  static const Map<CxRole, List<String>> _vars = {
    CxRole.accent: ['--ept-accent', '--ept-primary-500'],
    CxRole.accentStrong: ['--ept-accent-strong', '--ept-primary-600'],
    CxRole.onAccent: ['--ept-accent-contrast'],
    CxRole.primary50: ['--ept-primary-50'],
    CxRole.primary100: ['--ept-primary-100'],
    CxRole.primary200: ['--ept-primary-200'],
    CxRole.primary700: ['--ept-primary-700'],
    CxRole.primary900: ['--ept-primary-900'],
    CxRole.info50: ['--ept-info-50'],
    CxRole.info500: ['--ept-info-500'],
    CxRole.info600: ['--ept-info-600'],
    CxRole.info700: ['--ept-info-700'],
    CxRole.link: ['--ept-link', '--ept-info-700'],
    CxRole.bg: ['--ept-bg'],
    CxRole.surface: ['--ept-surface'],
    CxRole.border: ['--ept-border'],
    CxRole.borderStrong: ['--ept-border-strong'],
    CxRole.text: ['--ept-text'],
    CxRole.textSub: ['--ept-text-sub'],
    CxRole.textMuted: ['--ept-text-muted'],
    CxRole.neutral50: ['--ept-neutral-50'],
    CxRole.neutral100: ['--ept-neutral-100'],
    CxRole.neutral200: ['--ept-neutral-200'],
    CxRole.neutral300: ['--ept-neutral-300'],
    CxRole.neutral400: ['--ept-neutral-400'],
    CxRole.neutral500: ['--ept-neutral-500'],
    CxRole.neutral600: ['--ept-neutral-600'],
    CxRole.danger: ['--ept-danger-500', '--ept-danger'],
    CxRole.success: ['--ept-success-600', '--ept-success-500'],
    CxRole.callBg: [],
  };

  static final CxPalette erpDefault = CxPalette._([for (final r in CxRole.values) Color(_defaults[r]!)], '{}');

  /// Dựng từ `theme.vars` của portal (`{ "--ept-accent": "#8eceff", ... }`). Biến vắng / sai định dạng = mặc định ERP; `null`/rỗng = [erpDefault].
  /// Công ty chỉ đổi màu nhấn (không gửi bậc 50/100/200/600/700/900) thì dẫn xuất bậc đó từ màu nhấn bằng đúng cách trộn của web.
  static CxPalette fromVars(Map<dynamic, dynamic>? vars) {
    if (vars == null || vars.isEmpty) return erpDefault;
    final picked = <CxRole, Color>{};
    final used = <String, String>{};
    for (final role in CxRole.values) {
      for (final name in _vars[role]!) {
        final c = parseCssHex(vars[name]);
        if (c != null) {
          picked[role] = c;
          used[name] = _hex(c);
          break;
        }
      }
    }
    if (used.isEmpty) return erpDefault;
    final accent = picked[CxRole.accent];
    if (accent != null) {
      const white = Color(0xFFFFFFFF), black = Color(0xFF000000);
      picked[CxRole.primary50] ??= mixColor(accent, white, 0.92);
      picked[CxRole.primary100] ??= mixColor(accent, white, 0.84);
      picked[CxRole.primary200] ??= mixColor(accent, white, 0.68);
      picked[CxRole.accentStrong] ??= mixColor(accent, black, 0.12);
      picked[CxRole.primary700] ??= mixColor(accent, black, 0.28);
      picked[CxRole.primary900] ??= mixColor(accent, black, 0.6);
      picked[CxRole.onAccent] ??= webContrastOn(accent);
    }
    final keys = used.keys.toList()..sort();
    return CxPalette._(
      [for (final r in CxRole.values) picked[r] ?? Color(_defaults[r]!)],
      jsonEncode({for (final k in keys) k: used[k]}),
    );
  }

  /// Đọc lại bảng đã lưu bằng [signature]. Hỏng → null.
  static CxPalette? fromSignature(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final j = jsonDecode(raw);
      return j is Map ? fromVars(j) : null;
    } catch (_) {
      return null;
    }
  }

  /// Ô logo (nền, chữ) cho doanh nghiệp có màu nhấn [accent] (`ConnectAccountCompany.accent`); null = mặc định ERP.
  static (Color, Color) tileFor(Color? accent) {
    if (accent == null) return (erpDefault.tileBg, erpDefault.tileInk);
    return (mixColor(accent, const Color(0xFFFFFFFF), 0.84), mixColor(accent, const Color(0xFF000000), 0.6));
  }

  /// `#rrggbb` (hoặc `#rgb`) → màu; sai định dạng → null.
  static Color? parseCssHex(Object? raw) {
    if (raw is! String) return null;
    var v = raw.trim();
    if (!v.startsWith('#')) return null;
    v = v.substring(1);
    if (v.length == 3) v = v.split('').map((c) => '$c$c').join();
    if (v.length != 6) return null;
    final n = int.tryParse(v, radix: 16);
    return n == null ? null : Color(0xFF000000 | n);
  }

  /// Trộn [c] với [other] theo tỉ lệ [t] (0 = [c], 1 = [other]), làm tròn như web.
  static Color mixColor(Color c, Color other, double t) {
    int ch(double a, double b) => ((a + (b - a) * t) * 255).round().clamp(0, 255);
    return Color.fromARGB(255, ch(c.r, other.r), ch(c.g, other.g), ch(c.b, other.b));
  }

  static String _hex(Color c) => '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
}

/// Bảng màu phía khách ĐANG HIỆN. Mỗi vùng có màu riêng (vỏ khách theo doanh nghiệp đang mở, khung chat theo doanh nghiệp của hội thoại,
/// màn mời theo mặc định) đăng ký một mục; mục đăng ký SAU CÙNG (màn trên cùng) thắng. Không có mục nào = mặc định ERP.
abstract final class CxPaletteRuntime {
  static final List<_CxEntry> _stack = [];
  static CxPalette _current = CxPalette.erpDefault;
  static bool _active = false;
  static int _generation = 0;

  /// Tăng mỗi lần bảng màu đổi (nơi nghe vẽ lại cả app: màu [CxColor] là hằng, không tự báo đổi).
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static CxPalette get current => _current;
  static int get generation => _generation;

  /// Đang ở phía khách (có ít nhất một vùng khách đăng ký): màu dùng chung hai phía ([CxColor.dual]) theo bảng khách.
  static bool get active => _active;

  /// Đăng ký một vùng với bảng [palette]; trả về khoá để [update]/[remove].
  static Object push(CxPalette palette) {
    final e = _CxEntry(palette);
    _stack.add(e);
    _recompute();
    return e;
  }

  static void update(Object token, CxPalette palette) {
    if (token is! _CxEntry || !_stack.contains(token)) return;
    token.palette = palette;
    _recompute();
  }

  static void remove(Object token) {
    if (_stack.remove(token)) _recompute();
  }

  @visibleForTesting
  static void reset() {
    _stack.clear();
    _recompute();
  }

  static void _recompute() {
    final next = _stack.isEmpty ? CxPalette.erpDefault : _stack.last.palette;
    final active = _stack.isNotEmpty;
    if (next.signature == _current.signature && active == _active) return;
    _current = next;
    _active = active;
    _generation++;
    changes.value = _generation;
  }
}

class _CxEntry {
  _CxEntry(this.palette);
  CxPalette palette;
}

/// Màu hằng (`const`) của phía khách: vẽ theo bảng màu đang hiện ([CxPaletteRuntime.current]). Dùng được mọi chỗ `const Color(...)`.
/// Bản [CxColor.dual] dùng cho phần chung hai phía (thẻ ERP, CRM): ngoài phía khách vẽ [staff] (màu ERP nhân viên, theo theme nhân viên).
class CxColor extends Color {
  // ignore: use_super_parameters
  const CxColor(int argb, this.role)
      : _argb = argb,
        staff = null,
        _staffContrast = false,
        super(argb);

  // ignore: use_super_parameters
  const CxColor.dual(int argb, this.role, Color this.staff, {bool staffContrast = false})
      : _argb = argb,
        _staffContrast = staffContrast,
        super(argb);

  final int _argb;
  final CxRole role;

  /// Màu phía nhân viên (thường là `WebPalette.*`, tự theo theme nhân viên).
  final Color? staff;

  /// Phía nhân viên: vẽ màu chữ tương phản trên [staff] (chữ trên nút màu nhấn) thay vì chính [staff].
  final bool _staffContrast;

  Color get _live {
    final s = staff;
    if (s != null && !CxPaletteRuntime.active) return _staffContrast ? webContrastOn(s) : s;
    return CxPaletteRuntime.current[role];
  }

  // ignore: overridden_fields
  @override
  double get r => _live.r;

  // ignore: overridden_fields
  @override
  double get g => _live.g;

  // ignore: overridden_fields
  @override
  double get b => _live.b;

  @override
  bool operator ==(Object other) =>
      identical(this, other) || (other is CxColor && other._argb == _argb && other.role == role && other.staff == staff && other._staffContrast == _staffContrast);

  @override
  int get hashCode => Object.hash(_argb, role, staff, _staffContrast);

  @override
  String toString() => 'CxColor(${role.name})';
}

/// Tên truy cập của phía KHÁCH (giữ tên cũ để ít sửa nơi dùng). Màu theo doanh nghiệp đang mở: thanh trắng chữ tối kiểu ERP, màu nhấn
/// `--ept-accent` cho nút / tab đang chọn / tin của mình (chữ tối [onAccent]), ô logo `primary-100`/`primary-900`.
abstract final class ConnectCustomerPalette {
  // Màu nhấn (nút chính, tab đang chọn, tin của mình, nút gửi).
  static const Color accent = CxColor(0xFFFFC90A, CxRole.accent);
  static const Color accentStrong = CxColor(0xFFE0B109, CxRole.accentStrong);
  static const Color onAccent = CxColor(0xFF18181B, CxRole.onAccent);

  /// Tên cũ: nay là màu nhấn của công ty (KHÔNG dùng làm màu chữ trên nền trắng: dùng [link] / [text]).
  static const Color primary = accent;
  static const Color primaryText = onAccent;

  static const Color tileBg = CxColor(0xFFFFF6D8, CxRole.primary100);
  static const Color tileInk = CxColor(0xFF665004, CxRole.primary900);
  static const Color primarySoft = CxColor(0xFFFFFBEB, CxRole.primary50);
  static const Color navy = tileInk;

  static const Color link = CxColor(0xFF1B47A9, CxRole.link);
  static const Color info50 = CxColor(0xFFEEF3FD, CxRole.info50);
  static const Color info500 = CxColor(0xFF2563EB, CxRole.info500);
  static const Color info600 = CxColor(0xFF2157CF, CxRole.info600);
  static const Color info700 = CxColor(0xFF1B47A9, CxRole.info700);

  static const Color pageBg = CxColor(0xFFF6F7F9, CxRole.bg);
  static const Color surface = CxColor(0xFFFFFFFF, CxRole.surface);
  static const Color text = CxColor(0xFF18181B, CxRole.text);
  static const Color textSub = CxColor(0xFF4B5563, CxRole.textSub);
  static const Color muted = CxColor(0xFF6B7280, CxRole.textMuted);
  static const Color border = CxColor(0xFFEEF0F3, CxRole.border);
  static const Color borderStrong = CxColor(0xFFE5E7EB, CxRole.borderStrong);

  static const Color n50 = CxColor(0xFFF8FAFC, CxRole.neutral50);
  static const Color n100 = CxColor(0xFFF1F3F6, CxRole.neutral100);
  static const Color n200 = CxColor(0xFFE5E7EB, CxRole.neutral200);
  static const Color n300 = CxColor(0xFFCBD5E1, CxRole.neutral300);
  static const Color n400 = CxColor(0xFF94A3B8, CxRole.neutral400);
  static const Color n500 = CxColor(0xFF64748B, CxRole.neutral500);
  static const Color n600 = CxColor(0xFF475569, CxRole.neutral600);

  /// Ô tìm / ô nhập: viền `neutral-200`, nền trắng.
  static const Color inputBorder = n200;
  static const Color inputBg = n100;

  /// Ô soạn tin: viền `#d6dbe2` bo 14 (mẫu, cố định).
  static const Color composerBorder = Color(0xFFD6DBE2);

  static const Color bubbleOther = n100;
  static const Color bubbleMine = accent;
  static const Color bubbleMineText = onAccent;

  /// Thẻ ERP: nền trắng viền mảnh.
  static const Color cardBg = surface;
  static const Color cardBorder = borderStrong;

  static const Color badge = CxColor(0xFFDC2626, CxRole.danger);
  static const Color danger = badge;
  static const Color success = CxColor(0xFF059669, CxRole.success);
  static const Color warningBg = Color(0xFFFEF3C7);
  static const Color warningBorder = Color(0xFFF59E0B);
  static const Color warningText = Color(0xFF92400E);
  static const Color tagGreenBg = Color(0xFFDCFCE7);
  static const Color tagGreenText = Color(0xFF166534);
  static const Color tagBlueBg = info50;
  static const Color tagBlueText = info700;
  static const Color tagRedBg = Color(0xFFFEE2E2);
  static const Color tagRedText = Color(0xFF991B1B);

  // Ảnh tròn người (mẫu `.av.a1..a3`).
  static const Color avatarBlueBg = Color(0xFFE0E7FF);
  static const Color avatarBlueText = Color(0xFF3730A3);
  static const Color avatarGreenBg = Color(0xFFDCFCE7);
  static const Color avatarGreenText = Color(0xFF166534);
  static const Color avatarOrangeBg = Color(0xFFFFEDD5);
  static const Color avatarOrangeText = Color(0xFF9A3412);

  /// Chữ phụ trên thanh tiêu đề (giờ, "đang hoạt động").
  static const Color onPrimaryMuted = muted;

  /// Nền "Tắt" của nút bật/tắt dạng viên.
  static const Color off = Color(0xFF9CA3AF);

  /// Bóng mục đang chọn (segmented): `rgba(15,23,42,.12)`; bóng thẻ ERP: `rgba(15,23,42,.05)` (mẫu).
  static const Color selectedShadow = Color(0x1F0F172A);
  static const Color cardShadow = Color(0x0D0F172A);
}

/// Màu dùng chung HAI PHÍA (thẻ ERP trong chat, màn CRM): phía khách theo bảng màu công ty đang mở, phía nhân viên theo theme nhân viên
/// (màu [staff] là `WebPalette.*` nên tự đổi theo cấu hình giao diện của công ty nhân viên).
abstract final class ConnectSharedPalette {
  static const Color accent = CxColor.dual(0xFFFFC90A, CxRole.accent, _StaffTone.primary500);
  static const Color accentStrong = CxColor.dual(0xFFE0B109, CxRole.accentStrong, _StaffTone.primary600);
  static const Color onAccent = CxColor.dual(0xFF18181B, CxRole.onAccent, _StaffTone.primary500, staffContrast: true);
  static const Color tileBg = CxColor.dual(0xFFFFF6D8, CxRole.primary100, _StaffTone.primary100);
  static const Color tileInk = CxColor.dual(0xFF665004, CxRole.primary900, _StaffTone.primary900);
  static const Color link = CxColor.dual(0xFF1B47A9, CxRole.link, _StaffTone.info700);
  static const Color info50 = CxColor.dual(0xFFEEF3FD, CxRole.info50, _StaffTone.info50);
  static const Color info700 = CxColor.dual(0xFF1B47A9, CxRole.info700, _StaffTone.info700);
  static const Color surface = CxColor.dual(0xFFFFFFFF, CxRole.surface, _StaffTone.white);
  static const Color pageBg = CxColor.dual(0xFFF6F7F9, CxRole.bg, _StaffTone.neutral50);
  static const Color text = CxColor.dual(0xFF18181B, CxRole.text, _StaffTone.neutral900);
  static const Color muted = CxColor.dual(0xFF6B7280, CxRole.textMuted, _StaffTone.neutral500);
  static const Color border = CxColor.dual(0xFFEEF0F3, CxRole.border, _StaffTone.neutral100);
  static const Color borderStrong = CxColor.dual(0xFFE5E7EB, CxRole.borderStrong, _StaffTone.neutral200);
  static const Color n50 = CxColor.dual(0xFFF8FAFC, CxRole.neutral50, _StaffTone.neutral50);
  static const Color n100 = CxColor.dual(0xFFF1F3F6, CxRole.neutral100, _StaffTone.neutral100);
  static const Color n200 = CxColor.dual(0xFFE5E7EB, CxRole.neutral200, _StaffTone.neutral200);
  static const Color n500 = CxColor.dual(0xFF64748B, CxRole.neutral500, _StaffTone.neutral500);
  static const Color danger = CxColor.dual(0xFFDC2626, CxRole.danger, _StaffTone.danger500);
}

/// Màu ERP nhân viên cho [ConnectSharedPalette] (đi theo `EpColorRuntime` như mọi màu `WebPalette`).
abstract final class _StaffTone {
  static const Color primary100 = EpColor(0xFFFFF6D8, EpFamily.primary, 100);
  static const Color primary500 = EpColor(0xFFFFC90A, EpFamily.primary, 500);
  static const Color primary600 = EpColor(0xFFE0B109, EpFamily.primary, 600);
  static const Color primary900 = EpColor(0xFF665004, EpFamily.primary, 900);
  static const Color info50 = EpColor(0xFFEEF3FD, EpFamily.info, 50);
  static const Color info700 = EpColor(0xFF1B47A9, EpFamily.info, 700);
  static const Color white = Color(0xFFFFFFFF);
  static const Color neutral50 = EpColor(0xFFF6F7F9, EpFamily.neutral, 50);
  static const Color neutral100 = EpColor(0xFFF1F3F6, EpFamily.neutral, 100);
  static const Color neutral200 = EpColor(0xFFE5E7EB, EpFamily.neutral, 200);
  static const Color neutral500 = EpColor(0xFF64748B, EpFamily.neutral, 500);
  static const Color neutral900 = EpColor(0xFF18181B, EpFamily.neutral, 900);
  static const Color danger500 = EpColor(0xFFDC2626, EpFamily.danger, 500);
}
