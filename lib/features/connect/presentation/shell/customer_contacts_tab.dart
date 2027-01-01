import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../personal/data/personal_space_controller.dart';
import '../../personal/domain/personal_models.dart';
import '../../personal/presentation/personal_contacts.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import 'customer_calls_tab.dart';
import 'customer_chat_tab.dart' show CustomerEmptyState;

/// Tab Danh bạ của khách (docs/connect-chat-nhu-zalo.md mục 5): CHỈ người đã kết nối ở vùng Cá nhân — ô tìm (tên / tên gợi nhớ / số, bỏ dấu),
/// theo chữ cái, bấm là mở chat; "＋ Thêm" (nhập số / chọn danh bạ → Nhắn tin; không thấy → mời), "QR của tôi". Không ghi công ty, không mục
/// nhân viên / đồng nghiệp. Nhật ký cuộc gọi ở nút gọi trên thanh tiêu đề.
class CustomerContactsTab extends StatelessWidget {
  const CustomerContactsTab({super.key, required this.personal, required this.onOpenChat, this.aliasOf, this.onOpenConversation});

  /// Vùng Cá nhân (null: chưa có tài khoản / chưa gắn).
  final PersonalSpaceController? personal;
  final Future<void> Function(String conversationId, PersonalFriend friend) onOpenChat;
  final String? Function(PersonalFriend friend)? aliasOf;

  /// Mở hội thoại doanh nghiệp từ nhật ký cuộc gọi (để trống = không).
  final Future<void> Function(String tenantCode, String conversationId)? onOpenConversation;

  void _openCalls(BuildContext context) {
    Navigator.of(context).push(
      cxRoute<void>((ctx) => Scaffold(
        backgroundColor: Cx.surface,
        appBar: CxTopBar(title: 'connect.shell.calls'.tr()),
        body: const CustomerCallsTab(showHeader: false),
      )),
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = personal;
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: CxTopBar(
        key: const Key('cxContactsBar'),
        title: 'connect.shell.contacts'.tr(),
        showBack: false,
        actions: [
          IconButton(
            key: const Key('cxCallLog'),
            tooltip: 'connect.shell.calls'.tr(),
            onPressed: () => _openCalls(context),
            icon: const Icon(LucideIcons.phone, size: 21, color: Cx.n600),
          ),
        ],
      ),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: c == null
            ? const CustomerEmptyState(key: Key('cxContactsUnavailable'), icon: LucideIcons.bookUser, text: 'Chưa mở được danh bạ')
            : PersonalContactsView(key: const Key('cxContacts'), controller: c, onOpenChat: onOpenChat, aliasOf: aliasOf),
      ),
    );
  }
}
