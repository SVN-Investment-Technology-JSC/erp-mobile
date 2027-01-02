import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Ánh xạ TÊN icon dạng kebab mà máy chủ/web gửi (`ConnectErpCard.icon`, icon sự kiện nhóm,
/// icon loại nghiệp vụ, icon RSVP…) sang [IconData] của Lucide. Trước đây hợp đồng gửi emoji;
/// nay gửi tên để hai bên web/mobile vẽ cùng một bộ icon. Trả `null` khi không nhận ra tên
/// (gồm cả chuỗi rỗng) để nơi gọi tự bỏ qua icon và chỉ hiện chữ.
IconData? connectIconByName(String? name) {
  switch (name) {
    // Thẻ nghiệp vụ ERP + loại nghiệp vụ "Biến thành…".
    case 'package':
      return LucideIcons.package;
    case 'receipt':
      return LucideIcons.receipt;
    case 'file-text':
      return LucideIcons.fileText;
    case 'headphones':
      return LucideIcons.headphones;
    case 'bar-chart-3':
      return LucideIcons.chartColumn;
    case 'gift':
      return LucideIcons.gift;
    case 'wrench':
      return LucideIcons.wrench;
    case 'paperclip':
      return LucideIcons.paperclip;
    case 'check-circle':
      return LucideIcons.circleCheck;
    case 'folder':
      return LucideIcons.folder;
    // Sự kiện nhóm.
    case 'cake':
      return LucideIcons.cake;
    case 'handshake':
      return LucideIcons.handshake;
    case 'utensils':
      return LucideIcons.utensils;
    case 'plane':
      return LucideIcons.plane;
    case 'calendar':
      return LucideIcons.calendar;
    case 'party-popper':
      return LucideIcons.partyPopper;
    // RSVP.
    case 'thumbs-up':
      return LucideIcons.thumbsUp;
    case 'help-circle':
      return LucideIcons.circleHelp;
    case 'thumbs-down':
      return LucideIcons.thumbsDown;
    default:
      return null;
  }
}

/// Vị trí icon web gán được (`MobileIconSlots`, nhóm ERP Connect) của thẻ nghiệp vụ theo TÊN icon kebab (cùng tên với `ConnectErpCard.icon`
/// của web): package = đơn hàng, file-text = hợp đồng, receipt = đợt thanh toán, wrench = bảo hành, gift = khuyến mãi, bar-chart-3 = công
/// nợ, folder = dự án, check-circle = công việc, headphones = sự cố, paperclip = thẻ khác (mặc định khi máy chủ không gửi tên). Tên sự kiện
/// nhóm / RSVP không phải thẻ: xem [connectNamedSlot].
String? connectCardSlotByName(String? name) => switch (name) {
  'package' => MobileIconSlots.connectCardOrder,
  'file-text' => MobileIconSlots.connectCardContract,
  'receipt' => MobileIconSlots.connectCardPaymentTerm,
  'wrench' => MobileIconSlots.connectCardWarranty,
  'gift' => MobileIconSlots.connectCardPromotion,
  'bar-chart-3' => MobileIconSlots.connectCardReceivable,
  'folder' => MobileIconSlots.connectCardProject,
  'check-circle' => MobileIconSlots.connectCardTask,
  'headphones' => MobileIconSlots.connectCardIncident,
  'paperclip' => MobileIconSlots.connectCardOther,
  _ => null,
};

/// Vị trí icon của mọi tên icon Connect: thẻ nghiệp vụ ([connectCardSlotByName]), loại sự kiện nhóm (sinh nhật, gặp mặt, tiệc, du lịch,
/// khác) và lựa chọn RSVP (tham gia / có thể / không). null khi tên không có vị trí.
String? connectNamedSlot(String? name) =>
    connectCardSlotByName(name) ??
    switch (name) {
      'cake' => MobileIconSlots.connectGroupEventBirthday,
      'handshake' => MobileIconSlots.connectGroupEventMeetup,
      'utensils' => MobileIconSlots.connectGroupEventParty,
      'plane' => MobileIconSlots.connectGroupEventTravel,
      'calendar' => MobileIconSlots.connectGroupEventOther,
      'party-popper' => MobileIconSlots.connectGroupEventCelebrate,
      'thumbs-up' => MobileIconSlots.connectGroupRsvpYes,
      'help-circle' => MobileIconSlots.connectGroupRsvpMaybe,
      'thumbs-down' => MobileIconSlots.connectGroupRsvpNo,
      _ => null,
    };

/// Icon theo TÊN (tên có vị trí icon web thì đổi theo icon web đã gán); null khi không nhận ra tên.
Widget? connectNamedIcon(String? name, {double size = 16, Color? color, Key? key}) {
  final icon = connectIconByName(name);
  if (icon == null) return null;
  return BrandSlotIcon.lucide(connectNamedSlot(name), icon, key: key, size: size, color: color);
}

/// Tiền tố "icon + khoảng trắng" để chèn vào `Text.rich`/`TextSpan`: trả danh sách span rỗng
/// khi [name] không phải tên icon đã biết, nên nơi gọi chỉ còn chữ. [size]/[color] theo kiểu chữ.
List<InlineSpan> connectIconPrefixSpans(String? name, {double size = 15, Color? color}) {
  final icon = connectIconByName(name);
  if (icon == null) return const [];
  return [
    WidgetSpan(alignment: PlaceholderAlignment.middle, child: BrandSlotIcon.lucide(connectNamedSlot(name), icon, size: size, color: color)),
    const TextSpan(text: ' '),
  ];
}
