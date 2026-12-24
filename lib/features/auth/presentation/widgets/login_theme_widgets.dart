import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/theme/web_theme/brand_slot_icons.dart';
import '../../../../core/theme/web_theme/mobile_icon_slots.dart';
import '../../data/login_theme.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

/// Khung màn đăng nhập giống trang `/login` của web (`login-screen.tsx` + `login-screen.module.css`): nền gradient có sóng,
/// thẻ đăng nhập trắng ở giữa; khung rộng (>= 1024) thêm cột giới thiệu bên trái (thương hiệu, lưới phân hệ, ảnh minh hoạ,
/// ba điểm mạnh) bật/tắt theo cấu hình. Mọi màu, bo góc, cỡ chữ lấy từ [LoginThemeData].

/// Chữ của giao diện đăng nhập: chưa cấu hình (bằng mặc định tiếng Việt) thì dùng bản dịch theo ngôn ngữ app; đã cấu hình
/// trên web thì hiện đúng chữ đã cấu hình.
String loginThemeText(String value, String defaultValue, String key) => value == defaultValue ? key.tr() : value;

/// Bề rộng khung dùng bố cục hai cột như web (`@container login (min-width: 1024px)`).
const double kLoginWideBreakpoint = 1024;

/// Bề rộng từ đó thẻ rộng rãi hơn (`@container login (min-width: 480px)`).
const double kLoginRoomyBreakpoint = 480;

class LoginPageScaffold extends StatelessWidget {
  const LoginPageScaffold({super.key, required this.theme, required this.card, this.topBar, this.bottom, this.showIntro = true});

  final LoginThemeData theme;

  /// Thẻ đăng nhập (cột phải).
  final Widget card;

  /// Dòng trên cùng (nút đổi ngôn ngữ...).
  final Widget? topBar;

  /// Dòng dưới cùng (phiên bản app...).
  final Widget? bottom;

  /// Có cột giới thiệu ở khung rộng không (cổng doanh nghiệp: có).
  final bool showIntro;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Scaffold(
      backgroundColor: t.bgTo,
      resizeToAvoidBottomInset: true,
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [t.bgFrom, t.bgMid, t.bgTo],
            stops: const [0, 0.52, 1],
          ),
        ),
        child: Stack(
          children: [
            Positioned.fill(
              child: IgnorePointer(
                child: ExcludeSemantics(
                  child: CustomPaint(key: const Key('login.waves'), painter: LoginWavesPainter(t)),
                ),
              ),
            ),
            SafeArea(
              child: LayoutBuilder(
                builder: (context, box) {
                  final w = box.maxWidth;
                  final wide = w >= kLoginWideBreakpoint;
                  final padH = wide ? (w * 0.05).clamp(28.0, 80.0) : (w >= kLoginRoomyBreakpoint ? 24.0 : 16.0);
                  final padV = wide ? (w * 0.04).clamp(28.0, 64.0) : (w >= kLoginRoomyBreakpoint ? 24.0 : 16.0);
                  final Widget main;
                  if (wide && showIntro) {
                    final rightW = (w * 0.36).clamp(420.0, 540.0);
                    final gap = (w * 0.05).clamp(32.0, 96.0);
                    main = Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Expanded(
                          child: LoginIntroPanel(theme: t, height: box.maxHeight - 96, width: w),
                        ),
                        SizedBox(width: gap),
                        SizedBox(width: rightW, child: card),
                      ],
                    );
                  } else {
                    main = Center(
                      child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 480), child: card),
                    );
                  }
                  return SingleChildScrollView(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    padding: EdgeInsets.symmetric(horizontal: padH, vertical: padV),
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: math.max(0, box.maxHeight - padV * 2)),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          topBar ?? const SizedBox.shrink(),
                          Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: main),
                          bottom ?? const SizedBox.shrink(),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Thẻ đăng nhập trắng: viền nhạt pha màu sóng, bóng pha màu cuối của nút (như `.card`).
class LoginCard extends StatelessWidget {
  const LoginCard({super.key, required this.theme, required this.child});

  final LoginThemeData theme;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final roomy = MediaQuery.sizeOf(context).width >= kLoginRoomyBreakpoint;
    return Container(
      key: const Key('login.card'),
      padding: roomy ? const EdgeInsets.fromLTRB(36, 36, 36, 28) : const EdgeInsets.fromLTRB(22, 28, 22, 22),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(t.radius),
        border: Border.all(color: Color.lerp(t.card, t.wave, 0.14)!),
        boxShadow: [
          BoxShadow(color: t.accentTo.withValues(alpha: 0.42), offset: const Offset(0, 28), blurRadius: 64, spreadRadius: -24),
          BoxShadow(color: t.accentTo.withValues(alpha: 0.10), offset: const Offset(0, 2), blurRadius: 8),
        ],
      ),
      child: child,
    );
  }
}

/// Phần đầu thẻ: logo + thương hiệu và nhãn nhỏ, căn giữa; tiêu đề lớn chỉ hiện khi truyền [title].
class LoginCardHeader extends StatelessWidget {
  const LoginCardHeader({super.key, required this.theme, required this.eyebrow, this.title, this.subtitle});

  final LoginThemeData theme;
  final String eyebrow;
  final String? title;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final screenW = MediaQuery.sizeOf(context).width;
    final titleSize = screenW >= kLoginRoomyBreakpoint ? t.titleSize : math.min(t.titleSize, 28.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        LoginBrand(theme: t),
        const SizedBox(height: 18),
        Text(
          eyebrow,
          key: const Key('login.eyebrow'),
          textAlign: TextAlign.center,
          style: TextStyle(color: t.label, fontSize: 13, fontWeight: FontWeight.w700, letterSpacing: 0.52),
        ),
        if (title != null) ...[
          const SizedBox(height: 6),
          LoginBalancedText(
            title!,
            key: const Key('login.title'),
            style: TextStyle(
              color: t.title,
              fontSize: titleSize,
              fontWeight: FontWeight.w800,
              height: 1.15,
              letterSpacing: -0.01 * titleSize,
            ),
          ),
        ],
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(subtitle!, textAlign: TextAlign.center, style: TextStyle(color: t.muted, fontSize: 14, height: 1.5)),
        ],
      ],
    );
  }
}

/// Chữ nhiều dòng chia đều độ dài các dòng như `text-wrap: balance` của web (tiêu đề thẻ): tìm bề rộng nhỏ nhất vẫn giữ
/// nguyên số dòng.
class LoginBalancedText extends StatelessWidget {
  const LoginBalancedText(this.text, {super.key, required this.style});

  final String text;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final effective = DefaultTextStyle.of(context).style.merge(style);
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        final max = box.maxWidth;
        double? width;
        if (max.isFinite && max > 0) {
          int lines(double w) {
            final painter = TextPainter(
              text: TextSpan(text: text, style: effective),
              textDirection: direction,
              textScaler: scaler,
            )..layout(maxWidth: w);
            final count = painter.computeLineMetrics().length;
            painter.dispose();
            return count;
          }

          final target = lines(max);
          if (target > 1) {
            var lo = max / 2, hi = max;
            for (var i = 0; i < 12 && hi - lo > 1; i++) {
              final mid = (lo + hi) / 2;
              if (lines(mid) <= target) {
                hi = mid;
              } else {
                lo = mid;
              }
            }
            width = hi.ceilToDouble().clamp(0, max).toDouble();
          }
        }
        final child = Text(text, style: style);
        return width == null ? child : SizedBox(width: width, child: child);
      },
    );
  }
}

/// Logo + tên thương hiệu; từ cuối của tên nhấn màu nhãn (như `LoginBrand` của web).
class LoginBrand extends StatelessWidget {
  const LoginBrand({super.key, required this.theme, this.large = false});

  final LoginThemeData theme;
  final bool large;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final words = t.texts.brandName.trim().split(RegExp(r'\s+'));
    final last = words.length > 1 ? words.removeLast() : null;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LoginLogo(size: large ? 48 : 40),
        const SizedBox(width: 10),
        Flexible(
          child: Text.rich(
            TextSpan(
              text: words.join(' '),
              children: [
                if (last != null)
                  TextSpan(
                    text: ' $last',
                    style: TextStyle(color: t.label),
                  ),
              ],
            ),
            key: const Key('login.brand'),
            style: TextStyle(color: t.title, fontSize: 26, height: 1, fontWeight: FontWeight.w800, letterSpacing: -0.52),
          ),
        ),
      ],
    );
  }
}

/// Logo: vị trí thương hiệu `brand.logo` nếu web đã gán (đã lưu từ lần dùng trước), không thì logo mặc định của hệ thống
/// (cùng tệp `/brand-logo.svg` của web).
class LoginLogo extends StatelessWidget {
  const LoginLogo({super.key, required this.size});

  final double size;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: BrandSlotService.instance,
      builder: (context, _) {
        final custom = BrandSlotService.instance.svgFor(MobileIconSlots.brandLogo);
        Widget fallback(BuildContext context, Object error, StackTrace? stack) =>
            Image.asset('assets/images/svn_logo.png', width: size, height: size, fit: BoxFit.contain);
        return SizedBox(
          width: size,
          height: size,
          child: custom != null
              ? SvgPicture.string(custom, width: size, height: size, fit: BoxFit.contain, errorBuilder: fallback)
              : SvgPicture.asset(
                  'assets/images/brand_logo.svg',
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                  errorBuilder: fallback,
                ),
        );
      },
    );
  }
}

/// Ô nhập như `.field` của web: nhãn đậm phía trên, khung bo 12 có icon đầu, viền màu ô nhập; đang gõ thì viền màu nhấn và
/// quầng sáng 3px; lỗi kiểm tra hiện dưới khung bằng màu báo lỗi.
class LoginInput extends StatefulWidget {
  const LoginInput({
    super.key,
    required this.theme,
    required this.controller,
    required this.label,
    required this.hint,
    required this.icon,
    this.fieldKey,
    this.validator,
    this.obscureText = false,
    this.trailing,
    this.keyboardType,
    this.textInputAction,
    this.autofillHints,
    this.onSubmitted,
    this.focusNode,
    this.autocorrect = true,
    this.slot,
  });

  final LoginThemeData theme;
  final TextEditingController controller;
  final String label;
  final String hint;
  final IconData icon;

  /// Vị trí icon (MobileIconSlots) của [icon] đầu ô.
  final String? slot;
  final Key? fieldKey;
  final String? Function(String value)? validator;
  final bool obscureText;
  final Widget? trailing;
  final TextInputType? keyboardType;
  final TextInputAction? textInputAction;
  final Iterable<String>? autofillHints;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;
  final bool autocorrect;

  @override
  State<LoginInput> createState() => _LoginInputState();
}

class _LoginInputState extends State<LoginInput> {
  FocusNode? _ownFocus;
  FocusNode get _focus => widget.focusNode ?? (_ownFocus ??= FocusNode());

  @override
  void initState() {
    super.initState();
    _focus.addListener(_onFocus);
  }

  @override
  void didUpdateWidget(covariant LoginInput oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      (oldWidget.focusNode ?? _ownFocus)?.removeListener(_onFocus);
      _focus.addListener(_onFocus);
    }
  }

  void _onFocus() => setState(() {});

  @override
  void dispose() {
    _focus.removeListener(_onFocus);
    _ownFocus?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;
    return FormField<String>(
      key: widget.fieldKey,
      validator: widget.validator == null ? null : (_) => widget.validator!(widget.controller.text),
      builder: (state) {
        final focused = _focus.hasFocus;
        final borderColor = state.hasError ? t.error : (focused ? t.accentFrom : t.fieldBorder);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.label,
              style: TextStyle(color: t.title, fontSize: 15, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              constraints: const BoxConstraints(minHeight: 50),
              decoration: BoxDecoration(
                color: t.card,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: borderColor),
                boxShadow: focused
                    ? [BoxShadow(color: (state.hasError ? t.error : t.accentFrom).withValues(alpha: 0.32), spreadRadius: 3)]
                    : const [],
              ),
              child: Row(
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 14, right: 10),
                    child: BrandSlotIcon.lucide(widget.slot, widget.icon, size: 20, color: t.muted),
                  ),
                  Expanded(
                    child: TextField(
                      controller: widget.controller,
                      focusNode: _focus,
                      obscureText: widget.obscureText,
                      keyboardType: widget.keyboardType,
                      textInputAction: widget.textInputAction,
                      autofillHints: widget.autofillHints,
                      autocorrect: widget.autocorrect,
                      enableSuggestions: widget.autocorrect && !widget.obscureText,
                      onChanged: (value) {
                        if (state.hasError) state.validate();
                      },
                      onSubmitted: widget.onSubmitted,
                      cursorColor: t.accentTo,
                      style: TextStyle(color: t.text, fontSize: 16),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        contentPadding: EdgeInsets.only(top: 14, bottom: 14, right: widget.trailing == null ? 14 : 4),
                        hintText: widget.hint,
                        hintStyle: TextStyle(color: t.muted.withValues(alpha: 0.85), fontSize: 16),
                      ),
                    ),
                  ),
                  ?widget.trailing,
                ],
              ),
            ),
            if (state.hasError) ...[
              const SizedBox(height: 6),
              Text(
                state.errorText!,
                style: TextStyle(color: t.error, fontSize: 13, fontWeight: FontWeight.w600, height: 1.35),
              ),
            ],
          ],
        );
      },
    );
  }
}

/// Nút gửi gradient (màu đầu → màu cuối của nút), chữ màu "chữ trên nút" (như `.submit`).
class LoginSubmitButton extends StatelessWidget {
  const LoginSubmitButton({
    super.key,
    required this.theme,
    required this.label,
    required this.onPressed,
    this.busy = false,
    this.busyLabel,
  });

  final LoginThemeData theme;
  final String label;
  final VoidCallback? onPressed;
  final bool busy;
  final String? busyLabel;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final enabled = onPressed != null && !busy;
    final textStyle = TextStyle(color: t.onAccent, fontSize: 18, fontWeight: FontWeight.w700);
    return Semantics(
      button: true,
      enabled: enabled,
      child: Opacity(
        opacity: busy || onPressed == null ? 0.75 : 1,
        child: DecoratedBox(
          key: const Key('login.submit.surface'),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            gradient: LinearGradient(colors: [t.accentFrom, t.accentTo]),
            boxShadow: [
              BoxShadow(
                color: t.accentTo.withValues(alpha: 0.70),
                offset: const Offset(0, 14),
                blurRadius: 28,
                spreadRadius: -12,
              ),
            ],
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: enabled ? onPressed : null,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 54),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: busy
                        ? [
                            SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(strokeWidth: 2.2, color: t.onAccent),
                            ),
                            const SizedBox(width: 10),
                            Flexible(
                              child: Text(busyLabel ?? label, style: textStyle, textAlign: TextAlign.center),
                            ),
                          ]
                        : [
                            Flexible(
                              child: Text(label, style: textStyle, textAlign: TextAlign.center),
                            ),
                            const SizedBox(width: 10),
                            Icon(LucideIcons.arrowRight, size: 20, color: t.onAccent),
                          ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Khối báo lỗi (như `.error`): viền và chữ màu báo lỗi trên nền pha nhạt.
class LoginErrorBox extends StatelessWidget {
  const LoginErrorBox({super.key, required this.theme, required this.message});

  final LoginThemeData theme;
  final String message;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const Key('login.error'),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Color.lerp(t.card, t.error, 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: t.error),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 1),
              child: Icon(LucideIcons.circleAlert, size: 18, color: t.error),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: t.error, fontSize: 14, fontWeight: FontWeight.w600, height: 1.45),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ghi chú nền pha màu nhấn (như `.note`).
class LoginNote extends StatelessWidget {
  const LoginNote({super.key, required this.theme, required this.text});

  final LoginThemeData theme;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(color: Color.lerp(t.card, t.accentFrom, 0.10), borderRadius: BorderRadius.circular(10)),
      child: Text(text, style: TextStyle(color: t.text, fontSize: 14, height: 1.5)),
    );
  }
}

/// Liên kết gạch chân màu nhãn (như `.link`), vùng bấm đủ 48.
class LoginLink extends StatelessWidget {
  const LoginLink({super.key, required this.theme, required this.label, required this.onTap});

  final LoginThemeData theme;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Align(
          widthFactor: 1,
          child: Text(
            label,
            style: TextStyle(
              color: t.label,
              fontSize: 15,
              fontWeight: FontWeight.w500,
              decoration: TextDecoration.underline,
              decorationColor: t.label,
            ),
          ),
        ),
      ),
    );
  }
}

/// Dòng cuối thẻ (như `.footer`): đường kẻ mảnh phía trên, chữ phụ ở giữa.
class LoginCardFooter extends StatelessWidget {
  const LoginCardFooter({super.key, required this.theme, required this.text});

  final LoginThemeData theme;
  final String text;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return Container(
      key: const Key('login.footer'),
      margin: const EdgeInsets.only(top: 22),
      padding: const EdgeInsets.only(top: 18),
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: Color.lerp(t.card, t.muted, 0.22)!)),
      ),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: TextStyle(color: t.muted, fontSize: 14, height: 1.5),
      ),
    );
  }
}

/// Nút đổi ngôn ngữ VI/EN (riêng của app, web không có), tô theo giao diện đăng nhập.
class LoginLanguageToggle extends StatelessWidget {
  const LoginLanguageToggle({super.key, required this.theme});

  final LoginThemeData theme;

  @override
  Widget build(BuildContext context) {
    final t = theme;
    return ListenableBuilder(
      listenable: AppI18n.instance,
      builder: (context, _) {
        final isVi = AppI18n.instance.isVietnamese;
        Widget option(String code, bool selected, Locale locale) {
          return Semantics(
            button: true,
            selected: selected,
            child: InkWell(
              borderRadius: BorderRadius.circular(30),
              onTap: () => AppI18n.instance.setLocale(locale),
              child: Container(
                constraints: const BoxConstraints(minHeight: 32, minWidth: 44),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: selected ? LinearGradient(colors: [t.accentFrom, t.accentTo]) : null,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: Text(
                  code,
                  style: TextStyle(
                    color: selected ? t.onAccent : t.muted,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),
          );
        }

        return Container(
          padding: const EdgeInsets.all(3),
          decoration: BoxDecoration(
            color: t.card.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(30),
            border: Border.all(color: Color.lerp(t.card, t.wave, 0.14)!),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [option('VI', isVi, const Locale('vi')), option('EN', !isVi, const Locale('en'))],
            ),
          ),
        );
      },
    );
  }
}

/// Cột giới thiệu ở khung rộng (như `.left`): thương hiệu + khẩu hiệu, lưới phân hệ và ảnh minh hoạ, ba điểm mạnh.
class LoginIntroPanel extends StatelessWidget {
  const LoginIntroPanel({super.key, required this.theme, required this.height, required this.width});

  final LoginThemeData theme;
  final double height;
  final double width;

  static const List<(String, IconData, String)> _modules = [
    ('login.module.hrm', LucideIcons.users, MobileIconSlots.authIntroHrm),
    ('login.module.workspace', LucideIcons.clipboardCheck, MobileIconSlots.authIntroWork),
    ('login.module.correspondence', LucideIcons.fileText, MobileIconSlots.authIntroCorrespondence),
    ('login.module.inventory', LucideIcons.package, MobileIconSlots.authIntroInventory),
    ('login.module.project', LucideIcons.layers, MobileIconSlots.authIntroProject),
    ('login.module.sales', LucideIcons.chartColumn, MobileIconSlots.authIntroSales),
    ('login.module.finance', LucideIcons.banknote, MobileIconSlots.authIntroFinance),
    ('login.module.report', LucideIcons.chartPie, MobileIconSlots.authIntroReport),
  ];

  static const List<IconData> _strengthIcons = [LucideIcons.zap, LucideIcons.shieldCheck, LucideIcons.cloud];
  static const List<String> _strengthSlots = [MobileIconSlots.authIntroStrength1, MobileIconSlots.authIntroStrength2, MobileIconSlots.authIntroStrength3];

  @override
  Widget build(BuildContext context) {
    final t = theme;
    final d = kLoginThemeDefaultTexts;
    final showModules = t.showModules;
    final showIllustration = t.showIllustration;
    final columns = width >= 1840 ? 4 : 2;

    Widget tile((String, IconData, String) m) => Container(
      width: 112,
      padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
      decoration: BoxDecoration(
        color: t.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Color.lerp(t.card, t.wave, 0.12)!),
        boxShadow: [
          BoxShadow(color: t.accentTo.withValues(alpha: 0.35), offset: const Offset(0, 10), blurRadius: 24, spreadRadius: -12),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          BrandSlotIcon.lucide(m.$3, m.$2, size: 26, color: t.icon),
          const SizedBox(height: 8),
          Text(
            m.$1.tr(),
            textAlign: TextAlign.center,
            style: TextStyle(color: t.text, fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );

    Widget? stage;
    if (showModules || showIllustration) {
      final tiles = showModules
          ? SizedBox(
              width: columns * 112 + (columns - 1) * 12,
              child: Wrap(spacing: 12, runSpacing: 12, children: [for (final m in _modules) tile(m)]),
            )
          : null;
      final art = showIllustration
          ? ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: AspectRatio(
                aspectRatio: 520 / 380,
                child: LoginIllustration(theme: t),
              ),
            )
          : null;
      stage = tiles != null && art != null
          ? Row(
              children: [
                tiles,
                SizedBox(width: (width * 0.02).clamp(16.0, 32.0)),
                Expanded(child: art),
              ],
            )
          : Center(child: tiles ?? art);
    }

    final strengths = t.showStrengths
        ? Wrap(
            runSpacing: 12,
            children: [
              for (var i = 0; i < t.texts.strengths.length; i++)
                Container(
                  padding: EdgeInsets.only(left: i == 0 ? 0 : 18, right: 18),
                  decoration: i == 0
                      ? null
                      : BoxDecoration(
                          border: Border(left: BorderSide(color: t.muted.withValues(alpha: 0.30))),
                        ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandSlotIcon.lucide(_strengthSlots[i % _strengthSlots.length], _strengthIcons[i % _strengthIcons.length], size: 26, color: t.icon),
                      const SizedBox(width: 10),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            loginThemeText(
                              t.texts.strengths[i].title,
                              d.strengths[i].title,
                              'login.theme.strength${i + 1}_title',
                            ),
                            style: TextStyle(color: t.title, fontSize: 15, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            loginThemeText(t.texts.strengths[i].sub, d.strengths[i].sub, 'login.theme.strength${i + 1}_sub'),
                            style: TextStyle(color: t.muted, fontSize: 13),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
            ],
          )
        : null;

    return ConstrainedBox(
      key: const Key('login.intro'),
      constraints: BoxConstraints(minHeight: math.max(0, math.min(height - 120, 760))),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LoginBrand(theme: t, large: true),
              const SizedBox(height: 28),
              Text(
                loginThemeText(t.texts.tagline, d.tagline, 'login.theme.tagline'),
                style: TextStyle(color: t.text, fontSize: 15, fontWeight: FontWeight.w600, letterSpacing: 4.8),
              ),
            ],
          ),
          if (stage != null)
            Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: stage)
          else
            const SizedBox(height: 24),
          strengths ?? const SizedBox.shrink(),
        ],
      ),
    );
  }
}

/// Ảnh minh hoạ laptop dashboard + cây + chồng sách, vẽ lại từ `LoginIllustration` của web với màu của giao diện đăng nhập.
class LoginIllustration extends StatelessWidget {
  const LoginIllustration({super.key, required this.theme});

  final LoginThemeData theme;

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(child: SvgPicture.string(loginIllustrationSvg(theme), fit: BoxFit.contain));
  }
}

String loginIllustrationSvg(LoginThemeData t) {
  final af = t.hex('--ept-login-accent-from');
  final at = t.hex('--ept-login-accent-to');
  final w = t.hex('--ept-login-wave');
  final c = t.hex('--ept-login-card');
  final ti = t.hex('--ept-login-title');
  final m = t.hex('--ept-login-muted');
  final l = t.hex('--ept-login-leaf');
  final b = StringBuffer()
    ..write('<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 520 380">')
    ..write('<defs>')
    ..write(
      '<linearGradient id="lga" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stop-color="$af"/><stop offset="1" stop-color="$at"/></linearGradient>',
    )
    ..write(
      '<linearGradient id="lgg" x1="0" y1="0" x2="0" y2="1"><stop offset="0" stop-color="$w" stop-opacity="0.35"/><stop offset="1" stop-color="$w" stop-opacity="0"/></linearGradient>',
    )
    ..write('</defs>')
    ..write('<ellipse cx="270" cy="338" rx="235" ry="22" fill="url(#lgg)"/>')
    ..write('<rect x="352" y="318" width="136" height="14" rx="3" fill="url(#lga)"/>')
    ..write('<rect x="360" y="304" width="124" height="14" rx="3" fill="$c" stroke="$w" stroke-opacity="0.4"/>')
    ..write('<path d="M62 318 L460 318 L490 336 L34 336 Z" fill="$c" stroke="$w" stroke-opacity="0.35"/>')
    ..write('<path d="M44 330 L476 330 L490 336 L34 336 Z" fill="$w" fill-opacity="0.28"/>')
    ..write('<rect x="236" y="321" width="48" height="5" rx="2.5" fill="$w" fill-opacity="0.35"/>')
    ..write('<rect x="92" y="44" width="336" height="276" rx="14" fill="$ti"/>')
    ..write('<rect x="102" y="54" width="316" height="256" rx="8" fill="$c"/>')
    ..write('<rect x="102" y="54" width="62" height="256" rx="8" fill="$ti"/>')
    ..write('<rect x="112" y="68" width="30" height="8" rx="4" fill="$c" fill-opacity="0.9"/>');
  const ys = [96, 114, 132, 150, 168, 186];
  for (var i = 0; i < ys.length; i++) {
    b.write(
      i == 0
          ? '<rect x="112" y="${ys[i]}" width="42" height="7" rx="3.5" fill="$af"/>'
          : '<rect x="112" y="${ys[i]}" width="34" height="7" rx="3.5" fill="$c" fill-opacity="0.35"/>',
    );
  }
  for (var i = 0; i < 3; i++) {
    b
      ..write('<g transform="translate(${176 + i * 78} 70)">')
      ..write('<rect width="70" height="46" rx="8" fill="$w" fill-opacity="0.1"/>')
      ..write('<rect x="8" y="9" width="14" height="14" rx="4" fill="url(#lga)"/>')
      ..write('<rect x="28" y="12" width="30" height="8" rx="4" fill="$ti" fill-opacity="0.85"/>')
      ..write('<rect x="8" y="32" width="38" height="5" rx="2.5" fill="$m" fill-opacity="0.6"/>')
      ..write('</g>');
  }
  b.write('<rect x="176" y="128" width="148" height="170" rx="8" fill="$w" fill-opacity="0.08"/>');
  const heights = [34, 52, 44, 70, 62, 92, 84, 112];
  for (var i = 0; i < heights.length; i++) {
    b.write('<rect x="${188 + i * 16}" y="${284 - heights[i]}" width="10" height="${heights[i]}" rx="3" fill="url(#lga)"/>');
  }
  b
    ..write('<rect x="332" y="128" width="86" height="170" rx="8" fill="$w" fill-opacity="0.08"/>')
    ..write('<circle cx="375" cy="190" r="26" fill="none" stroke="$w" stroke-opacity="0.25" stroke-width="12"/>')
    ..write(
      '<circle cx="375" cy="190" r="26" fill="none" stroke="url(#lga)" stroke-width="12" stroke-dasharray="110 164" stroke-linecap="round" transform="rotate(-90 375 190)"/>',
    )
    ..write('<rect x="346" y="246" width="58" height="6" rx="3" fill="$m" fill-opacity="0.55"/>')
    ..write('<rect x="346" y="260" width="40" height="6" rx="3" fill="$m" fill-opacity="0.35"/>')
    ..write('<g transform="translate(24 120)">')
    ..write('<path d="M70 188 C 40 150 28 100 62 40 C 88 84 92 140 70 188 Z" fill="$l"/>')
    ..write('<path d="M74 188 C 84 140 104 96 150 74 C 150 124 120 168 74 188 Z" fill="$l" fill-opacity="0.8"/>')
    ..write('<path d="M68 190 C 40 170 6 150 -4 104 C 40 112 64 148 68 190 Z" fill="$l" fill-opacity="0.9"/>')
    ..write('<path d="M72 188 C 70 140 72 90 62 40" fill="none" stroke="$c" stroke-opacity="0.55" stroke-width="2"/>')
    ..write(
      '<path d="M38 186 L106 186 L98 232 Q96 240 88 240 L56 240 Q48 240 46 232 Z" fill="$c" stroke="$w" stroke-opacity="0.35"/>',
    )
    ..write('<rect x="38" y="186" width="68" height="9" rx="4" fill="$w" fill-opacity="0.25"/>')
    ..write('</g>')
    ..write('</svg>');
  return b.toString();
}

/// Đường sóng nền (như `LoginWaves` của web, `viewBox 0 0 1600 900`, `preserveAspectRatio="none"`): kéo giãn theo khung.
class LoginWavesPainter extends CustomPainter {
  LoginWavesPainter(this.theme);

  final LoginThemeData theme;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final t = theme;
    canvas.save();
    canvas.scale(size.width / 1600, size.height / 900);

    Path top() => Path()
      ..moveTo(840, 0)
      ..cubicTo(960, 70, 1000, 200, 1130, 290)
      ..cubicTo(1260, 380, 1440, 380, 1600, 300)
      ..lineTo(1600, 0)
      ..close();
    final topPath = top();
    final topBounds = topPath.getBounds();
    canvas.drawPath(
      topPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [t.wave.withValues(alpha: 0.55), t.accentTo.withValues(alpha: 0.85)],
        ).createShader(topBounds),
    );

    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawPath(
      Path()
        ..moveTo(700, 0)
        ..cubicTo(840, 60, 880, 170, 990, 250)
        ..cubicTo(1100, 330, 1230, 360, 1340, 350),
      line..color = t.wave.withValues(alpha: 0.28),
    );

    final bottomPath = Path()
      ..moveTo(0, 735)
      ..cubicTo(160, 700, 300, 770, 470, 820)
      ..cubicTo(640, 870, 760, 880, 900, 900)
      ..lineTo(0, 900)
      ..close();
    canvas.drawPath(
      bottomPath,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.bottomLeft,
          end: Alignment.topRight,
          colors: [t.accentTo.withValues(alpha: 0.7), t.wave.withValues(alpha: 0.05)],
        ).createShader(bottomPath.getBounds()),
    );

    canvas.drawPath(
      Path()
        ..moveTo(0, 690)
        ..cubicTo(180, 650, 330, 730, 510, 780)
        ..cubicTo(690, 830, 840, 850, 1000, 870),
      line..color = t.wave.withValues(alpha: 0.3),
    );

    canvas.drawPath(
      Path()
        ..moveTo(1600, 560)
        ..cubicTo(1450, 640, 1350, 700, 1180, 740)
        ..cubicTo(1050, 770, 960, 800, 900, 900)
        ..lineTo(1600, 900)
        ..close(),
      Paint()..color = t.wave.withValues(alpha: 0.12),
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant LoginWavesPainter oldDelegate) => !identical(oldDelegate.theme, theme);
}
