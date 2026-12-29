import 'package:flutter/widgets.dart';

/// Nguồn cuộc gọi của một vùng giao diện (vd. khung chat phía khách qua cầu nối tài khoản ERP): thẻ cuộc gọi ("Gọi lại"), thẻ cuộc họp ("Tham
/// gia") trong vùng này gọi / vào phòng qua nguồn [sourceId] của doanh nghiệp [tenantCode] thay vì nguồn mặc định của phiên.
class CallSourceScope extends InheritedWidget {
  const CallSourceScope({super.key, required this.sourceId, required this.tenantCode, required super.child});

  final String sourceId;
  final String tenantCode;

  static CallSourceScope? maybeOf(BuildContext context) => context.dependOnInheritedWidgetOfExactType<CallSourceScope>();

  @override
  bool updateShouldNotify(CallSourceScope oldWidget) => oldWidget.sourceId != sourceId || oldWidget.tenantCode != tenantCode;
}
