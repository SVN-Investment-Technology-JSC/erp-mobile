import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/connect_customer_palette.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../data/api/connect_w3_api.dart';
import '../../domain/connect_w3_models.dart';

/// Màu và khối giao diện phần W3 (mẫu màn 5, 6, 20–24). Phía KHÁCH: kiểu ERP theo màu của doanh nghiệp đang mở (`ConnectCustomerPalette`);
/// phía NHÂN VIÊN: giữ màu ERP (màu chủ đạo theo theme của app). Màn tối: nền/chữ theo theme, giữ màu nhấn.
class W3Look {
  const W3Look._({
    required this.side,
    required this.primary,
    required this.onPrimary,
    required this.topBg,
    required this.topFg,
    required this.bg,
    required this.surface,
    required this.text,
    required this.muted,
    required this.border,
    required this.inputBorder,
    required this.inputBg,
    required this.cardBg,
    required this.cardBorder,
    required this.danger,
    required this.success,
    required this.warningBg,
    required this.warningText,
  });

  final ConnectW3Side side;
  final Color primary;
  final Color onPrimary;
  final Color topBg;
  final Color topFg;
  final Color bg;
  final Color surface;
  final Color text;
  final Color muted;
  final Color border;
  final Color inputBorder;
  final Color inputBg;
  final Color cardBg;
  final Color cardBorder;
  final Color danger;
  final Color success;
  final Color warningBg;
  final Color warningText;

  bool get customer => side == ConnectW3Side.customer;

  // Bảng màu mẫu (CONNECT_CUSTOMER_THEME).
  static const Color blue = WebPalette.info600X0b5ed7;
  static const Color tagGreenBg = WebPalette.success50Xdcfce7;
  static const Color tagGreenText = WebPalette.success700X166534;
  static const Color tagBlueBg = WebPalette.info100Xdbeafe;
  static const Color tagBlueText = WebPalette.info700X1e40af;
  static const Color pinkBg = WebPalette.neutral100Xfdf2f8;
  static const Color pinkBorder = Color(0xFFF9A8D4);
  static const List<(Color, Color)> avatarTones = [
    (WebPalette.info300X93c5fd, WebPalette.info800X1e3a8a),
    (WebPalette.success100Xbbf7d0, WebPalette.success800X14532d),
    (WebPalette.warning200Xfed7aa, WebPalette.warning800X7c2d12),
  ];

  static W3Look of(BuildContext context, ConnectW3Side side) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    if (side == ConnectW3Side.customer) {
      // Phía khách kiểu ERP theo màu của doanh nghiệp đang mở (luôn sáng như web): thanh trắng, màu nhấn của công ty.
      return const W3Look._(
        side: ConnectW3Side.customer,
        primary: ConnectCustomerPalette.accent,
        onPrimary: ConnectCustomerPalette.onAccent,
        topBg: ConnectCustomerPalette.surface,
        topFg: ConnectCustomerPalette.text,
        bg: ConnectCustomerPalette.surface,
        surface: ConnectCustomerPalette.surface,
        text: ConnectCustomerPalette.text,
        muted: ConnectCustomerPalette.muted,
        border: ConnectCustomerPalette.border,
        inputBorder: ConnectCustomerPalette.n200,
        inputBg: ConnectCustomerPalette.n100,
        cardBg: ConnectCustomerPalette.n50,
        cardBorder: ConnectCustomerPalette.borderStrong,
        danger: ConnectCustomerPalette.danger,
        success: ConnectCustomerPalette.success,
        warningBg: ConnectCustomerPalette.warningBg,
        warningText: ConnectCustomerPalette.warningText,
      );
    }
    final cs = theme.colorScheme;
    return W3Look._(
      side: side,
      primary: cs.primary,
      onPrimary: cs.onPrimary,
      topBg: dark ? cs.surface : Colors.white,
      topFg: dark ? cs.onSurface : WebPalette.neutral900,
      bg: dark ? cs.surface : WebPalette.neutral50,
      surface: dark ? cs.surfaceContainer : Colors.white,
      text: dark ? cs.onSurface : WebPalette.neutral900,
      muted: dark ? cs.onSurfaceVariant : WebPalette.neutral500,
      border: dark ? cs.outlineVariant : WebPalette.neutral200,
      inputBorder: dark ? cs.outline : WebPalette.neutral300,
      inputBg: dark ? cs.surfaceContainerHighest : WebPalette.neutral100,
      cardBg: dark ? cs.surfaceContainerHigh : WebPalette.neutral50,
      cardBorder: dark ? cs.outlineVariant : WebPalette.neutral200,
      danger: WebPalette.danger500,
      success: WebPalette.success500,
      warningBg: dark ? WebPalette.primary950X3b2f0b : WebPalette.primary100Xfef3c7,
      warningText: dark ? WebPalette.primary300Xfde68a : WebPalette.warning800X92400e,
    );
  }

  TextStyle get mutedStyle => TextStyle(color: muted, fontSize: 12.5, height: 1.35);
  TextStyle get bodyStyle => TextStyle(color: text, fontSize: 14, height: 1.35);
  TextStyle get sectionStyle => TextStyle(color: text, fontSize: 14, fontWeight: FontWeight.w700);

  InputDecoration input(String hint, {String? label}) => InputDecoration(
    hintText: hint,
    labelText: label,
    isDense: true,
    filled: true,
    fillColor: surface,
    hintStyle: TextStyle(color: muted, fontSize: 14),
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: inputBorder)),
    enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: inputBorder)),
    focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: primary, width: 1.5)),
  );
}

/// Màn dạng điện thoại của mẫu: thanh trên "‹ Tiêu đề" + nút bên phải ("Tạo", "Đăng"), nội dung cuộn.
/// Khách: thanh trắng kiểu ERP theo màu doanh nghiệp đang mở; nhân viên: thanh trắng của ERP.
class W3Scaffold extends StatelessWidget {
  const W3Scaffold({super.key, required this.side, required this.title, required this.children, this.action, this.actionKey, this.onAction, this.center = false, this.padding});

  final ConnectW3Side side;
  final String title;
  final List<Widget> children;

  /// Chữ nút bên phải thanh trên (null = không có nút).
  final String? action;
  final Key? actionKey;
  final VoidCallback? onAction;
  final bool center;
  final EdgeInsets? padding;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    return Scaffold(
      backgroundColor: l.bg,
      appBar: AppBar(
        backgroundColor: l.topBg,
        foregroundColor: l.topFg,
        elevation: l.customer ? 0 : 0.5,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        shape: l.customer ? Border(bottom: BorderSide(color: l.cardBorder)) : null,
        titleSpacing: 0,
        leading: IconButton(
          key: const Key('w3Back'),
          tooltip: 'Quay lại',
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          icon: const Icon(LucideIcons.chevronLeft, size: 22),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: l.topFg, fontSize: 16, fontWeight: FontWeight.w600)),
        actions: [
          if (action != null)
            TextButton(
              key: actionKey,
              style: TextButton.styleFrom(foregroundColor: l.customer ? ConnectCustomerPalette.link : l.topFg, disabledForegroundColor: l.topFg.withValues(alpha: 0.5), minimumSize: const Size(56, 48)),
              onPressed: onAction,
              child: Text(action!, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
            ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: padding ?? const EdgeInsets.fromLTRB(14, 12, 14, 28),
          children: center ? [Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)] : children,
        ),
      ),
    );
  }
}

/// Mở một màn W3 toàn màn hình.
Future<T?> pushW3Screen<T>(BuildContext context, Widget screen) => Navigator.of(context).push<T>(MaterialPageRoute<T>(builder: (_) => screen));

/// Nút như mẫu: `.btn` (nền xanh) và `.btn.o` (viền xanh, nền trắng).
class W3Button extends StatelessWidget {
  const W3Button({super.key, required this.side, required this.label, this.onPressed, this.outline = false, this.danger = false, this.small = false, this.busy = false});

  final ConnectW3Side side;
  final String label;
  final VoidCallback? onPressed;
  final bool outline;
  final bool danger;
  final bool small;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    final color = danger ? l.danger : l.primary;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    final size = small ? const Size(48, 40) : const Size.fromHeight(46);
    final text = Text(busy ? 'Đang xử lý…' : label, textAlign: TextAlign.center, style: TextStyle(fontSize: small ? 13 : 14, fontWeight: FontWeight.w600));
    final onTap = busy ? null : onPressed;
    return Padding(
      padding: EdgeInsets.symmetric(vertical: small ? 2 : 4),
      child: outline
          ? OutlinedButton(
              // Khách (ERP): nút phụ viền `neutral-200` chữ tối; nhân viên giữ viền màu chủ đạo.
              style: OutlinedButton.styleFrom(
                foregroundColor: danger || !l.customer ? color : l.text,
                backgroundColor: l.surface,
                side: BorderSide(color: danger || !l.customer ? color : l.inputBorder),
                minimumSize: size,
                shape: shape,
              ),
              onPressed: onTap,
              child: text,
            )
          : FilledButton(
              style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: danger ? Colors.white : l.onPrimary, minimumSize: size, shape: shape),
              onPressed: onTap,
              child: text,
            ),
    );
  }
}

/// Nút chữ kiểu mẫu "[Duyệt] [Từ chối]" (chữ xanh đậm), vùng chạm ≥ 44.
class W3TextButton extends StatelessWidget {
  const W3TextButton({super.key, required this.side, required this.label, this.onPressed, this.danger = false, this.selected = false});

  final ConnectW3Side side;
  final String label;
  final VoidCallback? onPressed;
  final bool danger;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    // Khách: chữ màu liên kết (màu nhấn của công ty chỉ làm nền, không làm chữ trên nền trắng).
    final color = danger ? l.danger : (l.customer ? ConnectCustomerPalette.link : l.primary);
    return TextButton(
      style: TextButton.styleFrom(
        foregroundColor: color,
        backgroundColor: selected ? color.withValues(alpha: 0.12) : null,
        minimumSize: const Size(44, 40),
        padding: const EdgeInsets.symmetric(horizontal: 8),
        tapTargetSize: MaterialTapTargetSize.padded,
      ),
      onPressed: onPressed,
      child: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
    );
  }
}

/// Ảnh chữ viết tắt như mẫu (.av xanh / .av.g xanh lá / .av.o cam), màu cố định theo người.
class W3Avatar extends StatelessWidget {
  const W3Avatar({super.key, required this.seed, required this.name, this.size = 36, this.text});

  final String seed;
  final String name;
  final double size;
  final String? text;

  @override
  Widget build(BuildContext context) {
    var hash = 0;
    for (final c in seed.codeUnits) {
      hash = (hash * 31 + c) & 0x7fffffff;
    }
    final tone = W3Look.avatarTones[hash % 3];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: tone.$1, shape: BoxShape.circle),
      child: Text(text ?? connectInitials(name), style: TextStyle(color: tone.$2, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
  }
}

/// Ô đánh dấu kiểu mẫu (vuông viền xanh, tô xanh khi chọn) + nhãn; bấm cả dòng.
class W3Check extends StatelessWidget {
  const W3Check({super.key, required this.side, required this.checked, this.onChanged, this.child, this.label});

  final ConnectW3Side side;
  final bool checked;
  final ValueChanged<bool>? onChanged;
  final Widget? child;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    final enabled = onChanged != null;
    final box = AnimatedContainer(
      duration: const Duration(milliseconds: 120),
      width: 18,
      height: 18,
      decoration: BoxDecoration(
        color: checked ? l.primary.withValues(alpha: enabled ? 1 : 0.55) : Colors.transparent,
        border: Border.all(color: (checked || !l.customer ? l.primary : ConnectCustomerPalette.n400).withValues(alpha: enabled ? 1 : 0.55), width: 2),
        borderRadius: BorderRadius.circular(4),
      ),
      child: checked ? Icon(LucideIcons.check, size: 12, color: l.onPrimary) : null,
    );
    final content = child ?? (label == null ? null : Text(label!, style: l.bodyStyle.copyWith(color: enabled ? l.text : l.muted)));
    return Semantics(
      checked: checked,
      enabled: enabled,
      label: label,
      child: InkWell(
        onTap: enabled ? () => onChanged!(!checked) : null,
        borderRadius: BorderRadius.circular(6),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 40, minWidth: 40),
          child: Row(
            mainAxisSize: content == null ? MainAxisSize.min : MainAxisSize.max,
            children: [
              Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: box),
              if (content != null) ...[const SizedBox(width: 6), Expanded(child: content)],
            ],
          ),
        ),
      ),
    );
  }
}

/// Thẻ `.card` của mẫu (nền tím nhạt viền tím); [pink] = thẻ sinh nhật hồng.
class W3Card extends StatelessWidget {
  const W3Card({super.key, required this.side, required this.child, this.pink = false});

  final ConnectW3Side side;
  final Widget child;
  final bool pink;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: pink ? (dark ? const Color(0xFF3B1730) : W3Look.pinkBg) : l.cardBg,
        border: Border.all(color: pink ? W3Look.pinkBorder : l.cardBorder),
        borderRadius: BorderRadius.circular(10),
      ),
      child: DefaultTextStyle.merge(style: l.bodyStyle.copyWith(fontSize: 13.5), child: child),
    );
  }
}

/// Nhãn nhỏ `.tag` (xanh lá) / `.tag.e` (xanh dương).
class W3Tag extends StatelessWidget {
  const W3Tag(this.text, {super.key, this.blue = false});
  final String text;
  final bool blue;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 6),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(color: blue ? W3Look.tagBlueBg : W3Look.tagGreenBg, borderRadius: BorderRadius.circular(4)),
    child: Text(text, style: TextStyle(fontSize: 10.5, color: blue ? W3Look.tagBlueText : W3Look.tagGreenText, fontWeight: FontWeight.w600)),
  );
}

/// Dòng `.row` của mẫu: ảnh, nội dung, phần đuôi; [pending] = nền vàng "Chờ duyệt".
class W3Row extends StatelessWidget {
  const W3Row({super.key, required this.side, this.leading, required this.child, this.trailing, this.pending = false, this.onTap});

  final ConnectW3Side side;
  final Widget? leading;
  final Widget child;
  final Widget? trailing;
  final bool pending;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    return Material(
      color: pending ? l.warningBg : Colors.transparent,
      child: InkWell(
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 48),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: l.border))),
          child: Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 10)],
              Expanded(child: DefaultTextStyle.merge(style: l.bodyStyle, child: child)),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Câu báo thành công / lỗi dưới màn.
class W3Message extends StatelessWidget {
  const W3Message({super.key, required this.side, required this.text, this.error = false});
  final ConnectW3Side side;
  final String text;
  final bool error;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Text(text, key: Key(error ? 'w3Error' : 'w3Ok'), style: TextStyle(color: error ? l.danger : l.success, fontSize: 13.5, fontWeight: FontWeight.w500)),
    );
  }
}

/// Khung thông báo vàng (`.notice`).
class W3Notice extends StatelessWidget {
  const W3Notice({super.key, required this.side, required this.child});
  final ConnectW3Side side;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(color: l.warningBg, border: Border.all(color: WebPalette.warning500), borderRadius: BorderRadius.circular(8)),
      child: DefaultTextStyle.merge(style: TextStyle(color: l.warningText, fontSize: 13.5, height: 1.35), child: child),
    );
  }
}

/// Ô chọn kiểu mẫu "24 giờ ▾" (chữ đậm + mũi tên); bấm mở danh sách.
class W3Select<T> extends StatelessWidget {
  const W3Select({super.key, required this.side, required this.value, required this.options, required this.labelOf, this.onChanged, this.tooltip});

  final ConnectW3Side side;
  final T value;
  final List<T> options;
  final String Function(T) labelOf;
  final ValueChanged<T>? onChanged;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    final text = Text('${labelOf(value)} ▾', style: TextStyle(color: l.text, fontWeight: FontWeight.w700, fontSize: 13.5));
    if (onChanged == null) return text;
    return PopupMenuButton<T>(
      tooltip: tooltip ?? '',
      initialValue: value,
      onSelected: onChanged,
      itemBuilder: (_) => [for (final o in options) PopupMenuItem<T>(value: o, child: Text(labelOf(o)))],
      child: ConstrainedBox(constraints: const BoxConstraints(minHeight: 40), child: Align(widthFactor: 1, child: text)),
    );
  }
}

/// Khung QR (trắng, viền đen như mẫu) hoặc ô trống khi chưa có mã.
class W3QrFrame extends StatelessWidget {
  const W3QrFrame({super.key, required this.child, this.loading = true});
  final Widget? child;

  /// Chưa có mã: đang tạo thì vòng quay, không thì ô trống (mã vừa thu hồi).
  final bool loading;

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      margin: const EdgeInsets.symmetric(vertical: 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Colors.white, border: Border.all(color: Colors.black, width: 2)),
      child: SizedBox(width: 166, height: 166, child: child ?? (loading ? const Center(child: CircularProgressIndicator(strokeWidth: 2)) : const SizedBox.shrink())),
    ),
  );
}

/// Nút chọn gọn dạng viên (RSVP "Tham gia / Có thể / Không", "Tôi đã góp"): đang chọn thì tô nền; không dấu ngoặc, không emoji.
class W3Chip extends StatelessWidget {
  const W3Chip({super.key, required this.side, required this.label, this.icon, this.selected = false, this.onPressed});

  final ConnectW3Side side;
  final String label;
  final IconData? icon;
  final bool selected;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l = W3Look.of(context, side);
    final on = l.customer ? ConnectCustomerPalette.tileInk : l.primary;
    final bg = selected ? (l.customer ? ConnectCustomerPalette.tileBg : l.primary.withValues(alpha: 0.14)) : l.surface;
    final fg = selected ? on : l.text;
    final family = Theme.of(context).textTheme.labelLarge?.fontFamily;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: bg,
        shape: StadiumBorder(side: BorderSide(color: selected ? on.withValues(alpha: 0.35) : l.inputBorder)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Container(
            constraints: const BoxConstraints(minHeight: 36, minWidth: 56),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (icon != null) ...[Icon(icon, size: 15, color: fg), const SizedBox(width: 5)],
                Text(label, style: TextStyle(fontSize: 13.5, fontWeight: selected ? FontWeight.w700 : FontWeight.w600, color: onPressed == null ? fg.withValues(alpha: 0.5) : fg, fontFamily: family)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
