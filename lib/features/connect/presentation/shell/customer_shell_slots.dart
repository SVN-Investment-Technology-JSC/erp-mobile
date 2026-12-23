import 'package:flutter/material.dart';

import '../../domain/connect_models.dart';

/// Mục thêm vào menu "＋" của thanh "Tin nhắn ＋" (mẫu màn 3), do phần khác cắm (vd. M3 "Mời đồng nghiệp", M7 "Tạo nhóm / Mời bạn bè").
class CustomerNewMenuItem {
  const CustomerNewMenuItem({required this.id, required this.emoji, required this.label, required this.onSelected});

  /// Khoá ổn định (test: `Key('cxNewMenu_<id>')`).
  final String id;
  final String emoji;
  final String label;

  /// [session]: doanh nghiệp đang mở (null khi đang ở danh sách doanh nghiệp / vùng Cá nhân).
  final Future<void> Function(BuildContext context, CustomerSession? session) onSelected;
}

/// Bối cảnh cho các ô cắm: doanh nghiệp đang mở (null = chưa chọn doanh nghiệp nào / tài khoản nhiều doanh nghiệp đang ở danh sách),
/// chuỗi tìm kiếm ở ô "Tìm kiếm hội thoại, đơn hàng..." và cách mở một hội thoại của doanh nghiệp.
class CustomerSlotContext {
  const CustomerSlotContext({required this.session, required this.query, required this.openConversation});
  final CustomerSession? session;
  final String query;
  final Future<void> Function(String tenantCode, String conversationId) openConversation;
}

typedef CustomerSlotBuilder = Widget Function(BuildContext context, CustomerSlotContext slot);

/// Ô CẮM của vỏ khách (M1 dựng vỏ; phần khác dựng nội dung). Gán MỘT lần lúc khởi động (`CustomerShellSlots.instance = …`); null =
/// trang giữ chỗ có lời giải thích (như web khi chưa có phần đó).
///
/// TODO(integrator): M7 → [personalSpace] + [friendsSection] (+ mục menu ＋); M4 → [ordersTab]; M3 → [colleaguesSection] (+ mục menu ＋);
/// M0 → [claimAccount].
class CustomerShellSlots {
  const CustomerShellSlots({this.personalSpace, this.ordersTab, this.colleaguesSection, this.friendsSection, this.extraNewMenuItems = const [], this.claimAccount});

  /// Tab Chat › "Cá nhân" (M7: bạn bè, nhóm, sự kiện, gọi, nhật ký — tách biệt dữ liệu công ty). Nhận cả bộ lọc tìm kiếm.
  final CustomerSlotBuilder? personalSpace;

  /// Tab "📦 Đơn hàng" (M4: đơn hàng, hoá đơn, tiến độ với doanh nghiệp đang mở).
  final CustomerSlotBuilder? ordersTab;

  /// Tab "👥 Danh bạ" › "Đồng nghiệp" (M3: người cùng công ty khách trong doanh nghiệp đang mở).
  final CustomerSlotBuilder? colleaguesSection;

  /// Tab "👥 Danh bạ" › "Bạn bè" (M7).
  final CustomerSlotBuilder? friendsSection;

  /// Thêm vào menu "＋" sau mục có sẵn "Nhắn nhân viên…".
  final List<CustomerNewMenuItem> extraNewMenuItems;

  /// Cài đặt › "🆕 Tạo tài khoản" của khách vãng lai (M0: `account/claim`). Null = ẩn dòng đó.
  final Future<void> Function(BuildContext context, CustomerSession session)? claimAccount;

  static CustomerShellSlots instance = const CustomerShellSlots();
}
