import 'package:flutter/material.dart';

import '../../domain/connect_models.dart';

/// Mục CỦA DOANH NGHIỆP thêm vào menu ✎ của tab Chat, do phần khác cắm (vd. M3 "Tạo nhóm với doanh nghiệp", "Mời đồng nghiệp").
/// Chọn mục thì vỏ hỏi doanh nghiệp nào (khi ví có nhiều doanh nghiệp) rồi gọi [onSelected] với thẻ doanh nghiệp đó.
class CustomerNewMenuItem {
  const CustomerNewMenuItem({required this.id, required this.label, required this.onSelected, this.icon, this.slot, this.emoji = ''});

  /// Khoá ổn định (test: `Key('cxNewMenu_<id>')`).
  final String id;

  /// Biểu tượng Lucide của mục (null = biểu tượng chung).
  final IconData? icon;

  /// Vị trí icon của mục (quản trị gán icon web thay [icon]).
  final String? slot;

  /// Cũ (không còn hiện).
  final String emoji;
  final String label;

  /// [session]: doanh nghiệp đã chọn.
  final Future<void> Function(BuildContext context, CustomerSession? session) onSelected;
}

/// Ô CẮM của vỏ khách (M1 dựng vỏ; phần khác dựng nội dung). Gán MỘT lần lúc khởi động (`CustomerShellSlots.instance = …`).
/// Đợt 01/01/2027: bỏ tab Đơn hàng, vùng "Cá nhân" và mục Đồng nghiệp / Nhân viên ở Danh bạ (chat gộp một danh sách, Danh bạ là người quen).
class CustomerShellSlots {
  const CustomerShellSlots({this.extraNewMenuItems = const [], this.claimAccount});

  /// Mục của doanh nghiệp trong menu ✎ (sau "Nhắn nhân viên…").
  final List<CustomerNewMenuItem> extraNewMenuItems;

  /// Cài đặt › "Tạo tài khoản" của khách vãng lai (M0: `account/claim`). Null = ẩn dòng đó.
  final Future<void> Function(BuildContext context, CustomerSession session)? claimAccount;

  static CustomerShellSlots instance = const CustomerShellSlots();
}
