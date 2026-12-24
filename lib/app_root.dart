import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'features/auth/presentation/providers/auth_provider.dart';
import 'features/auth/presentation/screens/login_screen.dart';
import 'features/connect/presentation/auth/connect_account_unlock_screen.dart';
import 'features/connect/presentation/shell/customer_shell.dart';
import 'features/home/presentation/screens/home_screen.dart';

/// Màn gốc theo loại phiên. Phiên KHÁCH luôn vào `CustomerShell` và KHÔNG BAO GIỜ dựng `HomeScreen` ERP. Tài khoản khách bật Face ID / vân
/// tay mà chưa mở khoá trong lần chạy này: màn mở khoá trước.
/// Chưa đăng nhập: MỘT màn đăng nhập chung cho nhân viên (email) và khách (số điện thoại). Link mời / QR thiết bị đang chờ được
/// màn đăng nhập mở thẳng màn mời / màn ghép máy (xem `ConnectPendingLinkOpener`).
Widget rootScreenFor(AuthProvider auth) {
  if (auth.customerAccountLocked) return const ConnectAccountUnlockScreen();
  if (auth.isCustomerSession) return const CustomerShell();
  if (auth.isLoggedIn) return const HomeScreen();
  return const LoginScreen();
}

/// Tuyến gốc đi theo phiên (như tuyến đầu của app): dùng khi phải dựng lại gốc sau khi đăng nhập từ một màn không nằm dưới gốc này.
Route<void> appRootRoute() => MaterialPageRoute<void>(
  builder: (_) => Consumer<AuthProvider>(builder: (_, auth, _) => rootScreenFor(auth)),
);
