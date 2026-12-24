import 'package:flutter/widgets.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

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

/// Tiền tố "icon + khoảng trắng" để chèn vào `Text.rich`/`TextSpan`: trả danh sách span rỗng
/// khi [name] không phải tên icon đã biết, nên nơi gọi chỉ còn chữ. [size]/[color] theo kiểu chữ.
List<InlineSpan> connectIconPrefixSpans(String? name, {double size = 15, Color? color}) {
  final icon = connectIconByName(name);
  if (icon == null) return const [];
  return [
    WidgetSpan(alignment: PlaceholderAlignment.middle, child: Icon(icon, size: size, color: color)),
    const TextSpan(text: ' '),
  ];
}
