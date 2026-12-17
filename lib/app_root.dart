import 'package:flutter/widgets.dart';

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
  return AppEnvironment.connectEnabled ? const LoginChoiceScreen() : const LoginScreen();
}
