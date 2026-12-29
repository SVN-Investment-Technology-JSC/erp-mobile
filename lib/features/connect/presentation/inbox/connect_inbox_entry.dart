import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/data/services/chat_list_tab_memory.dart';
import '../../../chat/presentation/screens/communication_hub_screen.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_partner.dart';
import '../partner/connect_partner_thread.dart';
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
  // Mục phía khách ở doanh nghiệp khác (`p~<mã-dn>~<id>`, liên kết `#chat/khach/p~…` của trợ lý): mở khung phía khách của mục đó.
  final partner = parseConnectPartnerItemId(conversationId);
  if (partner != null) {
    unawaited(ChatListTabMemory.select(ChatListTab.customers));
    unawaited(_openPartnerItem(context, conversationId));
    return;
  }
  // Danh sách chat chuyển sang tab "Khách hàng" (đang mở thì đổi ngay, chưa mở thì lần mở tới vào đúng tab đó).
  if (auth == null || ConnectInboxAccess.canChat(auth)) unawaited(ChatListTabMemory.select(ChatListTab.customers));
  openConnectStaffThreadById(context, conversationId);
}

/// Tìm mục [itemId] trong các hội thoại mình là khách ở doanh nghiệp khác rồi mở; không thấy / lỗi thì mở danh sách Khách hàng.
Future<void> _openPartnerItem(BuildContext context, String itemId) async {
  ConnectPartnerConversation? found;
  try {
    final list = await (ConnectServices.instance..ensureReady()).partner.conversations();
    found = list.items.where((p) => p.itemId.toLowerCase() == itemId.toLowerCase()).firstOrNull;
  } catch (_) {
    found = null;
  }
  if (!context.mounted) return;
  if (found == null) {
    openConnectCustomersList(context);
    return;
  }
  await openConnectPartnerThread(context, found);
}

/// Liên kết cũ `/customers?view=` (thông báo, tìm nhanh): mở khung Chat ở tab Khách hàng (danh sách có bộ lọc), rồi mở đúng công cụ
/// ([ConnectStaffView.customers] danh bạ, `invite` mời khách, `settings`, `promotions`, `links`) đè lên; quay lại là về danh sách khách.
void openConnectCustomersList(BuildContext context, {ConnectStaffView view = ConnectStaffView.inbox}) {
  unawaited(ChatListTabMemory.select(ChatListTab.customers));
  unawaited(Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => const CommunicationHubScreen())));
  if (view != ConnectStaffView.inbox) unawaited(ConnectCustomerTools.openView(context, view));
}
