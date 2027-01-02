import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/web_theme/connect_customer_palette.dart';
import '../../../chat/presentation/thread/chat_thread_look.dart';
import '../connect_customer_theme.dart' show ConnectCustomerTheme;
import '../connect_style.dart';
import 'cx_brand.dart';
import 'cx_scope.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

export '../../../../core/theme/web_theme/connect_customer_palette.dart';
export 'cx_brand.dart';
export 'cx_scope.dart';

/// Giao diện phía KHÁCH kiểu ERP, THEO MÀU CỦA DOANH NGHIỆP đang mở (mẫu `erp-connect-khung-chat.html`): thanh trắng chữ tối, màu nhấn
/// `--ept-accent` cho nút / tab đang chọn / tin của mình (chữ tối), ô logo `primary-100`/`primary-900`, viền `neutral-200`, huy hiệu đỏ.
/// Màu đọc từ [CxPaletteRuntime] (vùng [CxBrand] trên cùng); vùng Cá nhân / màn mời / danh sách doanh nghiệp = mặc định ERP.
/// Chỉ dùng TRONG vỏ khách / khung chat khách / cài đặt khách (bọc bằng [cxThemed]); phía nhân viên giữ theme nhân viên.
typedef Cx = ConnectCustomerPalette;

/// Bóng nhẹ của mục đang chọn (segmented) như mẫu: `0 1px 2px rgba(15,23,42,.12)`.
const List<BoxShadow> kCxSelectedShadow = [BoxShadow(color: Cx.selectedShadow, blurRadius: 2, offset: Offset(0, 1))];

/// Theme của phía khách: màu chủ đạo = màu nhấn của công ty (tin của mình, nút gửi trong khung chat dùng chung đọc `colorScheme.primary`),
/// luôn nền sáng như ERP.
ThemeData cxTheme(ThemeData base) {
  final scheme = base.colorScheme.copyWith(
    brightness: Brightness.light,
    primary: Cx.accent,
    onPrimary: Cx.onAccent,
    primaryContainer: Cx.tileBg,
    onPrimaryContainer: Cx.tileInk,
    secondary: Cx.accent,
    onSecondary: Cx.onAccent,
    surface: Cx.surface,
    onSurface: Cx.text,
    onSurfaceVariant: Cx.textSub,
    outline: Cx.n200,
    outlineVariant: Cx.borderStrong,
    error: Cx.danger,
  );
  return base.copyWith(
    brightness: Brightness.light,
    colorScheme: scheme,
    scaffoldBackgroundColor: Cx.surface,
    canvasColor: Cx.surface,
    dividerColor: Cx.border,
    appBarTheme: base.appBarTheme.copyWith(
      backgroundColor: Cx.surface,
      foregroundColor: Cx.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: Cx.borderStrong)),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(color: Cx.accentStrong),
    textSelectionTheme: const TextSelectionThemeData(cursorColor: Cx.text, selectionColor: Cx.tileBg, selectionHandleColor: Cx.accentStrong),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Cx.onAccent : null),
      trackColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Cx.accent : null),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Cx.accent : Cx.surface),
      checkColor: const WidgetStatePropertyAll(Cx.onAccent),
    ),
  );
}

/// Bọc [child] bằng theme + dấu [CxScope] của phía khách. Mỗi màn đẩy bằng `Navigator` phải tự bọc (route mới không thừa kế theme của vỏ).
Widget cxThemed(BuildContext context, Widget child) => Theme(data: cxTheme(Theme.of(context)), child: CxScope(child: child));

/// `MaterialPageRoute` của phía khách (đã bọc [cxThemed]). [tenantCode] khác null: màn vẽ theo màu của doanh nghiệp đó ([CxBrand]).
Route<T> cxRoute<T>(WidgetBuilder builder, {String? tenantCode, bool brand = false}) => MaterialPageRoute<T>(
  builder: (ctx) {
    final page = cxThemed(ctx, builder(ctx));
    return brand || tenantCode != null ? CxBrand(tenantCode: tenantCode, child: page) : page;
  },
);

/// Khung chat khách kiểu Zalo: thanh trắng chữ tối (quay lại, tên + trạng thái, Gọi, Video, nút danh sách mở "Tuỳ chọn"), tin người khác
/// `neutral-100` không viền, bong bóng bo 16, tin liền nhau cùng người gộp cụm, không nút "⋯" cạnh tin. Mọi icon của khung qua vị trí
/// `connect.portal.thread.*` / `connect.portal.composer.*`.
const ChatThreadLook kCxThreadLook = ChatThreadLook(
  pageBackground: Cx.surface,
  barBackground: Cx.surface,
  barForeground: Cx.text,
  barSubtle: Cx.muted,
  barBorder: Cx.borderStrong,
  barOverlayStyle: SystemUiOverlayStyle.dark,
  otherBubble: Cx.bubbleOther,
  otherBubbleBorder: false,
  bubbleRadius: 16,
  // Ô soạn kiểu Zalo: ô "Tin nhắn" nền xám nhạt bo tròn, không viền; nút gửi tròn màu nhấn.
  composerField: Cx.n100,
  composerRadius: 20,
  compact: true,
  slots: {
    ChatThreadLookSlot.back: MobileIconSlots.connectPortalBack,
    ChatThreadLookSlot.options: MobileIconSlots.connectPortalThreadInfo,
    ChatThreadLookSlot.emoji: MobileIconSlots.connectPortalComposerEmoji,
    ChatThreadLookSlot.keyboard: MobileIconSlots.connectPortalComposerKeyboard,
    ChatThreadLookSlot.jumpLatest: MobileIconSlots.connectPortalThreadJumpLatest,
    ChatThreadLookSlot.pin: MobileIconSlots.connectPortalPinPinned,
    ChatThreadLookSlot.unpin: MobileIconSlots.connectPortalPinUnpin,
    ChatThreadLookSlot.more: MobileIconSlots.connectPortalComposerTools,
    ChatThreadLookSlot.mic: MobileIconSlots.connectPortalComposerVoice,
    ChatThreadLookSlot.image: MobileIconSlots.connectPortalComposerImage,
    ChatThreadLookSlot.send: MobileIconSlots.connectPortalComposerSend,
    ChatThreadLookSlot.file: MobileIconSlots.connectPortalComposerFile,
    ChatThreadLookSlot.location: MobileIconSlots.connectPortalComposerLocation,
    ChatThreadLookSlot.reply: MobileIconSlots.connectPortalMessageReply,
    ChatThreadLookSlot.forward: MobileIconSlots.connectPortalMessageForward,
  },
);

/// Thanh tiêu đề trắng kiểu ERP (`.bar` của mẫu): "‹" + (ô logo) + tiêu đề / dòng phụ bên trái, nút bên phải, gạch dưới mảnh.
class CxTopBar extends StatelessWidget implements PreferredSizeWidget {
  const CxTopBar({super.key, required this.title, this.subtitle, this.onBack, this.actions = const [], this.showBack, this.leading, this.titleWidget});
  final String title;

  /// Thay khối tiêu đề (thanh kiểu Zalo: ô "Tìm kiếm" chiếm cả hàng + biểu tượng bên phải).
  final Widget? titleWidget;
  final String? subtitle;

  /// Null + có route trước = nút quay lại mặc định (pop).
  final VoidCallback? onBack;
  final bool? showBack;
  final List<Widget> actions;

  /// Ô logo doanh nghiệp trước tiêu đề (mẫu: ô "SV" trong khung chat).
  final Widget? leading;

  @override
  Size get preferredSize => const Size.fromHeight(56);

  @override
  Widget build(BuildContext context) {
    final canPop = Navigator.of(context).canPop();
    final back = showBack ?? (onBack != null || canPop);
    final titleBlock = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cx.text, fontWeight: FontWeight.w700, fontSize: 16.5)),
        if ((subtitle ?? '').isNotEmpty)
          Text(subtitle!, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Cx.muted, fontSize: 12.5, fontWeight: FontWeight.w500)),
      ],
    );
    return AppBar(
      backgroundColor: Cx.surface,
      foregroundColor: Cx.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(bottom: BorderSide(color: Cx.borderStrong)),
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      automaticallyImplyLeading: false,
      titleSpacing: back ? 0 : (titleWidget != null ? 12 : 16),
      iconTheme: const IconThemeData(color: Cx.n600),
      actionsIconTheme: const IconThemeData(color: Cx.n600),
      leading: back
          ? IconButton(
              key: const Key('cxBack'),
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalBack, LucideIcons.chevronLeft, color: Cx.text),
              onPressed: onBack ?? () => Navigator.of(context).maybePop(),
            )
          : null,
      title: titleWidget ?? (leading == null ? titleBlock : Row(children: [leading!, const SizedBox(width: 10), Expanded(child: titleBlock)])),
      actions: [...actions, const SizedBox(width: 4)],
    );
  }
}

/// Nút biểu tượng trên thanh trắng (mẫu `.icbtn`: xám `neutral-600`, vùng chạm 48).
class CxIconButton extends StatelessWidget {
  const CxIconButton({super.key, required this.icon, required this.tooltip, required this.onPressed, this.slot});
  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;

  /// Vị trí icon (quản trị gán icon web thay [icon]).
  final String? slot;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
    icon: BrandSlotIcon.lucide(slot, icon, size: 21, color: Cx.n600),
    onPressed: onPressed,
  );
}

/// Ô logo doanh nghiệp (mẫu `.tile` / `.av.co`): vuông bo góc, nền `primary-100` chữ `primary-900` của công ty. [colors] tô theo màu riêng của
/// một doanh nghiệp (danh sách doanh nghiệp: mỗi dòng một màu); null = bảng màu đang hiện.
class CxBrandTile extends StatelessWidget {
  const CxBrandTile({super.key, required this.name, this.size = 38, this.colors, this.imageUrl, this.icon});
  final String name;
  final double size;
  final (Color, Color)? colors;
  final String? imageUrl;

  /// Biểu tượng thay chữ viết tắt (đầu thẻ ERP).
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = colors ?? (Cx.tileBg, Cx.tileInk);
    final radius = BorderRadius.circular(size * 0.27);
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: bg, borderRadius: radius),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: size * 0.52, color: fg)
          : Text(cxBrandInitials(name), style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: size * 0.34)),
    );
    final url = (imageUrl ?? '').trim();
    if (!url.startsWith('https://')) return fallback;
    return ClipRRect(
      borderRadius: radius,
      child: Image.network(url, width: size, height: size, cacheWidth: connectCachePx(context, size, max: 256), fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback),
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

/// Ảnh tròn kiểu mẫu: ảnh thật nếu có [imageUrl] (https), không thì chữ viết tắt trên nền nhạt theo [seed]. [brand]: doanh nghiệp → ô logo
/// vuông bo góc theo màu công ty ([CxBrandTile]; [brandColors] = màu riêng của doanh nghiệp đó).
class CxAvatar extends StatelessWidget {
  const CxAvatar({super.key, required this.seed, required this.name, this.imageUrl, this.size = 40, this.brand = false, this.image, this.brandColors});
  final String seed;
  final String name;
  final String? imageUrl;
  final double size;

  /// Doanh nghiệp: chữ viết tắt kiểu tên công ty ("AB").
  final bool brand;

  /// Ảnh dựng sẵn (ảnh nhóm, ảnh tài khoản tải về) thay chữ viết tắt.
  final Widget? image;

  /// Màu ô logo (nền, chữ) của riêng doanh nghiệp này; null = màu công ty đang mở.
  final (Color, Color)? brandColors;

  @override
  Widget build(BuildContext context) {
    if (brand && image == null) return CxBrandTile(name: name, size: size, colors: brandColors, imageUrl: imageUrl);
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
    final px = connectCachePx(context, size, max: 256);
    return ClipOval(child: Image.network(url, width: size, height: size, cacheWidth: px, cacheHeight: px, fit: BoxFit.cover, errorBuilder: (_, _, _) => fallback));
  }
}

/// Nhãn nhỏ sau tên (mẫu `.tag`: nền `info-50` chữ `info-700` "Nhóm của tôi"; xanh lá "Kênh chính").
class CxTag extends StatelessWidget {
  const CxTag(this.text, {super.key, this.blue = false});
  final String text;
  final bool blue;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(left: 6),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(color: blue ? Cx.tagBlueBg : Cx.tagGreenBg, borderRadius: BorderRadius.circular(6)),
    child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: blue ? Cx.tagBlueText : Cx.tagGreenText, fontWeight: FontWeight.w700)),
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
      constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: Cx.badge, borderRadius: BorderRadius.circular(10)),
      alignment: Alignment.center,
      child: Text(count > 99 ? '99+' : '$count', style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w700, height: 1.2)),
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

/// Một dòng cài đặt kiểu mẫu (`.row`): biểu tượng (Lucide [iconData] + vị trí icon web [slot], hoặc chữ/emoji [icon]) + nhãn (+ gợi ý) +
/// giá trị/nút + mũi tên khi bấm được; gạch dưới mảnh.
class CxRow extends StatelessWidget {
  const CxRow({super.key, this.icon, this.iconData, this.slot, required this.label, this.hint, this.value, this.trailing, this.onTap, this.danger = false, this.enabled = true, this.leading});
  final String? icon;

  /// Icon Lucide của dòng (ưu tiên hơn [icon]); [slot] là vị trí icon web gán được (`MobileIconSlots`).
  final IconData? iconData;
  final String? slot;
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
          if (iconData != null)
            ...[BrandSlotIcon.lucide(slot, iconData!, size: 19, color: danger ? Cx.danger : Cx.textSub), const SizedBox(width: 12)]
          else if (icon != null)
            ...[Text(icon!, style: const TextStyle(fontSize: 17)), const SizedBox(width: 10)],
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
          if (onTap != null) Padding(padding: const EdgeInsets.only(left: 6), child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalCommonChevron, LucideIcons.chevronRight, size: 18, color: Cx.muted)),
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

/// Chiều cao / bo góc chung của mọi nút vỏ khách (nút chính, phụ, nguy hiểm; kiểu Zalo).
const double kCxButtonHeight = 46;
const double kCxButtonRadius = 10;

/// Kiểu chữ của nút vỏ khách: font của app (`textStyle` của nút thay hẳn kiểu chữ, không đặt thì về font hệ thống).
TextStyle cxButtonText(BuildContext context) =>
    (Theme.of(context).textTheme.labelLarge ?? const TextStyle()).copyWith(fontSize: 15, fontWeight: FontWeight.w600, fontFamily: ConnectCustomerTheme.fontFamily);

/// Nút vỏ khách, ba loại thống nhất (cùng chiều cao 46, bo 10, font app): chính = nền màu chủ đạo; phụ ([outline]) = nền xám nhạt chữ tối;
/// nguy hiểm ([danger]) = nền xám nhạt chữ đỏ.
class CxButton extends StatelessWidget {
  const CxButton(this.label, {super.key, required this.onPressed, this.outline = false, this.danger = false, this.busy = false});
  final String label;
  final VoidCallback? onPressed;
  final bool outline;
  final bool danger;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final secondary = outline || danger;
    final bg = secondary ? Cx.n100 : Cx.primary;
    final fg = danger ? Cx.danger : (secondary ? Cx.text : Cx.primaryText);
    final child = busy
        ? SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
        : Text(label, textAlign: TextAlign.center);
    return FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: bg,
        foregroundColor: fg,
        disabledBackgroundColor: secondary ? Cx.n100 : Cx.primary.withValues(alpha: 0.45),
        disabledForegroundColor: fg.withValues(alpha: 0.55),
        minimumSize: const Size.fromHeight(kCxButtonHeight),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(kCxButtonRadius)),
        textStyle: cxButtonText(context),
        elevation: 0,
      ),
      onPressed: busy ? null : onPressed,
      child: child,
    );
  }
}

/// Ô nhập kiểu ERP (viền `neutral-200`, bo 8, nền trắng).
InputDecoration cxInput({String? label, String? hint, Widget? suffix, Widget? prefix, String? errorText}) => InputDecoration(
  labelText: label,
  hintText: hint,
  errorText: errorText,
  suffixIcon: suffix,
  prefixIcon: prefix,
  isDense: true,
  filled: true,
  fillColor: Cx.surface,
  labelStyle: const TextStyle(color: Cx.muted),
  hintStyle: const TextStyle(color: Cx.n500, fontSize: 14),
  contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
  border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Cx.inputBorder)),
  enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Cx.inputBorder)),
  focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: const BorderSide(color: Cx.accentStrong, width: 1.4)),
);

/// Ô tìm (mẫu `.search`: kính lúp xám, viền `neutral-200` bo 8, nền trắng).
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
    decoration: cxInput(
      hint: hint,
      prefix: Padding(padding: const EdgeInsets.only(left: 10, right: 6), child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalSearch, LucideIcons.search, size: 17, color: Cx.n500)),
    ).copyWith(prefixIconConstraints: const BoxConstraints(minWidth: 0, minHeight: 0), contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11)),
    onChanged: onChanged,
  );
}

/// Hai lựa chọn (mẫu `.seg`: "Công việc | Cá nhân"): nền `neutral-100` bo 10, mục đang chọn nền trắng có bóng, chữ tối.
class CxSegmented extends StatelessWidget {
  const CxSegmented({super.key, required this.labels, required this.index, required this.onChanged, this.badges = const [], this.icons = const [], this.slots = const []});

  /// Vị trí icon web gán được cho từng ô (`MobileIconSlots`), cùng thứ tự [icons].
  final List<String?> slots;
  final List<String> labels;

  /// Biểu tượng trước nhãn (mẫu: cặp công văn / hai người).
  final List<IconData> icons;
  final int index;
  final ValueChanged<int> onChanged;
  final List<int> badges;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(color: Cx.n100, borderRadius: BorderRadius.circular(10)),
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
                  constraints: const BoxConstraints(minHeight: 38),
                  alignment: Alignment.center,
                  decoration: i == index ? BoxDecoration(color: Cx.surface, borderRadius: BorderRadius.circular(8), boxShadow: kCxSelectedShadow) : null,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (i < icons.length) ...[BrandSlotIcon.lucide(i < slots.length ? slots[i] : null, icons[i], size: 16, color: i == index ? Cx.text : Cx.textSub), const SizedBox(width: 6)],
                      Flexible(
                        child: Text(
                          labels[i],
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, color: i == index ? Cx.text : Cx.textSub, fontWeight: i == index ? FontWeight.w700 : FontWeight.w600),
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

/// Hàng chip lọc dạng viên (Chat: Tất cả | Nhóm | Kênh): cuộn ngang khi hẹp, chip đang chọn nền
/// `primary-100` chữ `primary-900` của công ty. Khoá test `<keyPrefix><i>`.
class CxChips extends StatelessWidget {
  const CxChips({super.key, required this.labels, required this.index, required this.onChanged, required this.keyPrefix, this.badges = const []});
  final List<String> labels;
  final int index;
  final ValueChanged<int> onChanged;
  final String keyPrefix;
  final List<int> badges;

  // Canh trái như Zalo (trong Column căn giữa, hàng chip hẹp hơn màn hình vẫn nằm sát trái).
  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    child: SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
    child: Row(
      children: [
        for (var i = 0; i < labels.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Semantics(
            selected: i == index,
            button: true,
            child: Material(
              color: i == index ? Cx.tileBg : Cx.n100,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: Key('$keyPrefix$i'),
                borderRadius: BorderRadius.circular(16),
                onTap: () => onChanged(i),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 34, minWidth: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        labels[i],
                        maxLines: 1,
                        style: TextStyle(fontSize: 13.5, color: i == index ? Cx.tileInk : Cx.textSub, fontWeight: i == index ? FontWeight.w700 : FontWeight.w600),
                      ),
                      if (i < badges.length && badges[i] > 0) ...[const SizedBox(width: 6), CxBadge(badges[i])],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    ),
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
