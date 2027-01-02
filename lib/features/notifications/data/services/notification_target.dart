/// Bộ phân tích thông báo → đích (thuần Dart, không phụ thuộc Flutter để test được).
///
/// Đầu vào là payload của thông báo (FCM `data`, bản ghi chuông, realtime, liên kết mở app): `module`, `category`,
/// `sourceType`, `targetId/sourceId`, `deepLink` (đường dẫn gốc của máy chủ) và `webLink` (máy chủ đã đổi sang đường dẫn
/// màn hình web bằng `notificationDeepLink`). Đầu ra là [NotificationTarget]: màn nào của app và bản ghi nào.
/// [NotificationRouter] chỉ còn việc dựng màn theo đích. Thứ tự xét giữ y như bộ định tuyến cũ.
library;

enum NotificationTargetKind {
  /// Chat công việc/dự án (`/dashboard#chat/work/<id>`): [NotificationTarget.id] = id công việc/dự án.
  workChat,

  /// Nhắc việc trong chat công việc không có id: mở danh sách Chat công việc.
  workChatHub,

  /// Chat nội bộ (`/dashboard#chat/<id>`): [NotificationTarget.id] = conversationId.
  coreChat,

  /// Bài viết Mạng nội bộ: id = postId, [NotificationTarget.openComments].
  socialPost,

  /// Nhóm Mạng nội bộ: id = groupId, view = `requests` | `reports`, reportId.
  socialGroup,

  /// Hàng đợi kiểm duyệt (`/modules/social/pending`): view = tab (`reports`, `rejected`...), reportId.
  socialPending,

  /// Bảng tin Mạng nội bộ.
  socialFeed,

  /// Tài liệu công ty (`/modules/shared#library/<folderId>`): link = liên kết, id = thư mục (nếu có).
  sharedLibrary,

  /// Liên kết Kho NAS (`/modules/shared/nas?share=<thư mục chia sẻ>&path=<đường dẫn>`, dán trong chat/công việc): link = liên kết.
  /// Màn Kho NAS hỏi máy chủ (kiểm quyền) rồi vào đúng thư mục chia sẻ, thư mục, tệp.
  sharedNas,

  /// Khách hàng (ERP Connect, `/customers?conversation=<id>&view=customers|invite|settings`): id = hội thoại, view = màn.
  connectCustomers,

  /// Mail (`/mail?account=<hộp thư>&uid=<thư>`, `core.mail.received`): mở ứng dụng Mail.
  mail,

  /// Lịch biểu (`/calendar?event=<id>&at=`): id = eventId, at.
  calendarEvent,

  /// Điều xe (`/calendar?dispatch=<id>&at=`, đội xe cũ): id = dispatchId (có thể null), at.
  calendarDispatch,

  /// Đăng ký xe (`/calendar?fleetRequest=<id>`): id = requestId. Người duyệt vào hộp duyệt, người đăng ký xem chi tiết.
  calendarFleetRequest,

  /// Tài chính: liên kết `/modules/finance/open/<linkId>` (id = linkId).
  financeOpenLink,

  /// Tài chính: phiếu thu/chi/chuyển (id = voucherId).
  financeVoucher,

  /// Tài chính: tổng quan.
  financeDashboard,

  /// CRM: link = liên kết web `/modules/crm#<view>/<sub>` (null → trang mặc định).
  crm,

  /// Hồ sơ quy trình: id = instanceId (có thể null → danh sách), view = `adjust` khi là `?adjustFrom=`.
  procedure,

  /// Lệnh điều động: id = orderId.
  hrmSecondment,

  /// Duyệt đơn HRM: id = requestId, commentId, employeeName, requestType (`leave`, `overtime`...).
  hrmApproval,

  /// Đơn của tôi: id = requestId, status (`APPROVED`/`REJECTED`), subTab, adjust (`<loại>:<id>`).
  hrmMyRequest,

  /// Phiếu lương (`/modules/hrm/profile?view=payslips&selected=<id>`): id = payslipId.
  payslip,

  /// Hồ sơ cá nhân (`/modules/hrm/profile` không phải phiếu lương).
  hrmProfile,

  /// Quỹ phép.
  leaveBalances,

  /// Chấm công.
  attendance,

  /// Bảo trì: view = `history` | `occurrences` | `schedules` | `dashboard`, id = occurrenceId.
  maintenance,

  /// Kho › Xuất/nhập kho: view = `all` | `pending` | `requests`, id = khoá chứng từ.
  inventoryMovements,

  /// Kho › Lịch sử xuất nhập.
  inventoryTransactions,

  /// Kho › Tồn kho: id = materialId (tồn kho thấp `#stock/<materialId>`), view = `stocktakes` khi là kiểm kê.
  inventoryStock,

  /// Tài sản: tabIndex (0: Tài sản, 1: Cây tài sản), id = mã tài sản.
  inventoryAssets,

  /// Báo cáo kho.
  inventoryReports,

  /// Trang chủ Kho.
  inventoryHome,

  /// Trao đổi dự án Workspace: projectId, messageId.
  workspaceProjectChat,

  /// Nhắc tên/tin mới Workspace (`#my-work/mention/<id>`): messageId (router hỏi máy chủ tin nằm ở dự án nào).
  workspaceMention,

  /// Màn Workspace: tabIndex, projectId, id (work item / việc / lịch theo view), view = `work-item` | `task` |
  /// `calendar` | `project` | `documents`, openProjectChat.
  workspace,

  /// Công văn: id = letterId (null → tổng quan).
  correspondence,

  /// Danh sách ứng dụng doanh nghiệp.
  applications,

  /// Lịch sử hoạt động của chính mình (`/account/activity`; cảnh báo bảo mật `security_alert`).
  myActivity,

  /// Nhật ký hoạt động của mọi người (`/audit[?actorId=]`, chỉ quản trị doanh nghiệp): id = actorId cần lọc.
  auditLog,

  /// Nhật ký cá nhân của nhân viên (`/dashboard#nhat-ky/<bài>[/binh-luan/<id>]`, `connect.staff.notice` kind `personal_social`): id = bài (null =
  /// bảng tin), [NotificationTarget.commentId].
  staffFeed,

  /// Không xác định: trung tâm thông báo.
  notificationCenter,
}

class NotificationTarget {
  /// [view] của đích [NotificationTargetKind.coreChat] mở theo mã chưa rõ loại (`?conversation=<id>`): không phải cuộc nội bộ thì mở hội thoại
  /// khách (máy chủ kiểm quyền; cả hội thoại ở "Chờ nhận", nhóm nhờ "Thêm người").
  static const String anyChatView = 'any';

  final NotificationTargetKind kind;
  final String? id;
  final String? view;
  final String? at;
  final String? projectId;
  final String? messageId;
  final String? commentId;
  final String? reportId;
  final String? employeeName;
  final String? requestType;
  final String? status;
  final String? adjust;
  final String? link;
  final int? tabIndex;
  final bool openComments;
  final bool openProjectChat;

  const NotificationTarget(
    this.kind, {
    this.id,
    this.view,
    this.at,
    this.projectId,
    this.messageId,
    this.commentId,
    this.reportId,
    this.employeeName,
    this.requestType,
    this.status,
    this.adjust,
    this.link,
    this.tabIndex,
    this.openComments = false,
    this.openProjectChat = true,
  });

  @override
  String toString() {
    final parts = <String>[kind.name];
    void add(String key, Object? value) {
      if (value != null) parts.add('$key=$value');
    }

    add('id', id);
    add('view', view);
    add('at', at);
    add('projectId', projectId);
    add('messageId', messageId);
    add('commentId', commentId);
    add('reportId', reportId);
    add('employeeName', employeeName);
    add('requestType', requestType);
    add('status', status);
    add('adjust', adjust);
    add('link', link);
    add('tabIndex', tabIndex);
    if (openComments) parts.add('openComments');
    if (!openProjectChat) parts.add('noProjectChat');
    return 'NotificationTarget(${parts.join(', ')})';
  }
}

class NotificationTargetResolver {
  NotificationTargetResolver._();

  /// Đoạn sau `#stock/` là tab con của Kho hàng, không phải id mặt hàng (web `STOCK_HASH_RESERVED`).
  static const _stockHashReserved = {'goods', 'warehouse', 'serials', 'movements', 'history', 'stocktakes', 'reorder'};

  /// Web `notificationDeepLink` (contracts/realtime): đổi deepLink gốc của server sang đường dẫn màn hình web.
  /// Trả null khi link không hợp lệ hoặc không thuộc màn nào.
  static String? resolveWebLink(String value) {
    if (!value.startsWith('/') || value.startsWith('//') || RegExp(r'\\|%5c', caseSensitive: false).hasMatch(value)) {
      return null;
    }
    final url = Uri.tryParse('https://notification.invalid$value');
    if (url == null || url.host != 'notification.invalid') return null;
    final path = url.path;
    final routes = <(RegExp, String Function(String))>[
      (RegExp(r'^/procedures/instances/([^/]+)$'), (id) => '/modules/procedure#workspace/$id'),
      (RegExp(r'^/workspace/work-items/([^/]+)$'), (id) => '/modules/workspace#my-work/work-item/$id'),
      (RegExp(r'^/workspace/calendar/([^/]+)$'), (id) => '/modules/workspace#my-work/calendar/$id'),
      (RegExp(r'^/workspace/projects/([^/]+)$'), (id) => '/modules/workspace?project=$id#projects'),
      (RegExp(r'^/workspace/documents/([^/]+)$'), (id) => '/modules/workspace#documents/$id'),
      (
        RegExp(r'^/workspace/chat/([^/]+)$'),
        (id) => '/modules/workspace#my-work/mention/${Uri.encodeComponent(url.queryParameters['message'] ?? Uri.decodeComponent(id))}'
      ),
      (RegExp(r'^/hrm/requests/([^/]+)$'), (id) => '/modules/hrm/requests?request=$id'),
      // Phiếu lương là tab của trang Hồ sơ (web 2026-12-05); link cũ `/modules/hrm/payslips?selected=` vẫn nhận.
      (RegExp(r'^/hrm/payslips/([^/]+)$'), (id) => '/modules/hrm/profile?view=payslips&selected=$id'),
      (RegExp(r'^/maintenance/occurrences/([^/]+)$'), (id) => '/modules/maintenance#history/$id'),
      (RegExp(r'^/inventory/materials/([^/]+)$'), (id) => '/modules/inventory#stock/$id'),
      (RegExp(r'^/chat/([^/]+)$'), (id) => '/dashboard#chat/$id'),
      // Kênh khách (ERP Connect): chuông "được phân công / được giao trao đổi / khách mới vào" lưu `/connect/<hội thoại>`.
      (RegExp(r'^/connect/([^/]+)$'), (id) => '/customers?conversation=$id'),
    ];
    for (final (pattern, route) in routes) {
      final match = pattern.firstMatch(path);
      if (match != null) {
        try {
          return route(Uri.encodeComponent(Uri.decodeComponent(match.group(1)!)));
        } catch (_) {
          return null;
        }
      }
    }
    final rest = '${url.hasQuery ? '?${url.query}' : ''}${url.hasFragment ? '#${url.fragment}' : ''}';
    if (path == '/account/security') return '/login';
    if (path == '/settings/modules') return '/applications';
    if (path == '/dashboard' || path == '/calendar') return '$path$rest';
    if (const ['/workspace', '/inventory', '/maintenance'].contains(path)) return '/modules$path$rest';
    if (RegExp(r'^/modules/(procedure|workspace|hrm|finance|inventory|maintenance|social|crm|correspondence|shared)(/|$)')
            .hasMatch(path) ||
        const ['/applications', '/login'].contains(path)) {
      return '$path$rest';
    }
    return null;
  }

  /// Trích xuất id công việc/dự án từ link `/dashboard#chat/work/<id>` hoặc `#chat/work/<id>`.
  static String? extractWorkspaceChatId(String link) {
    if (link.isEmpty) return null;
    final match = RegExp(r'#chat/work/([a-zA-Z0-9_-]+)').firstMatch(link);
    return match?.group(1);
  }

  /// Trích xuất conversationId của chat nội bộ lõi (loại trừ `#chat/work/...`, `#chat/khach...`).
  static String? extractCoreChatId(String link) {
    // `/workspace/chat/<kênh>?message=` là trao đổi dự án Workspace (nhắc tên), không phải chat nội bộ.
    if (link.isEmpty || link.contains('#chat/work/') || link.contains('#chat/join/') || link.contains('/workspace/chat/')) return null;
    if (extractCustomerChatId(link) != null) return null;
    final match = RegExp(r'(?:#chat/|/chat/)([a-zA-Z0-9_-]+)').firstMatch(link);
    final id = match?.group(1);
    if (id == null || id.isEmpty || id.toLowerCase() == 'work') return null;
    return id;
  }

  /// Liên kết tab Khách hàng của khung chat (web, trợ lý `draftsFromConnect`): `#chat/khach` → chuỗi rỗng (chỉ mở tab), `#chat/khach/<id>` → mã
  /// hội thoại khách (cả hội thoại ở "Chờ nhận", nhóm nhờ "Thêm người"; mục phía khách ở doanh nghiệp khác `p~<mã-dn>~<id>`). Không phải: null.
  static String? extractCustomerChatId(String link) {
    if (link.isEmpty) return null;
    final match = RegExp(r'#chat/khach(?:/([^/?#&]*))?(?=$|[/?#&])', caseSensitive: false).firstMatch(link);
    if (match == null) return null;
    return _decode(match.group(1)) ?? '';
  }

  /// `?conversation=<id>` trên trang tổng quan / khung chat (trợ lý máy tính mở theo mã): chưa biết là cuộc nội bộ hay hội thoại khách. Null nếu
  /// không phải.
  static String? extractAnyConversationParam(String link) {
    if (link.isEmpty) return null;
    final path = _path(link);
    if (path != '/dashboard' && path != '/desktop/chat' && path != '/chat') return null;
    return _nonEmpty(_decode(_query(link)['conversation']));
  }

  /// Truy vấn của một đường dẫn tương đối (`/x?a=1#h`) hoặc tuyệt đối; rỗng khi không đọc được.
  static Map<String, String> _query(String link) {
    if (link.isEmpty) return const {};
    final normalized = link.startsWith('http') ? link : 'https://notification.invalid/${link.replaceFirst(RegExp(r'^/+'), '')}';
    try {
      return Uri.parse(normalized).queryParameters;
    } catch (_) {
      return const {};
    }
  }

  static String _path(String link) {
    if (link.isEmpty) return '';
    final normalized = link.startsWith('http') ? link : 'https://notification.invalid/${link.replaceFirst(RegExp(r'^/+'), '')}';
    return Uri.tryParse(normalized)?.path ?? '';
  }

  static String? _decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return Uri.decodeComponent(raw).trim();
    } catch (_) {
      return raw.trim();
    }
  }

  static final RegExp _staffFeedLink = RegExp(r'#nhat-ky(?:/([^/?#&]+)(?:/binh-luan/([^/?#&]+))?)?/?(?=$|[?&])');

  static String? _nonEmpty(String? value) => (value == null || value.trim().isEmpty) ? null : value.trim();

  static NotificationTarget resolve(Map<String, dynamic> data) {
    final type = (data['type'] ?? '').toString().toLowerCase();
    final module = (data['module'] ?? '').toString().toLowerCase();
    final category = (data['category'] ?? '').toString().toLowerCase();
    final sourceType = (data['sourceType'] ?? data['source_type'] ?? '').toString().toLowerCase();
    final rawDeepLink = (data['deepLink'] ?? data['deep_link'] ?? data['link'] ?? data['url'] ?? '').toString().trim();
    final givenWebLink = (data['webLink'] ?? data['web_link'] ?? '').toString().trim();
    // Server lưu deepLink dạng gốc (`/procedures/instances/<id>`, `/workspace/chat/<kênh>?message=`...); web đổi sang
    // đường dẫn màn hình bằng `notificationDeepLink` trước khi mở. Mobile đổi y như vậy rồi định tuyến theo link đó.
    final webLink = givenWebLink.isNotEmpty ? givenWebLink : (resolveWebLink(rawDeepLink) ?? '');
    final deepLink = rawDeepLink.toLowerCase();
    final body = (data['body'] ?? '').toString();
    final webQuery = _query(webLink);

    // 1. targetId: ưu tiên query của webLink (`?request=`, `?id=`, `?code=`), sau đó targetId/sourceId.
    String targetId = (data['targetId'] ?? data['target_id'] ?? data['sourceId'] ?? data['source_id'] ?? '').toString().trim();
    final paramId = webQuery['request'] ?? webQuery['id'] ?? webQuery['code'];
    if (paramId != null && paramId.isNotEmpty) targetId = paramId;

    // 1a. Nhật ký cá nhân của nhân viên (docs/connect-mang-xa-hoi.md mục 13): `/dashboard#nhat-ky/<bài>[/binh-luan/<id>]`. Xét TRƯỚC chat: thông báo
    // mang `module=chat`, `category=customer-chat` và `conversationId` = mã BÀI.
    for (final candidate in [rawDeepLink, webLink]) {
      final feed = _staffFeedLink.firstMatch(candidate);
      if (feed != null) {
        return NotificationTarget(NotificationTargetKind.staffFeed, id: _nonEmpty(_decode(feed.group(1))), commentId: _nonEmpty(_decode(feed.group(2))));
      }
    }
    if ((data['kind'] ?? '').toString() == 'personal_social') {
      final post = _nonEmpty((data['conversationId'] ?? data['conversation_id'])?.toString());
      return NotificationTarget(NotificationTargetKind.staffFeed, id: post);
    }

    // 1b. Nhật ký hoạt động (docs/nhat-ky-hoat-dong.md): cảnh báo bảo mật và liên kết `/account/activity`, `/audit[?actorId=]`.
    for (final candidate in [rawDeepLink, webLink]) {
      final path = _path(candidate).toLowerCase();
      if (path == '/audit' || path.startsWith('/audit/')) {
        final actor = _query(candidate)['actorId'];
        return NotificationTarget(NotificationTargetKind.auditLog, id: actor != null && actor.isNotEmpty ? actor : null);
      }
      if (path == '/account/activity') return const NotificationTarget(NotificationTargetKind.myActivity);
    }
    if (sourceType == 'security_alert') return const NotificationTarget(NotificationTargetKind.myActivity);

    // 2a. Chat công việc `#chat/work/<id>` xét TRƯỚC chat nội bộ (tránh nhầm `work` là conversationId).
    String? workspaceChatId;
    for (final candidate in [webLink, rawDeepLink]) {
      final extracted = extractWorkspaceChatId(candidate);
      if (extracted != null && extracted.isNotEmpty) {
        workspaceChatId = extracted;
        break;
      }
    }

    // 2b. conversationId của chat nội bộ.
    String? conversationId = (data['conversationId'] ?? data['conversation_id'])?.toString().trim();
    if (conversationId == null || conversationId.isEmpty) {
      for (final candidate in [webLink, rawDeepLink]) {
        final extracted = extractCoreChatId(candidate);
        if (extracted != null && extracted.isNotEmpty) {
          conversationId = extracted;
          break;
        }
      }
    }
    if ((conversationId == null || conversationId.isEmpty) &&
        workspaceChatId == null &&
        module == 'chat' &&
        targetId.isNotEmpty &&
        !targetId.contains(':')) {
      conversationId = targetId;
    }

    final linkForMatching = webLink.isNotEmpty ? webLink.toLowerCase() : deepLink;

    // 0. Chat công việc / dự án.
    if (workspaceChatId != null && workspaceChatId.isNotEmpty) {
      return NotificationTarget(NotificationTargetKind.workChat, id: workspaceChatId);
    }
    if (type == 'workspace.chat.reminder.due' || category == 'workspace.chat.reminder.due') {
      return const NotificationTarget(NotificationTargetKind.workChatHub);
    }

    // Khách hàng (ERP Connect): `/customers?conversation=` (thông báo chuông, `/connect/<id>` đã đổi ở trên) hoặc `?view=` (điểm vào tìm nhanh).
    // Xét TRƯỚC chat nội bộ: chuông kênh khách mang `module=chat` và `targetId` = mã hội thoại khách, xét sau thì mở nhầm chat nội bộ.
    for (final candidate in [webLink, rawDeepLink]) {
      if (RegExp(r'^/customers/?(?:[?#]|$)').hasMatch(candidate)) {
        final q = _query(candidate);
        return NotificationTarget(NotificationTargetKind.connectCustomers, id: _nonEmpty(q['conversation']), view: _nonEmpty(q['view']));
      }
    }
    // Tab Khách hàng của khung chat: `/dashboard#chat/khach[/<id>]` (trợ lý, liên kết mới của web).
    for (final candidate in [webLink, rawDeepLink]) {
      final customer = extractCustomerChatId(candidate);
      if (customer != null) return NotificationTarget(NotificationTargetKind.connectCustomers, id: _nonEmpty(customer));
    }
    // `/dashboard?conversation=<id>`: mở theo mã, nội bộ trước, không phải thì hội thoại khách ([NotificationTarget.anyChatView]).
    final dataConversation = (data['conversationId'] ?? data['conversation_id'])?.toString().trim() ?? '';
    if (dataConversation.isEmpty) {
      for (final candidate in [webLink, rawDeepLink]) {
        final any = extractAnyConversationParam(candidate);
        if (any != null) return NotificationTarget(NotificationTargetKind.coreChat, id: any, view: NotificationTarget.anyChatView);
      }
    }

    // 1. Chat nội bộ.
    final isChat = type == 'chat.message' ||
        module == 'chat' ||
        category.contains('chat') ||
        webLink.contains('#chat/') ||
        webLink.contains('/chat') ||
        deepLink.contains('/chat') ||
        (conversationId != null && conversationId.isNotEmpty);
    if (isChat && conversationId != null && conversationId.isNotEmpty) {
      return NotificationTarget(NotificationTargetKind.coreChat, id: conversationId);
    }

    // Mạng nội bộ.
    if (webLink.contains('/modules/social') || module == 'social' || rawDeepLink.contains('/modules/social')) {
      return _social(webLink.contains('/modules/social') ? webLink : rawDeepLink);
    }

    // Liên kết Kho NAS xét TRƯỚC Tài liệu công ty (cùng tiền tố `/modules/shared`).
    for (final candidate in [webLink, rawDeepLink]) {
      if (RegExp(r'^/modules/shared/nas/?(?:[?#]|$)').hasMatch(candidate)) {
        return NotificationTarget(NotificationTargetKind.sharedNas, link: candidate);
      }
    }

    // Tài liệu công ty (`/modules/shared#library/<folderId>`, đường mở của Trợ lý).
    if (webLink.contains('/modules/shared') || module == 'shared' || rawDeepLink.contains('/modules/shared')) {
      final link = webLink.contains('/modules/shared') ? webLink : rawDeepLink;
      return NotificationTarget(NotificationTargetKind.sharedLibrary, link: link);
    }

    // Mail (core): thư mới trong hộp thư của người dùng.
    if (type == 'core.mail.received' || module == 'mail' || sourceType == 'mail_message' || webLink.startsWith('/mail') || rawDeepLink.startsWith('/mail')) {
      final link = webLink.startsWith('/mail') ? webLink : (rawDeepLink.startsWith('/mail') ? rawDeepLink : '');
      final query = _query(link);
      final uid = int.tryParse(query['uid'] ?? data['uid']?.toString() ?? '');
      return NotificationTarget(NotificationTargetKind.mail, id: _nonEmpty(query['account']) ?? _nonEmpty(data['accountId']?.toString()), view: _nonEmpty(query['folder']), at: uid?.toString());
    }

    // Lịch biểu (`/calendar?event=<id>&at=`), điều xe (`/calendar?dispatch=<id>&at=`).
    final isFleetDispatched = type == 'core.calendar-fleet.dispatched' ||
        type == 'core.calendar-fleet.trip-notified' ||
        sourceType == 'calendar_fleet_dispatch' ||
        sourceType == 'calendar_fleet_trip' ||
        sourceType == 'fleet_dispatch';
    // Lịch của Workspace (`workspace.calendar-event.*`, category 'calendar', link `/modules/workspace…#…/calendar/<id>`)
    // thuộc Workspace, không phải Lịch biểu lõi.
    final isWorkspaceLink = module == 'workspace' || webLink.contains('/modules/workspace');
    final isCalendar = !isWorkspaceLink &&
        (isFleetDispatched ||
            module == 'calendar' ||
            category == 'calendar' ||
            category == 'calendar-reminder' ||
            webLink.startsWith('/calendar') ||
            rawDeepLink.startsWith('/calendar'));
    if (isCalendar) {
      final link = webLink.startsWith('/calendar') ? webLink : rawDeepLink;
      final query = _query(link);
      final at = _nonEmpty(query['at']) ?? _nonEmpty(data['at']?.toString());
      // `dispatch` xét TRƯỚC `event`: link điều xe thiếu `type` không được mở như lịch thường. Thông báo điều xe cũ chỉ có
      // `/calendar`: máy chủ gửi `data.eventId` là id lịch điều xe.
      // Đăng ký xe (`core.calendar-fleet.request-notified`): xét trước điều xe, vì cùng loại "Điều xe" nhưng mở đăng ký, không mở chuyến.
      final isFleetRequest = type == 'core.calendar-fleet.request-notified' || sourceType == 'calendar_fleet_request';
      final fleetRequestId = _nonEmpty(query['fleetRequest']) ?? (isFleetRequest ? _nonEmpty(data['requestId']?.toString()) : null);
      if (fleetRequestId != null) {
        return NotificationTarget(NotificationTargetKind.calendarFleetRequest, id: fleetRequestId);
      }
      if (isFleetRequest) return const NotificationTarget(NotificationTargetKind.calendarFleetRequest);
      var dispatchId = _nonEmpty(query['dispatch']);
      if (dispatchId == null && isFleetDispatched) dispatchId = _nonEmpty(data['eventId']?.toString());
      if (dispatchId != null || isFleetDispatched) {
        return NotificationTarget(NotificationTargetKind.calendarDispatch, id: dispatchId, at: at);
      }
      final eventId = _nonEmpty(query['event']) ?? _nonEmpty(data['eventId']?.toString()) ?? _nonEmpty(targetId);
      return NotificationTarget(NotificationTargetKind.calendarEvent, id: eventId, at: at);
    }

    // 1b. Tài chính — TRƯỚC HRM (thông báo duyệt phiếu có category 'approval').
    final isFinance = module == 'finance' ||
        sourceType.startsWith('finance_') ||
        webLink.contains('/modules/finance') ||
        deepLink.contains('/modules/finance');
    if (isFinance) return _finance(targetId, webLink.isNotEmpty ? webLink : deepLink);

    // 1c. CRM — TRƯỚC HRM (thông báo duyệt báo giá có category 'approval').
    if (module == 'crm' || webLink.contains('/modules/crm') || deepLink.contains('/modules/crm')) {
      return NotificationTarget(NotificationTargetKind.crm, link: _crmLink(data));
    }

    // 1d. Quy trình — TRƯỚC HRM.
    final isProcedure = webLink.contains('/modules/procedure') ||
        module == 'procedure' ||
        module == 'procedure-engine' ||
        category.contains('procedure') ||
        sourceType.contains('procedure') ||
        deepLink.contains('/procedure');
    if (isProcedure) {
      final match = RegExp(r'#workspace/([^/?#]+)').firstMatch(webLink);
      final adjustFrom = _nonEmpty(_query(webLink)['adjustFrom']);
      final rawId = match != null ? (_decode(match.group(1)) ?? '') : (adjustFrom ?? targetId);
      final id = rawId.contains(':') ? rawId.split(':').first : rawId;
      return NotificationTarget(
        NotificationTargetKind.procedure,
        id: _nonEmpty(id),
        view: adjustFrom != null ? 'adjust' : null,
      );
    }

    // 1d'. Phân hệ đã rõ (theo `module` của máy chủ hoặc trang của webLink) đi thẳng tới phân hệ đó, TRƯỚC các điều kiện
    // đoán theo category của HRM/Workspace: `workspace.standalone-task.review-requested`, `inventory.document.pending-approval`,
    // `correspondence.letter.step-assigned` có category 'approval' (trước đây bị mở nhầm sang Duyệt đơn HRM);
    // `correspondence.letter.commented` có category 'comment' (trước đây bị mở nhầm sang Workspace).
    final webPath = _path(webLink);
    bool isModule(String name) => module == name || webPath == '/modules/$name' || webPath.startsWith('/modules/$name/');
    if (isModule('correspondence')) {
      return NotificationTarget(
        NotificationTargetKind.correspondence,
        id: _letterId(targetId, webLink.isNotEmpty ? webLink : deepLink, data),
      );
    }
    if (isModule('inventory')) {
      return _inventory(webLink.isNotEmpty ? webLink : deepLink, category, sourceType, linkForMatching);
    }
    if (isModule('maintenance')) return _maintenance(webLink, category, sourceType, linkForMatching, targetId);
    if (isModule('workspace')) return _workspace(data, webLink, category, sourceType);

    // 1e. Điều động nhân viên (`/modules/hrm/secondments?order=<id>`).
    if (webLink.contains('/modules/hrm/secondments') ||
        rawDeepLink.contains('/modules/hrm/secondments') ||
        category.contains('secondment') ||
        sourceType.contains('secondment')) {
      final orderId = _query(webLink.isNotEmpty ? webLink : rawDeepLink)['order'];
      final fallback = targetId.contains(':') ? targetId.split(':').first : targetId;
      return NotificationTarget(NotificationTargetKind.hrmSecondment, id: _nonEmpty(orderId) ?? _nonEmpty(fallback));
    }

    // 1f. Phiếu lương (`/modules/hrm/profile?view=payslips&selected=<id>`, link cũ `/modules/hrm/payslips?selected=`).
    final payslip = _payslip(webLink, rawDeepLink, sourceType, category, targetId);
    if (payslip != null) return payslip;

    // 2. Đơn từ & phê duyệt.
    final isHrmRequestOrApproval = webLink.contains('/modules/hrm/requests') ||
        webLink.contains('/modules/hrm/approvals') ||
        category.contains('approval') ||
        category.contains('request') ||
        sourceType == 'approval' ||
        sourceType == 'request' ||
        sourceType == 'leave' ||
        sourceType == 'overtime' ||
        sourceType == 'business_trip' ||
        sourceType == 'absence' ||
        sourceType == 'trip' ||
        sourceType == 'attendance_correction' ||
        sourceType == 'shift_change' ||
        sourceType == 'advance' ||
        deepLink.contains('/hrm/requests') ||
        deepLink.contains('/hrm/approvals') ||
        deepLink.contains('/requests') ||
        deepLink.contains('/approvals');
    if (isHrmRequestOrApproval) {
      return _hrmRequest(category, sourceType, linkForMatching, targetId, body, webQuery);
    }

    // 3. Lương & thu nhập (bảng lương, hồ sơ).
    final isPayroll = webLink.contains('/modules/hrm/payroll') ||
        webLink.contains('/modules/identity/profile') ||
        category.contains('payroll') ||
        category.contains('payslip') ||
        category == 'payroll_payslip_issued' ||
        sourceType == 'payroll' ||
        sourceType == 'payslip' ||
        sourceType == 'salary' ||
        deepLink.contains('/payroll') ||
        deepLink.contains('/payslip') ||
        deepLink.contains('/income');
    if (isPayroll) return const NotificationTarget(NotificationTargetKind.payslip);
    if (webLink.contains('/modules/hrm/profile')) return const NotificationTarget(NotificationTargetKind.hrmProfile);

    // 4. Quỹ phép.
    final isLeaveBalance = webLink.contains('/modules/hrm/leave-balances') ||
        webLink.contains('/modules/hrm/leave_balances') ||
        category.contains('leave_balance') ||
        sourceType == 'leave_balance' ||
        sourceType == 'annual_leave' ||
        deepLink.contains('/leave-balance') ||
        deepLink.contains('/leave_balance');
    if (isLeaveBalance) return const NotificationTarget(NotificationTargetKind.leaveBalances);

    // 5. Chấm công.
    final isAttendance = webLink.contains('/modules/hrm/attendance') ||
        category.contains('attendance') ||
        category.contains('checkin') ||
        category.contains('checkout') ||
        sourceType == 'attendance' ||
        sourceType == 'timesheet' ||
        deepLink.contains('/attendance') ||
        deepLink.contains('/timesheet');
    if (isAttendance) return const NotificationTarget(NotificationTargetKind.attendance);

    // 7. Bảo trì.
    final isMaintenance = webLink.contains('/modules/maintenance') ||
        module == 'maintenance' ||
        category.contains('maintenance') ||
        sourceType.contains('maintenance') ||
        deepLink.contains('/maintenance');
    if (isMaintenance) return _maintenance(webLink, category, sourceType, linkForMatching, targetId);

    // 8. Kho & tài sản.
    final isInventory = webLink.contains('/modules/inventory') ||
        module == 'inventory' ||
        category.contains('inventory') ||
        sourceType.contains('inventory') ||
        deepLink.contains('/inventory');
    if (isInventory) {
      return _inventory(webLink.isNotEmpty ? webLink : deepLink, category, sourceType, linkForMatching);
    }

    // 9. Đội xe: điều xe nằm trong Lịch biểu (tab Điều xe).
    final isFleet = webLink.contains('/modules/fleet') ||
        module == 'fleet' ||
        category.contains('fleet') ||
        sourceType == 'fleet' ||
        sourceType == 'vehicle' ||
        deepLink.contains('/fleet') ||
        deepLink.contains('/vehicles');
    if (isFleet) return const NotificationTarget(NotificationTargetKind.calendarDispatch);

    // 10. Workspace.
    final isWorkspace = webLink.contains('/modules/workspace') ||
        webLink.contains('/modules/social') ||
        module == 'workspace' ||
        module == 'social' ||
        category.contains('workspace') ||
        category.contains('social') ||
        category.contains('post') ||
        category.contains('comment') ||
        category.contains('task') ||
        sourceType == 'post' ||
        sourceType == 'comment' ||
        sourceType == 'feed' ||
        sourceType == 'task' ||
        linkForMatching.contains('/workspace') ||
        linkForMatching.contains('/social') ||
        linkForMatching.contains('/posts');
    if (isWorkspace) return _workspace(data, webLink, category, sourceType);

    // 11. CRM (theo loại nguồn).
    final isCrm = webLink.contains('/modules/crm') ||
        module == 'crm' ||
        category.contains('crm') ||
        sourceType.contains('crm') ||
        sourceType.contains('lead') ||
        sourceType.contains('customer') ||
        sourceType.contains('quote') ||
        sourceType.contains('deal') ||
        deepLink.contains('/crm');
    if (isCrm) return NotificationTarget(NotificationTargetKind.crm, link: _crmLink(data));

    // 12. Văn thư.
    final isCorrespondence = module == 'correspondence' ||
        module == 'letter' ||
        category.contains('correspondence') ||
        sourceType.contains('correspondence') ||
        sourceType.contains('letter') ||
        webLink.contains('/modules/correspondence') ||
        webLink.contains('/correspondence') ||
        webLink.contains('#letters/') ||
        deepLink.contains('/correspondence') ||
        deepLink.contains('#letters/');
    if (isCorrespondence) {
      return NotificationTarget(
        NotificationTargetKind.correspondence,
        id: _letterId(targetId, webLink.isNotEmpty ? webLink : deepLink, data),
      );
    }

    // Đổi gói phân hệ (`/settings/modules` → `/applications`).
    if (webLink.startsWith('/applications') || module == 'platform' || category == 'entitlement') {
      return const NotificationTarget(NotificationTargetKind.applications);
    }

    return const NotificationTarget(NotificationTargetKind.notificationCenter);
  }

  /// Mạng nội bộ: `/posts/<id>[/comments/<id>]`, `/groups/<id>[/requests|/reports?report=]`,
  /// `/pending[?tab=reports&report=<id> | ?tab=rejected]`, còn lại bảng tin.
  static NotificationTarget _social(String link) {
    final seg = _path(link).split('/').where((p) => p.isNotEmpty).toList();
    final i = seg.indexOf('social');
    final rest = i < 0 ? const <String>[] : seg.sublist(i + 1);
    String? at(int k) => rest.length <= k ? null : _decode(rest[k]);
    final query = _query(link);

    if (rest.isNotEmpty && rest[0] == 'posts' && at(1) != null) {
      return NotificationTarget(NotificationTargetKind.socialPost, id: at(1), openComments: at(2) == 'comments');
    }
    if (rest.isNotEmpty && rest[0] == 'groups' && at(1) != null) {
      return NotificationTarget(
        NotificationTargetKind.socialGroup,
        id: at(1),
        view: at(2),
        reportId: _nonEmpty(query['report']),
      );
    }
    if (rest.isNotEmpty && rest[0] == 'pending') {
      return NotificationTarget(
        NotificationTargetKind.socialPending,
        view: _nonEmpty(query['tab']),
        reportId: _nonEmpty(query['report']),
      );
    }
    return const NotificationTarget(NotificationTargetKind.socialFeed);
  }

  /// Bảo trì: `#history/<id>` → Lịch sử (mở phiếu), còn lại đoán mục theo loại thông báo.
  static NotificationTarget _maintenance(
    String webLink,
    String category,
    String sourceType,
    String linkForMatching,
    String targetId,
  ) {
    final history = RegExp(r'#history(?:/([^/?#]+))?').firstMatch(webLink);
    final view = history != null
        ? 'history'
        : (category.contains('incident') ||
                category.contains('occurrence') ||
                sourceType.contains('incident') ||
                linkForMatching.contains('/occurrences') ||
                linkForMatching.contains('/incidents'))
            ? 'occurrences'
            : (category.contains('schedule') || sourceType.contains('schedule') || linkForMatching.contains('/schedules'))
                ? 'schedules'
                : 'dashboard';
    final occurrenceId = _decode(history?.group(1)) ??
        (sourceType.contains('maintenance') && targetId.isNotEmpty ? _nonEmpty(targetId.split(':').first) : null);
    return NotificationTarget(NotificationTargetKind.maintenance, view: view, id: occurrenceId);
  }

  static NotificationTarget _finance(String targetId, String rawLink) {
    // Liên kết từ hồ sơ quy trình (web open-link-screen): `/modules/finance/open/<linkId>`.
    final openLink = RegExp(r'/modules/finance/open/([^/?#]+)').firstMatch(rawLink);
    if (openLink != null) {
      return NotificationTarget(NotificationTargetKind.financeOpenLink, id: _decode(openLink.group(1)));
    }
    String voucherId = '';
    final match = RegExp(r'/modules/finance/(?:receipts|payments|transfers)/([0-9a-fA-F-]{36})').firstMatch(rawLink);
    if (match != null) voucherId = match.group(1) ?? '';
    if (voucherId.isEmpty && targetId.isNotEmpty) {
      final first = targetId.split(':').first.trim();
      if (RegExp(r'^[0-9a-fA-F-]{36}$').hasMatch(first)) voucherId = first;
    }
    if (voucherId.isNotEmpty) return NotificationTarget(NotificationTargetKind.financeVoucher, id: voucherId);
    return const NotificationTarget(NotificationTargetKind.financeDashboard);
  }

  /// Liên kết CRM có hash (`/modules/crm#<view>/<sub>`), giữ nguyên hoa/thường của id; null → trang mặc định.
  static String? _crmLink(Map<String, dynamic> data) {
    final links = [data['webLink'], data['web_link'], data['deepLink'], data['deep_link'], data['link'], data['url']]
        .where((v) => v != null)
        .map((v) => v.toString().trim())
        .where((v) => v.isNotEmpty);
    for (final link in links) {
      final hash = link.indexOf('#');
      if (link.contains('/modules/crm') && hash >= 0 && hash < link.length - 1) return link;
    }
    return null;
  }

  static NotificationTarget? _payslip(
    String webLink,
    String rawDeepLink,
    String sourceType,
    String category,
    String targetId,
  ) {
    final path = _path(webLink);
    final query = _query(webLink);
    final isProfilePayslips = path == '/modules/hrm/profile' && query['view'] == 'payslips';
    final isLegacyPayslips = path == '/modules/hrm/payslips';
    final raw = RegExp(r'^/hrm/payslips/([^/?#]+)').firstMatch(rawDeepLink);
    final isPayslipSource = sourceType == 'hrm_payslip' || category == 'payslip';
    if (!isProfilePayslips && !isLegacyPayslips && raw == null && !isPayslipSource) return null;
    final id = _nonEmpty(query['selected']) ??
        _decode(raw?.group(1)) ??
        (isPayslipSource && targetId.isNotEmpty && !targetId.contains(':') ? targetId : null);
    return NotificationTarget(NotificationTargetKind.payslip, id: id);
  }

  static NotificationTarget _hrmRequest(
    String category,
    String sourceType,
    String link,
    String targetId,
    String body,
    Map<String, String> webQuery,
  ) {
    final isManagerApproval = category.contains('approval') ||
        category == 'hrm_approval_required' ||
        sourceType == 'approval' ||
        link.contains('/approvals');
    if (isManagerApproval) {
      final match = RegExp(r'của\s+(.*?)\s+đang chờ', caseSensitive: false).firstMatch(body);
      final empName = match?.group(1)?.trim();
      String? reqType;
      if (category.contains('absence') || sourceType == 'absence' || link.contains('absence')) {
        reqType = 'absence';
      } else if (category.contains('trip') || sourceType == 'business_trip' || sourceType == 'trip' || link.contains('trip')) {
        reqType = 'businessTrip';
      } else if (category.contains('leave') || sourceType == 'leave' || link.contains('leave')) {
        reqType = 'leave';
      } else if (category.contains('overtime') ||
          category.contains('ot') ||
          sourceType == 'overtime' ||
          link.contains('overtime') ||
          link.contains('ot')) {
        reqType = 'overtime';
      } else if (category.contains('attendance') || sourceType == 'attendance_correction' || link.contains('attendance')) {
        reqType = 'attendanceCorrection';
      } else if (category.contains('shift') || sourceType == 'shift_change' || link.contains('shift')) {
        reqType = 'shiftChange';
      } else if (category.contains('advance') || sourceType == 'advance' || link.contains('advance')) {
        reqType = 'advance';
      }
      return NotificationTarget(
        NotificationTargetKind.hrmApproval,
        id: _nonEmpty(targetId),
        commentId: _nonEmpty(webQuery['comment']),
        employeeName: _nonEmpty(empName),
        requestType: reqType,
      );
    }

    // Đơn của tôi. `?adjust=<loại>:<id>` (đơn bị huỷ hiệu lực cần lập đơn điều chỉnh).
    final adjust = _nonEmpty(webQuery['adjust']);
    final isApproved = category.contains('approved') || sourceType.contains('approved');
    final isRejected = category.contains('rejected') || sourceType.contains('rejected');
    final status = isApproved ? 'APPROVED' : (isRejected ? 'REJECTED' : null);
    String? requestId = _nonEmpty(targetId);
    if (adjust != null && adjust.contains(':')) requestId = _nonEmpty(adjust.split(':').last);
    return NotificationTarget(
      NotificationTargetKind.hrmMyRequest,
      id: requestId,
      status: status,
      tabIndex: 3,
      adjust: adjust,
      commentId: _nonEmpty(webQuery['comment']),
    );
  }

  /// Kho: đọc hash của link web như `InventoryScreen` (web `movementHashTarget` + `LEGACY_TAB`).
  static NotificationTarget _inventory(String link, String category, String sourceType, String linkForMatching) {
    final hashIndex = link.indexOf('#');
    final parts = hashIndex < 0 ? const <String>[] : link.substring(hashIndex + 1).split('/');
    final head = parts.isNotEmpty ? parts[0] : '';
    String? decoded(int i) => parts.length <= i ? null : _decode(parts[i]);

    NotificationTarget movements(String view, [String? documentKey]) =>
        NotificationTarget(NotificationTargetKind.inventoryMovements, view: view, id: documentKey);

    if (head == 'stock' && parts.length > 1 && parts[1] == 'movements') return movements('all', decoded(2));
    switch (head) {
      case 'documents':
      case 'vouchers':
        return movements('all', decoded(1));
      case 'approvals':
        return movements('pending');
      case 'issue-requests':
        return movements('requests');
      case 'transactions':
        return const NotificationTarget(NotificationTargetKind.inventoryTransactions);
      case 'stock':
        final sub = decoded(1);
        // Tab con của Kho hàng (web `STOCK_HASH_RESERVED`): mở Tồn kho đúng tab con; `#stock/<materialId>` (tồn kho thấp)
        // mở mặt hàng; `#stock/scan/<mã>`... mở Tồn kho.
        if (sub != null && _stockHashReserved.contains(sub)) {
          return NotificationTarget(NotificationTargetKind.inventoryStock, view: sub);
        }
        if (sub != null && parts.length == 2) return NotificationTarget(NotificationTargetKind.inventoryStock, id: sub);
        return const NotificationTarget(NotificationTargetKind.inventoryStock);
      case 'items':
      case 'trade-items':
        return const NotificationTarget(NotificationTargetKind.inventoryStock);
      case 'assets':
        return NotificationTarget(NotificationTargetKind.inventoryAssets, tabIndex: 1, id: decoded(1));
      case 'custody':
        return const NotificationTarget(NotificationTargetKind.inventoryAssets, tabIndex: 0);
      case 'reports':
        return const NotificationTarget(NotificationTargetKind.inventoryReports);
    }
    if (category.contains('document') ||
        category.contains('voucher') ||
        sourceType.contains('document') ||
        linkForMatching.contains('/documents') ||
        linkForMatching.contains('/vouchers')) {
      return movements('all');
    }
    if (category.contains('asset') || sourceType.contains('asset') || linkForMatching.contains('/assets')) {
      return const NotificationTarget(NotificationTargetKind.inventoryAssets, tabIndex: 1);
    }
    return const NotificationTarget(NotificationTargetKind.inventoryHome);
  }

  /// Workspace theo link web: trao đổi dự án (`?project=&message=#projects/chat`), nhắc tên (`#my-work/mention/<id>`),
  /// `#projects/work-item/<id>`, `#my-work/work-item/<id>`, `#tasks[/<id>]`, `#…/calendar/<id>`, `#projects[/project/<id>]`,
  /// `#documents`, `#my-work`.
  static NotificationTarget _workspace(
    Map<String, dynamic> data,
    String webLink,
    String category,
    String sourceType,
  ) {
    final rawLink = (data['webLink'] ?? data['web_link'] ?? data['deepLink'] ?? data['deep_link'] ?? '').toString();
    final chatQuery = rawLink.contains('#projects/chat') ? _query(rawLink) : const <String, String>{};
    final chatProjectId = _nonEmpty(chatQuery['project']);
    if (chatProjectId != null) {
      return NotificationTarget(
        NotificationTargetKind.workspaceProjectChat,
        projectId: chatProjectId,
        messageId: _nonEmpty(chatQuery['message']),
      );
    }
    final mentionId = _mentionMessageId(rawLink);
    if (mentionId != null) {
      return NotificationTarget(NotificationTargetKind.workspaceMention, messageId: mentionId);
    }
    final opened = _workspaceTarget(webLink);
    if (opened != null) return opened;
    if (category == 'mention' && sourceType == 'workspace_chat_message') {
      return const NotificationTarget(NotificationTargetKind.workspace, tabIndex: 2);
    }
    return const NotificationTarget(NotificationTargetKind.workspace, tabIndex: 0);
  }

  static NotificationTarget? _workspaceTarget(String link) {
    if (!link.contains('/modules/workspace')) return null;
    final hashIndex = link.indexOf('#');
    final parts = hashIndex < 0 ? const <String>[''] : link.substring(hashIndex + 1).split('/');
    String? at(int i) => parts.length <= i || parts[i].isEmpty ? null : _decode(parts[i]);
    final project = _nonEmpty(_query(link)['project']);
    final view = at(0);
    final kind = at(1);
    if ((view == 'projects' || view == 'my-work') && kind == 'work-item' && at(2) != null) {
      return NotificationTarget(
        NotificationTargetKind.workspace,
        view: 'work-item',
        tabIndex: view == 'projects' ? 2 : 0,
        projectId: project,
        id: at(2),
      );
    }
    if (view == 'tasks') {
      return NotificationTarget(NotificationTargetKind.workspace, view: 'task', tabIndex: 1, id: at(1));
    }
    if ((view == 'projects' || view == 'my-work') && kind == 'calendar' && at(2) != null) {
      return NotificationTarget(
        NotificationTargetKind.workspace,
        view: 'calendar',
        tabIndex: view == 'projects' ? 2 : 0,
        projectId: project,
        id: at(2),
      );
    }
    if (view == 'projects') {
      return NotificationTarget(
        NotificationTargetKind.workspace,
        view: 'project',
        tabIndex: 2,
        projectId: kind == 'project' ? at(2) : project,
        openProjectChat: false,
      );
    }
    if (view == 'documents') {
      return NotificationTarget(NotificationTargetKind.workspace, view: 'documents', tabIndex: 4, id: at(1));
    }
    if (view == 'my-work' && kind != 'mention') {
      return const NotificationTarget(NotificationTargetKind.workspace, tabIndex: 0);
    }
    return null;
  }

  /// Id tin trong link nhắc tên/tin mới của Workspace: `#my-work/mention/{id}` hoặc `/workspace/chat/{kênh}?message={id}`.
  static String? _mentionMessageId(String link) {
    final hash = RegExp(r'#my-work/mention/([^/?#]+)').firstMatch(link);
    if (hash != null) return _decode(hash.group(1));
    if (link.contains('/workspace/chat/')) {
      final id = _query(link)['message'];
      if (id != null && id.isNotEmpty) return id;
    }
    return null;
  }

  static String? _letterId(String targetId, String rawLink, Map<String, dynamic> data) {
    String letterId = targetId.trim();
    // "<letterId>:<eventType>:<eventId>" hoặc "<letterId>:<kind>:<dueAt>".
    if (letterId.contains(':')) {
      final firstPart = letterId.split(':').first.trim();
      if (firstPart.isNotEmpty && !firstPart.contains('correspondence')) letterId = firstPart;
    }
    if (letterId.isEmpty || letterId == 'correspondence') {
      final payloadId = (data['letterId'] ?? data['letter_id'])?.toString().trim();
      if (payloadId != null && payloadId.isNotEmpty) letterId = payloadId;
    }
    if (letterId.isEmpty || letterId == 'correspondence') {
      final match = RegExp(r'#letters/([a-zA-Z0-9_\-]+)').firstMatch(rawLink) ??
          RegExp(r'/letters/([a-zA-Z0-9_\-]+)').firstMatch(rawLink);
      if (match != null) letterId = match.group(1) ?? '';
    }
    return (letterId.isNotEmpty && letterId != 'correspondence') ? letterId : null;
  }
}
