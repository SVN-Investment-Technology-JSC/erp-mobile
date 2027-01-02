import '../../personal/presentation/personal_birthdays.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/utils/search_highlight.dart' show containsFolded;
import '../../../call/domain/call_models.dart' show CallMedia;
import '../../personal/data/personal_space_controller.dart';
import '../../personal/domain/personal_models.dart';
import '../../personal/presentation/personal_contacts.dart';
import '../chat/connect_group_avatar.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import 'customer_chat_tab.dart' show CustomerEmptyState;
import 'customer_inbox_controller.dart';

/// Ba phần của Danh bạ: Bạn bè | Nhóm | Danh bạ máy.
const List<String> kCustomerContactSegments = ['Bạn bè', 'Nhóm', 'Danh bạ máy'];

/// Tab Danh bạ của khách kiểu Zalo (02/01/2027): thanh đầu = ô "Tìm kiếm" + thêm bạn; ba phần
/// - Bạn bè: người đã kết nối (Nhắn tin / Gọi / Video, menu Đặt tên gợi nhớ, Xoá kết nối, Chặn), lời mời, đã chặn;
/// - Nhóm: nhóm cá nhân (mở, Tạo nhóm);
/// - Danh bạ máy: số trong máy (xin quyền, đồng bộ `contacts/match`): đang dùng ERP Connect → Nhắn tin, chưa → Mời (link một lần).
/// Không ghi công ty, không mục nhân viên / đồng nghiệp. Nhật ký cuộc gọi ở Thêm › Cuộc gọi.
class CustomerContactsTab extends StatefulWidget {
  const CustomerContactsTab({
    super.key,
    required this.personal,
    required this.onOpenChat,
    this.onCall,
    this.aliasOf,
    this.onAlias,
    this.groups = const [],
    this.onOpenGroup,
    this.onCreateGroup,
    this.onViewDiary,
  });

  /// "Trang cá nhân" của một người bạn (tab Nhật ký bật).
  final void Function(PersonalFriend friend)? onViewDiary;

  /// Vùng Cá nhân (null: chưa có tài khoản / chưa gắn).
  final PersonalSpaceController? personal;
  final Future<void> Function(String conversationId, PersonalFriend? friend) onOpenChat;

  /// Gọi thoại / video từ dòng người đó (chỉ hiện nút khi vùng Cá nhân bật gọi).
  final Future<void> Function(String conversationId, String name, CallMedia media)? onCall;
  final String? Function(PersonalFriend friend)? aliasOf;

  /// "Đặt tên gợi nhớ" cho một người bạn.
  final Future<void> Function(PersonalFriend friend)? onAlias;

  /// Nhóm cá nhân (từ danh sách chat gộp).
  final List<CustomerThread> groups;
  final Future<void> Function(CustomerThread thread)? onOpenGroup;
  final Future<void> Function()? onCreateGroup;

  @override
  State<CustomerContactsTab> createState() => _CustomerContactsTabState();
}

class _CustomerContactsTabState extends State<CustomerContactsTab> {
  final _search = TextEditingController();
  String _query = '';
  int _segment = 0;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Widget _groups() {
    final q = _query.trim();
    final list = [
      for (final g in widget.groups)
        if (q.isEmpty || containsFolded(g.title, q)) g,
    ];
    final create = widget.onCreateGroup;
    return ListView(
      key: const Key('contactsGroups'),
      physics: const AlwaysScrollableScrollPhysics(),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        if (create != null)
          Material(
            color: Cx.surface,
            child: InkWell(
              key: const Key('contactsCreateGroup'),
              onTap: () => unawaited(create()),
              child: Container(
                constraints: const BoxConstraints(minHeight: 56),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: const BoxDecoration(color: Cx.tileBg, shape: BoxShape.circle),
                      alignment: Alignment.center,
                      child: BrandSlotIcon.lucide(MobileIconSlots.connectPortalAdd, LucideIcons.usersRound, size: 21, color: Cx.tileInk),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(child: Text('Tạo nhóm', style: TextStyle(fontWeight: FontWeight.w600, color: Cx.text, fontSize: 15))),
                  ],
                ),
              ),
            ),
          ),
        if (list.isEmpty)
          Padding(
            key: const Key('contactsGroupsEmpty'),
            padding: const EdgeInsets.fromLTRB(24, 28, 24, 12),
            child: Text(q.isEmpty ? 'Chưa có nhóm' : 'Không tìm thấy', textAlign: TextAlign.center, style: const TextStyle(color: Cx.muted)),
          )
        else
          for (final g in list)
            Material(
              color: Cx.surface,
              child: InkWell(
                key: Key('groupRow_${g.conversation.id}'),
                onTap: widget.onOpenGroup == null ? null : () => unawaited(widget.onOpenGroup!(g)),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 60),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  child: Row(
                    children: [
                      ConnectConversationAvatar(name: g.conversation.title, conversationId: g.conversation.id, group: true, size: 44),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(g.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: Cx.text, fontSize: 15)),
                            if (g.conversation.participants.isNotEmpty)
                              Text('${g.conversation.participants.length} thành viên', style: const TextStyle(color: Cx.muted, fontSize: 12.5)),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
      ],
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
          if (c != null)
            IconButton(
              key: const Key('contactsAdd'),
              tooltip: 'Thêm bạn',
              onPressed: () => PersonalContactsView.add(context, c, onOpenChat: widget.onOpenChat),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalListAddFriend, LucideIcons.userPlus, size: 21, color: Cx.n600),
            ),
        ],
      ),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: c == null
            ? const CustomerEmptyState(key: Key('cxContactsUnavailable'), slot: MobileIconSlots.connectPortalContactsEmpty, icon: LucideIcons.bookUser, text: 'Chưa mở được danh bạ')
            : ListenableBuilder(
                listenable: c,
                builder: (context, _) => Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                      child: CxSegmented(
                        key: const Key('contactsSegments'),
                        labels: kCustomerContactSegments,
                        index: _segment,
                        badges: [c.incomingCount, 0, 0],
                        onChanged: (i) => setState(() => _segment = i),
                      ),
                    ),
                    Expanded(
                      child: switch (_segment) {
                        1 => _groups(),
                        2 => PersonalContactsView(
                          key: const Key('cxPhoneBook'),
                          controller: c,
                          mode: PersonalContactsMode.phoneBook,
                          query: _query,
                          onOpenChat: widget.onOpenChat,
                        ),
                        _ => PersonalContactsView(
                          key: const Key('cxContacts'),
                          controller: c,
                          mode: PersonalContactsMode.friends,
                          query: _query,
                          onOpenChat: widget.onOpenChat,
                          onCall: c.callsEnabled ? widget.onCall : null,
                          aliasOf: widget.aliasOf,
                          onAlias: widget.onAlias,
                          onViewDiary: widget.onViewDiary,
                          // Như Zalo: dòng "Sinh nhật" đầu Bạn bè (hôm nay / sắp tới, Gửi lời chúc).
                          header: [if (!c.isBridge) PersonalBirthdayRow(controller: c)],
                        ),
                      },
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
