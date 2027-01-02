import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/utils/search_highlight.dart' show containsFolded;
import '../../domain/connect_message_actions.dart';
import '../../domain/connect_models.dart';
import '../../../chat/presentation/widgets/components/chat_conversation_actions.dart' show SwipeableConversationRow, ConversationMenuAction;
import '../chat/connect_conversation_menu.dart';
import '../chat/connect_group_avatar.dart';
import '../chat/connect_message_search.dart';
import '../connect_list_tile.dart';
import '../connect_style.dart';
import '../customer/cx_theme.dart';
import '../auth/connect_claim.dart';
import 'connect_notify_prompt.dart';
import 'customer_inbox_controller.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';

/// Một doanh nghiệp của khách (Cài đặt › Doanh nghiệp, chọn doanh nghiệp cho các mục ✎ của doanh nghiệp).
/// Gộp từ ví phiên trên máy (số chưa đọc / tin cuối lấy trực tiếp từ danh sách hội thoại) và `account/companies`.
class CustomerCompanyRow {
  const CustomerCompanyRow({
    required this.tenantCode,
    required this.name,
    this.logoUrl,
    this.unread = 0,
    this.preview = '',
    this.at,
    this.inWallet = true,
    this.accent,
  });
  final String tenantCode;
  final String name;
  final String? logoUrl;
  final int unread;
  final String preview;
  final DateTime? at;

  /// Máy đã có thẻ doanh nghiệp (false: phải đổi thẻ tài khoản lấy thẻ doanh nghiệp khi mở).
  final bool inWallet;

  /// Màu nhấn của doanh nghiệp (ô logo theo màu riêng từng công ty); null = mặc định ERP.
  final Color? accent;
}

/// Màu màn kết quả tìm phía khách: theo màu doanh nghiệp đang mở (chữ khớp nền `primary-100`).
const ChatSearchLook kCxSearchLook = ChatSearchLook(
  surface: Cx.surface,
  ink: Cx.text,
  body: Cx.textSub,
  muted: Cx.muted,
  faint: Cx.n400,
  tile: Cx.n100,
  tileIcon: Cx.n600,
  divider: Cx.border,
  accent: Cx.accentStrong,
  link: Cx.tileInk,
  highlight: TextStyle(fontWeight: FontWeight.w800, color: Cx.text, backgroundColor: Cx.tileBg),
);

/// Tên hiện ở danh sách: tên gợi nhớ (1-1, chat người quen) → TÊN NGƯỜI máy chủ đặt sẵn → tên nhóm. Không còn "Kênh chính" mang tên doanh nghiệp.
String customerChannelName(CustomerThread t) => t.title;

/// Nhãn sau tên: "Nhóm của tôi" (nhóm khách làm trưởng nhóm). Không còn nhãn "Kênh chính".
enum CustomerChannelTag { mine }

CustomerChannelTag? customerChannelTag(ConnectConversation c) {
  if (c.isGroup && c.myRole == ConnectRole.owner) return CustomerChannelTag.mine;
  return null;
}

/// Nhân viên khách đã trao đổi ở các hội thoại (khách không xem được danh bạ nhân viên): mỗi người một dòng, 1-1 trước nhóm, mới trước.
List<({ConnectParticipant person, CustomerThread thread})> customerKnownStaff(Iterable<CustomerThread> threads) {
  DateTime at(CustomerThread t) => t.conversation.lastMessageAt ?? t.conversation.lastMessage?.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0);
  final ordered = threads.toList()
    ..sort((a, b) {
      if (a.conversation.isGroup != b.conversation.isGroup) return a.conversation.isGroup ? 1 : -1;
      return at(b).compareTo(at(a));
    });
  final seen = <String>{};
  final out = <({ConnectParticipant person, CustomerThread thread})>[];
  for (final t in ordered) {
    for (final p in t.conversation.participants) {
      if (!p.isStaff || !seen.add(p.id)) continue;
      out.add((person: p, thread: t));
    }
  }
  out.sort((a, b) => a.person.displayName.toLowerCase().compareTo(b.person.displayName.toLowerCase()));
  return out;
}

/// Mục menu ✎ / ⋮ của tab Chat (cả biểu tượng Lucide và khoá test `cxNewMenu_<id>` / `cxMore_<id>`).
class CustomerChatMenuItem {
  const CustomerChatMenuItem({required this.id, required this.label, required this.icon, required this.onSelected, this.slot});
  final String id;
  final String label;
  final IconData icon;
  final String? slot;
  final FutureOr<void> Function() onSelected;
}

/// Nhãn chip lọc của tab Chat: Tất cả | Nhóm (nhóm cá nhân + nhóm của doanh nghiệp) | Kênh (hội thoại với doanh nghiệp trong ERP).
const List<String> kCustomerChatFilters = ['Tất cả', 'Nhóm', 'Kênh'];

/// Lọc danh sách chat theo chip: 0 = tất cả, 1 = nhóm, 2 = kênh doanh nghiệp.
List<CustomerThread> customerChatFilter(List<CustomerThread> list, int filter) => switch (filter) {
  1 => [for (final t in list) if (t.conversation.isGroup) t],
  2 => [for (final t in list) if (!t.isPersonal) t],
  _ => list,
};

/// Tab Chat của vỏ khách: MỘT danh sách gộp mọi doanh nghiệp trong ví + chat người quen / nhóm cá nhân (vùng Cá nhân), ghim trước rồi mới
/// nhất; chip Tất cả | Nhóm | Kênh; ô tìm lọc cả hai. Lịch, sự kiện nằm trong màn thông tin hội thoại (không giữa danh sách). Không còn "Công việc | Cá nhân", không bước chọn doanh nghiệp. Dòng kiểu Zalo ([ConnectThreadTile]): ảnh tròn, tên
/// NGƯỜI (hoặc tên gợi nhớ), tin cuối một dòng, giờ bên phải, số chưa đọc, ghim / tắt thông báo.
class CustomerChatTab extends StatefulWidget {
  const CustomerChatTab({
    super.key,
    required this.inbox,
    required this.companies,
    required this.onOpenThread,
    required this.onAddBusiness,
    required this.onSearchOpen,
    this.newMenu = const [],
    this.searchSources = const [],
    this.topBanner,
  });

  /// Dải nhắc trên danh sách (sinh nhật bạn bè hôm nay).
  final Widget? topBanner;

  final CustomerInboxController inbox;

  /// Doanh nghiệp của khách (hiện ở kết quả tìm).
  final List<CustomerCompanyRow> companies;
  final Future<void> Function(CustomerThread t) onOpenThread;
  final VoidCallback onAddBusiness;

  /// Bấm tin / tệp ở kết quả tìm: mở đúng hội thoại của nguồn đó tại tin đó.
  final void Function(ConnectSearchSource source, String conversationId, String messageId) onSearchOpen;

  /// Menu "+": Thêm bạn, Tạo nhóm, Tin nhắn đã lưu, mục của doanh nghiệp. Nút quét QR ([onAddBusiness]) đứng riêng.
  final List<CustomerChatMenuItem> newMenu;

  /// Nguồn tìm tin / tệp (mọi doanh nghiệp trong ví + vùng Cá nhân).
  final List<ConnectSearchSource> searchSources;

  @override
  State<CustomerChatTab> createState() => _CustomerChatTabState();
}

class _CustomerChatTabState extends State<CustomerChatTab> {
  final _searchCtl = TextEditingController();
  String _query = '';

  /// Dòng đang vuốt trái lộ nút "Xoá" (như danh sách chat nội bộ).
  String? _swipedKey;

  /// Chip lọc đang chọn ([kCustomerChatFilters]).
  int _filter = 0;

  CustomerInboxController get _c => widget.inbox;

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  void _search(String q) {
    setState(() => _query = q.trim());
    _c.search(q);
  }

  /// Hội thoại để thao tác (xoá, menu): 1-1 mang tên đang hiện.
  ConnectConversation _convOf(CustomerThread t) => t.conversation.isGroup ? t.conversation : t.conversation.copyWith(title: customerChannelName(t));

  /// Vuốt trái → "Xoá": hỏi lại rồi xoá hội thoại phía mình (cùng hộp thoại với mục "Xoá hội thoại" của menu).
  Future<void> _swipeDelete(CustomerThread t) async {
    setState(() => _swipedKey = null);
    if (await ConnectConversationActions(_c.repositoryOf(t)).run(context, _convOf(t), ConversationMenuAction.delete)) await _c.reload(silent: true);
  }

  /// Nhấn giữ: menu hội thoại (đọc/chưa đọc, ghim, tắt thông báo, tên gợi nhớ — cả chat người quen, ẩn, xoá).
  Future<void> _menu(CustomerThread t) async {
    if (_swipedKey != null) setState(() => _swipedKey = null);
    final changed = await showConnectConversationMenu<Never>(context, repository: _c.repositoryOf(t), conversation: _convOf(t), staffSide: false, personName: t.realName);
    if (changed) await _c.reload(silent: true);
  }

  Widget _menuButton({required Key key, required String tooltip, required Widget icon, required List<CustomerChatMenuItem> items, required String prefix}) {
    return PopupMenuButton<String>(
      key: key,
      tooltip: tooltip,
      icon: icon,
      onSelected: (v) {
        for (final i in items) {
          if (i.id == v) unawaited(Future.sync(i.onSelected));
        }
      },
      itemBuilder: (_) => [
        for (final i in items)
          PopupMenuItem(
            key: Key('$prefix${i.id}'),
            value: i.id,
            child: Row(
              children: [
                BrandSlotIcon.lucide(i.slot, i.icon, size: 18, color: Cx.n600),
                const SizedBox(width: 12),
                Flexible(child: Text(i.label, maxLines: 1, overflow: TextOverflow.ellipsis)),
              ],
            ),
          ),
      ],
    );
  }

  /// Ảnh của một dòng: nhóm có ảnh → ảnh nhóm; nhóm → ảnh chữ của nhóm; 1-1 / chat người quen → ảnh NGƯỜI.
  Widget _threadAvatar(CustomerThread t, {double size = 48}) {
    final conv = t.conversation;
    final name = customerChannelName(t);
    if (conv.isGroup && conv.avatarVersion != null) {
      return ConnectConversationAvatar(name: conv.title, conversationId: conv.id, group: true, avatarVersion: conv.avatarVersion, repository: _c.repositoryOf(t), size: size);
    }
    if (conv.isGroup) return ConnectConversationAvatar(name: conv.title, conversationId: conv.id, group: true, size: size);
    final person = t.staff;
    return CxAvatar(seed: conv.peerId ?? person?.id ?? name, name: t.realName, size: size);
  }

  /// Khớp ô tìm (tên như danh sách ghi, tên thật, tên nhóm; không phân biệt dấu) cho phần Liên hệ của màn kết quả.
  static bool _threadMatches(CustomerThread t, String q) => [customerChannelName(t), t.realName, t.conversation.title].any((n) => containsFolded(n, q));

  /// Gõ từ [kConnectSearchMinLength] ký tự: kết quả kiểu Zalo như chat nội bộ (Tất cả · Liên hệ · Tin nhắn · File) trên MỌI nguồn.
  Widget _searchView() {
    final q = _query;
    final threads = [
      for (final t in _c.items)
        if (_threadMatches(t, q)) t,
    ];
    return ConnectChatSearchView(
      key: const ValueKey('cxSearch'),
      query: q,
      look: kCxSearchLook,
      sources: widget.searchSources,
      contacts: [
        for (final t in threads)
          ChatSearchContact(
            key: Key('chatSearchThread_${t.key}'),
            leading: _threadAvatar(t, size: 40),
            title: customerChannelName(t),
            subtitle: t.conversation.isGroup && t.conversation.participants.isNotEmpty ? connectSearchMembers(t.conversation.participants.length) : null,
            onTap: () => unawaited(widget.onOpenThread(t)),
          ),
      ],
      known: (source, conversationId) {
        for (final t in _c.items) {
          if (t.tenantCode == source.key && t.conversation.id == conversationId) return (title: customerChannelName(t), avatar: _threadAvatar(t, size: 40));
        }
        return null;
      },
      onOpen: widget.onSearchOpen,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Thanh đầu kiểu Zalo: ô "Tìm kiếm" chiếm cả hàng, bên phải nút quét QR và "+" (Thêm bạn, Tạo nhóm, Tin nhắn đã lưu…).
    return Scaffold(
      backgroundColor: Cx.surface,
      appBar: CxTopBar(
        key: const Key('cxChatBar'),
        title: 'connect.shell.messages'.tr(),
        showBack: false,
        titleWidget: CxSearchField(key: const Key('convSearch'), controller: _searchCtl, hint: 'Tìm kiếm', onChanged: _search),
        actions: [
          IconButton(
            key: const Key('cxScan'),
            tooltip: 'Quét mã QR',
            onPressed: widget.onAddBusiness,
            icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalListQr, LucideIcons.scanLine, size: 21, color: Cx.n600),
          ),
          if (widget.newMenu.isNotEmpty)
            _menuButton(
              key: const Key('cxNewMenu'),
              tooltip: 'connect.shell.new'.tr(),
              icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalListNew, LucideIcons.plus, size: 23, color: Cx.n600),
              items: widget.newMenu,
              prefix: 'cxNewMenu_',
            ),
        ],
      ),
      body: ConnectMaxWidth(
        maxWidth: 760,
        child: Column(
          children: [
            const ConnectNotifyBanner(),
            // Khách vào nhanh kiểu cũ (doanh nghiệp chưa gắn tài khoản): máy chủ chặn chat → thay danh sách bằng màn "Đặt mật khẩu để tiếp tục".
            Expanded(child: ConnectClaimBanner(child: _body())),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_query.length >= kConnectSearchMinLength) return _searchView();
    final all = _c.items;
    final list = _c.visible;
    if (_c.loading && all.isEmpty) return const Center(child: CircularProgressIndicator(color: Cx.accentStrong));
    if (_c.failed && all.isEmpty) {
      return CustomerEmptyState(
        slot: MobileIconSlots.connectPortalCommonOffline,
        icon: LucideIcons.wifiOff,
        text: 'connect.chat.load_failed'.tr(),
        actions: [CxButton('connect.common.retry'.tr(), onPressed: () => _c.reload())],
      );
    }
    if (all.isEmpty) {
      final add = [
        for (final i in widget.newMenu)
          if (i.id == 'new-chat') i,
        CustomerChatMenuItem(id: 'scan', label: 'connect.workspaces.add'.tr(), icon: LucideIcons.building2, onSelected: widget.onAddBusiness),
      ];
      return RefreshIndicator(
        color: Cx.accentStrong,
        onRefresh: () => _c.reload(silent: true),
        child: CustomerEmptyState(
          key: const Key('cxChatEmpty'),
          slot: MobileIconSlots.connectPortalChatEmpty,
          icon: LucideIcons.messageCircle,
          text: 'Chưa có tin nhắn',
          actions: [
            for (final (i, item) in add.indexed)
              CxButton(item.label, key: Key('cxEmpty_${item.id}'), outline: i > 0, onPressed: () => unawaited(Future.sync(item.onSelected))),
          ],
        ),
      );
    }
    final shown = customerChatFilter(list, _filter);
    return Column(
      children: [
        ?widget.topBanner,
        CxChips(key: const Key('chatFilters'), keyPrefix: 'chatFilter_', labels: kCustomerChatFilters, index: _filter, onChanged: (i) => setState(() => _filter = i)),
        Expanded(
          child: RefreshIndicator(
            color: Cx.accentStrong,
            onRefresh: () => _c.reload(silent: true),
            child: shown.isEmpty
                ? ListView(
                    key: const Key('customerThreadsEmpty'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(32),
                        child: CxNote(list.isEmpty ? 'connect.shell.no_match'.tr(args: {'q': _query}) : 'Chưa có', center: true),
                      ),
                    ],
                  )
                : ListView.separated(
                    key: const Key('customerThreads'),
                    physics: const AlwaysScrollableScrollPhysics(),
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: shown.length,
                    separatorBuilder: (_, _) => const Divider(height: 1, indent: 76, color: Cx.border),
                    itemBuilder: (context, i) => _threadTile(shown[i]),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _threadTile(CustomerThread t) {
    final conv = t.conversation;
    final tag = customerChannelTag(conv);
    // Hội thoại của doanh nghiệp: nhãn nhỏ tên công ty (phân biệt với chat người quen); nhóm khách làm trưởng nhóm: "Nhóm của tôi".
    final company = t.isPersonal ? '' : t.session.tenantName.trim();
    final mine = tag == null ? null : CxTag('connect.shell.my_group'.tr(), blue: true);
    // Nhãn công ty co lại (cắt "…") khi hẹp / chữ to; tên người vẫn ưu tiên.
    final companyTag = company.isEmpty
        ? null
        : Flexible(child: ConstrainedBox(key: Key('threadCompany_${t.key}'), constraints: const BoxConstraints(maxWidth: 116), child: CxTag(company)));
    final Widget? titleTag = companyTag == null ? mine : Flexible(child: Row(mainAxisSize: MainAxisSize.min, children: [companyTag, if (mine != null) Flexible(child: mine)]));
    // 1-1 với doanh nghiệp: tin của nhân viên nào cũng ghi tên người gửi (nhiều nhân viên cùng trả lời); chat người quen là 1-1 thật.
    final preview = connectPreviewText(conv, selfId: t.session.accountId, alwaysSender: !conv.personalDirect && !t.isPersonal);
    // Như mọi danh sách chat: vuốt trái lộ "Xoá", nhấn giữ mở menu hội thoại.
    return SwipeableConversationRow(
      conversationId: t.key,
      isOpen: _swipedKey == t.key,
      onOpenChanged: () => setState(() => _swipedKey = t.key),
      onDeleteTap: () => unawaited(_swipeDelete(t)),
      onLongPress: () => unawaited(_menu(t)),
      bottomGap: 0,
      radius: 0,
      child: ConnectThreadTile(
        key: Key('thread_${t.key}'),
        avatar: _threadAvatar(t),
        title: customerChannelName(t),
        titleTag: titleTag,
        preview: preview,
        time: conv.lastMessageAt ?? conv.lastMessage?.createdAt ?? conv.createdAt,
        unread: conv.unreadCount,
        markedUnread: conv.markedUnread,
        pinned: conv.pinned,
        muted: conv.isMutedNow,
        onTap: () {
          if (_swipedKey != null) {
            setState(() => _swipedKey = null);
            return;
          }
          unawaited(widget.onOpenThread(t));
        },
      ),
    );
  }
}

/// Trạng thái trống gọn (biểu tượng Lucide, một dòng chữ, nút).
class CustomerEmptyState extends StatelessWidget {
  const CustomerEmptyState({super.key, required this.icon, required this.text, this.actions = const [], this.slot});
  final IconData icon;

  /// Vị trí icon của hình minh hoạ (quản trị gán icon web thay [icon]).
  final String? slot;
  final String text;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, c) => SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: c.maxHeight.isFinite ? c.maxHeight : 0),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  BrandSlotIcon.lucide(slot, icon, size: 40, color: Cx.n400),
                  const SizedBox(height: 12),
                  Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 15, color: Cx.textSub)),
                  for (final a in actions) ...[const SizedBox(height: 10), SizedBox(width: 240, child: a)],
                ],
              ),
            ),
          ),
        ),
      );
}

/// Chọn một doanh nghiệp trong ví cho mục ✎ của doanh nghiệp (nhiều doanh nghiệp mới hỏi).
Future<CustomerSession?> pickCustomerCompany(BuildContext context, List<CustomerSession> wallet, {Map<String, CustomerCompanyRow> rows = const {}}) async {
  if (wallet.isEmpty) return null;
  if (wallet.length == 1) return wallet.single;
  return showModalBottomSheet<CustomerSession>(
    context: context,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: Cx.surface,
    builder: (ctx) => cxThemed(
      ctx,
      SafeArea(
        child: ListView(
          key: const Key('cxPickCompany'),
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Chọn doanh nghiệp', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cx.text)),
            ),
            for (final s in wallet)
              ListTile(
                key: Key('cxPickCompany_${s.tenantCode}'),
                minTileHeight: 56,
                leading: CxBrandTile(name: s.tenantName, imageUrl: s.logoUrl ?? rows[s.tenantCode]?.logoUrl, size: 40, colors: CxPalette.tileFor(rows[s.tenantCode]?.accent)),
                title: Text(s.tenantName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, color: Cx.text)),
                onTap: () => Navigator.pop(ctx, s),
              ),
          ],
        ),
      ),
    ),
  );
}

/// Nguồn tìm tin / tệp của mọi doanh nghiệp trong ví (+ vùng Cá nhân nếu có).
List<ConnectSearchSource> customerSearchSources(List<({CustomerSession session, ConnectMessageActions actions})> sources) => [
      for (final x in sources) ConnectSearchSource(key: x.session.tenantCode, actions: x.actions, meId: x.session.accountId, label: x.session.tenantName),
    ];
