import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../../core/i18n/app_i18n.dart';
import '../../../../core/utils/app_toast.dart';
import '../../../workspace/data/datasources/workspace_links_api.dart';

import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../connect/data/connect_link_router.dart';
import '../../../connect/domain/connect_links.dart';
import '../../../connect/domain/connect_partner.dart' show ConnectPartnerLinkInbox, ConnectPartnerTarget, parsePartnerAcceptLink;
import '../../../connect/presentation/inbox/connect_inbox_entry.dart';
import '../../../connect/personal/presentation/staff_feed.dart';
import '../../../connect/presentation/inbox/connect_inbox_view.dart' show ConnectStaffView;
import '../../../chat/data/models/chat_group_models.dart' show chatInviteTokenFromLink;
import '../../../chat/data/models/chat_models.dart';
import '../../../chat/presentation/widgets/sheets/chat_join_dialog.dart';
import '../../../hrm/data/models/hrm_models.dart';
import '../models/notification_models.dart';
import '../../../chat/presentation/providers/chat_provider.dart';
import '../../presentation/providers/notification_provider.dart';
import '../../../chat/data/services/chat_list_tab_memory.dart';
import '../../../chat/data/services/chat_service.dart';
import 'notification_target.dart';
import '../../../call/domain/call_launch_inbox.dart';
import '../../../call/domain/meeting_logic.dart';

// Screens
import '../../../attendance/presentation/screens/attendance_screen.dart';
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../../chat/presentation/screens/communication_hub_screen.dart';
import '../../../hrm/presentation/screens/hrm_hub_screen.dart';
import '../../../inventory/presentation/screens/inventory_assets_screen.dart';
import '../../../inventory/presentation/screens/inventory_items_screen.dart';
import '../../../inventory/presentation/screens/inventory_reports_screen.dart';
import '../../../inventory/presentation/screens/inventory_screen.dart';
import '../../../leave_balances/presentation/screens/leave_balances_screen.dart';
import '../../../maintenance/presentation/screens/maintenance_screen.dart';
import '../../../requests/presentation/screens/my_requests_screen.dart';
import '../../presentation/screens/notification_center_screen.dart';
import '../../../procedure/presentation/screens/procedure_screen.dart';
import '../../../home/presentation/screens/enterprise_applications_screen.dart';
import '../../../shared_docs/data/nas_link_service.dart';
import '../../../shared_docs/presentation/shared_documents_screen.dart';
import '../../../shared_docs/presentation/shared_nas_screen.dart';
import '../../../shared_docs/domain/shared_models.dart';
import '../../../social/presentation/widgets/components/social_feed_view.dart';
import '../../../social/presentation/screens/social_post_screen.dart';
import '../../../social/presentation/screens/social_group_screen.dart';
import '../../../social/presentation/screens/social_pending_screen.dart';
import '../../../profile_income/presentation/screens/profile_income_screen.dart';
import '../../../workspace/presentation/screens/workspace_screen.dart';
import '../../../calendar/presentation/screens/calendar_screen.dart';
import '../../../mail/presentation/screens/mail_screen.dart';
import '../../../crm/presentation/crm_nav.dart';
import '../../../crm/presentation/crm_routes.dart';
import '../../../correspondence/presentation/screens/correspondence_letter_detail_screen.dart';
import '../../../correspondence/presentation/screens/correspondence_overview_screen.dart';
import '../../../finance/presentation/finance_routes.dart';
import '../../../finance/presentation/widgets/common/finance_page_guard.dart';
import '../../../finance/presentation/utils/finance_format.dart';
import '../../../finance/presentation/utils/finance_scope.dart';
import '../../../audit/presentation/screens/audit_log_screen.dart';

/// Bộ điều hướng tập trung chuyển màn hình dựa trên dữ liệu sự kiện thông báo (Deep Linking).
/// Phân tích payload → đích ở [NotificationTargetResolver] (thuần, có test); ở đây chỉ dựng màn theo đích.
class NotificationRouter {
  static final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

  /// Trích xuất id công việc/dự án từ link `/dashboard#chat/work/<id>` hoặc `#chat/work/<id>`.
  static String? extractWorkspaceChatId(String link) => NotificationTargetResolver.extractWorkspaceChatId(link);

  /// Id tin cần cuộn tới khi mở chat từ thông báo: `messageId` của push FCM `chat.message`, hoặc `?message=` của link nhắc hẹn
  /// (`/chat/<id>?message=<tin>`); web bỏ `?message=` khi đổi link nên lấy từ link gốc.
  static String? extractChatMessageId(Map<String, dynamic> data) {
    final direct = (data['messageId'] ?? data['message_id'])?.toString().trim() ?? '';
    if (direct.isNotEmpty) return direct;
    for (final key in const ['deepLink', 'deep_link', 'link', 'url', 'webLink', 'web_link']) {
      final raw = data[key]?.toString().trim() ?? '';
      if (raw.isEmpty || !raw.contains('message=')) continue;
      final uri = Uri.tryParse(raw.startsWith('/') ? 'https://x.invalid$raw' : raw);
      final id = uri?.queryParameters['message']?.trim() ?? '';
      if (id.isNotEmpty) return id;
    }
    return null;
  }

  /// Trích xuất conversationId của chat nội bộ lõi (loại trừ `#chat/work/...`).
  static String? extractCoreChatId(String link) => NotificationTargetResolver.extractCoreChatId(link);

  /// Web `notificationDeepLink` (contracts/realtime): đổi deepLink gốc của server sang đường dẫn màn hình web.
  static String? resolveWebLink(String value) => NotificationTargetResolver.resolveWebLink(value);

  /// Thông báo bấm khi app chưa đăng nhập xong (mở từ trạng thái tắt hẳn): giữ lại, mở sau khi đăng nhập.
  static Map<String, dynamic>? _pendingPayload;

  /// Xử lý sự kiện nhấn thông báo khi app đang chạy hoặc mở từ nền/terminated
  static void handleAppNotificationTap(Map<String, dynamic> data) {
    debugPrint('[NotificationRouter] Handling notification tap: $data');
    _handleTap(data);
  }

  static void _handleTap(Map<String, dynamic> data) {
    // Phiên khách: chỉ nhận thông báo của kênh khách (mở hội thoại trong vỏ khách), TUYỆT ĐỐI không mở màn ERP.
    final auth = AuthProvider.instance;
    // Thông báo kênh khách (`connect.*`): chờ app đọc xong phiên (mở từ trạng thái tắt hẳn) rồi chuyển doanh nghiệp + mở hội thoại.
    if (ConnectLink.fromPushData(data) != null) {
      unawaited(_routeConnectPush(data));
      return;
    }
    if (auth?.isCustomerSession == true) {
      ConnectLinkRouter.handlePushData(data, auth: auth);
      return;
    }
    unawaited(_navigateWhenReady(data));
  }

  static Future<void> _routeConnectPush(Map<String, dynamic> data) async {
    final auth = AuthProvider.instance;
    // Đã có phiên thì định tuyến ngay; chưa có (app vừa mở) thì chờ đọc xong phiên đã lưu.
    if (auth != null && !auth.isCustomerSession && !auth.isLoggedIn) {
      try {
        await auth.ready.timeout(const Duration(seconds: 5));
      } catch (_) {}
    }
    ConnectLinkRouter.handlePushData(data, auth: AuthProvider.instance);
  }

  /// Mở thông báo đang chờ (nếu có) khi người dùng đã đăng nhập. Gọi từ [DeepLinkService.flushPendingIfLoggedIn].
  static void flushPendingIfLoggedIn({required bool isLoggedIn}) {
    if (!isLoggedIn) return;
    final pending = _pendingPayload;
    if (pending == null) return;
    _pendingPayload = null;
    handleAppNotificationTap(pending);
  }

  static Future<void> _navigateWhenReady(Map<String, dynamic> data) async {
    // Chờ tối đa 5 giây cho đến khi Navigator tree được mount hoàn chỉnh (đặc biệt khi mở từ trạng thái app đóng hoàn toàn)
    for (int i = 0; i < 25; i++) {
      final state = navigatorKey.currentState;
      final context = navigatorKey.currentContext;
      if (state != null && context != null && context.mounted) {
        // Mở từ trạng thái tắt: phiên đăng nhập đọc từ bộ nhớ máy sau khung hình đầu. Chờ thêm tối đa 3 giây; vẫn chưa
        // đăng nhập thì giữ lại, mở sau khi đăng nhập (không đẩy màn nghiệp vụ lên trên màn đăng nhập).
        for (int j = 0; j < 15 && AuthProvider.instance?.isLoggedIn != true; j++) {
          await Future.delayed(const Duration(milliseconds: 200));
        }
        if (AuthProvider.instance != null && AuthProvider.instance!.isLoggedIn != true) {
          _pendingPayload = data;
          return;
        }
        final ready = navigatorKey.currentContext;
        if (ready == null || !ready.mounted) return;
        await navigateFromPayload(ready, data);
        return;
      }
      await Future.delayed(const Duration(milliseconds: 200));
    }
    debugPrint('[NotificationRouter] Timeout waiting for NavigatorState to become ready');
  }

  /// Điều hướng từ NotificationRecord (khi người dùng bấm vào danh sách thông báo trong app)
  static Future<void> navigateFromRecord(BuildContext context, NotificationRecord record) async {
    try {
      Provider.of<NotificationProvider>(context, listen: false).markAsRead(record.id);
    } catch (_) {}

    final data = <String, dynamic>{
      'notificationId': record.id,
      // Phân hệ gốc của máy chủ (enum của app gộp phân hệ lạ như `crm` vào `hrm`).
      'module': record.rawModule ?? record.module.name,
      'category': record.category,
      'sourceType': record.sourceType,
      'targetId': record.sourceId,
      'sourceId': record.sourceId,
      'deepLink': record.deepLink,
      'title': record.title,
      'body': record.body,
    };

    await navigateFromPayload(context, data);
  }

  /// Điều hướng từ Map payload nhận được từ FCM hoặc Local Notifications
  /// Mã cuộc họp nếu payload là link họp bằng link (`/meet/<mã>` hoặc `https://erp.svndts.com/meet/<mã>`).
  static String? meetingCodeOf(Map<String, dynamic> data) {
    for (final key in const ['deepLink', 'deep_link', 'webLink', 'web_link', 'link', 'url']) {
      final raw = data[key]?.toString().trim() ?? '';
      if (raw.isEmpty) continue;
      final code = parseMeetingCode(raw);
      if (code != null && (raw.startsWith('/') || raw.contains('/meet/') || raw.contains('://meet/'))) return code;
    }
    return null;
  }

  /// Lời mời nhận bằng tài khoản ERP trong thông báo (trang ERP nhận lời mời ở `deepLink`/`webLink`…); null nếu không phải.
  static ConnectPartnerTarget? partnerAcceptInviteOf(Map<String, dynamic> data) {
    for (final key in const ['deepLink', 'deep_link', 'webLink', 'web_link', 'link', 'url']) {
      final invite = parsePartnerAcceptLink(data[key]?.toString() ?? '');
      if (invite != null) return ConnectPartnerTarget.invite(invite);
    }
    return null;
  }

  static Future<void> navigateFromPayload(BuildContext context, Map<String, dynamic> data) async {
    // Tự động đánh dấu đã đọc nếu có notificationId (kể cả thông báo mời họp / tin khách, đi nhánh riêng bên dưới).
    final notificationId = data['notificationId'] ?? data['notification_id'];
    if (notificationId != null && notificationId.toString().isNotEmpty) {
      try {
        Provider.of<NotificationProvider>(context, listen: false).markAsRead(notificationId.toString());
      } catch (_) {}
    }
    // Lời mời vào nhóm của doanh nghiệp khác (đồng nghiệp đang là khách ở đó mời, deepLink `/connect/nhan-loi-moi#<mã-dn>/nhom/<mã>`): luồng nhận
    // lời mời bằng tài khoản ERP có sẵn ("Tham gia <DN>?" → vào / chờ duyệt). Phải đứng trước các nhánh Khách hàng bên dưới.
    final partnerInvite = partnerAcceptInviteOf(data);
    if (partnerInvite != null) {
      ConnectPartnerLinkInbox.deliver(partnerInvite);
      return;
    }
    // Tin khách nhắn (push `connect.inbox.*`) gửi cho nhân viên: mở đúng hội thoại, danh sách chat sang tab con "Khách hàng".
    final inboxConversation = ConnectLink.staffInboxConversationId(data);
    if (inboxConversation != null) {
      openConnectInboxConversation(context, inboxConversation);
      return;
    }
    // Link họp (kể cả thông báo "mời bạn họp trực tuyến", deepLink `/meet/<mã>`): vào màn xem trước mic/camera
    // (nếu chưa có bộ điều khiển cuộc gọi thì giữ tới khi có).
    final meetingCode = meetingCodeOf(data);
    if (meetingCode != null) {
      CallLaunchInbox.putMeeting(meetingCode);
      return;
    }
    // Liên kết mời vào nhóm chat (`/dashboard#chat/join/<mã>`): hộp xem trước rồi tham gia.
    for (final key in const ['deepLink', 'deep_link', 'link', 'url', 'webLink', 'web_link']) {
      final token = chatInviteTokenFromLink(data[key]?.toString() ?? '');
      if (token != null) {
        await showChatJoinDialog(context, token);
        return;
      }
    }
    final target = NotificationTargetResolver.resolve(data);
    debugPrint('[NotificationRouter] $target');

    final nav = Navigator.of(context);
    void push(Widget screen) => nav.push(MaterialPageRoute(builder: (_) => screen));
    Widget socialFeed(SocialFeedView view) =>
        Scaffold(appBar: AppBar(title: Text('home_shell.nav.social'.tr())), body: view);

    switch (target.kind) {
      case NotificationTargetKind.workChat:
        push(CommunicationHubScreen(initialIndex: 1, initialWorkChatId: target.id));
      case NotificationTargetKind.workChatHub:
        push(const CommunicationHubScreen(initialIndex: 1));
      case NotificationTargetKind.coreChat:
        await _openChatConversation(context, target.id!, data, orCustomer: target.view == NotificationTarget.anyChatView);
      case NotificationTargetKind.socialPost:
        push(SocialPostScreen(postId: target.id!, openComments: target.openComments));
      case NotificationTargetKind.socialGroup:
        // Màn nhóm có đủ thẻ Bảng tin / Thông báo / Thành viên / Yêu cầu / Báo cáo (`?report=<id>` tô báo cáo).
        push(SocialGroupScreen(groupId: target.id!, initialSection: socialParseGroupSection(target.view), reportId: target.reportId));
      case NotificationTargetKind.socialPending:
        // `?tab=reports&report=<id>` tô báo cáo, `?tab=rejected` thẻ Bị từ chối (web PendingView).
        push(SocialPendingScreen(initialTab: target.view, reportId: target.reportId));
      case NotificationTargetKind.socialFeed:
        push(socialFeed(const SocialFeedView()));
      case NotificationTargetKind.staffFeed:
        final post = target.id;
        unawaited(post == null ? openStaffFeed(context) : openStaffFeedPost(context, post, commentId: target.commentId));
      case NotificationTargetKind.sharedNas:
        final nas = NasLinkService.instance.parse(target.link ?? '');
        push(nas == null ? const SharedNasScreen() : SharedNasScreen(initialLink: nas));
      case NotificationTargetKind.sharedLibrary:
        push(SharedDocumentsScreen(initialFolderId: sharedFolderIdOfLink(target.link ?? '')));
      case NotificationTargetKind.connectCustomers:
        final convId = target.id;
        if (convId != null) {
          openConnectInboxConversation(context, convId);
        } else {
          openConnectCustomersList(context, view: switch (target.view) {
            'customers' => ConnectStaffView.customers,
            'invite' => ConnectStaffView.invite,
            'settings' => ConnectStaffView.settings,
            'promotions' => ConnectStaffView.promotions,
            'links' => ConnectStaffView.links,
            _ => ConnectStaffView.inbox,
          });
        }
      case NotificationTargetKind.mail:
        push(MailScreen(initialAccountId: target.id, initialFolder: target.view, initialUid: int.tryParse(target.at ?? '')));
      case NotificationTargetKind.calendarEvent:
        push(CalendarScreen(initialEventId: target.id, initialAt: target.at));
      case NotificationTargetKind.calendarDispatch:
        push(CalendarScreen(initialTabIndex: 2, initialDispatchId: target.id, initialAt: target.at));
      case NotificationTargetKind.calendarFleetRequest:
        push(CalendarScreen(initialTabIndex: 2, initialFleetRequestId: target.id));
      case NotificationTargetKind.financeOpenLink:
        await _openFinanceLink(context, target.id!);
      case NotificationTargetKind.financeVoucher:
        await FinanceRoutes.openVoucherDetail(context, target.id!);
      case NotificationTargetKind.financeDashboard:
        await FinanceRoutes.openPage(context, FinancePage.dashboard);
      case NotificationTargetKind.crm:
        // `#tasks/<id>` (duyệt điều chỉnh công nợ): `CrmRoutes.openLink` mở Việc cần xử lý, tô/cuộn tới việc.
        final link = target.link;
        if (link == null || !await CrmRoutes.openLink(context, link)) {
          if (context.mounted) await CrmRoutes.open(context, kCrmDefaultView);
        }
      case NotificationTargetKind.procedure:
        // Màn Quy trình tự mở hồ sơ và làm mới danh sách sau khi xử lý. `?adjustFrom=` (lập hồ sơ điều chỉnh): mở hồ sơ gốc.
        push(ProcedureScreen(initialTab: 1, initialInstanceId: target.id));
      case NotificationTargetKind.hrmSecondment:
        push(HrmHubScreen(initialView: 'secondments', initialSecondmentId: target.id));
      case NotificationTargetKind.hrmApproval:
        push(HrmHubScreen(
          initialView: 'approvals',
          initialRequestId: target.id,
          initialEmployeeName: target.employeeName,
          initialRequestType: HrmRequestType.values.where((t) => t.name == target.requestType).firstOrNull,
          initialCommentId: target.commentId,
        ));
      case NotificationTargetKind.hrmMyRequest:
        push(MyRequestsScreen(
          initialSubTab: target.tabIndex ?? 3,
          initialRequestId: target.id,
          initialStatus: target.status,
          initialAdjust: target.adjust,
          autoOpenDetail: target.adjust == null,
        ));
      case NotificationTargetKind.payslip:
        push(ProfileIncomeScreen(initialTabIndex: 1, initialPayslipId: target.id));
      case NotificationTargetKind.hrmProfile:
        push(const ProfileIncomeScreen());
      case NotificationTargetKind.leaveBalances:
        push(const LeaveBalancesScreen());
      case NotificationTargetKind.attendance:
        push(const AttendanceScreen());
      case NotificationTargetKind.maintenance:
        push(MaintenanceScreen(
          view: target.view ?? 'dashboard',
          initialHistoryId: target.view == 'history' ? target.id : null,
        ));
      case NotificationTargetKind.inventoryMovements:
        push(InventoryItemsScreen(initialTabIndex: 2, initialMovementView: target.view, initialDocumentKey: target.id));
      case NotificationTargetKind.inventoryTransactions:
        push(const InventoryItemsScreen(initialTabIndex: 3));
      case NotificationTargetKind.inventoryStock:
        // Tồn kho thấp `#stock/<materialId>`: mở Kho hàng và chi tiết mặt hàng.
        push(InventoryItemsScreen(initialMaterialId: target.id));
      case NotificationTargetKind.inventoryAssets:
        push(InventoryAssetsScreen(initialTab: target.tabIndex ?? 1));
      case NotificationTargetKind.inventoryReports:
        push(const InventoryReportsScreen());
      case NotificationTargetKind.inventoryHome:
        push(const InventoryScreen());
      case NotificationTargetKind.workspaceProjectChat:
        push(WorkspaceScreen(initialTab: 2, initialProjectId: target.projectId, initialMessageId: target.messageId));
      case NotificationTargetKind.workspaceMention:
        await _openWorkspaceMention(context, nav, target.messageId!);
      case NotificationTargetKind.workspace:
        push(_workspaceScreen(target));
      case NotificationTargetKind.correspondence:
        final letterId = target.id;
        if (letterId != null) {
          CorrespondenceLetterDetailScreen.open(context, letterId);
        } else {
          push(const CorrespondenceOverviewScreen());
        }
      case NotificationTargetKind.applications:
        push(const EnterpriseApplicationsScreen());
      case NotificationTargetKind.myActivity:
        push(const AuditLogScreen(admin: false));
      case NotificationTargetKind.auditLog:
        push(AuditLogScreen(admin: true, initialActorId: target.id ?? ''));
      case NotificationTargetKind.notificationCenter:
        push(const NotificationCenterScreen());
    }
  }

  static WorkspaceScreen _workspaceScreen(NotificationTarget target) {
    final tab = target.tabIndex ?? 0;
    switch (target.view) {
      case 'work-item':
        return WorkspaceScreen(initialTab: tab, initialProjectId: target.projectId, initialWorkItemId: target.id);
      case 'task':
        return WorkspaceScreen(initialTab: 1, initialStandaloneTaskId: target.id);
      case 'calendar':
        return WorkspaceScreen(initialTab: tab, initialProjectId: target.projectId, initialCalendarEventId: target.id);
      case 'project':
        return WorkspaceScreen(initialTab: 2, initialProjectId: target.projectId, openProjectChat: false);
      default:
        return WorkspaceScreen(initialTab: tab);
    }
  }

  /// Nhắc tên/tin mới Workspace: hỏi server tin nằm ở dự án nào (web `getChatMessageLocation`) rồi mở dự án ở tab
  /// Trao đổi, cuộn tới tin.
  static Future<void> _openWorkspaceMention(BuildContext context, NavigatorState nav, String mentionId) async {
    final place = await WorkspaceLinksApi().chatMessageLocation(mentionId);
    final projectId = place.ok ? place.data!['projectId']?.toString() : null;
    if (projectId == null || projectId.isEmpty) {
      if (context.mounted) AppToast.error(context, 'workspace.mention.open_failed'.tr());
      nav.push(MaterialPageRoute(builder: (_) => const WorkspaceScreen(initialTab: 2)));
      return;
    }
    nav.push(MaterialPageRoute(
      builder: (_) => WorkspaceScreen(initialTab: 2, initialProjectId: projectId, initialMessageId: mentionId),
    ));
  }

  /// Liên kết từ hồ sơ quy trình (web open-link-screen): `/modules/finance/open/<linkId>` → tra phiếu rồi mở chi tiết.
  static Future<void> _openFinanceLink(BuildContext context, String linkId) async {
    try {
      final found = await FinanceScope.instance.repository.getVoucherByLink(linkId);
      if (!context.mounted) return;
      await FinanceRoutes.openVoucherDetail(context, found.id);
    } catch (e) {
      FinanceScope.instance.onError(e);
      if (!context.mounted) return;
      AppToast.error(context, 'finance.open_link.error'.tr(args: {'error': financeErrorMessage(e, 'finance.open_link.failed')}));
      await FinanceRoutes.openPage(context, FinancePage.dashboard);
    }
  }

  /// Mở màn hình hội thoại chat tương ứng
  static Future<void> _openChatConversation(
    BuildContext context,
    String conversationId,
    Map<String, dynamic> data, {
    bool orCustomer = false,
  }) async {
    // Mở theo mã chưa rõ loại (`?conversation=<id>` của trợ lý): không phải cuộc nội bộ thì là hội thoại khách (cả "Chờ nhận", nhóm nhờ "Thêm người").
    if (orCustomer) {
      final internal = await ChatService().getConversation(conversationId);
      if (!context.mounted) return;
      if (internal == null) {
        openConnectInboxConversation(context, conversationId);
        return;
      }
    }
    if (!context.mounted) return;
    // Tin nội bộ: danh sách chat về tab con "Nội bộ" (đối xứng với tin khách sang tab "Khách hàng").
    unawaited(ChatListTabMemory.select(ChatListTab.internal));
    final nav = Navigator.of(context);
    ChatConversation? targetConv;

    try {
      final chatProvider = Provider.of<ChatProvider>(context, listen: false);
      for (final conv in chatProvider.conversations) {
        if (conv.id == conversationId) {
          targetConv = conv;
          break;
        }
      }
    } catch (_) {}

    if (targetConv == null) {
      try {
        final list = await ChatService().getConversations();
        for (final conv in list) {
          if (conv.id == conversationId) {
            targetConv = conv;
            break;
          }
        }
      } catch (_) {}
    }
    // Cuộc đã ẩn khỏi danh sách: hỏi riêng cuộc đó để biết loại cuộc / người còn lại / tên nhóm.
    targetConv ??= await ChatService().getConversation(conversationId);

    final fallbackTitle = (data['title'] ?? data['actorName'] ?? data['conversationTitle'] ?? 'Trò chuyện').toString();
    final convToOpen = targetConv ??
        ChatConversation(
          id: conversationId,
          kind: 'direct',
          title: fallbackTitle,
          createdAt: DateTime.now().toIso8601String(),
        );

    nav.push(
      MaterialPageRoute(
        builder: (_) => ChatThreadScreen(
          conversation: convToOpen,
          title: convToOpen.title ?? fallbackTitle,
          initialMessageId: data['type']?.toString() == 'chat.recalled' ? null : extractChatMessageId(data),
        ),
      ),
    );
  }
}
