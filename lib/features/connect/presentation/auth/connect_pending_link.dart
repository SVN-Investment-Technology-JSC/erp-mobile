import 'package:flutter/material.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../domain/connect_links.dart';
import 'customer_entry_screen.dart';
import 'device_login_screen.dart';
import 'invite_start_screen.dart';

/// Màn CHƯA đăng nhập (màn đăng nhập chung, màn chọn lối cũ) nhận link kênh khách đang chờ trong [ConnectLinkInbox]: link mời mở
/// thẳng màn "Trò chuyện với (Doanh nghiệp)", QR thiết bị mở màn ghép máy, mã doanh nghiệp trơn mở màn quét/dán link.
mixin ConnectPendingLinkOpener<T extends StatefulWidget> on State<T> {
  bool _openingConnectLink = false;

  /// Tắt khi kênh khách bị tắt bằng cờ build.
  bool get opensConnectLinks => true;

  @override
  void initState() {
    super.initState();
    if (!opensConnectLinks) return;
    ConnectLinkInbox.pending.addListener(_consumeConnectLink);
    WidgetsBinding.instance.addPostFrameCallback((_) => _consumeConnectLink());
  }

  @override
  void dispose() {
    ConnectLinkInbox.pending.removeListener(_consumeConnectLink);
    super.dispose();
  }

  bool _waitingSession = false;

  void _consumeConnectLink() {
    if (!mounted || _openingConnectLink) return;
    final link = ConnectLinkInbox.pending.value;
    if (link == null) return;
    final auth = AuthProvider.instance;
    // Mở nguội bằng link khi app còn đang đọc phiên đã lưu: chờ biết là nhân viên hay chưa đăng nhập. Nhân viên thì link mời đi lối tài khoản
    // ERP (`ConnectPartnerLinkHost` nhận lại), không mở lối khách.
    if (auth != null && auth.restoringSession) {
      if (_waitingSession) return;
      _waitingSession = true;
      auth.ready.whenComplete(() {
        _waitingSession = false;
        if (mounted) _consumeConnectLink();
      });
      return;
    }
    if (auth != null && auth.isLoggedIn) return;
    final route = ModalRoute.of(context);
    if (route?.isCurrent != true) {
      // Màn khác đang phủ lên (màn quét, màn đăng nhập): link mời / QR thiết bị vẫn phải mở, đưa về màn này trước.
      if (!(link.isInvite || link.isDeviceLogin) || route == null) return;
      Navigator.of(context).popUntil((r) => r == route);
    }
    ConnectLinkInbox.take();
    _openingConnectLink = true;
    Navigator.of(context)
        .push<void>(MaterialPageRoute(
          builder: (_) => link.isInvite
              ? InviteStartScreen(tenantCode: link.tenantCode, inviteCode: link.inviteCode, via: link.via)
              : link.isDeviceLogin
              ? const DeviceLoginScreen()
              : const CustomerEntryScreen(),
        ))
        .whenComplete(() => _openingConnectLink = false);
  }
}
