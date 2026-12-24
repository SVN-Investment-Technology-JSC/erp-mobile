// Mã "Vị trí sử dụng icon" mà app mobile vẽ (web: Super admin → Thư viện icon → Vị trí sử dụng icon, lọc "Có trên mobile").
//
// Nguồn: web `packages/shared/brand-icon/src/lib/mobile-slots.ts`, bản chép ở `tool/mobile-icon-slots.json` (lấy từ web
// `packages/shared/brand-icon/mobile/mobile-icon-slots.json`). Thêm/bớt vị trí: sửa ở web, sinh lại JSON ở web, chép JSON sang
// đây rồi sửa hằng số dưới; test `test/core/theme/mobile_icon_slots_test.dart` báo khi hai bên lệch hoặc code dùng mã lạ.
//
// Mỗi vị trí vẽ bằng `BrandSlotIcon` / `BrandAssetTile`: web chưa gán icon thì giữ icon Lucide (hoặc ảnh) sẵn có, gán rồi thì
// vẽ icon web, tự cập nhật khi manifest đổi.

abstract final class MobileIconSlots {
  // ---- Chỉ có trên mobile (web: nhóm "Ứng dụng di động", nhãn Mobile) ----
  static const accountSupport = 'mobile.account.support';
  static const chatCustomers = 'mobile.chat.customers';
  static const chatInternal = 'mobile.chat.internal';
  static const chatWork = 'mobile.chat.work';
  static const connectCustomers = 'mobile.connect.customers';
  static const connectInbox = 'mobile.connect.inbox';
  /// Mã cũ của ô "Mời khách" ở màn hình chính (đã bỏ). Giữ để cấu hình icon đã lưu không lỗi, KHÔNG vẽ nữa: nút Mời khách dùng
  /// [connectActionInvite] (thống nhất web / mobile / trợ lý). Nằm trong [retired].
  static const connectInvite = 'mobile.connect.invite';
  static const connectSettings = 'mobile.connect.settings';
  static const correspondenceOverview = 'mobile.correspondence.overview';
  static const correspondenceReports = 'mobile.correspondence.reports';
  static const crmCustomers = 'mobile.crm.customers';
  static const crmOverview = 'mobile.crm.overview';
  static const crmReports = 'mobile.crm.reports';
  static const crmSettings = 'mobile.crm.settings';
  static const financeOverview = 'mobile.finance.overview';
  static const financeReports = 'mobile.finance.reports';
  static const homeAttention = 'mobile.home.attention';
  static const homeMetricApps = 'mobile.home.metric-apps';
  static const homeMetricUsers = 'mobile.home.metric-users';
  static const hrmDashboard = 'mobile.hrm.dashboard';
  static const hrmEmployees = 'mobile.hrm.employees';
  static const hrmMyLeave = 'mobile.hrm.my-leave';
  static const hrmPunch = 'mobile.hrm.punch';
  static const inventoryOverview = 'mobile.inventory.overview';
  static const inventoryReports = 'mobile.inventory.reports';
  static const mailArchive = 'mobile.mail.archive';
  static const mailDrafts = 'mobile.mail.drafts';
  static const mailFolder = 'mobile.mail.folder';
  static const mailInbox = 'mobile.mail.inbox';
  static const mailJunk = 'mobile.mail.junk';
  static const mailSent = 'mobile.mail.sent';
  static const mailTrash = 'mobile.mail.trash';
  static const mailUnified = 'mobile.mail.unified';
  static const maintenanceOverview = 'mobile.maintenance.overview';
  static const notificationIdentity = 'mobile.notification.identity';
  static const procedureOverview = 'mobile.procedure.overview';
  static const socialDirectory = 'mobile.social.directory';
  static const socialPending = 'mobile.social.pending';
  static const socialScheduled = 'mobile.social.scheduled';
  static const socialWall = 'mobile.social.wall';
  static const workspaceCustomers = 'mobile.workspace.customers';
  static const workspaceReports = 'mobile.workspace.reports';

  // ---- ERP Connect (web: nhóm "ERP Connect", dùng chung web + mobile; danh sách chung với web/trợ lý) ----
  static const connectGroupCompany = 'connect.group.company';
  static const connectInboxMine = 'connect.inbox.mine';
  static const connectInboxWaiting = 'connect.inbox.waiting';
  static const connectInboxAll = 'connect.inbox.all';
  static const connectInboxDone = 'connect.inbox.done';
  static const connectActionInvite = 'connect.action.invite';
  static const connectActionDone = 'connect.action.done';
  static const connectActionHandover = 'connect.action.handover';
  static const connectActionTransfer = 'connect.action.transfer';
  static const connectActionCreateGroup = 'connect.action.create-group';
  static const connectActionRelink = 'connect.action.relink';
  static const connectActionQrDownload = 'connect.action.qr-download';
  static const connectActionCompanyQr = 'connect.action.company-qr';
  static const connectActionCopyLink = 'connect.action.copy-link';
  static const connectProfileErp = 'connect.profile.erp';
  static const connectProfileCallHistory = 'connect.profile.call-history';
  static const connectMemberMenu = 'connect.member.menu';
  static const connectPortalTabChat = 'connect.portal.tab.chat';
  static const connectPortalTabOrders = 'connect.portal.tab.orders';
  static const connectPortalTabContacts = 'connect.portal.tab.contacts';
  static const connectPortalTabSettings = 'connect.portal.tab.settings';
  static const connectPortalSpaceWork = 'connect.portal.space.work';
  static const connectPortalSpacePersonal = 'connect.portal.space.personal';
  static const connectPortalCall = 'connect.portal.call';
  static const connectPortalVideo = 'connect.portal.video';
  static const connectPortalSettingsProfile = 'connect.portal.settings.profile';
  static const connectPortalSettingsSecurity = 'connect.portal.settings.security';
  static const connectPortalSettingsPrivacy = 'connect.portal.settings.privacy';
  static const connectPortalSettingsCalls = 'connect.portal.settings.calls';
  static const connectPortalSettingsNotify = 'connect.portal.settings.notify';
  static const connectPortalSettingsStorage = 'connect.portal.settings.storage';
  static const connectPortalSettingsLanguage = 'connect.portal.settings.language';
  static const connectPortalSettingsTerms = 'connect.portal.settings.terms';
  static const connectPortalSettingsMethods = 'connect.portal.settings.methods';
  static const connectPortalSettingsDelete = 'connect.portal.settings.delete';
  static const connectPortalSettingsClaim = 'connect.portal.settings.claim';
  static const connectPortalSettingsCompanies = 'connect.portal.settings.companies';
  static const connectCardOrder = 'connect.card.order';
  static const connectCardContract = 'connect.card.contract';
  static const connectCardPaymentTerm = 'connect.card.payment-term';
  static const connectCardWarranty = 'connect.card.warranty';
  static const connectCardPromotion = 'connect.card.promotion';
  static const connectCardReceivable = 'connect.card.receivable';
  static const connectCardProject = 'connect.card.project';
  static const connectCardTask = 'connect.card.task';
  static const connectCardIncident = 'connect.card.incident';

  // ---- Email khôi phục + quên mật khẩu (dùng chung web / mobile / trợ lý) ----
  static const authForgotPassword = 'auth.forgot-password';
  static const profileRecoveryEmail = 'profile.recovery-email';

  // ---- Vị trí web có sẵn, mobile dùng lại cho cùng chức năng (web: nhãn Web + Mobile) ----
  static const brandLogo = 'brand.logo';
  static const dashboardApprovals = 'dashboard.approvals';
  static const dashboardMaintenanceIncidents = 'dashboard.maintenance-incidents';
  static const dashboardProcedureTasks = 'dashboard.procedure-tasks';
  static const headerAssistant = 'header.assistant';
  static const headerNotifications = 'header.notifications';
  static const moduleAssistant = 'module.assistant';
  static const moduleCalendar = 'module.calendar';
  static const moduleChat = 'module.chat';
  static const moduleCorrespondence = 'module.correspondence';
  static const moduleCrm = 'module.crm';
  static const moduleFinance = 'module.finance';
  static const moduleHrm = 'module.hrm';
  static const moduleInventory = 'module.inventory';
  static const moduleMail = 'module.mail';
  static const moduleMaintenance = 'module.maintenance';
  static const moduleProcedure = 'module.procedure';
  static const moduleReport = 'module.report';
  static const moduleShared = 'module.shared';
  static const moduleSocial = 'module.social';
  static const moduleWorkspace = 'module.workspace';
  static const navAccount = 'nav.account';
  static const navAppearance = 'nav.appearance';
  static const navApplications = 'nav.applications';
  static const navAuthorization = 'nav.authorization';
  static const navDashboard = 'nav.dashboard';
  static const navOrganization = 'nav.organization';
  static const navUsers = 'nav.users';
  static const notificationFinance = 'notification.finance';
  static const notificationHrm = 'notification.hrm';
  static const notificationInventory = 'notification.inventory';
  static const notificationMaintenance = 'notification.maintenance';
  static const notificationProcedure = 'notification.procedure';
  static const notificationSocial = 'notification.social';
  static const notificationWorkspace = 'notification.workspace';
  static const shellHome = 'shell.home';
  static const shellLogout = 'shell.logout';
  static const sidebarCorrespondenceArchive = 'sidebar.correspondence.archive';
  static const sidebarCorrespondenceIncoming = 'sidebar.correspondence.incoming';
  static const sidebarCorrespondenceMine = 'sidebar.correspondence.mine';
  static const sidebarCorrespondenceOutgoing = 'sidebar.correspondence.outgoing';
  static const sidebarCorrespondenceTracking = 'sidebar.correspondence.tracking';
  static const sidebarCrmActivities = 'sidebar.crm.activities';
  static const sidebarCrmContracts = 'sidebar.crm.contracts';
  static const sidebarCrmLeads = 'sidebar.crm.leads';
  static const sidebarCrmOpportunities = 'sidebar.crm.opportunities';
  static const sidebarCrmOrders = 'sidebar.crm.orders';
  static const sidebarCrmQuotes = 'sidebar.crm.quotes';
  static const sidebarCrmReceivables = 'sidebar.crm.receivables';
  static const sidebarCrmTasks = 'sidebar.crm.tasks';
  static const sidebarCrmWarranty = 'sidebar.crm.warranty';
  static const sidebarFinanceAccounts = 'sidebar.finance.accounts';
  static const sidebarFinancePayments = 'sidebar.finance.payments';
  static const sidebarFinanceReceipts = 'sidebar.finance.receipts';
  static const sidebarFinanceTransfers = 'sidebar.finance.transfers';
  static const sidebarHrmApprovals = 'sidebar.hrm.approvals';
  static const sidebarHrmAttendanceMonitor = 'sidebar.hrm.attendance-monitor';
  static const sidebarHrmLeave = 'sidebar.hrm.leave';
  static const sidebarHrmMyWork = 'sidebar.hrm.my-work';
  static const sidebarHrmPayroll = 'sidebar.hrm.payroll';
  static const sidebarHrmProfile = 'sidebar.hrm.profile';
  static const sidebarHrmRequests = 'sidebar.hrm.requests';
  static const sidebarHrmTimekeeping = 'sidebar.hrm.timekeeping';
  static const sidebarInventoryAssetsTree = 'sidebar.inventory.assets-tree';
  static const sidebarInventoryCustody = 'sidebar.inventory.custody';
  static const sidebarInventoryStock = 'sidebar.inventory.stock';
  static const sidebarMaintenanceHistory = 'sidebar.maintenance.history';
  static const sidebarMaintenanceMatrix = 'sidebar.maintenance.matrix';
  static const sidebarMaintenanceOccurrences = 'sidebar.maintenance.occurrences';
  static const sidebarMaintenanceSchedules = 'sidebar.maintenance.schedules';
  static const sidebarProcedureRaci = 'sidebar.procedure.raci';
  static const sidebarProcedureWorkspace = 'sidebar.procedure.workspace';
  static const sidebarSharedLibrary = 'sidebar.shared.library';
  static const sidebarSharedNas = 'sidebar.shared.nas';
  static const sidebarSocialBirthday = 'sidebar.social.birthday';
  static const sidebarSocialFeed = 'sidebar.social.feed';
  static const sidebarSocialGroups = 'sidebar.social.groups';
  static const sidebarSocialSaved = 'sidebar.social.saved';
  static const sidebarWorkspaceDocuments = 'sidebar.workspace.documents';
  static const sidebarWorkspaceMyWork = 'sidebar.workspace.my-work';
  static const sidebarWorkspaceProjects = 'sidebar.workspace.projects';
  static const sidebarWorkspaceTasks = 'sidebar.workspace.tasks';

  /// Vị trí chỉ có trên mobile.
  static const Set<String> mobileOnly = {
    accountSupport,
    chatCustomers,
    chatInternal,
    chatWork,
    connectCustomers,
    connectInbox,
    connectInvite,
    connectSettings,
    correspondenceOverview,
    correspondenceReports,
    crmCustomers,
    crmOverview,
    crmReports,
    crmSettings,
    financeOverview,
    financeReports,
    homeAttention,
    homeMetricApps,
    homeMetricUsers,
    hrmDashboard,
    hrmEmployees,
    hrmMyLeave,
    hrmPunch,
    inventoryOverview,
    inventoryReports,
    mailArchive,
    mailDrafts,
    mailFolder,
    mailInbox,
    mailJunk,
    mailSent,
    mailTrash,
    mailUnified,
    maintenanceOverview,
    notificationIdentity,
    procedureOverview,
    socialDirectory,
    socialPending,
    socialScheduled,
    socialWall,
    workspaceCustomers,
    workspaceReports,
  };

  /// Vị trí web dùng chung với mobile.
  static const Set<String> shared = {
    authForgotPassword,
    profileRecoveryEmail,
    connectGroupCompany,
    connectActionInvite,
    connectPortalSettingsProfile,
    connectPortalSettingsSecurity,
    connectPortalSettingsPrivacy,
    connectPortalSettingsCalls,
    connectPortalSettingsNotify,
    connectPortalSettingsStorage,
    connectPortalSettingsLanguage,
    connectPortalSettingsTerms,
    connectPortalSettingsMethods,
    connectPortalSettingsDelete,
    connectPortalSettingsClaim,
    connectPortalSettingsCompanies,
    connectInboxMine,
    connectInboxWaiting,
    connectInboxAll,
    connectInboxDone,
    connectActionDone,
    connectActionHandover,
    connectActionTransfer,
    connectActionCreateGroup,
    connectActionRelink,
    connectActionQrDownload,
    connectActionCompanyQr,
    connectActionCopyLink,
    connectProfileErp,
    connectProfileCallHistory,
    connectMemberMenu,
    connectPortalTabChat,
    connectPortalTabOrders,
    connectPortalTabContacts,
    connectPortalTabSettings,
    connectPortalSpaceWork,
    connectPortalSpacePersonal,
    connectPortalCall,
    connectPortalVideo,
    connectCardOrder,
    connectCardContract,
    connectCardPaymentTerm,
    connectCardWarranty,
    connectCardPromotion,
    connectCardReceivable,
    connectCardProject,
    connectCardTask,
    connectCardIncident,
    brandLogo,
    dashboardApprovals,
    dashboardMaintenanceIncidents,
    dashboardProcedureTasks,
    headerAssistant,
    headerNotifications,
    moduleAssistant,
    moduleCalendar,
    moduleChat,
    moduleCorrespondence,
    moduleCrm,
    moduleFinance,
    moduleHrm,
    moduleInventory,
    moduleMail,
    moduleMaintenance,
    moduleProcedure,
    moduleReport,
    moduleShared,
    moduleSocial,
    moduleWorkspace,
    navAccount,
    navAppearance,
    navApplications,
    navAuthorization,
    navDashboard,
    navOrganization,
    navUsers,
    notificationFinance,
    notificationHrm,
    notificationInventory,
    notificationMaintenance,
    notificationProcedure,
    notificationSocial,
    notificationWorkspace,
    shellHome,
    shellLogout,
    sidebarCorrespondenceArchive,
    sidebarCorrespondenceIncoming,
    sidebarCorrespondenceMine,
    sidebarCorrespondenceOutgoing,
    sidebarCorrespondenceTracking,
    sidebarCrmActivities,
    sidebarCrmContracts,
    sidebarCrmLeads,
    sidebarCrmOpportunities,
    sidebarCrmOrders,
    sidebarCrmQuotes,
    sidebarCrmReceivables,
    sidebarCrmTasks,
    sidebarCrmWarranty,
    sidebarFinanceAccounts,
    sidebarFinancePayments,
    sidebarFinanceReceipts,
    sidebarFinanceTransfers,
    sidebarHrmApprovals,
    sidebarHrmAttendanceMonitor,
    sidebarHrmLeave,
    sidebarHrmMyWork,
    sidebarHrmPayroll,
    sidebarHrmProfile,
    sidebarHrmRequests,
    sidebarHrmTimekeeping,
    sidebarInventoryAssetsTree,
    sidebarInventoryCustody,
    sidebarInventoryStock,
    sidebarMaintenanceHistory,
    sidebarMaintenanceMatrix,
    sidebarMaintenanceOccurrences,
    sidebarMaintenanceSchedules,
    sidebarProcedureRaci,
    sidebarProcedureWorkspace,
    sidebarSharedLibrary,
    sidebarSharedNas,
    sidebarSocialBirthday,
    sidebarSocialFeed,
    sidebarSocialGroups,
    sidebarSocialSaved,
    sidebarWorkspaceDocuments,
    sidebarWorkspaceMyWork,
    sidebarWorkspaceProjects,
    sidebarWorkspaceTasks,
  };

  static const Set<String> all = {...mobileOnly, ...shared};

  /// Mã còn khai (cấu hình cũ có thể đã lưu) nhưng app không vẽ nữa.
  static const Set<String> retired = {connectInvite};

  /// Vị trí icon của phân hệ theo `moduleKey` (như web `moduleSlotId`); null nếu web không có vị trí riêng.
  static String? forModuleKey(String key) => _moduleSlots[key.toLowerCase().replaceAll('_', '-').trim()];

  static const Map<String, String> _moduleSlots = {
    'workspace': moduleWorkspace,
    'hrm': moduleHrm,
    'inventory': moduleInventory,
    'maintenance': moduleMaintenance,
    'finance': moduleFinance,
    'procedure-engine': moduleProcedure,
    'procedure': moduleProcedure,
    'crm': moduleCrm,
    'shared': moduleShared,
    'social': moduleSocial,
    'assistant': moduleAssistant,
    'chat': moduleChat,
    'calendar': moduleCalendar,
    'report': moduleReport,
    'mail': moduleMail,
    'correspondence': moduleCorrespondence,
  };
}
