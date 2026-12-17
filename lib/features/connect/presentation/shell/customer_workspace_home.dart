import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../../notifications/data/services/push_notification_service.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_push_registrar.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_models.dart';
import '../chat/connect_chat_thread_backend.dart';
import '../connect_style.dart';
import 'customer_account_tab.dart';
import 'customer_conversations_controller.dart';
import 'customer_conversations_tab.dart';
import 'customer_notifications_tab.dart';

/// Màn làm việc của khách trong MỘT doanh nghiệp: Trò chuyện · Thông báo · Tài khoản. Được dựng với `ValueKey(tenantCode)` nên khi chuyển
/// doanh nghiệp toàn bộ state (danh sách hội thoại, thông báo, bộ điều khiển) bị huỷ và dựng lại: dữ liệu hai doanh nghiệp không lẫn.
class CustomerWorkspaceHome extends StatefulWidget {
  const CustomerWorkspaceHome({super.key, this.pushTokenProvider, this.pollInterval = const Duration(seconds: 45), this.onSwitchWorkspace});

  /// Mở bảng chuyển doanh nghiệp (bấm tên doanh nghiệp ở thanh trên).
  final VoidCallback? onSwitchWorkspace;

  /// Lấy token FCM hiện có để đăng ký push kênh khách (thay được khi test; mặc định đọc từ PushNotificationService).
  final Future<String?> Function()? pushTokenProvider;
  final Duration pollInterval;

  @override
  State<CustomerWorkspaceHome> createState() => _CustomerWorkspaceHomeState();
}

class _CustomerWorkspaceHomeState extends State<CustomerWorkspaceHome> {
  late final CustomerConversationsController _controller;
  int _index = 0;
  bool _opening = false;

  @override
  void initState() {
    super.initState();
    final services = ConnectServices.instance..ensureReady();
    _controller = CustomerConversationsController(chat: services.customerChat, pollInterval: widget.pollInterval)
      ..addListener(_onChanged)
      ..start();
    ConnectLinkInbox.pending.addListener(_consumeLink);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumeLink();
      unawaited(_registerPush());
    });
  }

  Future<void> _registerPush() async {
    // Token FCM thường đã có trước khi phiên khách được khôi phục: đăng ký ngay; token đổi sau đó đi qua
    // PushNotificationService.registerDeviceToken (nhánh phiên khách -> ConnectPushRegistrar).
    try {
      final token = await (widget.pushTokenProvider ?? () async => PushNotificationService.instance.fcmToken)();
      if (token != null && token.isNotEmpty) await ConnectPushRegistrar.instance.register(token);
    } catch (_) {}
  }

  void _onChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    ConnectLinkInbox.pending.removeListener(_consumeLink);
    _controller.removeListener(_onChanged);
    _controller.dispose();
    super.dispose();
  }

  Future<void> _consumeLink() async {
    final link = ConnectLinkInbox.pending.value;
    final id = link?.conversationId;
    if (!mounted || id == null || _opening) return;
    // Link hội thoại của doanh nghiệp KHÁC do vỏ ngoài xử lý (chuyển doanh nghiệp trước).
    final mine = context.read<AuthProvider>().customerSession?.tenantCode.toLowerCase();
    if (link!.tenantCode.isNotEmpty && link.tenantCode != mine) return;
    ConnectLinkInbox.take();
    if (_controller.byId(id) == null) await _controller.reload(silent: true);
    final conv = _controller.byId(id);
    if (conv == null || !mounted) return;
    setState(() => _index = 0);
    await openConversation(conv);
  }

  Future<void> openConversation(ConnectConversation c) async {
    if (_opening) return;
    _opening = true;
    final session = context.read<AuthProvider>().customerSession;
    if (session == null) {
      _opening = false;
      return;
    }
    final services = ConnectServices.instance;
    final backend = ConnectChatThreadBackend(
      repository: services.customerChat,
      conversationId: c.id,
      title: c.title,
      selfId: session.accountId,
      participants: c.participants,
      isGroup: c.isGroup,
      onLeftGroup: () => Navigator.of(context).maybePop(),
    );
    try {
      await Navigator.of(context).push<void>(
        MaterialPageRoute(
          builder: (_) => ChatThreadScreen(
            conversation: connectConversationToChat(c),
            title: c.title,
            subtitle: c.isGroup ? 'connect.chat.members'.tr(args: {'n': c.participants.length}) : null,
            backend: backend,
          ),
        ),
      );
    } finally {
      _opening = false;
      unawaited(_controller.reload(silent: true));
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = context.watch<AuthProvider>().customerSession;
    final titles = ['connect.shell.chats'.tr(), 'connect.shell.notifications'.tr(), 'connect.shell.account'.tr()];
    return Scaffold(
      backgroundColor: ConnectStyle.surface,
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0.5,
        titleSpacing: 16,
        title: InkWell(
          key: const Key('workspaceSwitcher'),
          borderRadius: BorderRadius.circular(10),
          onTap: widget.onSwitchWorkspace,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(titles[_index], style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
                      if ((session?.tenantName ?? '').isNotEmpty)
                        Text(session!.tenantName, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, color: ConnectStyle.muted)),
                    ],
                  ),
                ),
                if (widget.onSwitchWorkspace != null) const Icon(Icons.unfold_more_rounded, size: 20, color: ConnectStyle.muted),
              ],
            ),
          ),
        ),
      ),
      body: IndexedStack(
        index: _index,
        children: [
          CustomerConversationsTab(controller: _controller, onOpen: openConversation),
          CustomerNotificationsTab(
            controller: _controller,
            onOpen: (id) {
              final c = _controller.byId(id);
              if (c != null) openConversation(c);
            },
            active: _index == 1,
          ),
          const CustomerAccountTab(),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        key: const Key('customerNav'),
        selectedIndex: _index,
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        indicatorColor: const Color(0xFFCCFBF1),
        onDestinationSelected: (i) => setState(() => _index = i),
        destinations: [
          NavigationDestination(
            icon: Badge(isLabelVisible: _controller.unreadTotal > 0, label: Text('${_controller.unreadTotal}'), child: const Icon(Icons.chat_bubble_outline_rounded)),
            selectedIcon: const Icon(Icons.chat_bubble_rounded),
            label: titles[0],
          ),
          NavigationDestination(
            icon: Badge(isLabelVisible: _controller.unreadNotifications > 0, label: Text('${_controller.unreadNotifications}'), child: const Icon(Icons.notifications_none_rounded)),
            selectedIcon: const Icon(Icons.notifications_rounded),
            label: titles[1],
          ),
          NavigationDestination(icon: const Icon(Icons.person_outline_rounded), selectedIcon: const Icon(Icons.person_rounded), label: titles[2]),
        ],
      ),
    );
  }
}
