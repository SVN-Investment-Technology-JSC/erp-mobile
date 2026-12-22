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
import '../../../connect/presentation/chat_list/connect_chat_list.dart';
import '../../../connect/presentation/inbox/connect_inbox_view.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

class CommunicationHubScreen extends StatefulWidget {
  final int initialIndex;
  final String? initialWorkChatId;

  /// Vị trí tab "Khách hàng" (chỉ có khi nhân viên có quyền `connect.inbox.view` và máy chủ đã bật kênh khách).
  static const int customersTabIndex = 2;

  /// Mở tab "Khách hàng" đúng hội thoại này (bấm thông báo đẩy).
  final String? initialConnectConversationId;

  /// Màn mở sẵn trong tab Khách hàng (mục Khách hàng ở màn hình chính).
  final ConnectStaffView initialConnectView;

  /// Chỉ dùng trong test: thay các tab nặng (cần mạng/provider) bằng widget giả.
  @visibleForTesting
  final Widget? debugInternalView;
  @visibleForTesting
  final Widget? debugWorkView;
  @visibleForTesting
  final Widget? debugCustomersView;
  @visibleForTesting
  final bool debugSkipWorkUnread;

  const CommunicationHubScreen({
    super.key,
    this.initialIndex = 0,
    this.initialWorkChatId,
    this.initialConnectConversationId,
    this.initialConnectView = ConnectStaffView.inbox,
    this.debugInternalView,
    this.debugWorkView,
    this.debugCustomersView,
    this.debugSkipWorkUnread = false,
  });

  @override
  State<CommunicationHubScreen> createState() => _CommunicationHubScreenState();
}

class _CommunicationHubScreenState extends State<CommunicationHubScreen> with TickerProviderStateMixin {
  late TabController _tabController;
  int _workspaceInboxUnread = 0;
  bool _showCustomers = false;

  void _onTabChanged() {
    if (_tabController.indexIsChanging) {
      setState(() {});
    }
  }

  @override
  void initState() {
    super.initState();
    ChatBubbleVisibility.enterChatScreen();
    final auth = context.read<AuthProvider>();
    // Tab "Khách hàng": chỉ hiện khi đủ quyền VÀ máy chủ đã bật tính năng. Đã biết kết quả (lần mở trước) thì vẽ ngay.
    _showCustomers = ConnectInboxAccess.cachedVisible(auth) == true;
    _tabController = TabController(
      length: _showCustomers ? 3 : 2,
      vsync: this,
      initialIndex: widget.initialIndex.clamp(0, _showCustomers ? 2 : 1),
    );
    _tabController.addListener(_onTabChanged);
    if (ConnectInboxAccess.cachedVisible(auth) == null && ConnectInboxAccess.canView(auth)) {
      ConnectInboxAccess.resolve(auth).then((ok) {
        if (mounted && ok && !_showCustomers) {
          _enableCustomersTab();
          ConnectInboxAccess.refreshUnread(auth);
        }
      });
    }
    if (_showCustomers) ConnectInboxAccess.refreshUnread(auth);
    if (!widget.debugSkipWorkUnread) {
      WorkspaceChatInboxApi().loadUnread().then((res) {
        if (mounted && res.data != null) {
          setState(() => _workspaceInboxUnread = res.data!.total);
        }
      });
    }
  }

  void _enableCustomersTab() {
    final old = _tabController;
    final want = widget.initialIndex == CommunicationHubScreen.customersTabIndex ? 2 : old.index;
    old.removeListener(_onTabChanged);
    _tabController = TabController(length: 3, vsync: this, initialIndex: want.clamp(0, 2))..addListener(_onTabChanged);
    setState(() => _showCustomers = true);
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    ChatBubbleVisibility.leaveChatScreen();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final unreadTotal = context.select<ChatProvider, int>((p) => p.unreadTotal);

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        elevation: 0.5,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(LucideIcons.chevronLeft, size: 18, color: WebPalette.neutral900),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Tin nhắn & Trợ lý',
          style: TextStyle(
            fontSize: 16.5,
            fontWeight: FontWeight.bold,
            color: WebPalette.neutral900,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'meeting.entry.tooltip'.tr(),
            icon: const Icon(LucideIcons.video, color: WebPalette.neutral900),
            onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const MeetingHubScreen())),
          ),
          if (_tabController.index == 0)
            Container(
              margin: const EdgeInsets.only(right: 14),
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(
                color: WebPalette.success50Xecfdf5,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: WebPalette.success200Xa7f3d0),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  CircleAvatar(radius: 3.5, backgroundColor: WebPalette.success500X10b981),
                  SizedBox(width: 5),
                  Text(
                    'Trực tuyến',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: WebPalette.success600X059669,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(50),
          child: Container(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            height: scaledExtent(context, 42),
            decoration: BoxDecoration(
              color: WebPalette.neutral100,
              borderRadius: BorderRadius.circular(10),
            ),
            child: TabBar(
              controller: _tabController,
              indicator: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(8),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.06),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
              indicatorSize: TabBarIndicatorSize.tab,
              dividerColor: Colors.transparent,
              labelColor: WebPalette.neutral900,
              unselectedLabelColor: WebPalette.neutral500,
              labelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
              unselectedLabelStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
              padding: const EdgeInsets.all(3),
              tabs: [
                Tab(
                  // Chưa đọc của tab Nội bộ = tab con Nội bộ + tab con Khách hàng (khách của mình) bên trong.
                  child: ValueListenableBuilder<int>(
                    valueListenable: ConnectChatListController.unread,
                    builder: (_, customers, _) {
                      final total = unreadTotal + customers;
                      return FittedBox(fit: BoxFit.scaleDown, child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.chatInternal, LucideIcons.messageCircle, size: 16),
                      const SizedBox(width: 6),
                      const Text('Nội bộ', style: TextStyle(fontSize: 12.5)),
                      if (total > 0) ...[
                        const SizedBox(width: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            total > 99 ? '99+' : '$total',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 9.5,
                              fontWeight: FontWeight.bold,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ));
                    },
                  ),
                ),
                Tab(
                  child: FittedBox(fit: BoxFit.scaleDown, child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      BrandSlotIcon.lucide(MobileIconSlots.chatWork, LucideIcons.briefcase, size: 16),
                      const SizedBox(width: 6),
                      const Text('Công việc', style: TextStyle(fontSize: 13)),
                      if (_workspaceInboxUnread > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                          decoration: BoxDecoration(
                            color: Colors.redAccent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            _workspaceInboxUnread > 99 ? '99+' : '$_workspaceInboxUnread',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              height: 1.1,
                            ),
                          ),
                        ),
                      ],
                    ],
                  )),
                ),
                if (_showCustomers)
                  Tab(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          BrandSlotIcon.lucide(MobileIconSlots.chatCustomers, LucideIcons.headset, size: 16),
                          const SizedBox(width: 6),
                          const Text('Khách hàng', style: TextStyle(fontSize: 12.5)),
                          ValueListenableBuilder<int>(
                            valueListenable: ConnectInboxAccess.unread,
                            builder: (_, n, _) => n <= 0
                                ? const SizedBox.shrink()
                                : Container(
                                    key: const Key('customersTabBadge'),
                                    margin: const EdgeInsets.only(left: 6),
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                    decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(10)),
                                    child: Text(n > 99 ? '99+' : '$n', style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, height: 1.1)),
                                  ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          widget.debugInternalView ?? const ChatInternalView(),
          widget.debugWorkView ??
              WorkspaceChatInboxView(
                initialWorkChatId: widget.initialWorkChatId,
                onUnreadChanged: (n) {
                  if (mounted && _workspaceInboxUnread != n) {
                    setState(() => _workspaceInboxUnread = n);
                  }
                },
              ),
          if (_showCustomers)
            widget.debugCustomersView ?? ConnectInboxView(initialConversationId: widget.initialConnectConversationId, initialView: widget.initialConnectView),
        ],
      ),
    );
  }
}
