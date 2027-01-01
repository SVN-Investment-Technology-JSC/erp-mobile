import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../call/domain/call_models.dart' show CallMedia;
import '../../personal/data/personal_space_controller.dart';
import '../../personal/domain/personal_models.dart';
import '../../personal/presentation/personal_contacts.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import 'customer_calls_tab.dart';
import 'customer_chat_tab.dart' show CustomerEmptyState;

/// Tab Danh bạ của khách kiểu Zalo: thanh đầu = ô "Tìm kiếm" + nhật ký cuộc gọi + thêm người; danh sách người đã kết nối và người trong danh bạ
/// máy đang dùng ERP Connect (đồng bộ danh bạ), theo chữ cái; mỗi dòng ảnh tròn + tên + nút gọi thoại / video. Không ghi công ty, không mục
/// nhân viên / đồng nghiệp.
class CustomerContactsTab extends StatefulWidget {
  const CustomerContactsTab({super.key, required this.personal, required this.onOpenChat, this.onCall, this.aliasOf});

  /// Vùng Cá nhân (null: chưa có tài khoản / chưa gắn).
  final PersonalSpaceController? personal;
  final Future<void> Function(String conversationId, PersonalFriend? friend) onOpenChat;

  /// Gọi thoại / video từ dòng người đó (chỉ hiện nút khi vùng Cá nhân bật gọi).
  final Future<void> Function(String conversationId, String name, CallMedia media)? onCall;
  final String? Function(PersonalFriend friend)? aliasOf;

  @override
  State<CustomerContactsTab> createState() => _CustomerContactsTabState();
}

class _CustomerContactsTabState extends State<CustomerContactsTab> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openCalls() {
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
    final c = widget.personal;
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: CxTopBar(
        key: const Key('cxContactsBar'),
        title: 'connect.shell.contacts'.tr(),
        showBack: false,
        titleWidget: CxSearchField(key: const Key('contactsSearch'), controller: _search, hint: 'Tìm kiếm', onChanged: (v) => setState(() => _query = v)),
        actions: [
          IconButton(
            key: const Key('cxCallLog'),
            tooltip: 'connect.shell.calls'.tr(),
            onPressed: _openCalls,
            icon: const Icon(LucideIcons.history, size: 21, color: Cx.n600),
          ),
          if (c != null)
            IconButton(
              key: const Key('contactsAdd'),
              tooltip: 'Thêm bạn',
              onPressed: () => PersonalContactsView.add(context, c, onOpenChat: widget.onOpenChat),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalPersonalAddFriend, LucideIcons.userPlus, size: 21, color: Cx.n600),
            ),
        ],
      ),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: c == null
            ? const CustomerEmptyState(key: Key('cxContactsUnavailable'), icon: LucideIcons.bookUser, text: 'Chưa mở được danh bạ')
            : ListenableBuilder(
                listenable: c,
                builder: (context, _) => PersonalContactsView(
                  key: const Key('cxContacts'),
                  controller: c,
                  query: _query,
                  onOpenChat: widget.onOpenChat,
                  onCall: c.callsEnabled ? widget.onCall : null,
                  aliasOf: widget.aliasOf,
                ),
              ),
      ),
    );
  }
}
