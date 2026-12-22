import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/services/chat_list_tab_memory.dart';
import '../../../chat/presentation/screens/communication_hub_screen.dart';
import '../../data/connect_inbox_access.dart';
import 'connect_inbox_view.dart';
import 'connect_staff_thread.dart';

/// Mở đúng hội thoại với khách (bấm thông báo đẩy `connect.*` của nhân viên): có tab "Khách hàng" (`connect.inbox.view`) thì mở tab đó;
/// người chỉ có quyền mời khách (không có tab) thì mở thẳng khung chat với khách của mình.
void openConnectInboxConversation(BuildContext context, String conversationId) {
  AuthProvider? auth;
  try {
    auth = context.read<AuthProvider>();
  } catch (_) {
    auth = null;
  }
  // Danh sách chat chuyển sang tab con "Khách hàng" (đang mở thì đổi ngay, chưa mở thì lần mở tới vào đúng tab đó).
  if (auth == null || ConnectInboxAccess.canChat(auth)) unawaited(ChatListTabMemory.select(ChatListTab.customers));
  // Mở thẳng cuộc trò chuyện như bấm từ tab con Khách hàng của danh sách chat, không vòng qua tab Khách hàng của hub.
  if (auth != null && ConnectInboxAccess.canChat(auth)) {
    openConnectStaffThreadById(context, conversationId);
    return;
  }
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
