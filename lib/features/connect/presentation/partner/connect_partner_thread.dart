import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../call/domain/call_source.dart' show partnerCallSourceId;
import '../../../call/presentation/call_source_scope.dart';
import '../../call/connect_call_buttons.dart';
import '../../../chat/presentation/thread/chat_composer_trigger.dart';
import '../../data/api/api_connect_crm.dart';
import '../../data/api/connect_w3_api.dart';
import '../../data/connect_services.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_partner.dart';
import '../../personal/presentation/personal_profile.dart' show openPersonalProfile, personalProfileQuickAction;
import '../../personal/presentation/personal_share_post.dart' show PersonalSharedPostCard;
import '../../personal/presentation/personal_social.dart' show PersonalFeedLook;
import '../../personal/presentation/staff_feed.dart' show StaffFeedAccess, StaffFeedSpace;
import '../chat/connect_conversation_info_parts.dart' show ConnectInfoExtras;
import '../chat/connect_conversation_menu.dart';
import '../shell/customer_inbox_controller.dart';
import '../shell/customer_shell.dart';
import '../w3/connect_customer_plus_menu.dart';
import '../w3/connect_invite_colleagues_screen.dart';
import 'connect_partner_group_invite_screen.dart';

/// Khung chat của tài khoản ERP là KHÁCH ở doanh nghiệp khác (docs/connect-tai-khoan-erp.md): CÙNG khung phía khách với app khách
/// ([openCustomerThread] + [ConnectChatThreadBackend]), mọi lời gọi qua cầu nối `partner/<mã-dn>` bằng phiên ERP. Menu "⋯" có "Tạo nhóm",
/// "Mời đồng nghiệp" và "Họp online" (như web). Gọi thoại/video và vào phòng họp như khách, qua nguồn cuộc gọi cầu nối
/// (`connect-partner/<mã-dn>/calls`, [partnerConnectCallActions]); thẻ cuộc gọi / cuộc họp trong khung cũng đi nguồn đó ([CallSourceScope]).

ConnectPartnerRepository _repo(ConnectPartnerRepository? r) => r ?? (ConnectServices.instance..ensureReady()).partner;

/// API khách (mời đồng nghiệp, tạo nhóm) của doanh nghiệp [tenant] qua cầu nối.
ConnectCustomerW3Api connectPartnerW3Api(ConnectPartnerTenant tenant, {ConnectPartnerRepository? repository}) {
  final repo = _repo(repository);
  return ConnectCustomerW3Api(
    call: (method, path, {data, query}) => repo.call(tenant.tenantCode, method, path, data: data, query: query),
    selfId: tenant.customerId,
  );
}

/// Tên mình trong hội thoại (tên ERP mà doanh nghiệp đó thấy).
String _meName(ConnectPartnerConversation p) {
  for (final x in p.conversation.participants) {
    if (x.id == p.customerId && x.displayName.trim().isNotEmpty) return x.displayName.trim();
  }
  final full = AuthProvider.instance?.fullName?.trim() ?? '';
  return full.isEmpty ? 'Bạn' : full;
}

/// Mục menu "⋯" của khung phía khách qua cầu nối: "Tạo nhóm" (màn 6, có người phụ trách / danh bạ / "Thêm người") và "Mời đồng nghiệp".
List<ChatThreadMenuAction> connectPartnerMenuActions(
  ConnectPartnerConversation p, {
  ConnectPartnerRepository? repository,
  ValueChanged<ConnectConversation>? onGroupCreated,
}) {
  final api = connectPartnerW3Api(p.tenant, repository: repository);
  return [
    ChatThreadMenuAction(
      id: 'partner-new-group',
      label: 'Tạo nhóm',
      icon: LucideIcons.users,
      run: (ctx) async {
        await openConnectCreateGroup(ctx, api: api, meName: _meName(p), onGroupCreated: onGroupCreated);
        return null;
      },
    ),
    // Trong NHÓM: chọn đồng nghiệp trong danh bạ ERP công ty mình để mời vào nhóm này (máy chủ báo chuông từng người, như web "Mời đồng nghiệp" ở thông tin nhóm).
    // Ngoài nhóm: mời đồng nghiệp vào kênh của doanh nghiệp bằng QR / link (màn 5).
    if (p.conversation.isGroup && !p.conversation.isDissolved)
      ChatThreadMenuAction(
        id: 'partner-group-invite',
        label: 'Mời đồng nghiệp vào nhóm',
        icon: LucideIcons.userPlus,
        run: (ctx) async {
          await showConnectPartnerGroupInvite(ctx, repository: _repo(repository), tenantCode: p.tenantCode, conversationId: p.conversation.id);
          return null;
        },
      ),
    ChatThreadMenuAction(
      id: 'partner-invite',
      label: 'Mời đồng nghiệp',
      icon: LucideIcons.userPlus,
      run: (ctx) async {
        await showConnectInviteColleagues(ctx, api: api);
        return null;
      },
    ),
  ];
}

/// Màn thông tin chat 1-1 người quen của nhân viên: "Trang cá nhân" (và bấm ảnh) khi công ty bật Nhật ký (`capabilities.staffFeed`).
ConnectInfoExtras _staffProfileExtras(BuildContext context, ConnectConversation c) {
  final auth = AuthProvider.instance;
  final peer = c.isGroup ? null : c.peerId;
  if (auth == null || peer == null || peer.isEmpty || StaffFeedAccess.cached(auth) != true) return ConnectInfoExtras.none;
  void open() => unawaited(openPersonalProfile(context, StaffFeedSpace.of(auth), peer, name: c.displayTitle, look: PersonalFeedLook.staffErp));
  return ConnectInfoExtras(onAvatarTap: open, quickActions: [personalProfileQuickAction(open)]);
}

/// Mở khung phía khách của [p]. Đóng khung (hoặc có thay đổi trong đó) thì gọi [onChanged] để danh sách tải lại.
Future<void> openConnectPartnerThread(
  BuildContext context,
  ConnectPartnerConversation p, {
  String? initialMessageId,
  VoidCallback? onChanged,
  ConnectPartnerRepository? repository,
}) async {
  final repo = _repo(repository);
  final chat = repo.chatFor(p.tenantCode);
  final navigator = Navigator.of(context);
  void openCreated(ConnectConversation g) {
    onChanged?.call();
    // Nhóm vừa tạo: thay khung đang mở bằng khung của nhóm mới (như web mở `p~<mã-dn>~<id>`).
    unawaited(Future<void>.microtask(() async {
      if (!navigator.mounted) return;
      navigator.pop();
      if (!navigator.mounted) return;
      await openConnectPartnerThread(navigator.context, p.withConversation(g), onChanged: onChanged, repository: repository);
    }));
  }

  // Vùng Cá nhân (chat người quen, nhóm cá nhân): không thẻ ERP / đơn hàng, không mục của doanh nghiệp (tạo nhóm, mời đồng nghiệp, họp);
  // gọi thoại/video qua `connect-partner/ca-nhan/calls` như cầu nối cũ.
  if (p.isPersonal) {
    await openCustomerThread(
      context,
      CustomerThread(session: p.tenant.asThreadSession(displayName: _meName(p)), conversation: p.conversation.copyWith(title: p.realTitle)),
      initialMessageId: initialMessageId,
      source: CustomerThreadSource(
        repository: chat,
        callActions: (_) => [
          ConnectCallButtons(
            conversationId: p.conversation.id,
            title: p.realTitle,
            staffSide: false,
            group: p.conversation.isGroup,
            sourceId: partnerCallSourceId(p.tenantCode),
          ),
        ],
        wrap: (child) => CallSourceScope(sourceId: partnerCallSourceId(p.tenantCode), tenantCode: p.tenantCode, child: child),
        onOpenMessage: (ctx, conversationId, messageId) =>
            openConnectPartnerThreadById(ctx, p.tenantCode, conversationId, messageId: messageId, onChanged: onChanged, repository: repository),
        // Nhật ký của nhân viên: thẻ bài được chia sẻ (bấm mở bài) + "Trang cá nhân" ở màn thông tin 1-1.
        inlineCard: (ctx, m, {required isMe}) => PersonalSharedPostCard.maybe(ctx, StaffFeedSpace.of(AuthProvider.instance), m, isMe: isMe, look: PersonalFeedLook.staffErp),
        infoExtras: _staffProfileExtras,
      ),
    );
    onChanged?.call();
    return;
  }
  await openCustomerThread(
    context,
    CustomerThread(session: p.tenant.asThreadSession(displayName: _meName(p)), conversation: p.conversation.copyWith(title: p.realTitle)),
    initialMessageId: initialMessageId,
    source: CustomerThreadSource(
      repository: chat,
      // Thẻ nghiệp vụ ERP: `chat/erp-refs`, `chat/conversations/:id/erp-cards` có trong danh sách cầu nối.
      cards: ApiConnectErpCardRepository((method, path, {data, query}) => repo.call(p.tenantCode, method, path, data: data, query: query)),
      menuActions: () async => [
        ...connectPartnerMenuActions(p, repository: repository, onGroupCreated: openCreated),
        ...await partnerConnectMeetingActions(tenantCode: p.tenantCode, conversationId: p.conversation.id, title: p.realTitle),
      ],
      callActions: (_) => partnerConnectCallActions(
        tenantCode: p.tenantCode,
        conversationId: p.conversation.id,
        title: p.realTitle,
        isGroup: p.conversation.isGroup,
      ),
      wrap: (child) => CallSourceScope(sourceId: partnerCallSourceId(p.tenantCode), tenantCode: p.tenantCode, child: child),
      onOpenMessage: (ctx, conversationId, messageId) =>
          openConnectPartnerThreadById(ctx, p.tenantCode, conversationId, messageId: messageId, onChanged: onChanged, repository: repository),
    ),
  );
  onChanged?.call();
}

/// Mở hội thoại [conversationId] của doanh nghiệp [tenantCode] (bấm thông báo, link, vừa vào bằng link mời). Không phải doanh nghiệp mình là khách
/// hoặc không còn trong hội thoại: báo ngắn, không mở gì.
Future<bool> openConnectPartnerThreadById(
  BuildContext context,
  String tenantCode,
  String conversationId, {
  String? messageId,
  VoidCallback? onChanged,
  ConnectPartnerRepository? repository,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  ConnectPartnerConversation? p;
  try {
    p = await _repo(repository).conversation(tenantCode, conversationId);
  } catch (_) {
    p = null;
  }
  if (p == null) {
    messenger?.showSnackBar(SnackBar(content: Text('connect.chat.load_failed'.tr()), behavior: SnackBarBehavior.floating));
    return false;
  }
  if (!context.mounted) return false;
  await openConnectPartnerThread(context, p, initialMessageId: messageId, onChanged: onChanged, repository: repository);
  return true;
}

/// Nhấn giữ dòng phía khách: CÙNG menu nhấn giữ với app khách (đọc/chưa đọc, ghim, tắt thông báo, tên gợi nhớ, đổi tên nhóm, ẩn, xoá phía mình).
Future<bool> showConnectPartnerConversationMenu(BuildContext context, ConnectPartnerConversation p, {ConnectPartnerRepository? repository}) =>
    showConnectConversationMenu<Never>(context, repository: _repo(repository).chatFor(p.tenantCode), conversation: p.conversation, staffSide: false, personName: p.realTitle);
