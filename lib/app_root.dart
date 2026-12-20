import 'package:flutter/widgets.dart';

import 'features/connect/domain/connect_links.dart';

import 'core/config/app_environment.dart';
import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/connect/presentation/auth/login_choice_screen.dart';
import 'features/connect/presentation/shell/customer_shell.dart';
import 'features/home/presentation/screens/home_screen.dart';

/// Màn gốc theo loại phiên. Phiên KHÁCH luôn vào `CustomerShell` và KHÔNG BAO GIỜ dựng `HomeScreen` ERP.
/// Chưa đăng nhập: nếu kênh khách bật thì chọn lối (Nhân viên / Khách hàng), không thì màn đăng nhập nhân viên như cũ.
Widget rootScreenFor(AuthProvider auth) {
  if (auth.isCustomerSession) return const CustomerShell();
  if (auth.isLoggedIn) return const HomeScreen();
  if (AppEnvironment.connectEnabled) return const LoginChoiceScreen();
  return const _StaffLoginOrInvite();
}

/// Bản phát hành ẩn lối "Khách hàng" ở màn đăng nhập, nhưng khách bấm link mời / QR mà máy đã có app thì app phải mở đúng
/// lối khách (Bắt đầu → chat), không bắt nhập tài khoản nhân viên. Có link kênh khách đang chờ thì dùng màn chọn lối (màn này
/// nhận link và mở ngay màn mời), không thì màn đăng nhập nhân viên như cũ.
class _StaffLoginOrInvite extends StatelessWidget {
  const _StaffLoginOrInvite();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<ConnectLink?>(
    valueListenable: ConnectLinkInbox.pending,
    builder: (_, link, _) => loggedOutScreenFor(link),
  );
}

/// Màn khi chưa đăng nhập ở bản ẩn lối khách: có link kênh khách đang chờ thì màn chọn lối (mở ngay màn mời), không thì đăng nhập nhân viên.
Widget loggedOutScreenFor(ConnectLink? pending) =>
    pending != null && AppEnvironment.connectStaffEnabled ? const LoginChoiceScreen() : const LoginScreen();
