import 'package:flutter/material.dart';

import '../../../chat/presentation/screens/communication_hub_screen.dart';

/// Mở tab "Khách hàng" của màn Tin nhắn đúng hội thoại (bấm thông báo đẩy `connect.inbox.*` của nhân viên).
void openConnectInboxConversation(BuildContext context, String conversationId) {
  Navigator.of(context).push<void>(
    MaterialPageRoute(builder: (_) => CommunicationHubScreen(initialIndex: CommunicationHubScreen.customersTabIndex, initialConnectConversationId: conversationId)),
  );
}
