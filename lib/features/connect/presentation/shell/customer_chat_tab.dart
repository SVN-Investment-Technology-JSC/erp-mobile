import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../../shared/utils/search_highlight.dart' show containsFolded;
import '../../../auth/presentation/providers/auth_provider.dart';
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
import 'customer_shell.dart';
import 'customer_shell_slots.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';

/// Một dòng vùng "Công việc" khi tài khoản làm việc với ≥ 2 doanh nghiệp (sơ đồ: POSO "Hệ thống điện mặt trời mái nhà…", SAVINA "Thí nghiệm…").
/// Gộp từ ví phiên trên máy (số chưa đọc / tin cuối lấy trực tiếp từ danh sách hội thoại) và `account/companies` (doanh nghiệp đã nối với
/// tài khoản nhưng chưa mở trên máy này: số liệu của máy chủ).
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

/// Tên hiện ở danh sách kênh (mẫu màn 3): tên gợi nhớ (1-1) → "Kênh chính" mang tên DOANH NGHIỆP → tên nhóm / tên nhân viên.
String customerChannelName(CustomerThread t) {
  final c = t.conversation;
  if (!c.isGroup && c.hasAlias) return c.alias!.trim();
  if (!c.isGroup && c.isMainChannel) return t.session.tenantName;
  return t.title;
}

/// Nhãn sau tên (mẫu màn 3): "Kênh chính" (1-1 chính, xanh lá) / "Nhóm của tôi" (nhóm khách làm trưởng nhóm, xanh dương).
enum CustomerChannelTag { main, mine }

CustomerChannelTag? customerChannelTag(ConnectConversation c) {
  if (!c.isGroup && c.isMainChannel) return CustomerChannelTag.main;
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

/// Tab 💬 Chat của vỏ khách: thanh "Tin nhắn ＋", ô "Tìm kiếm hội thoại, đơn hàng...", "💼 Công việc | 👨‍👩‍👧 Cá nhân".
/// Công việc: ≥ 2 doanh nghiệp → mỗi dòng một doanh nghiệp (số chưa đọc đỏ); 1 doanh nghiệp (hoặc đã chọn) → danh sách kênh (màn 3).
class CustomerChatTab extends StatefulWidget {
  const CustomerChatTab({
    super.key,
    required this.inbox,
    required this.companies,
    required this.openTenant,
    required this.onOpenCompany,
    required this.onBackToCompanies,
    required this.onOpenThread,
    required this.onAddBusiness,
    required this.space,
    required this.onSpace,
    required this.openConversation,
    this.openingTenant,
  });

  final CustomerInboxController inbox;
  final List<CustomerCompanyRow> companies;

  /// Doanh nghiệp đang mở danh sách kênh; null = danh sách doanh nghiệp (khi ≥ 2) hoặc doanh nghiệp duy nhất.
  final String? openTenant;

  /// Đang đổi thẻ để mở doanh nghiệp này (hiện vòng xoay ở dòng).
  final String? openingTenant;
  final Future<void> Function(String tenantCode) onOpenCompany;
  final VoidCallback onBackToCompanies;
  final Future<void> Function(CustomerThread t) onOpenThread;
  final VoidCallback onAddBusiness;

  /// 0 = Công việc, 1 = Cá nhân.
  final int space;
  final ValueChanged<int> onSpace;
  final Future<void> Function(String tenantCode, String conversationId) openConversation;

  @override
  State<CustomerChatTab> createState() => _CustomerChatTabState();
}

class _CustomerChatTabState extends State<CustomerChatTab> {
  final _searchCtl = TextEditingController();
  String _query = '';

  /// Dòng đang vuốt trái lộ nút "Xoá" (như danh sách chat nội bộ).
  String? _swipedKey;

  @override
  void dispose() {
    _searchCtl.dispose();
    super.dispose();
  }

  bool get _multi => widget.companies.length >= 2;

  /// Doanh nghiệp có danh sách kênh đang hiện.
  String? get _tenant => widget.openTenant ?? (widget.companies.length == 1 ? widget.companies.single.tenantCode : null);

  CustomerCompanyRow? get _company {
    final code = _tenant;
    for (final c in widget.companies) {
      if (c.tenantCode == code) return c;
    }
    return null;
  }

  void _search(String q) {
    setState(() => _query = q.trim());
    widget.inbox.search(q);
  }

  /// Vuốt trái → "Xoá": hỏi lại rồi xoá hội thoại phía mình (cùng hộp thoại với mục "Xoá hội thoại" của menu).
  Future<void> _swipeDelete(CustomerThread t) async {
    setState(() => _swipedKey = null);
    final c = widget.inbox;
    final conv = t.conversation.isGroup ? t.conversation : t.conversation.copyWith(title: customerChannelName(t));
    if (await ConnectConversationActions(c.repositoryOf(t)).run(context, conv, ConversationMenuAction.delete)) await c.reload(silent: true);
  }

  Future<void> _menu(CustomerThread t) async {
    if (_swipedKey != null) setState(() => _swipedKey = null);
    final c = widget.inbox;
    final conv = t.conversation.isGroup ? t.conversation : t.conversation.copyWith(title: customerChannelName(t));
    final changed = await showConnectConversationMenu<Never>(context, repository: c.repositoryOf(t), conversation: conv, staffSide: false, personName: t.realName);
    if (changed) await c.reload(silent: true);
  }

  Future<void> _newMenu(String id) async {
    if (id == 'staff') return _pickStaff();
    if (id == 'scan') return widget.onAddBusiness();
    for (final item in CustomerShellSlots.instance.extraNewMenuItems) {
      if (item.id == id) {
        final code = _tenant;
        CustomerSession? s;
        for (final t in widget.inbox.items) {
          if (t.tenantCode == code) s = t.session;
        }
        await item.onSelected(context, widget.space == 0 ? s : null);
      }
    }
  }

  /// "Nhắn nhân viên…": chọn trong những nhân viên đã trao đổi (doanh nghiệp đang mở) → mở hội thoại có người đó (1-1 trước).
  Future<void> _pickStaff() async {
    final code = _tenant;
    final staff = customerKnownStaff(widget.inbox.items.where((t) => t.tenantCode == code));
    final picked = await showModalBottomSheet<CustomerThread>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      backgroundColor: Cx.surface,
      builder: (ctx) => cxThemed(
        ctx,
        SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Text('connect.shell.pick_staff'.tr(), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Cx.text)),
              ),
              if (staff.isEmpty) Padding(padding: const EdgeInsets.fromLTRB(20, 4, 20, 20), child: CxNote('connect.shell.no_staff'.tr())),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    for (final s in staff)
                      ListTile(
                        key: Key('cxStaff_${s.person.id}'),
                        minTileHeight: 56,
                        leading: CxAvatar(seed: s.person.id, name: s.person.displayName, size: 40),
                        title: Text(s.person.displayName, style: const TextStyle(fontWeight: FontWeight.w600, color: Cx.text)),
                        subtitle: Text(s.thread.session.tenantName, style: const TextStyle(color: Cx.muted)),
                        onTap: () => Navigator.pop(ctx, s.thread),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) await widget.onOpenThread(picked);
  }

  /// Menu "⋮" của danh sách tin (mẫu màn 3): "Tin nhắn đã lưu" của mọi doanh nghiệp trong ví.
  Widget _moreButton() {
    return PopupMenuButton<String>(
      key: const Key('customerListMore'),
      tooltip: 'Thêm',
      icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalMore, LucideIcons.ellipsisVertical, size: 21, color: Cx.n600),
      onSelected: (v) {
        if (v == 'saved') unawaited(openCustomerSavedMessages(context));
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          key: const Key('customerSavedMessages'),
          value: 'saved',
          child: Row(
            children: [
              BrandSlotIcon.lucide(MobileIconSlots.connectToolsSavedMessages, LucideIcons.star, size: 16),
              const SizedBox(width: 10),
              const Text('Tin nhắn đã lưu'),
            ],
          ),
        ),
      ],
    );
  }

  /// Khớp ô tìm (tên như danh sách ghi, tên thật, tên nhóm; không phân biệt dấu) cho phần Liên hệ của màn kết quả.
  static bool _threadMatches(CustomerThread t, String q) =>
      [customerChannelName(t), t.title, t.realName, t.conversation.title].any((n) => containsFolded(n, q));

  /// Ảnh của một dòng hội thoại (danh sách + kết quả tìm).
  Widget _threadAvatar(CustomerThread t, {double size = 44}) {
    final conv = t.conversation;
    final name = customerChannelName(t);
    return conv.isGroup && conv.avatarVersion != null
        ? ConnectConversationAvatar(name: conv.title, conversationId: conv.id, group: true, avatarVersion: conv.avatarVersion, repository: widget.inbox.repositoryOf(t), size: size)
        : CxAvatar(seed: conv.isMainChannel ? t.tenantCode : (conv.isGroup ? conv.id : name), name: name, size: size, brand: conv.isMainChannel);
  }

  void _clearSearch() {
    _searchCtl.clear();
    _search('');
  }

  /// Gõ từ [kConnectSearchMinLength] ký tự: kết quả kiểu Zalo như chat nội bộ (Tất cả · Liên hệ · Tin nhắn · File). Liên hệ = doanh nghiệp
  /// và hội thoại khớp tên trong danh sách đang mở; Tin nhắn / File hỏi `GET chat/search`, `chat/search/files` của doanh nghiệp đang mở
  /// (danh sách doanh nghiệp: mọi doanh nghiệp trong ví); bấm tin / tệp mở đúng hội thoại, cuộn tới tin.
  Widget _searchView() {
    final q = _query;
    final tenant = _multi && widget.openTenant == null ? null : _tenant;
    final c = widget.inbox;
    final companies = [
      if (tenant == null)
        for (final r in widget.companies)
          if (containsFolded(r.name, q)) r,
    ];
    final threads = [
      for (final t in c.items)
        if ((tenant == null || t.tenantCode == tenant) && _threadMatches(t, q)) t,
    ];
    final wallet = context.read<AuthProvider>().customerWallet;
    final all = [
      for (final x in customerMessageSources(wallet)) ConnectSearchSource(key: x.session.tenantCode, actions: x.actions, meId: x.session.accountId, label: x.session.tenantName),
    ];
    final inTenant = [for (final s in all) if (s.key == tenant) s];
    final multi = tenant == null && widget.companies.length > 1;
    return ConnectChatSearchView(
      // Đổi doanh nghiệp đang mở = đổi nguồn tìm: dựng lại để tìm lại.
      key: ValueKey('cxSearch:${tenant ?? '*'}'),
      query: q,
      look: kCxSearchLook,
      sources: tenant == null || inTenant.isEmpty ? all : inTenant,
      contacts: [
        for (final r in companies)
          ChatSearchContact(
            key: Key('chatSearchCompany_${r.tenantCode}'),
            leading: CxBrandTile(name: r.name, imageUrl: r.logoUrl, size: 40, colors: CxPalette.tileFor(r.accent)),
            title: r.name,
            onTap: () {
              _clearSearch();
              unawaited(widget.onOpenCompany(r.tenantCode));
            },
          ),
        for (final t in threads)
          ChatSearchContact(
            key: Key('chatSearchThread_${t.key}'),
            leading: _threadAvatar(t, size: 40),
            title: customerChannelName(t),
            subtitle: [
              if (multi) t.session.tenantName,
              if (t.conversation.isGroup && t.conversation.participants.isNotEmpty) connectSearchMembers(t.conversation.participants.length),
            ].join(' · '),
            onTap: () => unawaited(widget.onOpenThread(t)),
          ),
      ],
      known: (source, conversationId) {
        for (final t in c.items) {
          if (t.tenantCode == source.key && t.conversation.id == conversationId) return (title: customerChannelName(t), avatar: _threadAvatar(t, size: 40));
        }
        return null;
      },
      onOpen: (source, conversationId, messageId) => unawaited(openCustomerConversationAt(context, source.key, conversationId, messageId: messageId)),
    );
  }

  Widget _plusButton() {
    final extra = CustomerShellSlots.instance.extraNewMenuItems;
    final inCompany = widget.space == 0 && _tenant != null;
    return PopupMenuButton<String>(
      key: const Key('cxNewMenu'),
      tooltip: 'connect.shell.new'.tr(),
      icon: BrandSlotIcon.lucide(MobileIconSlots.connectPortalNew, LucideIcons.squarePen, size: 20, color: Cx.n600),
      onSelected: (v) => _newMenu(v),
      itemBuilder: (_) => [
        if (inCompany) PopupMenuItem(key: const Key('cxNewMenu_staff'), value: 'staff', child: Text('💬  ${'connect.shell.message_staff'.tr()}')),
        PopupMenuItem(key: const Key('cxNewMenu_scan'), value: 'scan', child: Text('🏢  ${'connect.workspaces.add'.tr()}')),
        for (final item in extra) PopupMenuItem(key: Key('cxNewMenu_${item.id}'), value: item.id, child: Text('${item.emoji}  ${item.label}')),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final inCompany = _multi && widget.openTenant != null && widget.space == 0;
    final company = _company;
    final title = inCompany ? (company?.name ?? 'connect.shell.messages'.tr()) : 'connect.shell.messages'.tr();
    return PopScope(
      canPop: !inCompany,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && inCompany) widget.onBackToCompanies();
      },
      child: Scaffold(
        backgroundColor: Cx.surface,
        appBar: CxTopBar(
          key: const Key('cxChatBar'),
          title: title,
          subtitle: inCompany ? null : 'ERP Connect',
          showBack: inCompany,
          onBack: inCompany ? widget.onBackToCompanies : null,
          leading: inCompany && company != null ? CxBrandTile(key: const Key('cxBarTile'), name: company.name, imageUrl: company.logoUrl, size: 32) : null,
          actions: [_moreButton(), _plusButton()],
        ),
        body: ConnectMaxWidth(
          maxWidth: 760,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                child: CxSearchField(key: const Key('convSearch'), controller: _searchCtl, hint: 'connect.shell.search'.tr(), onChanged: _search),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
                child: CxSegmented(
                  key: const Key('cxSpaces'),
                  labels: ['connect.shell.work'.tr(), 'connect.shell.personal'.tr()],
                  icons: const [LucideIcons.briefcase, LucideIcons.users],
                  slots: const [MobileIconSlots.connectPortalSpaceWork, MobileIconSlots.connectPortalSpacePersonal],
                  index: widget.space,
                  onChanged: widget.onSpace,
                  badges: [widget.inbox.unreadTotal],
                ),
              ),
              const ConnectNotifyBanner(),
              // Khách vào nhanh kiểu cũ (doanh nghiệp chưa gắn tài khoản): máy chủ chặn chat → thay danh sách bằng màn "Đặt mật khẩu để tiếp tục".
              Expanded(child: ConnectClaimBanner(child: widget.space == 1 ? _personal() : _work())),
            ],
          ),
        ),
      ),
    );
  }

  Widget _personal() {
    final slot = CustomerShellSlots.instance.personalSpace;
    if (slot != null) {
      return slot(context, CustomerSlotContext(session: null, query: _query, openConversation: widget.openConversation));
    }
    return CxEmpty(key: const Key('cxPersonalPlaceholder'), icon: '👨‍👩‍👧', text: 'connect.shell.personal_empty'.tr());
  }

  Widget _work() {
    final c = widget.inbox;
    if (widget.companies.isEmpty) {
      if (c.loading) return const Center(child: CircularProgressIndicator(color: Cx.accentStrong));
      return CxEmpty(
        icon: '💬',
        text: 'connect.shell.no_companies'.tr(),
        action: SizedBox(width: 240, child: CxButton('connect.workspaces.add'.tr(), key: const Key('emptyAddWorkspace'), onPressed: widget.onAddBusiness)),
      );
    }
    if (_query.length >= kConnectSearchMinLength) return _searchView();
    if (_multi && widget.openTenant == null) return _companyList();
    return _channelList(_tenant!);
  }

  Widget _companyList() {
    final q = _query.toLowerCase();
    final rows = [
      for (final r in widget.companies)
        if (q.isEmpty || r.name.toLowerCase().contains(q) || r.preview.toLowerCase().contains(q)) r,
    ];
    // Tìm: thêm các hội thoại khớp ở MỌI doanh nghiệp (mỗi dòng ghi doanh nghiệp).
    final threads = q.isEmpty ? const <CustomerThread>[] : c0.visible;
    return RefreshIndicator(
      color: Cx.accentStrong,
      onRefresh: () => c0.reload(silent: true),
      child: ListView(
        key: const Key('cxCompanies'),
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.only(bottom: 8),
        children: [
          if (rows.isNotEmpty) _sectionTitle('connect.shell.your_companies'.tr()),
          for (final r in rows) _companyTile(r),
          if (q.isNotEmpty && rows.isEmpty && threads.isEmpty)
            Padding(padding: const EdgeInsets.all(28), child: CxNote('connect.shell.no_match'.tr(args: {'q': _query}), center: true)),
          if (threads.isNotEmpty) ...[
            _sectionTitle('connect.shell.conversations'.tr()),
            for (final t in threads) _threadTile(t, showCompany: true),
          ],
        ],
      ),
    );
  }

  CustomerInboxController get c0 => widget.inbox;

  /// Tiêu đề nhóm (mẫu `.section`: chữ hoa nhỏ xám đậm).
  Widget _sectionTitle(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
    child: Text(text.toUpperCase(), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: Cx.n500, letterSpacing: 0.5)),
  );

  /// Một doanh nghiệp (mẫu `.item`): ô logo theo màu RIÊNG của doanh nghiệp đó, tên + giờ, tin cuối (đậm khi chưa đọc), huy hiệu đỏ.
  Widget _companyTile(CustomerCompanyRow r) {
    final opening = widget.openingTenant == r.tenantCode;
    final unread = r.unread > 0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(10),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: Key('company_${r.tenantCode}'),
          onTap: opening ? null : () => widget.onOpenCompany(r.tenantCode),
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            child: Row(
              children: [
                CxBrandTile(key: Key('companyTile_${r.tenantCode}'), name: r.name, imageUrl: r.logoUrl, size: 42, colors: CxPalette.tileFor(r.accent)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(r.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: Cx.text)),
                          ),
                          if (r.at != null) ...[const SizedBox(width: 8), Text(connectListTime(r.at), style: const TextStyle(fontSize: 12, color: Cx.n500))],
                        ],
                      ),
                      if (r.preview.isNotEmpty)
                        Text(
                          r.preview,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 13.5, color: unread ? Cx.text : Cx.n500, fontWeight: unread ? FontWeight.w700 : FontWeight.w400),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                if (opening) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)) else CxBadge(r.unread),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _threadTile(CustomerThread t, {bool showCompany = false}) {
    final conv = t.conversation;
    final name = customerChannelName(t);
    final tag = customerChannelTag(conv);
    final avatar = _threadAvatar(t);
    final preview = connectPreviewText(conv, selfId: t.session.accountId, alwaysSender: true);
    // Như mọi danh sách chat: vuốt trái lộ "Xoá", nhấn giữ mở menu hội thoại.
    return SwipeableConversationRow(
      conversationId: t.key,
      isOpen: _swipedKey == t.key,
      onOpenChanged: () => setState(() => _swipedKey = t.key),
      onDeleteTap: () => unawaited(_swipeDelete(t)),
      onLongPress: () => unawaited(_menu(t)),
      bottomGap: 0,
      radius: 0,
      child: _threadTileBody(t, conv: conv, name: name, tag: tag, avatar: avatar, preview: preview, showCompany: showCompany),
    );
  }

  Widget _threadTileBody(
    CustomerThread t, {
    required ConnectConversation conv,
    required String name,
    required CustomerChannelTag? tag,
    required Widget avatar,
    required String preview,
    required bool showCompany,
  }) {
    return ConnectThreadTile(
      key: Key('thread_${t.key}'),
      avatar: avatar,
      title: name,
      titleTag: tag == null ? null : CxTag(tag == CustomerChannelTag.main ? 'connect.shell.main_channel'.tr() : 'connect.shell.my_group'.tr(), blue: tag == CustomerChannelTag.mine),
      preview: showCompany ? '${t.session.tenantName} · $preview' : preview,
      time: conv.lastMessageAt ?? conv.lastMessage?.createdAt,
      unread: conv.unreadCount,
      markedUnread: conv.markedUnread,
      pinned: conv.pinned,
      muted: conv.isMutedNow,
      onTap: () {
        if (_swipedKey != null) {
          setState(() => _swipedKey = null);
          return;
        }
        widget.onOpenThread(t);
      },
    );
  }

  Widget _channelList(String tenant) {
    final c = widget.inbox;
    final all = [for (final t in c.items) if (t.tenantCode == tenant) t];
    final list = [for (final t in c.visible) if (t.tenantCode == tenant) t];
    if (c.loading && all.isEmpty) return const Center(child: CircularProgressIndicator(color: Cx.accentStrong));
    if (c.failed && c.items.isEmpty) {
      return CxEmpty(icon: '📶', text: 'connect.chat.load_failed'.tr(), action: SizedBox(width: 200, child: CxButton('connect.common.retry'.tr(), onPressed: () => c.reload())));
    }
    final name = _company?.name ?? '';
    return RefreshIndicator(
      color: Cx.accentStrong,
      onRefresh: () => c.reload(silent: true),
      child: all.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [Padding(padding: const EdgeInsets.all(32), child: CxNote('connect.shell.empty_hint'.tr(args: {'name': name}), center: true))],
            )
          : list.isEmpty
          ? ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              children: [Padding(padding: const EdgeInsets.all(32), child: CxNote('connect.shell.no_match'.tr(args: {'q': _query}), center: true))],
            )
          : ListView.separated(
              key: const Key('customerThreads'),
              physics: const AlwaysScrollableScrollPhysics(),
              itemCount: list.length,
              separatorBuilder: (_, _) => const Divider(height: 1, indent: 72, color: Cx.border),
              itemBuilder: (context, i) => _threadTile(list[i]),
            ),
    );
  }
}
