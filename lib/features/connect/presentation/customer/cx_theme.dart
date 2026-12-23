import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/web_theme/connect_customer_palette.dart';
import '../../../chat/presentation/thread/chat_thread_look.dart';
import '../connect_style.dart';
import 'cx_scope.dart';

export 'cx_scope.dart';

/// Giao diện phía KHÁCH đúng mẫu `erp_chat_mockup.html` (màn 3, 4, 8–11): thanh xanh `#0b5ed7` chữ trắng, huy hiệu đỏ, nhãn xanh lá /
/// xanh dương, ảnh tròn nền xanh / xanh lá / cam, tin của mình xanh chữ trắng, tin người khác `#f1f5f9`, dòng có gạch mảnh `#eee`.
/// Chỉ dùng TRONG vỏ khách / khung chat khách / cài đặt khách (bọc bằng [cxThemed]); phía nhân viên giữ màu ERP.
typedef Cx = ConnectCustomerPalette;

/// Theme của phía khách: màu chủ đạo xanh mẫu (tin của mình trong khung chat dùng chung đọc `colorScheme.primary`), luôn nền sáng.
ThemeData cxTheme(ThemeData base) {
  final scheme = base.colorScheme.copyWith(
    brightness: Brightness.light,
    primary: Cx.primary,
    onPrimary: Cx.primaryText,
    primaryContainer: Cx.tagBlueBg,
    onPrimaryContainer: Cx.tagBlueText,
    secondary: Cx.primary,
    onSecondary: Cx.primaryText,
    surface: Cx.surface,
    onSurface: Cx.text,
    error: Cx.danger,
  );
  return base.copyWith(
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: Cx.surface,
    canvasColor: Cx.surface,
    dividerColor: Cx.border,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: Cx.primary,
      foregroundColor: Cx.primaryText,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Cx.primary),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: Cx.primary),
  );
}

/// Bọc [child] bằng theme + dấu [CxScope] của phía khách. Mỗi màn đẩy bằng `Navigator` phải tự bọc (route mới không thừa kế theme của vỏ).
Widget cxThemed(BuildContext context, Widget child) => Theme(data: cxTheme(Theme.of(context)), child: CxScope(child: child));

/// `MaterialPageRoute` của phía khách (đã bọc [cxThemed]).
Route<T> cxRoute<T>(WidgetBuilder builder) => MaterialPageRoute<T>(builder: (ctx) => cxThemed(ctx, builder(ctx)));

/// Màu khung chat khách (mẫu màn 4): thanh xanh chữ trắng, tin người khác `#f1f5f9` không viền, ô soạn dạng viên xám.
const ChatThreadLook kCxThreadLook = ChatThreadLook(
  pageBackground: Cx.surface,
  barBackground: Cx.primary,
  barForeground: Cx.primaryText,
  barSubtle: Cx.onPrimaryMuted,
  otherBubble: Cx.bubbleOther,
  otherBubbleBorder: false,
  composerField: Cx.inputBg,
);

/// Thanh tiêu đề xanh (`.top` của mẫu): "‹ Tiêu đề" bên trái, nút bên phải.
class CxTopBar extends StatelessWidget implements PreferredSizeWidget {
  const CxTopBar({super.key, required this.title, this.subtitle, this.onBack, this.actions = const [], this.showBack});
  final String title;
  final String? subtitle;

  /// Null + có route trước = nút quay lại mặc định (pop).
  final VoidCallback? onBack;
  final bool? showBack;
  final List<Widget> actions;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final back = showBack ?? (onBack != null || canPop);
    return AppBar(
      backgroundColor: Cx.primary,
      foregroundColor: Cx.primaryText,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      systemOverlayStyle: SystemUiOverlayStyle.light,
      automaticallyImplyLeading: false,
      titleSpacing: back ? 0 : 16,
      leading: back
          ? IconButton(
              key: const Key('cxBack'),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: const Icon(LucideIcons.chevronLeft, color: Cx.primaryText),
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            )
          : null,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cx.primaryText, fontWeight: FontWeight.w600, fontSize: 17)),
          if ((subtitle ?? '').isNotEmpty)
            Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cx.onPrimaryMuted, fontSize: 12)),
        ],
      ),
      actions: actions,
    );
  }
}

/// Màu ảnh tròn theo [seed] (mẫu: `.av` xanh, `.av.g` xanh lá, `.av.o` cam), cùng thuật toán băm với web `CxAvatar`.
(Color, Color) cxAvatarTint(String seed) {
  var hash = 0;
  for (final c in seed.codeUnits) {
    hash = (hash * 31 + c) & 0xFFFFFFFF;
  }
  return switch (hash % 3) {
    0 => (Cx.avatarBlueBg, Cx.avatarBlueText),
    1 => (Cx.avatarGreenBg, Cx.avatarGreenText),
    _ => (Cx.avatarOrangeBg, Cx.avatarOrangeText),
  };
}

/// Chữ viết tắt của DOANH NGHIỆP (mẫu "ABC Logistics" → "AB"): hai chữ cái đầu của từ đầu, hoặc chữ đầu hai từ khi từ đầu chỉ 1 ký tự.
String cxBrandInitials(String name) {
  final words = name.trim().split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
  if (words.isEmpty) return '?';
  final first = words.first;
  if (first.length >= 2) return first.substring(0, 2).toUpperCase();
  return (words.length > 1 ? '$first${words[1][0]}' : first).toUpperCase();
}

/// Ảnh tròn kiểu mẫu: ảnh thật nếu có [imageUrl] (https), không thì chữ viết tắt trên nền nhạt theo [seed].
class CxAvatar extends StatelessWidget {
  const CxAvatar({super.key, required this.seed, required this.name, this.imageUrl, this.size = 40, this.brand = false, this.image});
  final String seed;
  final String name;
  final String? imageUrl;
  final double size;

  /// Doanh nghiệp: chữ viết tắt kiểu tên công ty ("AB").
  final bool brand;

  /// Ảnh dựng sẵn (ảnh nhóm, ảnh tài khoản tải về) thay chữ viết tắt.
  final Widget? image;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = cxAvatarTint(seed.isEmpty ? name : seed);
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, shape: BoxShape.circle),
      alignment: Alignment.center,
      child: Text(brand ? cxBrandInitials(name) : connectInitials(name), style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
    );
    if (image != null) return ClipOval(child: SizedBox(width: size, height: size, child: image));
    final url = (imageUrl ?? '').trim();
    if (!url.startsWith('https://')) return fallback;
    return ClipOval(child: Image.network(url, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback));
  }
}

/// Nhãn nhỏ sau tên (mẫu `.tag`: xanh lá "Kênh chính", `.tag.e` xanh dương "Nhóm của tôi").
class CxTag extends StatelessWidget {
  const CxTag(this.text, {super.key, this.blue = false});
  final String text;
  final bool blue;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 4),
    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
    decoration: BoxDecoration(color: blue ? Cx.tagBlueBg : Cx.tagGreenBg, borderRadius: BorderRadius.circular(4)),
    child: Text(text, style: TextStyle(fontSize: 10.5, color: blue ? Cx.tagBlueText : Cx.tagGreenText, fontWeight: FontWeight.w600)),
  );
}

/// Huy hiệu đỏ số chưa đọc (mẫu `.badge`).
class CxBadge extends StatelessWidget {
  const CxBadge(this.count, {super.key});
  final int count;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(minWidth: 20),
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(color: Cx.badge, borderRadius: BorderRadius.circular(10)),
      alignment: Alignment.center,
      child: Text(count > 99 ? '99+' : '$count', style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w700)),
    );
  }
}

/// Nút bật/tắt dạng viên của mẫu ("Bật" xanh lá / "Tắt" xám). Bấm để đổi; [onChanged] null = khoá.
class CxSwitch extends StatelessWidget {
  const CxSwitch({super.key, required this.value, required this.onChanged, required this.onLabel, required this.offLabel, this.semanticLabel});
  final bool value;
  final ValueChanged<bool>? onChanged;
  final String onLabel;
  final String offLabel;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final enabled = onChanged != null;
    return Semantics(
      toggled: value,
      enabled: enabled,
      label: semanticLabel,
      button: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: enabled ? () => onChanged!(!value) : null,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 40),
          child: Center(
            child: Opacity(
              opacity: enabled ? 1 : 0.55,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                decoration: BoxDecoration(color: value ? Cx.success : Cx.off, borderRadius: BorderRadius.circular(10)),
                child: Text(value ? onLabel : offLabel, style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Một dòng cài đặt kiểu mẫu (`.row`): biểu tượng chữ (emoji) + nhãn (+ gợi ý) + giá trị/nút + "›" khi bấm được; gạch dưới mảnh.
class CxRow extends StatelessWidget {
  const CxRow({super.key, this.icon, required this.label, this.hint, this.value, this.trailing, this.onTap, this.danger = false, this.enabled = true, this.leading});
  final String? icon;
  final Widget? leading;
  final String label;
  final String? hint;
  final String? value;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final color = danger ? Cx.danger : Cx.text;
    final content = Container(
      constraints: const BoxConstraints(minHeight: 50),
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cx.border))),
      child: Row(
        children: [
          ?leading,
          if (leading != null) const SizedBox(width: 10),
          if (icon != null) ...[Text(icon!, style: const TextStyle(fontSize: 17)), const SizedBox(width: 10)],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: TextStyle(fontSize: 14.5, color: color, fontWeight: danger ? FontWeight.w600 : FontWeight.w500)),
                if ((hint ?? '').isNotEmpty) Text(hint!, style: const TextStyle(fontSize: 12, color: Cx.muted)),
              ],
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 8),
            Flexible(child: Text(value!, textAlign: TextAlign.end, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: Cx.text))),
          ],
          // Nút bên phải không đẩy nhãn ra ngoài khi chữ to / màn hẹp (chữ của nút xuống dòng).
          if (trailing != null) ...[const SizedBox(width: 6), ConstrainedBox(constraints: const BoxConstraints(maxWidth: 132), child: trailing!)],
          if (onTap != null) const Padding(padding: EdgeInsets.only(left: 6), child: Text('›', style: TextStyle(fontSize: 20, color: Cx.muted))),
        ],
      ),
    );
    final body = Opacity(opacity: enabled ? 1 : 0.5, child: content);
    if (onTap == null) return body;
    return InkWell(onTap: enabled ? onTap : null, child: body);
  }
}

/// Tiêu đề nhóm trong trang cài đặt (mẫu: chữ đậm "Đọc", "Lưu", "Xoá").
class CxSectionTitle extends StatelessWidget {
  const CxSectionTitle(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 2),
    child: Text(text, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Cx.text)),
  );
}

/// Chữ phụ xám (mẫu `.mut`).
class CxNote extends StatelessWidget {
  const CxNote(this.text, {super.key, this.center = false, this.color});
  final String text;
  final bool center;
  final Color? color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
    child: Text(text, textAlign: center ? TextAlign.center : TextAlign.start, style: TextStyle(fontSize: 12.5, color: color ?? Cx.muted, height: 1.4)),
  );
}

/// Nút kiểu mẫu: `.btn` (xanh đặc), `.btn.o` (viền xanh), viền đỏ (Đăng xuất / xoá).
class CxButton extends StatelessWidget {
  const CxButton(this.label, {super.key, required this.onPressed, this.outline = false, this.danger = false, this.icon, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool outline;
  final bool danger;
  final String? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final text = Text(icon == null ? label : '$icon $label', textAlign: TextAlign.center);
    final child = busy ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)) : text;
    final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(8));
    const minSize = Size.fromHeight(46);
    if (outline || danger) {
      final c = danger ? Cx.danger : Cx.primary;
      return OutlinedButton(
        style: OutlinedButton.styleFrom(foregroundColor: c, side: BorderSide(color: c), backgroundColor: Cx.surface, minimumSize: minSize, shape: shape, textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
        onPressed: busy ? null : onPressed,
        child: child,
      );
    }
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: Cx.primary,
        foregroundColor: Cx.primaryText,
        disabledBackgroundColor: Cx.primary.withValues(alpha: 0.4),
        disabledForegroundColor: Cx.primaryText,
        minimumSize: minSize,
        shape: shape,
        textStyle: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600),
      ),
      onPressed: busy ? null : onPressed,
      child: child,
    );
  }
}

/// Ô nhập kiểu mẫu (`input`: viền `#d1d5db`, bo 8).
InputDecoration cxInput({String? label, String? hint, Widget? suffix, String? errorText}) => InputDecoration(
  labelText: label,
  hintText: hint,
  errorText: errorText,
  suffixIcon: suffix,
  isDense: true,
  filled: true,
  fillColor: Cx.surface,
  labelStyle: const TextStyle(color: Cx.muted),
  hintStyle: const TextStyle(color: Cx.muted),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Cx.inputBorder)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Cx.inputBorder)),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Cx.primary, width: 1.4)),
);

/// Ô tìm "🔍 Tìm kiếm hội thoại, đơn hàng..." (mẫu màn 3).
class CxSearchField extends StatelessWidget {
  const CxSearchField({super.key, required this.hint, required this.onChanged, this.controller});
  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    textInputAction: TextInputAction.search,
    style: const TextStyle(color: Cx.text, fontSize: 14.5),
    decoration: cxInput(hint: '🔍 $hint'),
    onChanged: onChanged,
  );
}

/// Hai lựa chọn dạng viên (mẫu màn 19: "💼 Công việc | 👨‍👩‍👧 Cá nhân"): nền `#f1f5f9`, mục đang chọn nền trắng chữ xanh đậm.
class CxSegmented extends StatelessWidget {
  const CxSegmented({super.key, required this.labels, required this.index, required this.onChanged, this.badges = const []});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final List<int> badges;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(color: Cx.inputBg, borderRadius: BorderRadius.circular(10)),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++)
          Expanded(
            child: Semantics(
              selected: i == index,
              button: true,
              child: InkWell(
                key: Key('cxSegment_$i'),
                borderRadius: BorderRadius.circular(8),
                onTap: () => onChanged(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 40),
                  alignment: Alignment.center,
                  decoration: i == index ? BoxDecoration(color: Cx.surface, borderRadius: BorderRadius.circular(8)) : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Flexible(
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: i == index ? Cx.primary : Cx.muted, fontWeight: i == index ? FontWeight.w700 : FontWeight.w500),
                        ),
                      ),
                      if (i < badges.length && badges[i] > 0) ...[const SizedBox(width: 6), CxBadge(badges[i])],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

/// Trang trống có lời giải thích (Cá nhân / Đơn hàng khi phần đó chưa cắm vào).
class CxEmpty extends StatelessWidget {
  const CxEmpty({super.key, required this.icon, required this.text, this.action});
  final String icon;
  final String text;
  final Widget? action;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => SingleChildScrollView(
      child: ConstrainedBox(
        constraints: BoxConstraints(minHeight: c.maxHeight.isFinite ? c.maxHeight : 0),
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(icon, style: const TextStyle(fontSize: 40)),
                const SizedBox(height: 10),
                Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 14.5, color: Cx.muted, height: 1.45)),
                if (action != null) ...[const SizedBox(height: 14), action!],
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

/// Dòng trạng thái dưới biểu mẫu (lỗi đỏ / xong xanh lá).
class CxStatus extends StatelessWidget {
  const CxStatus({super.key, this.error, this.ok});
  final String? error;
  final String? ok;

  @override
  Widget build(BuildContext context) {
    if ((error ?? '').isNotEmpty) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(error!, key: const Key('cxError'), style: const TextStyle(color: Cx.danger, fontSize: 13)));
    }
    if ((ok ?? '').isNotEmpty) {
      return Padding(padding: const EdgeInsets.symmetric(vertical: 6), child: Text(ok!, key: const Key('cxOk'), style: const TextStyle(color: Cx.tagGreenText, fontSize: 13)));
    }
    return const SizedBox.shrink();
  }
}
