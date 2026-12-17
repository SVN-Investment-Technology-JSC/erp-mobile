import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../../../core/lifecycle/polling_controller.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_workspace_actions.dart';
import '../../domain/connect_links.dart';
import '../auth/connect_qr_scanner.dart';
import '../auth/invite_start_screen.dart';
import '../connect_style.dart';
import 'connect_device_approval.dart';
import 'customer_workspace_home.dart';

/// Vỏ app cho phiên KHÁCH. Phiên khách luôn vào đây, KHÔNG BAO GIỜ dựng `HomeScreen` ERP. Không dùng provider/dịch vụ ERP nào.
///
/// Khách có "ví phiên" gồm nhiều doanh nghiệp: có đúng 1 doanh nghiệp thì vào thẳng; từ 2 doanh nghiệp thì chọn ở màn danh sách
/// (tên + logo + số tin chưa đọc) hoặc chuyển ngay từ thanh trên. Mỗi doanh nghiệp là một [CustomerWorkspaceHome] riêng (khoá theo mã
/// doanh nghiệp) nên chuyển qua lại không lẫn dữ liệu.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key, this.pushTokenProvider, this.pollInterval = const Duration(seconds: 45)});

  final Future<String?> Function()? pushTokenProvider;
  final Duration pollInterval;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

class _CustomerShellState extends State<CustomerShell> {
  PollingController? _unreadTimer;
  bool _handlingLink = false;

  @override
  void initState() {
    super.initState();
    ConnectLinkInbox.pending.addListener(_onLink);
    _unreadTimer = PollingController(name: 'connect_workspaces_unread', interval: widget.pollInterval, onTick: _refreshUnread)..start();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _refreshUnread();
      _autoOpenSingle();
      _onLink();
    });
  }

  @override
  void dispose() {
    _unreadTimer?.dispose();
    ConnectLinkInbox.pending.removeListener(_onLink);
    super.dispose();
  }

  Future<void> _refreshUnread() async {
    if (!mounted) return;
    await ConnectWorkspaceActions(context.read<AuthProvider>()).refreshUnread();
  }

  /// Đúng một doanh nghiệp trong ví: vào thẳng, không qua màn danh sách.
  void _autoOpenSingle() {
    final auth = context.read<AuthProvider>();
    if (auth.customerSession == null && auth.customerWallet.length == 1) {
      unawaited(auth.setActiveWorkspace(auth.customerWallet.first.tenantCode));
    }
  }

  /// Link do vỏ ngoài xử lý: QR đăng nhập thiết bị mới, link mời, link hội thoại của doanh nghiệp khác (chuyển doanh nghiệp rồi mở).
  Future<void> _onLink() async {
    final link = ConnectLinkInbox.pending.value;
    if (!mounted || link == null || _handlingLink) return;
    final auth = context.read<AuthProvider>();
    final active = auth.customerSession?.tenantCode;
    final inWallet = link.tenantCode.isNotEmpty && auth.customerWallet.any((s) => s.tenantCode == link.tenantCode);
    if (link.isDeviceLogin) {
      ConnectLinkInbox.take();
      _handlingLink = true;
      try {
        await approveDeviceLogin(context, auth, link.deviceCode!);
      } finally {
        _handlingLink = false;
      }
      return;
    }
    if (link.isInvite) {
      ConnectLinkInbox.take();
      if (inWallet) {
        await auth.setActiveWorkspace(link.tenantCode); // đã có thẻ của doanh nghiệp này: mở lại, không tạo thẻ mới
      } else {
        await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => InviteStartScreen(tenantCode: link.tenantCode, inviteCode: link.inviteCode)));
      }
      return;
    }
    if (link.conversationId != null && link.tenantCode.isNotEmpty && link.tenantCode != active) {
      ConnectLinkInbox.take();
      if (!inWallet) return;
      await auth.setActiveWorkspace(link.tenantCode);
      // Doanh nghiệp mới đã dựng: đặt lại link để màn của doanh nghiệp đó mở đúng hội thoại.
      WidgetsBinding.instance.addPostFrameCallback((_) => ConnectLinkInbox.pending.value = link);
    }
  }

  Future<void> _addWorkspace() async {
    final raw = await ConnectScanners.scanner.scan(context, title: 'connect.entry.scan_title'.tr(), hint: 'connect.entry.scan_hint'.tr());
    if (raw == null || !mounted) return;
    final link = connectLinkFromScan(raw);
    if (link == null || !link.isInvite) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('connect.entry.bad_link'.tr())));
      return;
    }
    ConnectLinkInbox.pending.value = link;
  }

  Future<void> _showSwitcher() {
    return showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      backgroundColor: Colors.white,
      showDragHandle: true,
      builder: (ctx) => WorkspaceList(
        onPick: (code) async {
          Navigator.pop(ctx);
          await context.read<AuthProvider>().setActiveWorkspace(code);
        },
        onAdd: () {
          Navigator.pop(ctx);
          _addWorkspace();
        },
        shrink: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final session = auth.customerSession;
    if (session == null) {
      return Scaffold(
        backgroundColor: ConnectStyle.surface,
        appBar: AppBar(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          elevation: 0.5,
          title: Text('connect.workspaces.title'.tr(), style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: ConnectStyle.ink)),
        ),
        body: WorkspaceList(
          onPick: (code) => auth.setActiveWorkspace(code),
          onAdd: _addWorkspace,
        ),
      );
    }
    return KeyedSubtree(
      key: ValueKey('workspace:${session.tenantCode}'),
      child: CustomerWorkspaceHome(pushTokenProvider: widget.pushTokenProvider, pollInterval: widget.pollInterval, onSwitchWorkspace: _showSwitcher),
    );
  }
}

/// Danh sách doanh nghiệp của khách: logo (chữ cái đầu), tên, số tin chưa đọc, dấu doanh nghiệp đang mở; bấm để chuyển.
class WorkspaceList extends StatelessWidget {
  const WorkspaceList({super.key, required this.onPick, required this.onAdd, this.shrink = false});
  final void Function(String tenantCode) onPick;
  final VoidCallback onAdd;
  final bool shrink;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final active = auth.customerSession?.tenantCode;
    final unread = auth.customerUnread;
    return ListView(
      shrinkWrap: shrink,
      children: [
        for (final s in auth.customerWallet)
          InkWell(
            key: Key('workspace_${s.tenantCode}'),
            onTap: () => onPick(s.tenantCode),
            child: Container(
              constraints: const BoxConstraints(minHeight: 64),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  ConnectAvatar(name: s.tenantName, size: 44),
                  const SizedBox(width: 12),
                  Expanded(child: Text(s.tenantName, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: ConnectStyle.ink))),
                  if (s.tenantCode == active) const Padding(padding: EdgeInsets.only(left: 6), child: Icon(Icons.check_circle_rounded, color: ConnectStyle.brand, size: 20)),
                  const SizedBox(width: 6),
                  ConnectCountBadge(unread[s.tenantCode] ?? 0),
                ],
              ),
            ),
          ),
        const Divider(height: 1, color: ConnectStyle.line),
        InkWell(
          key: const Key('workspaceAdd'),
          onTap: onAdd,
          child: Container(
            constraints: const BoxConstraints(minHeight: 56),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                const Icon(Icons.add_rounded, color: ConnectStyle.brandDark),
                const SizedBox(width: 12),
                Expanded(child: Text('connect.workspaces.add'.tr(), style: const TextStyle(fontWeight: FontWeight.w600, color: ConnectStyle.brandDark))),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
