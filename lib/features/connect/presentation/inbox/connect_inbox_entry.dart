import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/services/chat_list_tab_memory.dart';
import '../../../chat/presentation/screens/communication_hub_screen.dart';
import '../../data/connect_inbox_access.dart';
import '../chat_list/connect_customer_tools.dart';
import 'connect_inbox_view.dart';
import 'connect_staff_thread.dart';

/// Mở đúng hội thoại với khách (bấm thông báo đẩy `connect.*` của nhân viên, liên kết `/customers?conversation=`): danh sách chat chuyển
/// sang tab Khách hàng rồi mở thẳng khung chat (máy chủ kiểm phạm vi; không mở được thì báo ngắn). Không còn màn Khách hàng riêng.
void openConnectInboxConversation(BuildContext context, String conversationId) {
  AuthProvider? auth;
  try {
    auth = context.read<AuthProvider>();
  } catch (_) {
    auth = null;
  }
  // Danh sách chat chuyển sang tab "Khách hàng" (đang mở thì đổi ngay, chưa mở thì lần mở tới vào đúng tab đó).
  if (auth == null || ConnectInboxAccess.canChat(auth)) unawaited(ChatListTabMemory.select(ChatListTab.customers));
  openConnectStaffThreadById(context, conversationId);
}

/// Liên kết cũ `/customers?view=` (thông báo, tìm nhanh): mở khung Tin nhắn ở tab Khách hàng (danh sách có bộ lọc), rồi mở đúng công cụ
/// ([ConnectStaffView.customers] danh bạ, `invite` mời khách, `settings`, `promotions`, `links`) đè lên; quay lại là về danh sách khách.
void openConnectCustomersList(BuildContext context, {ConnectStaffView view = ConnectStaffView.inbox}) {
  unawaited(ChatListTabMemory.select(ChatListTab.customers));
  unawaited(Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CommunicationHubScreen())));
  if (view != ConnectStaffView.inbox) unawaited(ConnectCustomerTools.openView(context, view));
}
