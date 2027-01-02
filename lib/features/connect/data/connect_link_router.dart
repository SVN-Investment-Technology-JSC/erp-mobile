import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_links.dart';
import '../domain/connect_partner.dart';

/// Định tuyến link / push của kênh khách. Quy tắc:
/// - Phiên KHÁCH: chỉ nhận link của đúng doanh nghiệp đang đăng nhập và chỉ mở hội thoại trong vỏ khách; không bao giờ mở màn ERP.
/// - Chưa đăng nhập: link mời được giữ trong [ConnectLinkInbox] để màn chọn lối đăng nhập mở lối Khách hàng.
/// - Phiên NHÂN VIÊN: link mời / QR của doanh nghiệp khác vào bằng CHÍNH tài khoản ERP (cầu nối `partner/*`, [ConnectPartnerLinkInbox]); push /
///   link hội thoại của doanh nghiệp mình là khách mở khung chat phía khách của doanh nghiệp đó. Không đăng xuất, không vào lối khách.
class ConnectLinkRouter {
  ConnectLinkRouter._();

  /// Trả `true` nếu [raw] là link kênh khách (đã được xử lý hoặc cố ý bỏ qua), để DeepLinkService không xử lý tiếp như link ERP.
  static bool handleIncomingLink(String raw, {required AuthProvider? auth}) {
    // Trang ERP nhận lời mời (nút "Vào bằng tài khoản ERP" ở cổng khách): chỉ dùng được bằng phiên nhân viên.
    final accept = parsePartnerAcceptLink(raw);
    if (accept != null) {
      // Phiên khách không có tài khoản ERP: bỏ. Chưa đăng nhập: giữ tới khi đăng nhập ERP xong.
      if (auth?.isCustomerSession != true) ConnectPartnerLinkInbox.deliver(ConnectPartnerTarget.invite(accept));
      return true;
    }
    final link = ConnectLink.tryParse(raw) ?? ConnectLink.tryParsePath(raw);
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

  /// Việc phía tài khoản ERP của [link] (link mời, hội thoại của doanh nghiệp khác); null = không dùng được bằng phiên nhân viên.
  static ConnectPartnerTarget? partnerTargetOf(ConnectLink link) {
    if (link.isInvite && link.tenantCode.isNotEmpty) {
      return ConnectPartnerTarget.invite(ConnectPartnerInvite(
        tenantCode: link.tenantCode,
        kind: link.isGroupLink ? 'nhom' : link.isShared ? 'chung' : 'moi',
        invitationCode: link.inviteCode!,
        via: link.via == 'qr' ? 'qr' : 'link',
      ));
    }
    final conv = link.conversationId;
    if (conv != null && conv.isNotEmpty && link.tenantCode.isNotEmpty) return ConnectPartnerTarget.open(tenantCode: link.tenantCode, conversationId: conv);
    return null;
  }

  static void _route(ConnectLink link, AuthProvider? auth) {
    if (auth != null && auth.isLoggedIn) {
      // Nhân viên: vào bằng tài khoản ERP (QR thiết bị / phòng họp của khách không dùng được bằng phiên nhân viên: bỏ).
      final target = partnerTargetOf(link);
      if (target != null) ConnectPartnerLinkInbox.deliver(target);
      return;
    }
    if (auth != null && auth.isCustomerSession) {
      // Đã có ví phiên: link mời (thêm doanh nghiệp / mở lại), link hội thoại (có thể của doanh nghiệp khác), link phòng họp
      // (`/<mã-dn>/hop/<id>`) và mã QR đăng nhập thiết bị mới giao cho vỏ khách xử lý.
      ConnectLinkInbox.pending.value = link;
      return;
    }
    // Chưa có phiên: link mời (vào chat ngay) hoặc QR đăng nhập thiết bị; link hội thoại / phòng họp cần phiên, bỏ.
    if (link.isMeeting || link.isSocialPost) return;
    if (link.isInvite || link.isDeviceLogin || link.conversationId == null) ConnectLinkInbox.pending.value = link;
  }
}
