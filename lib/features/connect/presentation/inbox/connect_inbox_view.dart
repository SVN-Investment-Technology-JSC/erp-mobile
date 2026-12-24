import 'package:flutter/material.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../domain/connect_models.dart';

/// Nhãn / màu trạng thái hội thoại khách và các nhóm xem của danh sách khách. Màn Khách hàng riêng (hộp thư) đã bỏ: danh sách khách
/// có bộ lọc nằm ở tab Khách hàng của khung Tin nhắn (`ConnectCustomerScopeBar`), công cụ (danh bạ, cài đặt…) ở nút "⋯" cạnh Mời khách.

String connectStatusLabel(ConnectInboxStatus s) => switch (s) {
  ConnectInboxStatus.open => 'connect.inbox.status.open'.tr(),
  ConnectInboxStatus.pending => 'connect.inbox.status.pending'.tr(),
  ConnectInboxStatus.resolved => 'connect.inbox.status.resolved'.tr(),
};

Color connectStatusColor(ConnectInboxStatus s) => switch (s) {
  ConnectInboxStatus.open => WebPalette.info500,
  ConnectInboxStatus.pending => WebPalette.warning600Xd97706,
  ConnectInboxStatus.resolved => WebPalette.success500,
};

/// Điểm vào cũ `/customers?view=` (liên kết, thông báo): danh sách khách (mặc định), danh bạ khách, mời khách, cài đặt, khuyến mãi,
/// Hub "Liên kết từ chat". Nay mở khung Tin nhắn ở tab Khách hàng rồi mở đúng công cụ (`openConnectCustomersView`).
enum ConnectStaffView { inbox, customers, invite, settings, promotions, links }

/// Bộ lọc của danh sách khách: Của tôi / Chờ nhận / Tất cả / Đã xong.
enum ConnectInboxScope { mine, waiting, all, done }
