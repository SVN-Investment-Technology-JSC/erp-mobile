import 'package:flutter/foundation.dart';

import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_links.dart';

/// Định tuyến link / push của kênh khách. Quy tắc:
/// - Phiên KHÁCH: chỉ nhận link của đúng doanh nghiệp đang đăng nhập và chỉ mở hội thoại trong vỏ khách; không bao giờ mở màn ERP.
/// - Chưa đăng nhập: link mời được giữ trong [ConnectLinkInbox] để màn chọn lối đăng nhập mở lối Khách hàng.
/// - Phiên NHÂN VIÊN: link mời của khách bị bỏ qua (phải đăng xuất mới vào lối khách).
class ConnectLinkRouter {
  ConnectLinkRouter._();

  /// Trả `true` nếu [raw] là link kênh khách (đã được xử lý hoặc cố ý bỏ qua), để DeepLinkService không xử lý tiếp như link ERP.
  static bool handleIncomingLink(String raw, {required AuthProvider? auth}) {
    final link = ConnectLink.tryParse(raw);
    if (link == null) return false;
    _route(link, auth);
    return true;
  }

  /// Dữ liệu push/thông báo của kênh khách. Trả `true` nếu thuộc kênh khách.
  static bool handlePushData(Map<String, dynamic> data, {required AuthProvider? auth}) {
    final link = ConnectLink.fromPushData(data);
    if (link == null) return false;
    _route(link, auth);
    return true;
  }

  static void _route(ConnectLink link, AuthProvider? auth) {
    final customer = auth?.customerSession;
    if (auth != null && auth.isCustomerSession && customer != null) {
      if (link.isInvite) return; // đã đăng nhập, link mời không còn tác dụng
      if (link.tenantCode.isNotEmpty && link.tenantCode != customer.tenantCode.toLowerCase()) {
        debugPrint('[Connect] bỏ qua link của doanh nghiệp khác');
        return;
      }
      if (link.conversationId != null) ConnectLinkInbox.pending.value = link;
      return;
    }
    if (auth != null && auth.isLoggedIn) return; // nhân viên: không vào lối khách
    // Chưa đăng nhập: chỉ link mời / mã doanh nghiệp có ích (link hội thoại cần đăng nhập, bỏ).
    if (link.isInvite || link.conversationId == null) ConnectLinkInbox.pending.value = link;
  }
}
