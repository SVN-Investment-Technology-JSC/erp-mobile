import 'package:flutter/material.dart';

import '../../../chat/presentation/screens/communication_hub_screen.dart';
import 'connect_inbox_view.dart';

/// Mở tab "Khách hàng" của màn Tin nhắn đúng hội thoại (bấm thông báo đẩy `connect.inbox.*` của nhân viên).
void openConnectInboxConversation(BuildContext context, String conversationId) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => CommunicationHubScreen(initialIndex: CommunicationHubScreen.customersTabIndex, initialConnectConversationId: conversationId)),
  );
}

/// Mở khu Khách hàng của nhân viên (mục Khách hàng ở màn hình chính/menu/tìm nhanh) ở màn [view].
void openConnectStaffArea(BuildContext context, {ConnectStaffView view = ConnectStaffView.inbox}) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => CommunicationHubScreen(initialIndex: CommunicationHubScreen.customersTabIndex, initialConnectView: view)),
  );
}
