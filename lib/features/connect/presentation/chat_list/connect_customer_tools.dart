import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';
import 'package:power_quality_analysis/core/theme/web_theme/web_palette.g.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/connect_crm_services.dart';
import '../../data/connect_extensions.dart';
import '../../data/connect_inbox_access.dart';
import '../../data/connect_services.dart';
import '../../data/connect_work_api.dart';
import '../crm/connect_promotion_composer_screen.dart';
import '../inbox/connect_customers_screen.dart';
import '../inbox/connect_inbox_view.dart' show ConnectStaffView;
import '../inbox/connect_invite_sheet.dart';
import '../inbox/connect_settings_screen.dart';
import '../inbox/connect_staff_thread.dart';
import '../work/connect_work_hub.dart';

/// Công cụ của màn Khách hàng cũ (đã bỏ), nay ở nút "⋯" cạnh "Mời khách" đầu danh sách khách: danh bạ khách, tin đã lưu, mẫu trả lời
/// nhanh, Liên kết từ chat, thông báo khuyến mãi, cài đặt. Mục nào thiếu quyền / máy chủ chưa có thì ẩn.
class ConnectCustomerTools {
  ConnectCustomerTools._();

  static String _tenant(BuildContext context) {
    try {
      return connectTenantLabel(context.read<AuthProvider>().tenantSlug ?? '');
    } catch (_) {
      return '';
    }
  }

  static Future<void> _open(BuildContext context, String id, {VoidCallback? onChanged, String? messageId}) =>
      openConnectStaffThreadById(context, id, onChanged: onChanged, initialMessageId: messageId);

  static Future<void> directory(BuildContext context, {VoidCallback? onChanged}) =>
      showConnectCustomers(context, tenantName: _tenant(context), onOpenConversation: (id) => _open(context, id, onChanged: onChanged));

  static Future<void> invite(BuildContext context, {VoidCallback? onChanged}) =>
      showConnectInviteSheet(context, tenantName: _tenant(context), onOpenConversation: (id) {
        onChanged?.call();
        return _open(context, id, onChanged: onChanged);
      });

  static Future<void> settings(BuildContext context) async {
    final auth = context.read<AuthProvider>();
    final ok = await ConnectInboxAccess.resolveConfigure(auth, directory: ConnectServices.instance.directory);
    if (!ok || !context.mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => ConnectSettingsScreen(inbox: (ConnectServices.instance..ensureReady()).inbox)));
  }

  /// Hub "Liên kết từ chat": công ty tắt phần Nghiệp vụ (`capabilities.work`) / không có quyền thì không mở (kể cả từ liên kết cũ).
  static Future<void> workHub(BuildContext context, {VoidCallback? onChanged}) async {
    if (await ConnectWork.capabilities() == null || !context.mounted) return;
    await Navigator.of(context).push<void>(MaterialPageRoute(
      builder: (ctx) => ConnectWorkHubScreen(onOpen: (link) => _open(ctx, link.conversationId, onChanged: onChanged, messageId: link.messageId)),
    ));
  }

  /// Mở đúng công cụ của liên kết cũ `/customers?view=` (người gọi đã mở danh sách khách); [ConnectStaffView.inbox] không làm gì thêm.
  static Future<void> openView(BuildContext context, ConnectStaffView view, {VoidCallback? onChanged}) async {
    final auth = context.read<AuthProvider>();
    switch (view) {
      case ConnectStaffView.customers:
        await directory(context, onChanged: onChanged);
      case ConnectStaffView.invite:
        if (ConnectInboxAccess.canInvite(auth)) await invite(context, onChanged: onChanged);
      case ConnectStaffView.settings:
        await settings(context);
      case ConnectStaffView.promotions:
        // Màn tự kiểm quyền `connect.promotion.send`; công ty tắt phần Bán hàng thì không mở.
        if ((await ConnectExtensions.flags()).sales && context.mounted) await openConnectPromotionComposer(context);
      case ConnectStaffView.links:
        await workHub(context, onChanged: onChanged);
      case ConnectStaffView.inbox:
        break;
    }
  }
}

/// Nút "⋯" công cụ khách hàng (cạnh "Mời khách" ở đầu danh sách khách).
class ConnectCustomerToolsButton extends StatefulWidget {
  const ConnectCustomerToolsButton({super.key, this.onChanged, this.staffTools = true, this.onJoin, this.onMerge});

  /// Sau thao tác có thể đổi danh sách (mở hội thoại từ danh bạ / tin đã lưu…): danh sách tải lại.
  final VoidCallback? onChanged;

  /// Công cụ Khách hàng của công ty mình (danh bạ, tin đã lưu, mẫu trả lời…). false = chỉ là khách ở doanh nghiệp khác: chỉ "Nhập link mời".
  final bool staffTools;

  /// "Nhập link mời" (vào doanh nghiệp khác bằng tài khoản ERP); null = không có mục này.
  final Future<void> Function()? onJoin;

  /// "Gộp tài khoản khách" (tài khoản SĐT cũ vào tài khoản ERP, docs/connect-tai-khoan-erp.md 3.6); null = không có.
  final Future<void> Function()? onMerge;

  @override
  State<ConnectCustomerToolsButton> createState() => _ConnectCustomerToolsButtonState();
}

class _ConnectCustomerToolsButtonState extends State<ConnectCustomerToolsButton> {
  bool _canConfigure = false;
  bool _canPromote = false;
  bool _workHub = false;

  @override
  void initState() {
    super.initState();
    // Không có Khách hàng ở công ty mình: không hỏi quyền cấu hình / CRM / Liên kết (các mục đó không hiện).
    if (widget.staffTools) _resolve();
  }

  @override
  void didUpdateWidget(covariant ConnectCustomerToolsButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Danh sách khách vừa bật (tải xong sau khung đầu): giờ mới hỏi.
    if (widget.staffTools && !oldWidget.staffTools) _resolve();
  }

  void _resolve() {
    final auth = context.read<AuthProvider>();
    _canConfigure = ConnectInboxAccess.canConfigureCached(auth);
    ConnectInboxAccess.resolveConfigure(auth, directory: (ConnectServices.instance..ensureReady()).directory).then((ok) {
      if (mounted && ok != _canConfigure) setState(() => _canConfigure = ok);
    }).catchError((Object _) {});
    ConnectCrmServices.instance.staff.capabilities().then((c) {
      final ok = c.crmAvailable && c.canSendPromotions;
      if (mounted && ok != _canPromote) setState(() => _canPromote = ok);
    }).catchError((Object _) {});
    ConnectWork.capabilities().then((caps) {
      if (mounted && (caps != null) != _workHub) setState(() => _workHub = caps != null);
    }).catchError((Object _) {});
  }

  @override
  Widget build(BuildContext context) {
    final changed = widget.onChanged;
    PopupMenuItem<String> item(String value, IconData icon, String label, {String? slot}) => PopupMenuItem<String>(
      key: Key('customerTool_$value'),
      value: value,
      child: Row(
        children: [
          BrandSlotIcon.lucide(slot, icon, size: 19, color: WebPalette.neutral700),
          const SizedBox(width: 12),
          Flexible(child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14.5, color: WebPalette.neutral900))),
        ],
      ),
    );
    return PopupMenuButton<String>(
      key: const Key('customerToolsButton'),
      tooltip: 'connect.inbox.tools'.tr(),
      position: PopupMenuPosition.under,
      color: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      icon: BrandSlotIcon.lucide(MobileIconSlots.connectInboxTools, LucideIcons.ellipsis, color: WebPalette.neutral900, size: 20),
      onSelected: (v) => switch (v) {
        'directory' => unawaited(ConnectCustomerTools.directory(context, onChanged: changed)),
        'saved' => unawaited(openConnectStaffSavedMessages(context, onChanged: changed)),
        'quickReplies' => unawaited(openConnectStaffQuickReplies(context)),
        'links' => unawaited(ConnectCustomerTools.workHub(context, onChanged: changed)),
        'promotions' => unawaited(openConnectPromotionComposer(context)),
        'join' => unawaited(widget.onJoin?.call()),
        'merge' => unawaited(widget.onMerge?.call()),
        _ => unawaited(ConnectCustomerTools.settings(context)),
      },
      itemBuilder: (_) => [
        if (widget.staffTools) ...[
          item('directory', LucideIcons.bookUser, 'connect.customers.directory'.tr(), slot: MobileIconSlots.connectCustomers),
          item('saved', LucideIcons.bookmark, 'Tin nhắn đã lưu', slot: MobileIconSlots.connectToolsSavedMessages),
          item('quickReplies', LucideIcons.zap, 'Mẫu trả lời nhanh', slot: MobileIconSlots.connectToolsQuickReplies),
          if (_workHub) item('links', LucideIcons.link2, 'connect.work.hub_title'.tr(), slot: MobileIconSlots.connectToolsWorkHub),
          if (_canPromote) item('promotions', LucideIcons.megaphone, 'Thông báo khuyến mãi', slot: MobileIconSlots.connectToolsPromotions),
          if (_canConfigure) item('settings', LucideIcons.settings, 'connect.settings.title'.tr(), slot: MobileIconSlots.connectSettings),
        ],
        // Web: mục cuối "Nhập link mời" (dán link / QR / mã của doanh nghiệp khác, vào bằng tài khoản ERP).
        if (widget.onJoin != null) item('join', LucideIcons.link, 'Nhập link mời'),
        if (widget.onMerge != null) item('merge', LucideIcons.merge, 'Gộp tài khoản khách'),
      ],
    );
  }
}
