import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import '../widgets/chat_bubble_logic.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../call/presentation/screens/meeting_hub_screen.dart';
import '../../../workspace/data/datasources/workspace_chat_inbox_api.dart';
import '../providers/chat_provider.dart';
import '../widgets/components/chat_internal_view.dart';
import '../widgets/components/workspace_chat_inbox_view.dart';
import '../../../../core/theme/text_scale.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../connect/data/connect_inbox_access.dart';
import '../../data/services/chat_list_tab_memory.dart';
import '../../../connect/presentation/chat_list/connect_chat_list.dart';
import '../../../connect/personal/presentation/staff_feed.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Khung Tin nhắn: MỘT hàng tab "Nội bộ | Khách hàng | Công việc", mỗi tab một huy hiệu chưa đọc riêng. Tab Khách hàng (hội thoại với
/// khách CỦA MÌNH, ERP Connect) chỉ có khi đủ quyền và công ty bật tính năng; không thì chỉ "Nội bộ | Công việc". Danh sách khách có bộ
/// lọc Của tôi / Chờ nhận / Tất cả / Đã xong và nút "⋯" công cụ (danh bạ, cài đặt…); không còn màn Khách hàng riêng.
/// `initialIndex`: 0 = Nội bộ (hoặc Khách hàng nếu lần trước chọn Khách hàng / vừa bấm thông báo tin khách), 1 = Công việc.
class CommunicationHubScreen extends StatefulWidget {
  final int initialIndex;
  final String? initialWorkChatId;

  /// Chỉ dùng trong test: thay các tab nặng (cần mạng/provider) bằng widget giả.
  @visibleForTesting
  final Widget? debugInternalView;
  @visibleForTesting
  final Widget? debugCustomersView;
  @visibleForTesting
  final Widget? debugWorkView;
  @visibleForTesting
  final Widget? debugFeedView;
  @visibleForTesting
  final bool debugSkipWorkUnread;

  const CommunicationHubScreen({
    super.key,
    this.initialIndex = 0,
    this.initialWorkChatId,
    this.debugInternalView,
    this.debugCustomersView,
    this.debugWorkView,
    this.debugFeedView,
    this.debugSkipWorkUnread = false,
  });

  @override
  State<CommunicationHubScreen> createState() => _CommunicationHubScreenState();
}

/// Các tab của khung Tin nhắn, đúng thứ tự hiển thị. [feed]: "Nhật ký" cá nhân của nhân viên (docs/connect-mang-xa-hoi.md mục 13), chỉ khi
/// máy chủ báo `capabilities.staffFeed`.
enum CommunicationHubTab { internal, customers, work, feed }

class _CommunicationHubScreenState extends State<CommunicationHubScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  late List<CommunicationHubTab> _tabs;
  late CommunicationHubTab _current;
  int _workspaceInboxUnread = 0;

  /// Danh sách khách của mình, dùng chung cho tab Khách hàng (và biết có hiện tab đó không).
  final ConnectChatListController _customers = ConnectChatListController();

  /// Doanh nghiệp đã biết là bật chat với khách (bộ nhớ đệm của lần trước): hiện tab ngay, không đợi máy chủ.
  bool _cachedCustomers = false;

  /// Người dùng đã tự chọn tab (bấm hoặc vuốt): không tự nhảy sang Khách hàng khi danh sách khách tải xong muộn.
  bool _userPicked = false;

  /// Đang tự chuyển tab (nhớ tab, thông báo tin khách): lần đổi tab này không tính là người dùng chọn.
  bool _autoMove = false;

  bool get _customersAvailable => _customers.enabled || _cachedCustomers;

  AuthProvider? _auth;

  /// Tab "Nhật ký" (Nhật ký cá nhân của nhân viên): theo `capabilities.staffFeed` đã biết.
  bool get _feedAvailable => widget.debugFeedView != null || (_auth != null && StaffFeedAccess.cached(_auth!) == true);

  List<CommunicationHubTab> _computeTabs() => [
    CommunicationHubTab.internal,
    if (_customersAvailable) CommunicationHubTab.customers,
    CommunicationHubTab.work,
    if (_feedAvailable) CommunicationHubTab.feed,
  ];

  /// Tab muốn mở khi chưa ai chọn: Công việc nếu `initialIndex` = 1; không thì Khách hàng khi nhớ/thông báo chọn Khách hàng và có tab đó.
  CommunicationHubTab _wanted() {
    if (widget.initialIndex >= 1) return CommunicationHubTab.work;
    return ChatListTabMemory.selected.value == ChatListTab.customers && _customersAvailable
        ? CommunicationHubTab.customers
        : CommunicationHubTab.internal;
  }

  void _bindController(CommunicationHubTab tab) {
    final index = _tabs.indexOf(tab);
    _tabController = TabController(length: _tabs.length, vsync: this, initialIndex: index < 0 ? 0 : index);
    _current = _tabs[_tabController.index];
    _tabController.addListener(_onTabChanged);
  }

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      setState(() {});
      return;
    }
    final tab = _tabs[_tabController.index];
    final auto = _autoMove;
    _autoMove = false;
    if (tab == _current) return;
    if (!auto) _userPicked = true;
    setState(() => _current = tab);
    if (_feedSyncPending && tab != CommunicationHubTab.feed) {
      _feedSyncPending = false;
      WidgetsBinding.instance.addPostFrameCallback((_) => _syncTabs());
    }
    // Nhớ Nội bộ / Khách hàng cho lần mở sau (như tab con trước đây); Công việc mở bằng `initialIndex`.
    if (tab == CommunicationHubTab.internal && ChatListTabMemory.selected.value != ChatListTab.internal) {
      unawaited(ChatListTabMemory.select(ChatListTab.internal));
    } else if (tab == CommunicationHubTab.customers && ChatListTabMemory.selected.value != ChatListTab.customers) {
      unawaited(ChatListTabMemory.select(ChatListTab.customers));
    }
  }

  void _go(CommunicationHubTab tab) {
    final index = _tabs.indexOf(tab);
    if (index < 0 || index == _tabController.index) return;
    _autoMove = true;
    _tabController.animateTo(index);
  }

  /// Số tab đổi (danh sách khách vừa bật/tắt): dựng lại bộ điều khiển, giữ tab đang xem.
  void _syncTabs() {
    if (!mounted) return;
    final next = _computeTabs();
    if (listEquals(next, _tabs)) {
      if (!_userPicked && _current == CommunicationHubTab.internal && _wanted() == CommunicationHubTab.customers) _go(CommunicationHubTab.customers);
      return;
    }
    // Tab đang xem bị bỏ (Khách hàng / Nhật ký vừa tắt): về Nội bộ.
    final keep = _userPicked ? _current : _wanted();
    final old = _tabController..removeListener(_onTabChanged);
    // TabBar còn gỡ lắng nghe khỏi bộ điều khiển cũ khi dựng lại: huỷ sau khung này.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
    setState(() {
      _tabs = next;
      _bindController(next.contains(keep) ? keep : (next.contains(_current) ? _current : CommunicationHubTab.internal));
    });
  }

  void _onCustomers() => _syncTabs();

  /// Công ty vừa tắt Nhật ký khi đang xem tab đó: giữ tab (báo "Nhật ký đang tắt") tới khi rời tab, rồi mới bỏ.
  bool _feedSyncPending = false;

  void _onFeedAccess() {
    // Đích của tab đang chuyển (chỉ số đổi ngay khi bấm) hoặc tab đang xem.
    final viewing = _current == CommunicationHubTab.feed || _tabs[_tabController.index] == CommunicationHubTab.feed;
    if (viewing && !_feedAvailable) {
      _feedSyncPending = true;
      return;
    }
    _syncTabs();
  }

  /// Bấm thông báo tin khách (khung đang mở): sang tab Khách hàng; chọn lại Nội bộ ở nơi khác thì về Nội bộ.
  void _onTabMemory() {
    if (!mounted) return;
    final tab = ChatListTabMemory.selected.value == ChatListTab.customers ? CommunicationHubTab.customers : CommunicationHubTab.internal;
    if (tab == _current) return;
    if (tab == CommunicationHubTab.internal && _current != CommunicationHubTab.customers) return;
    _go(tab);
  }

  @override
  void initState() {
    super.initState();
    ChatBubbleVisibility.enterChatScreen();
    AuthProvider? auth;
    try {
      auth = context.read<AuthProvider>();
    } catch (_) {
      auth = null;
    }
    _auth = auth;
    _cachedCustomers = auth != null && ConnectInboxAccess.canChat(auth) && ConnectInboxAccess.cachedChat(auth) == true;
    _tabs = _computeTabs();
    _bindController(_wanted());
    _customers.addListener(_onCustomers);
    StaffFeedAccess.changes.addListener(_onFeedAccess);
    if (auth != null) unawaited(StaffFeedAccess.resolve(auth).then((_) => _syncTabs()));
    ChatListTabMemory.selected.addListener(_onTabMemory);
    unawaited(ChatListTabMemory.load().then((_) => _syncTabs()));
    if (auth != null) {
      final started = auth;
      unawaited(_customers.start(started).then((_) {
        // Máy chủ báo không bật: bỏ tab đã hiện tạm theo bộ nhớ đệm.
        if (!_customers.enabled && _cachedCustomers) {
          _cachedCustomers = false;
          _syncTabs();
        }
      }));
    }
    if (!widget.debugSkipWorkUnread) {
      WorkspaceChatInboxApi().loadUnread().then((res) {
        if (mounted && res.data != null) {
          setState(() => _workspaceInboxUnread = res.data!.total);
        }
      });
    }
  }

  @override
  void dispose() {
    ChatBubbleVisibility.leaveChatScreen();
    ChatListTabMemory.selected.removeListener(_onTabMemory);
    StaffFeedAccess.changes.removeListener(_onFeedAccess);
    _customers.removeListener(_onCustomers);
    _customers.dispose();
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    super.dispose();
  }

  /// Nhãn một tab: icon (khi đủ chỗ) + chữ một dòng + huy hiệu chưa đọc đứng SAU chữ (không đè lên chữ). [width] cố định bề ngang
  /// (đo ở chữ đậm) để tab không đổi cỡ khi chọn / bỏ chọn; nhỏ hơn bề ngang cần thì thu nhỏ cả cụm, không xuống dòng, không cắt chữ.
  Widget _tabLabel(_HubTabSpec spec, {required bool showIcon, required double width}) {
    final label = FittedBox(
      fit: BoxFit.scaleDown,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            BrandSlotIcon.lucide(spec.slot, spec.icon, size: _tabIconSize),
            const SizedBox(width: _tabIconGap),
          ],
          Text(spec.label, key: Key('chatListTabText_${spec.tab.name}'), maxLines: 1, softWrap: false, style: _tabTextStyle),
          if (spec.unread > 0) ...[
            const SizedBox(width: _tabBadgeGap),
            Container(
              key: Key('chatListTabBadge_${spec.tab.name}'),
              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
              decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
              child: Text(spec.badge, maxLines: 1, softWrap: false, style: _tabBadgeStyle),
            ),
          ],
        ],
      ),
    );
    return SizedBox(key: Key('chatListTab_${spec.tab.name}'), width: width, child: Center(child: label));
  }

  static const double _tabIconSize = 16;
  static const double _tabIconGap = 6;
  static const double _tabBadgeGap = 5;
  static const double _tabMinPadding = 6;
  static const double _tabMinScale = 0.72;
  static const TextStyle _tabTextStyle = TextStyle(fontSize: 12.5);
  static const TextStyle _tabBadgeStyle = TextStyle(color: Colors.white, fontSize: 9.5, fontWeight: FontWeight.bold, height: 1.1);

  /// Bề ngang cần cho nhãn tab (đo ở chữ đậm của tab đang chọn).
  double _labelWidth(BuildContext context, _HubTabSpec spec, {required bool withIcon}) {
    final scaler = MediaQuery.textScalerOf(context);
    double measure(String text, TextStyle style) {
      final painter = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr, textScaler: scaler, maxLines: 1)..layout();
      final w = painter.width;
      painter.dispose();
      return w;
    }

    final base = DefaultTextStyle.of(context).style;
    var w = measure(spec.label, base.merge(_tabTextStyle).copyWith(fontWeight: FontWeight.w700));
    if (withIcon) w += _tabIconSize + _tabIconGap;
    if (spec.unread > 0) w += _tabBadgeGap + 10 + measure(spec.badge, base.merge(_tabBadgeStyle));
    return w.ceilToDouble();
  }

  _HubTabSpec _spec(CommunicationHubTab tab, {required int internalUnread, required int customersUnread}) => switch (tab) {
    // Chỉ chưa đọc chat nội bộ (khách có huy hiệu riêng ở tab Khách hàng).
    CommunicationHubTab.internal => _HubTabSpec(tab, MobileIconSlots.chatInternal, LucideIcons.messageCircle, 'connect.chat.tab_internal'.tr(), internalUnread),
    // Vị trí icon "Khách hàng" của chat (web cấu hình được), trước đây ở tab con Khách hàng.
    CommunicationHubTab.customers => _HubTabSpec(tab, MobileIconSlots.chatCustomers, LucideIcons.headset, 'connect.chat.tab_customers'.tr(), customersUnread),
    CommunicationHubTab.work => _HubTabSpec(tab, MobileIconSlots.chatWork, LucideIcons.briefcase, 'Công việc', _workspaceInboxUnread),
    CommunicationHubTab.feed => _HubTabSpec(tab, MobileIconSlots.moduleFeed, LucideIcons.notebookPen, 'Nhật ký', 0),
  };

  Widget _view(CommunicationHubTab tab) {
    switch (tab) {
      case CommunicationHubTab.internal:
        return widget.debugInternalView ?? ChatInternalView(key: const Key('hubInternalView'), customers: _customers);
      case CommunicationHubTab.customers:
        return widget.debugCustomersView ?? ChatInternalView(key: const Key('hubCustomersView'), tab: ChatListTab.customers, customers: _customers);
      case CommunicationHubTab.work:
        return widget.debugWorkView ??
            WorkspaceChatInboxView(
              initialWorkChatId: widget.initialWorkChatId,
              onUnreadChanged: (n) {
                if (mounted && _workspaceInboxUnread != n) {
                  setState(() => _workspaceInboxUnread = n);
                }
              },
            );
      case CommunicationHubTab.feed:
        return widget.debugFeedView ?? StaffFeedTab(auth: _auth);
    }
  }

  /// Ô tab dạng viên (nền xám nhạt, chỉ báo trắng) nằm giữa nút quay lại và nút Họp, cùng một hàng. Tab rộng theo chữ của nó (phần
  /// dư chia đều) để "Khách hàng" có huy hiệu không bị bóp bằng "Nội bộ"; hẹp thì bỏ icon mọi tab trước; vẫn hẹp thì mọi nhãn thu
  /// nhỏ cùng tỉ lệ cho vừa.
  Widget _tabsBar(BuildContext context, int unreadTotal) {
    const barPadding = 3.0;
    final indicator = BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(8),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.06),
          blurRadius: 4,
          offset: const Offset(0, 1),
        ),
      ],
    );
    return Container(
      key: const Key('chatHubTabs'),
      width: double.infinity,
      height: scaledExtent(context, 42),
      decoration: BoxDecoration(
        color: WebPalette.neutral100,
        borderRadius: BorderRadius.circular(10),
      ),
      child: ValueListenableBuilder<int>(
        valueListenable: ConnectChatListController.unread,
        builder: (context, customersUnread, _) => LayoutBuilder(
          builder: (context, constraints) {
            final specs = [for (final tab in _tabs) _spec(tab, internalUnread: unreadTotal, customersUnread: customersUnread)];
            final n = specs.length;
            final inner = constraints.maxWidth - barPadding * 2;
            final withIcons = [for (final spec in specs) _labelWidth(context, spec, withIcon: true)];
            final noIcons = [for (final spec in specs) _labelWidth(context, spec, withIcon: false)];
            double sum(List<double> w) => w.fold<double>(0, (a, b) => a + b);
            final room = inner - n * 2 * _tabMinPadding;
            final showIcons = sum(withIcons) <= room;
            final natural = showIcons ? withIcons : noIcons;
            // Vẫn hẹp khi đã bỏ icon: thu mọi nhãn cùng một tỉ lệ (chữ các tab bằng nhau), không xuống dòng, không mất chữ.
            // Không thu nhỏ quá [_tabMinScale] (bốn tab: thêm "Nhật ký"): vẫn không vừa thì hàng tab cuộn ngang, tab đang chọn tự cuộn vào.
            final shrink = sum(natural) <= room ? 1.0 : math.max(_tabMinScale, room / sum(natural));
            final w = [for (final x in natural) (x * shrink).floorToDouble()];
            final pad = math.max(_tabMinPadding, ((inner - sum(w)) / (2 * n)).floorToDouble());
            return TabBar(
              controller: _tabController,
              indicator: indicator,
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: WebPalette.neutral900,
              unselectedLabelColor: WebPalette.neutral500,
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              padding: const EdgeInsets.all(barPadding),
              isScrollable: true,
              tabAlignment: TabAlignment.center,
              labelPadding: EdgeInsets.symmetric(horizontal: pad),
              tabs: [for (var i = 0; i < n; i++) Tab(child: _tabLabel(specs[i], showIcon: showIcons, width: w[i]))],
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unreadTotal = context.select<ChatProvider, int>((p) => p.unreadTotal);
    // Ô tab nằm trong tiêu đề AppBar (chữ tiêu đề AppBar có trần cỡ chữ ~1.34): thanh cao theo ô tab để chữ to không bị cắt.
    final tabsHeight = 42 * textScaleOf(context).clamp(1.0, 1.34);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0.5,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        toolbarHeight: math.max(kToolbarHeight, tabsHeight + 12),
        leadingWidth: 40,
        leading: IconButton(
          key: const Key('chatHubBack'),
          constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
          padding: EdgeInsets.zero,
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: WebPalette.neutral900),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: false,
        titleSpacing: 0,
        title: _tabsBar(context, unreadTotal),
        actions: [
          IconButton(
            key: const Key('chatHubMeeting'),
            constraints: const BoxConstraints(minWidth: 40, minHeight: 44),
            padding: EdgeInsets.zero,
            tooltip: 'meeting.entry.tooltip'.tr(),
            icon: BrandSlotIcon.lucide(MobileIconSlots.callMeetingEntry, LucideIcons.video, color: WebPalette.neutral900),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MeetingHubScreen())),
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: TabBarView(
        controller: _tabController,
        children: [for (final tab in _tabs) _view(tab)],
      ),
    );
  }
}

/// Nội dung một tab của màn Chat.
class _HubTabSpec {
  const _HubTabSpec(this.tab, this.slot, this.icon, this.label, this.unread);

  final CommunicationHubTab tab;
  final String slot;
  final IconData icon;
  final String label;
  final int unread;

  String get badge => unread > 99 ? '99+' : '$unread';
}
