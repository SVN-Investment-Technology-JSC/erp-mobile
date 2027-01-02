import '../../personal/presentation/personal_birthdays.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:provider/provider.dart';

import '../../../../core/i18n/app_i18n.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../call/presentation/call_service.dart';
import '../../../chat/data/models/chat_models.dart' show ChatMessage;
import '../../../chat/presentation/screens/chat_thread_screen.dart';
import '../../../notifications/data/services/push_notification_service.dart';
import '../../../chat/presentation/thread/chat_composer_trigger.dart';
import '../../../call/domain/call_models.dart' show CallMedia;
import '../../call/connect_call_buttons.dart';
import '../../call/connect_meetings_screen.dart';
import '../../data/account/connect_account_gateway.dart';
import '../../data/account/connect_device_prefs.dart';
import '../../data/account/connect_media_autosave.dart';
import '../../data/account/connect_settings_api.dart';
import '../../data/connect_brand_themes.dart';
import '../../data/connect_chat_mapper.dart';
import '../../data/connect_crm_services.dart';
import '../../data/connect_push_registrar.dart';
import '../../data/connect_services.dart';
import '../../data/connect_workspace_actions.dart';
import '../../domain/connect_account_models.dart';
import '../../domain/connect_crm_models.dart';
import '../../domain/connect_crm_repository.dart';
import '../../domain/connect_links.dart';
import '../../domain/connect_message_actions.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_repositories.dart';
import '../auth/connect_biometric_offer.dart';
import '../auth/customer_entry_screen.dart';
import '../../../call/domain/call_controller.dart';
import '../auth/connect_email_gate.dart';
import '../auth/connect_recovery_email.dart' show openConnectRecoveryEmail;
import '../auth/invite_start_screen.dart';
import '../chat/connect_chat_thread_backend.dart';
import '../chat/connect_conversation_info_parts.dart' show ConnectInfoExtrasBuilder;
import '../chat/connect_conversation_menu.dart' show ConnectConversationActions;
import '../chat/connect_direct_info_screen.dart';
import '../chat/connect_saved_messages.dart';
import '../chat/connect_message_search.dart' show ConnectSearchSource;
import '../connect_list_tile.dart';
import '../crm/connect_erp_chat_binding.dart';
import '../crm/customer_order_detail.dart' show openCustomerOrderDetail;
import '../customer/cx_theme.dart';
import '../settings/customer_settings_tab.dart';
import '../settings/customer_terms_gate.dart';
import 'connect_device_approval.dart';
import 'customer_calls_tab.dart';
import 'customer_chat_tab.dart';
import 'customer_contacts_tab.dart';
import 'customer_inbox_controller.dart';
import 'customer_shell_slots.dart';
import '../../personal/data/personal_space_controller.dart';
import '../../personal/domain/personal_models.dart' show PersonalFriend, kPersonalTenantCode, kPersonalTenantName;
import '../../personal/presentation/personal_calendar.dart';
import '../../personal/presentation/personal_contacts.dart';
import '../../personal/presentation/personal_invite_landing.dart';
import '../../personal/presentation/personal_profile.dart' show openPersonalProfile;
import '../../personal/presentation/personal_sheets.dart' show CreatePersonalGroupSheet;
import '../../personal/presentation/personal_social.dart';
import '../../personal/presentation/personal_thread.dart';
import 'package:power_quality_analysis/core/theme/web_theme/brand_slot_icons.dart';
import 'package:power_quality_analysis/core/theme/web_theme/mobile_icon_slots.dart';

/// Nút gọi thoại/video trên đầu khung chat của KHÁCH (nối ở `features/connect/call`); null = chưa có gọi.
typedef CustomerCallActions = List<Widget> Function(BuildContext context, CustomerThread thread);

/// Vỏ app cho phiên KHÁCH kiểu ERP, như Zalo: thanh tab dưới Chat / Danh bạ / Cài đặt (docs/connect-chat-nhu-zalo.md mục 5). Phiên khách luôn
/// vào đây, KHÔNG BAO GIỜ dựng `HomeScreen` ERP. Không dùng provider/dịch vụ ERP nào.
///
/// Chat: MỘT danh sách gộp mọi doanh nghiệp trong ví + chat người quen / nhóm cá nhân (vùng Cá nhân, thẻ cá nhân), chip Tất cả | Nhóm | Kênh;
/// mỗi hội thoại mở bằng thẻ của đúng nơi chứa nó, dữ liệu không lẫn. Danh bạ: Bạn bè | Nhóm | Danh bạ máy. Cài đặt (như tab "Cá nhân" của
/// Zalo): ảnh + tên, Lịch, Cuộc gọi, Doanh nghiệp, các mục cài đặt, Đăng xuất.
class CustomerShell extends StatefulWidget {
  const CustomerShell({super.key, this.pushTokenProvider, this.pollInterval = const Duration(seconds: 45), this.personal});

  final Future<String?> Function()? pushTokenProvider;
  final Duration pollInterval;

  /// Vùng Cá nhân (thẻ cá nhân); null = [PersonalSpaceController.instance] (gắn ở `installConnectCustomerIntegration`).
  final PersonalSpaceController? personal;

  /// Số vỏ khách đang dựng (màn bắt đầu dùng để quay về vỏ có sẵn thay vì dựng vỏ mới).
  static int mounted = 0;

  /// Nút gọi thoại/video trên đầu khung chat (mặc định nút gọi Connect; ẩn khi máy chủ tắt gọi). Thay được khi test.
  static CustomerCallActions? callActions = customerCallActions;

  /// Mục menu "⋯" của khung chat khách (mặc định "Họp online" khi doanh nghiệp bật). Thay được khi test.
  static Future<List<ChatThreadMenuAction>> Function(CustomerThread thread)? menuActions = customerThreadMenuActions;

  @override
  State<CustomerShell> createState() => _CustomerShellState();
}

/// Tab của vỏ khách như Zalo: Chat | Danh bạ | Nhật ký | Cài đặt. "Nhật ký" chỉ khi vùng Cá nhân bật (`socialEnabled`); không còn tab Đơn
/// hàng (thẻ đơn hàng vẫn ở trong chat).
enum CustomerTab { chat, contacts, feed, settings }

class _CustomerShellState extends State<CustomerShell> with WidgetsBindingObserver {
  late final CustomerInboxController _inbox;
  late final AuthProvider _auth;
  late final ConnectMediaAutoSave _autoSave;
  PersonalSpaceController? _personal;
  String _walletKey = '';
  CustomerTab _tab = CustomerTab.chat;
  bool _handlingLink = false;
  bool _opening = false;
  ConnectAccountMe? _account;
  List<ConnectAccountCompany> _accountCompanies = const [];
  bool _termsGateOpen = false;
  bool _emailGateOpen = false;

  /// Đã bấm "Để sau" ở bước email bắt buộc (chỉ khi máy chủ chưa gửi được thư): không hỏi lại tới lần mở app sau.
  bool _emailLater = false;

  /// Doanh nghiệp của tài khoản đã thử đổi thẻ để gộp vào danh sách (không thử lại trong phiên này).
  final Set<String> _exchangeTried = {};

  ConnectAccountGateway get _gateway => ConnectAccountGateways.current;

  @override
  void initState() {
    super.initState();
    CustomerShell.mounted++;
    WidgetsBinding.instance.addObserver(this);
    _auth = context.read<AuthProvider>();
    _personal = widget.personal ?? PersonalSpaceController.instance;
    final services = ConnectServices.instance..ensureReady();
    _walletKey = _keyOf(_auth.customerWallet);
    final personal = _personal;
    _inbox = CustomerInboxController(
      wallet: () => _auth.customerWallet,
      repositoryFor: services.customerChatFor,
      personal: personal == null
          ? null
          : CustomerPersonalSource(ensure: personal.ensureSession, session: () => personal.session, repository: () => personal.personalChatRepository),
      pollInterval: widget.pollInterval,
    );
    _inbox.start();
    _inbox.addListener(_onInbox);
    personal?.addListener(_onPersonal);
    _autoSave = ConnectMediaAutoSave(wallet: () => _auth.customerWallet, repositoryFor: services.customerChatFor)..sync();
    _auth.addListener(_onAuth);
    ConnectBrandThemes.instance.addListener(_onBrand);
    _prefetchBrands();
    ConnectLinkInbox.pending.addListener(_onLink);
    // "Đổ chuông khi có cuộc gọi đến" (Cài đặt › Cuộc gọi & họp online) chỉ áp cho phiên khách.
    CallService.ringInAppAllowed = () => !CallService.instance.isCustomer || ConnectDevicePrefs.ringtone;
    unawaited(ConnectDevicePrefs.load());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _ensureActive();
      unawaited(_registerPush());
      unawaited(_loadAccount(gates: true));
      // Sinh nhật bạn bè (dải nhắc trong ngày ở Chat, dòng Sinh nhật ở Danh bạ).
      final p = _personal;
      if (p != null && !p.isBridge) unawaited(p.loadBirthdays());
      // Gợi ý bật Face ID / vân tay một lần sau khi có tài khoản (mẫu màn 10); tự ẩn khi máy không hỗ trợ / đã bật / đã từ chối.
      unawaited(ConnectBiometricOffer.showIfPending(context));
      _onLink();
    });
  }

  @override
  void dispose() {
    CustomerShell.mounted--;
    WidgetsBinding.instance.removeObserver(this);
    _auth.removeListener(_onAuth);
    ConnectBrandThemes.instance.removeListener(_onBrand);
    ConnectLinkInbox.pending.removeListener(_onLink);
    _inbox.removeListener(_onInbox);
    _personal?.removeListener(_onPersonal);
    _inbox.dispose();
    _autoSave.dispose();
    _stopWaitingCall();
    super.dispose();
  }

  void _onBrand() {
    if (mounted) setState(() {});
  }

  /// Vùng Cá nhân đổi (trang chính / phiên mới): tab "Nhật ký" hiện / ẩn theo `socialEnabled`.
  bool _socialShown = false;

  /// Đã mở tab Nhật ký ít nhất một lần (giữ bảng tin khi chuyển tab).
  bool _feedOpened = false;
  void _onPersonal() {
    final on = _personal?.socialEnabled ?? false;
    if (on == _socialShown || !mounted) return;
    setState(() {
      _socialShown = on;
      if (!on && _tab == CustomerTab.feed) _tab = CustomerTab.chat;
    });
  }

  /// Tab đang hiện theo thứ tự thanh dưới.
  List<CustomerTab> get _visibleTabs => [
    CustomerTab.chat,
    CustomerTab.contacts,
    if (_personal?.socialEnabled ?? false) CustomerTab.feed,
    CustomerTab.settings,
  ];

  /// Quay lại app: đọc lại `account/me` (thoả thuận mới, màn "Cập nhật email").
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) unawaited(_loadAccount(gates: true));
  }

  /// Màu của các doanh nghiệp trong ví (ô logo ở danh sách doanh nghiệp; mở doanh nghiệp không phải chờ).
  void _prefetchBrands() {
    for (final s in _auth.customerWallet) {
      unawaited(ConnectBrandThemes.instance.ensure(s.tenantCode));
    }
  }

  static String _keyOf(List<CustomerSession> wallet) => (wallet.map((s) => s.tenantCode).toList()..sort()).join(',');

  void _onAuth() {
    final key = _keyOf(_auth.customerWallet);
    if (key == _walletKey) return;
    _walletKey = key;
    _prefetchBrands();
    _inbox.walletChanged();
    _autoSave.sync();
    _ensureActive();
    unawaited(_registerPush());
    unawaited(_loadAccount());
  }

  /// Danh sách chat đổi: KHÔNG dựng lại cả vỏ — chỉ phần nghe [_inbox] (tab Chat, Cài đặt), số chưa đọc ([CustomerInboxController.unreadListenable])
  /// và nhóm cá nhân ([CustomerInboxController.personalGroupsListenable]) tự dựng lại.
  void _onInbox() {
    if (!mounted) return;
    // Số chưa đọc theo doanh nghiệp (thông báo, danh sách doanh nghiệp) lấy luôn từ danh sách, không gọi thêm máy chủ.
    if (!_inbox.loading) unawaited(_auth.updateCustomerWallet(unread: _inbox.unreadByTenant));
  }

  /// Luôn có MỘT doanh nghiệp "đang mở" (thẻ mặc định cho Cài đặt, push, duyệt thiết bị).
  void _ensureActive() {
    if (_auth.customerSession == null && _auth.customerWallet.isNotEmpty) {
      unawaited(_auth.setActiveWorkspace(_auth.customerWallet.first.tenantCode));
    }
  }

  /// Phiên tài khoản (nếu có): hồ sơ cho Cài đặt + doanh nghiệp đã nối nhưng chưa mở trên máy này (đổi thẻ để gộp vào danh sách chat).
  /// [gates]: lúc MỞ / VÀO LẠI app — mới hiện màn Thoả thuận / "Cập nhật email" (đổi doanh nghiệp, tải lại hồ sơ thì không).
  Future<void> _loadAccount({bool gates = false}) async {
    if (!_gateway.hasAccount) {
      if (_account != null && mounted) {
        setState(() {
          _account = null;
          _accountCompanies = const [];
        });
      }
      return;
    }
    try {
      final me = await _gateway.me();
      var companies = me?.companies ?? const <ConnectAccountCompany>[];
      if (me != null && companies.isEmpty) companies = await _gateway.companies();
      if (!mounted) return;
      setState(() {
        _account = me;
        _accountCompanies = companies;
      });
      if (me != null && me.account.language != context.read<AppI18n>().locale.languageCode) {
        unawaited(context.read<AppI18n>().setLocale(Locale(me.account.language)));
      }
      final terms = me?.terms;
      if (gates && me != null && me.termsOutdated && terms != null) {
        unawaited(_termsGate(terms));
      } else if (gates && me != null && me.account.needsRecoveryEmail) {
        unawaited(_emailGate());
      }
      unawaited(_syncAccountCompanies(companies));
    } catch (_) {}
  }

  /// Danh sách chat gộp MỌI doanh nghiệp của tài khoản: doanh nghiệp đã nối nhưng chưa có thẻ trên máy thì đổi thẻ tài khoản lấy thẻ doanh nghiệp
  /// (`account/companies/:mã/token`) rồi cất vào ví (không đổi doanh nghiệp đang mở). Lỗi (bị khoá…) bỏ qua, không thử lại trong phiên.
  Future<void> _syncAccountCompanies(List<ConnectAccountCompany> companies) async {
    for (final c in companies) {
      // Đã đăng xuất / rời vỏ giữa chừng: không nạp lại thẻ nào.
      if (!mounted || !_gateway.hasAccount || _auth.customerWallet.isEmpty) return;
      if (c.status != 'active' || _auth.customerWallet.any((s) => s.tenantCode == c.tenantCode) || !_exchangeTried.add(c.tenantCode)) continue;
      try {
        final session = await _gateway.exchange(c.tenantCode);
        if (!mounted || !_gateway.hasAccount || _auth.customerWallet.isEmpty || session.tenantCode != c.tenantCode) continue;
        await _auth.addWalletSession(session, activate: false);
      } catch (_) {}
    }
  }

  /// Thoả thuận đổi phiên bản / chưa từng đồng ý (Luật BVDLCN 2025): chặn bằng màn Thoả thuận; "Không đồng ý" = đăng xuất.
  Future<void> _termsGate(ConnectAccountTerms terms) async {
    if (_termsGateOpen || !mounted) return;
    _termsGateOpen = true;
    try {
      final agreed = await showConnectTermsGate(
        context,
        terms: terms,
        accept: (version) => ConnectSettingsApis.current.acceptTerms(version),
        decline: _logout,
      );
      if (agreed && mounted) await _loadAccount(gates: true);
    } finally {
      _termsGateOpen = false;
    }
  }

  /// Tài khoản cũ chưa có email khôi phục đã xác nhận: màn "Cập nhật email" (mã 6 số) khi mở / vào lại app ([ConnectEmailGate]). Không chặn
  /// tin nhắn / cuộc gọi; đang gọi thì chờ cuộc gọi xong; máy chủ báo chưa gửi được thư thì đóng và thôi nhắc. Xác nhận xong đọc lại hồ sơ.
  Future<void> _emailGate() async {
    if (_emailGateOpen || _emailLater || _termsGateOpen || !mounted) return;
    await ConnectEmailGate.load();
    final me = _account;
    if (!mounted || _emailGateOpen || me == null || !ConnectEmailGate.wanted(me.account)) return;
    if (ConnectEmailGate.callBusy(CallService.instance.controller.value)) {
      _waitCallThenEmailGate();
      return;
    }
    _emailGateOpen = true;
    try {
      final email = await openConnectRecoveryEmail(context, required: true, onMailUnavailable: () => unawaited(ConnectEmailGate.markMailUnavailable()));
      if (!mounted) return;
      if (email == null) {
        _emailLater = true;
      } else {
        await _loadAccount();
      }
    } finally {
      _emailGateOpen = false;
    }
  }

  /// Chờ cuộc gọi đang có (đổ chuông / đang nói / màn kết thúc) xong rồi mới mở màn "Cập nhật email".
  bool _emailAfterCall = false;
  CallController? _watchedCall;

  void _waitCallThenEmailGate() {
    if (_emailAfterCall) return;
    _emailAfterCall = true;
    CallService.instance.controller.addListener(_onCallChanged);
    _watchCall(CallService.instance.controller.value);
  }

  void _watchCall(CallController? c) {
    if (identical(c, _watchedCall)) return;
    _watchedCall?.removeListener(_onCallChanged);
    _watchedCall = c;
    c?.addListener(_onCallChanged);
  }

  void _onCallChanged() {
    if (!_emailAfterCall) return;
    final c = CallService.instance.controller.value;
    _watchCall(c);
    if (ConnectEmailGate.callBusy(c)) return;
    _stopWaitingCall();
    // Không mở route ngay trong lúc bộ điều khiển cuộc gọi đang báo thay đổi.
    unawaited(Future<void>.microtask(() {
      if (mounted) return _emailGate();
    }));
  }

  void _stopWaitingCall() {
    if (!_emailAfterCall && _watchedCall == null) return;
    _emailAfterCall = false;
    CallService.instance.controller.removeListener(_onCallChanged);
    _watchedCall?.removeListener(_onCallChanged);
    _watchedCall = null;
  }

  Future<void> _registerPush() async {
    // Token FCM thường đã có trước khi phiên khách được khôi phục: đăng ký ngay với MỌI doanh nghiệp; token đổi sau đó đi qua
    // PushNotificationService.registerDeviceToken (nhánh phiên khách -> ConnectPushRegistrar).
    try {
      final token = await (widget.pushTokenProvider ?? () async => PushNotificationService.instance.fcmToken)();
      if (token != null && token.isNotEmpty) await ConnectPushRegistrar.instance.register(token);
    } catch (_) {}
  }

  /// Link do vỏ khách xử lý: QR đăng nhập thiết bị mới, link mời (doanh nghiệp mới -> màn bắt đầu; đã kết nối -> mở chat), link của vùng Cá nhân
  /// (`/ca-nhan/moi|nhom/<mã>`, hội thoại người quen từ thông báo), link hội thoại (push) của doanh nghiệp bất kỳ trong ví.
  Future<void> _onLink() async {
    final link = ConnectLinkInbox.pending.value;
    if (!mounted || link == null || _handlingLink) return;
    _handlingLink = true;
    try {
      ConnectLinkInbox.take();
      if (link.isDeviceLogin) {
        await approveDeviceLogin(context, _auth, link.deviceCode!);
        return;
      }
      if (PersonalSpaceController.isPersonalTenant(link.tenantCode)) {
        await _onPersonalLink(link);
        return;
      }
      final inWallet = link.tenantCode.isNotEmpty && _auth.customerWallet.any((s) => s.tenantCode == link.tenantCode);
      if (link.isInvite && !inWallet) {
        await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => InviteStartScreen(tenantCode: link.tenantCode, inviteCode: link.inviteCode)));
        return;
      }
      if (link.tenantCode.isNotEmpty && !inWallet) return;
      // Link phòng họp `/<mã-dn>/hop/<id>` (Sao chép link của cuộc họp): vào phòng họp luôn (mẫu màn 14).
      if (link.isMeeting) {
        await joinConnectCustomerMeeting(context, tenantCode: link.tenantCode, meetingId: link.meetingId!);
        return;
      }
      setState(() => _tab = CustomerTab.chat);
      final id = link.conversationId;
      CustomerThread? t = id == null ? _inbox.latestOf(link.tenantCode) : _findAny(link.tenantCode, id);
      if (t == null) {
        await _inbox.reload(silent: true);
        t = id == null ? _inbox.latestOf(link.tenantCode) : _findAny(link.tenantCode, id);
      }
      if (t != null && mounted) {
        Navigator.of(context).popUntil((r) => r.isFirst);
        unawaited(_open(t));
      }
    } finally {
      _handlingLink = false;
      // Link đến trong lúc đang xử lý link trước (vd. "Bắt đầu" ở màn mời đặt link hội thoại mới): xử lý tiếp.
      if (mounted && ConnectLinkInbox.pending.value != null) WidgetsBinding.instance.addPostFrameCallback((_) => _onLink());
    }
  }

  /// Link / thông báo của vùng Cá nhân: lời mời → màn nhận lời mời; hội thoại → mở chat người quen trong danh sách gộp.
  Future<void> _onPersonalLink(ConnectLink link) async {
    final personal = _personal;
    if (personal == null) return;
    if (link.isInvite) {
      await Navigator.of(context).push<void>(MaterialPageRoute(builder: (_) => PersonalInviteLanding(controller: personal, code: link.inviteCode!)));
      unawaited(_inbox.reload(silent: true));
      return;
    }
    // Thông báo Nhật ký (`connect.social`): sang tab Nhật ký rồi mở bài (có bình luận thì mở luôn bảng bình luận).
    if (link.isSocialPost) {
      if (!await personal.ensureSession() || !mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      if (personal.socialEnabled) setState(() => _tab = CustomerTab.feed);
      await openPersonalSocialPost(context, personal, link.socialPostId!, commentId: link.socialCommentId);
      return;
    }
    final id = link.conversationId;
    if (id == null) return;
    setState(() => _tab = CustomerTab.chat);
    Navigator.of(context).popUntil((r) => r.isFirst);
    final t = _inbox.find(kPersonalTenantCode, id);
    if (t != null) {
      await _open(t);
    } else {
      await _openPersonal(id);
    }
  }

  CustomerThread? _findAny(String tenantCode, String id) {
    if (tenantCode.isNotEmpty) return _inbox.find(tenantCode, id);
    for (final t in _inbox.items) {
      if (t.conversation.id == id) return t;
    }
    return null;
  }

  Future<void> _addBusiness() async {
    final link = await scanConnectInvite(context);
    if (link == null || !mounted) return;
    ConnectLinkInbox.pending.value = link;
  }

  Future<void> _open(CustomerThread t, {String? messageId}) async {
    if (_opening) return;
    _opening = true;
    try {
      if (t.isPersonal) {
        final personal = _personal;
        if (personal != null) await openPersonalConversation(context, personal, t.conversation.id, fallbackTitle: t.title, initialMessageId: messageId);
        return;
      }
      if (_auth.customerSession?.tenantCode != t.tenantCode) await _auth.setActiveWorkspace(t.tenantCode);
      if (!mounted) return;
      await openCustomerThread(context, t, initialMessageId: messageId);
    } finally {
      _opening = false;
      unawaited(_inbox.reload(silent: true));
    }
  }

  /// Mở hội thoại vùng Cá nhân theo mã (vừa nhắn bằng số, bấm một người trong Danh bạ, thông báo); [startCall]: gọi luôn (nút gọi ở Danh bạ).
  Future<void> _openPersonal(String conversationId, {String? title, CallMedia? startCall}) async {
    final personal = _personal;
    if (personal == null) return;
    if (startCall == null) {
      var t = _inbox.find(kPersonalTenantCode, conversationId);
      if (t == null) {
        await _inbox.reload(silent: true);
        t = _inbox.find(kPersonalTenantCode, conversationId);
      }
      if (!mounted) return;
      if (t != null) return _open(t);
    }
    await openPersonalConversation(context, personal, conversationId, fallbackTitle: title, startCall: startCall);
    unawaited(_inbox.reload(silent: true));
  }

  Future<void> _confirmLeave(String tenantCode) async {
    CustomerSession? s;
    for (final x in _auth.customerWallet) {
      if (x.tenantCode == tenantCode) s = x;
    }
    if (s == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => cxThemed(
        ctx,
        AlertDialog(
          backgroundColor: Cx.surface,
          title: Text('connect.workspaces.leave_title'.tr(args: {'name': s!.tenantName})),
          actions: [
            TextButton(style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Cx.muted), onPressed: () => Navigator.pop(ctx, false), child: Text('connect.common.cancel'.tr())),
            TextButton(
              key: const Key('confirmLeaveWorkspace'),
              style: TextButton.styleFrom(minimumSize: const Size(48, 48), foregroundColor: Cx.danger),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('connect.workspaces.leave'.tr()),
            ),
          ],
        ),
      ),
    );
    if (ok == true) await ConnectWorkspaceActions(_auth).leave(s);
  }

  /// Doanh nghiệp của khách (Cài đặt › Doanh nghiệp, chọn doanh nghiệp cho mục ✎): ví trên máy (số liệu trực tiếp) + doanh nghiệp của tài khoản
  /// chưa mở trên máy (số liệu máy chủ).
  List<CustomerCompanyRow> get _companies {
    final unread = _inbox.unreadByTenant;
    final latest = <String, CustomerThread>{};
    for (final t in _inbox.items) {
      if (t.isPersonal) continue;
      final at = t.conversation.lastMessageAt ?? t.conversation.lastMessage?.createdAt;
      final cur = latest[t.tenantCode];
      final curAt = cur?.conversation.lastMessageAt ?? cur?.conversation.lastMessage?.createdAt;
      if (cur == null || (at != null && (curAt == null || at.isAfter(curAt)))) latest[t.tenantCode] = t;
    }
    final byCode = {for (final c in _accountCompanies) c.tenantCode: c};
    final rows = <CustomerCompanyRow>[
      for (final s in _auth.customerWallet)
        CustomerCompanyRow(
          tenantCode: s.tenantCode,
          name: s.tenantName,
          logoUrl: s.logoUrl ?? byCode[s.tenantCode]?.logoUrl,
          unread: unread[s.tenantCode] ?? byCode[s.tenantCode]?.unread ?? 0,
          // Doanh nghiệp đã khoá tài khoản khách (kiểm duyệt): báo ngắn thay cho tin cuối.
          preview: byCode[s.tenantCode]?.status == 'blocked'
              ? 'connect.account.auth.company_blocked'.tr()
              : latest[s.tenantCode] == null
                  ? (byCode[s.tenantCode]?.lastMessagePreview ?? '')
                  : connectPreviewText(latest[s.tenantCode]!.conversation, selfId: s.accountId, alwaysSender: true),
          at: latest[s.tenantCode]?.conversation.lastMessageAt ?? byCode[s.tenantCode]?.lastMessageAt,
          accent: _accentOf(s.tenantCode, byCode[s.tenantCode]?.accent),
        ),
      for (final c in _accountCompanies)
        if (c.status == 'active' && !_auth.customerWallet.any((s) => s.tenantCode == c.tenantCode))
          CustomerCompanyRow(
            tenantCode: c.tenantCode,
            name: c.tenantName,
            logoUrl: c.logoUrl,
            unread: c.unread,
            preview: c.lastMessagePreview ?? '',
            at: c.lastMessageAt,
            inWallet: false,
            accent: _accentOf(c.tenantCode, c.accent),
          ),
    ];
    rows.sort((a, b) {
      final x = a.at;
      final y = b.at;
      if (x == null && y == null) return 0;
      if (x == null) return 1;
      if (y == null) return -1;
      return y.compareTo(x);
    });
    return rows;
  }

  /// Màu nhấn của doanh nghiệp cho ô logo: `accent` của máy chủ, không có thì bảng màu đã lưu của doanh nghiệp đó; null = mặc định ERP.
  static Color? _accentOf(String tenantCode, String? accent) {
    final fromServer = CxPalette.parseCssHex(accent);
    if (fromServer != null) return fromServer;
    final cached = ConnectBrandThemes.instance.cached(tenantCode);
    return cached == null || cached.isDefault ? null : cached.accent;
  }

  Future<int> _readAll(String? tenant) async {
    if (tenant == null) return 0;
    final n = _inbox.items.where((t) => t.tenantCode == tenant && (t.conversation.unreadCount > 0 || t.conversation.markedUnread)).length;
    await _inbox.repositoryFor(tenant).markAllRead();
    await _inbox.reload(silent: true);
    return n;
  }

  Future<void> _logout() async {
    await _gateway.logout();
    await _auth.logout();
  }

  Future<void> _deleted() async {
    await _gateway.forget();
    await _auth.logout();
  }

  // ------------------------------------------------------------------ menu ✎ / ⋮

  /// "Nhắn tin mới": nhập số / chọn danh bạ → Nhắn tin (mở chat ngay); không thấy → mời dùng ERP Connect.
  Future<void> _newChat() async {
    final personal = _personal;
    if (personal == null) return;
    await PersonalNewChatSheet.show(context, personal, onOpen: (id, friend) => _openPersonal(id, title: friend?.displayName));
  }

  /// "Tạo nhóm" (vùng Cá nhân) với người trong danh bạ.
  Future<void> _newGroup() async {
    final personal = _personal;
    if (personal == null) return;
    if (personal.friends == null) await personal.loadFriends();
    if (!mounted) return;
    await CreatePersonalGroupSheet.show(context, personal, personal.friends?.friends ?? const [], onCreated: (id) => unawaited(_openPersonal(id)));
  }

  /// Mục ✎ của doanh nghiệp: nhiều doanh nghiệp thì hỏi doanh nghiệp nào trước.
  Future<CustomerSession?> _pickCompany() => pickCustomerCompany(context, _auth.customerWallet, rows: {for (final r in _companies) r.tenantCode: r});

  /// "Nhắn nhân viên…": chọn trong những nhân viên đã trao đổi (doanh nghiệp đã chọn) → mở hội thoại có người đó (1-1 trước).
  Future<void> _pickStaff() async {
    final session = await _pickCompany();
    if (session == null || !mounted) return;
    final staff = customerKnownStaff(_inbox.items.where((t) => t.tenantCode == session.tenantCode));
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
    if (picked != null && mounted) await _open(picked);
  }

  /// Menu "+" của tab Chat (như Zalo): Thêm bạn, Tạo nhóm, Tin nhắn đã lưu, rồi mục của doanh nghiệp. Quét QR (thêm doanh nghiệp bằng
  /// link / QR) là nút riêng cạnh "+". Lịch ở Cài đặt; Nhật ký đã bỏ.
  List<CustomerChatMenuItem> _newMenu() {
    final personal = _personal;
    final hasCompany = _auth.customerWallet.isNotEmpty;
    return [
      if (personal != null) ...[
        CustomerChatMenuItem(id: 'new-chat', label: 'Thêm bạn', icon: LucideIcons.userPlus, slot: MobileIconSlots.connectPortalListAddFriend, onSelected: _newChat),
        CustomerChatMenuItem(id: 'new-group', label: 'Tạo nhóm', icon: LucideIcons.usersRound, slot: MobileIconSlots.connectPortalListNewGroup, onSelected: _newGroup),
      ],
      CustomerChatMenuItem(
        id: 'saved',
        label: 'Tin nhắn đã lưu',
        icon: LucideIcons.star,
        slot: MobileIconSlots.connectToolsSavedMessages,
        onSelected: () => openCustomerSavedMessages(context, personal: _inbox.personalSession == null ? null : personal),
      ),
      if (hasCompany) ...[
        CustomerChatMenuItem(id: 'staff', label: 'connect.shell.message_staff'.tr(), icon: LucideIcons.headset, slot: MobileIconSlots.connectPortalChatStaff, onSelected: _pickStaff),
        for (final item in CustomerShellSlots.instance.extraNewMenuItems)
          CustomerChatMenuItem(
            id: item.id,
            label: item.label,
            icon: item.icon ?? LucideIcons.circlePlus,
            slot: item.slot,
            onSelected: () async {
              final session = await _pickCompany();
              if (session != null && mounted) await item.onSelected(context, session);
            },
          ),
      ],
    ];
  }

  /// Nguồn tìm tin / tệp: mọi doanh nghiệp trong ví + vùng Cá nhân (khi đã có thẻ cá nhân).
  List<ConnectSearchSource> _searchSources() {
    final personal = _personal;
    final session = _inbox.personalSession;
    return [
      ...customerSearchSources(customerMessageSources(_auth.customerWallet)),
      if (personal != null && session != null)
        if (personal.personalChatRepository case final ConnectMessageActions a) ConnectSearchSource(key: kPersonalTenantCode, actions: a, meId: session.accountId, label: kPersonalTenantName),
    ];
  }

  void _onSearchOpen(ConnectSearchSource source, String conversationId, String messageId) {
    if (PersonalSpaceController.isPersonalTenant(source.key)) {
      final t = _inbox.find(kPersonalTenantCode, conversationId);
      final personal = _personal;
      if (t != null) {
        unawaited(_open(t, messageId: messageId));
      } else if (personal != null) {
        unawaited(openPersonalConversation(context, personal, conversationId, initialMessageId: messageId));
      }
      return;
    }
    unawaited(openCustomerConversationAt(context, source.key, conversationId, messageId: messageId));
  }

  /// Tên gợi nhớ mình đặt cho người quen (theo hội thoại 1-1) — Danh bạ hiện thay tên thật.
  String? _aliasOf(PersonalFriend f) {
    final id = f.conversationId;
    if (id == null) return null;
    final t = _inbox.find(kPersonalTenantCode, id);
    final c = t?.conversation;
    return c != null && c.hasAlias ? c.alias!.trim() : null;
  }

  /// "Đặt tên gợi nhớ" cho một người bạn (Danh bạ › Bạn bè): tên gợi nhớ nằm trên hội thoại 1-1 (chưa mở thì mở trước).
  Future<void> _setAlias(PersonalFriend f) async {
    final personal = _personal;
    if (personal == null) return;
    var id = f.conversationId;
    try {
      if ((id ?? '').isEmpty) id = await personal.api.friendChat(f.id);
    } catch (_) {
      return;
    }
    var t = _inbox.find(kPersonalTenantCode, id!);
    if (t == null) {
      await _inbox.reload(silent: true);
      t = _inbox.find(kPersonalTenantCode, id);
    }
    if (t == null || !mounted) return;
    final res = await ConnectConversationActions(_inbox.repositoryOf(t)).editAlias(context, t.conversation, personName: t.realName);
    if (res.saved) await _inbox.reload(silent: true);
  }

  void _openCalls() => Navigator.of(context).push<void>(
    cxRoute<void>((ctx) => Scaffold(backgroundColor: Cx.surface, appBar: CxTopBar(key: const Key('cxCallsBar'), title: 'connect.shell.calls'.tr()), body: const CustomerCallsTab(showHeader: false))),
  );

  void _openCalendar() {
    final personal = _personal;
    if (personal != null) Navigator.of(context).push<void>(cxRoute((_) => PersonalCalendar(controller: personal)));
  }

  /// Cài đặt theo doanh nghiệp đang mở (thẻ mặc định): dựng lại khi danh sách chat đổi (số chưa đọc, hội thoại của doanh nghiệp).
  CustomerSettingsContext _settingsContext(CustomerSession? session, List<CustomerCompanyRow> rows) {
    final personal = _personal;
    return CustomerSettingsContext(
      account: _account,
      session: session,
      threads: [for (final t in _inbox.items) if (t.tenantCode == session?.tenantCode) t],
      companies: rows,
      onAccountChanged: _loadAccount,
      onReadAll: () => _readAll(session?.tenantCode),
      onCleared: () => unawaited(_inbox.reload(silent: true)),
      onLogout: _logout,
      onDeleted: _deleted,
      onAddBusiness: _addBusiness,
      onLeave: _confirmLeave,
      onCalendar: personal == null ? null : _openCalendar,
      onCalls: _openCalls,
      // Trang cá nhân của mình (ảnh bìa, giới thiệu, bài của mình) khi Nhật ký bật.
      onProfile: personal != null && personal.socialEnabled ? () => unawaited(openPersonalProfile(context, personal, 'me')) : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    // Một doanh nghiệp thì theo màu doanh nghiệp đó.
    final single = _auth.customerWallet.length == 1 ? _auth.customerWallet.single.tenantCode : null;
    final session = _auth.customerSession ?? (_auth.customerWallet.isEmpty ? null : _auth.customerWallet.first);
    final personal = _personal;
    final visible = _visibleTabs;
    _socialShown = visible.contains(CustomerTab.feed);
    final tab = visible.contains(_tab) ? _tab : CustomerTab.chat;
    if (tab == CustomerTab.feed) _feedOpened = true;
    final pages = <CustomerTab, Widget>{
      CustomerTab.chat: ListenableBuilder(
        listenable: _inbox,
        builder: (context, _) => CustomerChatTab(
          inbox: _inbox,
          companies: _companies,
          onOpenThread: _open,
          onAddBusiness: _addBusiness,
          onSearchOpen: _onSearchOpen,
          newMenu: _newMenu(),
          searchSources: _searchSources(),
          topBanner: personal == null || personal.isBridge ? null : PersonalBirthdayBanner(controller: personal),
        ),
      ),
      CustomerTab.contacts: ValueListenableBuilder<List<CustomerThread>>(
        valueListenable: _inbox.personalGroupsListenable,
        builder: (context, groups, _) => CustomerContactsTab(
          personal: personal,
          onOpenChat: (id, f) => _openPersonal(id, title: f?.displayName),
          onCall: (id, name, media) => _openPersonal(id, title: name, startCall: media),
          aliasOf: _aliasOf,
          onAlias: _setAlias,
          groups: groups,
          onOpenGroup: _open,
          onCreateGroup: personal == null ? null : _newGroup,
          onViewDiary: personal != null && personal.socialEnabled
              ? (f) => unawaited(openPersonalProfile(context, personal, f.id, name: f.displayName, avatarUrl: f.avatarUrl))
              : null,
        ),
      ),
      // Nhật ký dựng lần đầu khi mở tab (không tải bảng tin lúc mở app).
      if (personal != null && visible.contains(CustomerTab.feed) && (_feedOpened || tab == CustomerTab.feed))
        CustomerTab.feed: PersonalSocialFeed(key: const Key('cxFeedTab'), controller: personal),
      CustomerTab.settings: ListenableBuilder(listenable: _inbox, builder: (context, _) => CustomerSettingsTab(settings: _settingsContext(session, _companies))),
    };
    final tabs = [for (final t in visible) pages[t] ?? const SizedBox.shrink()];
    return CxBrand(
      tenantCode: single,
      child: cxThemed(
        context,
        LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 720;
            final body = IndexedStack(index: visible.indexOf(tab), children: tabs);
            if (wide) {
              return Scaffold(
                backgroundColor: Cx.surface,
                body: Row(
                  children: [
                    ValueListenableBuilder<int>(
                      valueListenable: _inbox.unreadListenable,
                      builder: (context, unread, _) => _CxRail(tabs: visible, tab: tab, unread: unread, onTab: (t) => setState(() => _tab = t)),
                    ),
                    Expanded(child: body),
                  ],
                ),
              );
            }
            return Scaffold(
              backgroundColor: Cx.surface,
              body: body,
              bottomNavigationBar: ValueListenableBuilder<int>(
                valueListenable: _inbox.unreadListenable,
                builder: (context, unread, _) => _CxTabBar(tabs: visible, tab: tab, unread: unread, onTab: (t) => setState(() => _tab = t)),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// Vị trí icon web gán được của từng tab (cổng khách, nhóm ERP Connect).
const Map<CustomerTab, String> _tabSlot = {
  CustomerTab.chat: MobileIconSlots.connectPortalTabChat,
  CustomerTab.contacts: MobileIconSlots.connectPortalTabContacts,
  CustomerTab.feed: MobileIconSlots.connectPortalTabFeed,
  CustomerTab.settings: MobileIconSlots.connectPortalTabSettings,
};
const Map<CustomerTab, IconData> _tabIcon = {
  CustomerTab.chat: LucideIcons.messageCircle,
  CustomerTab.contacts: LucideIcons.users,
  CustomerTab.feed: LucideIcons.clock3,
  CustomerTab.settings: LucideIcons.settings,
};
const Map<CustomerTab, String> _tabLabel = {
  CustomerTab.chat: 'connect.shell.tab_chat',
  CustomerTab.contacts: 'connect.shell.tab_contacts',
  CustomerTab.feed: 'connect.shell.tab_feed',
  CustomerTab.settings: 'connect.shell.tab_settings',
};

/// Một nút tab kiểu ERP (mẫu `.navbtn`): biểu tượng trong "viên" 44×28, đang chọn nền màu nhấn chữ tối; nhãn dưới; số chưa đọc đỏ trên Chat.
class _CxNavButton extends StatelessWidget {
  const _CxNavButton({required this.tab, required this.selected, required this.unread, required this.onTap, this.fontSize = 11.5});
  final CustomerTab tab;
  final bool selected;
  final int unread;
  final VoidCallback onTap;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Semantics(
    selected: selected,
    button: true,
    child: InkWell(
      key: Key('customerTab_${tab.name}'),
      borderRadius: BorderRadius.circular(10),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 56),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    key: selected ? Key('customerTabPill_${tab.name}') : null,
                    width: 44,
                    height: 28,
                    decoration: BoxDecoration(color: selected ? Cx.accent : null, borderRadius: BorderRadius.circular(14)),
                    alignment: Alignment.center,
                    child: BrandSlotIcon.lucide(_tabSlot[tab], _tabIcon[tab]!, size: 19, color: selected ? Cx.onAccent : Cx.textSub),
                  ),
                  if (tab == CustomerTab.chat && unread > 0) Positioned(right: -8, top: -5, child: CxBadge(unread)),
                ],
              ),
              const SizedBox(height: 3),
              Text(
                _tabLabel[tab]!.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: fontSize, color: selected ? Cx.text : Cx.textSub, fontWeight: selected ? FontWeight.w700 : FontWeight.w500),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// Thanh tab dưới kiểu ERP (mẫu `.tabbar`): nền trắng, gạch trên mảnh, tab đang chọn có "viên" màu nhấn của công ty.
class _CxTabBar extends StatelessWidget {
  const _CxTabBar({required this.tabs, required this.tab, required this.unread, required this.onTab});
  final List<CustomerTab> tabs;
  final CustomerTab tab;
  final int unread;
  final ValueChanged<CustomerTab> onTab;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('customerNav'),
    decoration: const BoxDecoration(color: Cx.surface, border: Border(top: BorderSide(color: Cx.borderStrong))),
    child: SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 4),
        child: Row(
          children: [
            for (final t in tabs) Expanded(child: _CxNavButton(tab: t, selected: t == tab, unread: unread, onTap: () => onTab(t))),
          ],
        ),
      ),
    ),
  );
}

/// Máy tính bảng / màn rộng (mẫu `.rail`): cột trắng 72px gạch phải mảnh, nút tab như thanh dưới.
class _CxRail extends StatelessWidget {
  const _CxRail({required this.tabs, required this.tab, required this.unread, required this.onTab});
  final List<CustomerTab> tabs;
  final CustomerTab tab;
  final int unread;
  final ValueChanged<CustomerTab> onTab;

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('customerNav'),
    width: 72,
    decoration: const BoxDecoration(color: Cx.surface, border: Border(right: BorderSide(color: Cx.borderStrong))),
    child: SafeArea(
      right: false,
      child: Column(
        children: [
          const SizedBox(height: 12),
          for (final t in tabs)
            Tooltip(
              message: _tabLabel[t]!.tr(),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                child: _CxNavButton(tab: t, selected: t == tab, unread: unread, onTap: () => onTab(t), fontSize: 10.5),
              ),
            ),
        ],
      ),
    ),
  );
}

/// Khung chat phía KHÁCH mở bằng nguồn KHÁC ví khách: tài khoản ERP là khách của doanh nghiệp khác (cầu nối `partner/<mã-dn>`, phiên nhân viên).
/// Cùng màn/backend với app khách; khác: [repository] riêng, thẻ ERP qua [cards] (null = không có), menu "⋯" riêng ([menuActions]), nút gọi riêng
/// ([callActions], gọi qua cầu nối), màu mặc định (không theo màu doanh nghiệp).
class CustomerThreadSource {
  const CustomerThreadSource({required this.repository, this.cards, this.menuActions, this.onOpenMessage, this.callActions, this.wrap, this.inlineCard, this.infoExtras});
  final ConnectChatRepository repository;

  /// Thẻ trong bong bóng (vùng Cá nhân qua cầu nối: tin chia sẻ bài Nhật ký).
  final Widget? Function(BuildContext context, ChatMessage message, {required bool isMe})? inlineCard;

  /// Phần thêm của màn thông tin 1-1 (vùng Cá nhân qua cầu nối: "Trang cá nhân").
  final ConnectInfoExtrasBuilder? infoExtras;
  final ConnectErpCardRepository? cards;
  final Future<List<ChatThreadMenuAction>> Function()? menuActions;

  /// Nút gọi thoại / video ở đầu khung (cầu nối: gọi qua `connect-partner/<mã-dn>/calls`); null = không có nút gọi.
  final List<Widget> Function(BuildContext context)? callActions;

  /// Bọc màn khung chat (cầu nối: nguồn cuộc gọi cho thẻ cuộc gọi / thẻ cuộc họp trong khung).
  final Widget Function(Widget child)? wrap;

  /// "Tin nhắn đã lưu" / tìm: mở hội thoại khác của cùng doanh nghiệp tại đúng tin.
  final Future<void> Function(BuildContext context, String conversationId, String messageId)? onOpenMessage;
}

/// Mở khung chat của KHÁCH cho [t]: đầu khung là ảnh + tên NHÂN VIÊN (chat 1-1, hoặc tên gợi nhớ mình đặt) kèm "(Doanh nghiệp) · đang
/// hoạt động", nút gọi (khi có), khung tin dùng chung với chat nội bộ (bong bóng, đã xem, tệp dạng thẻ, ảnh, trả lời, cảm xúc...).
/// Bấm tên: nhóm -> thông tin nhóm; 1-1 -> "Thông tin hội thoại" (tên gợi nhớ, tắt thông báo, ghim, Ảnh/Video - Tệp - Liên kết, ẩn, xoá).
/// [source]: mở bằng nguồn khác ví khách ([CustomerThreadSource]); null = thẻ của doanh nghiệp [t] trong ví.
Future<void> openCustomerThread(BuildContext context, CustomerThread t, {String? initialMessageId, CustomerThreadSource? source}) async {
  final c = t.conversation;
  final repo = source?.repository ?? (ConnectServices.instance..ensureReady()).customerChatFor(t.tenantCode);
  final staff = t.staff;
  final title = customerChannelName(t);
  // Chat người quen (vùng Cá nhân): không ghi tên "doanh nghiệp".
  final company = t.isPersonal ? null : t.session.tenantName;
  final subtitle = c.isGroup
      ? 'connect.chat.members'.tr(args: {'n': c.participants.length})
      : (company == null ? null : (staff?.online == true ? 'connect.chat.online'.tr(args: {'tenant': company}) : company));
  final navigator = Navigator.of(context);
  final backend = ConnectChatThreadBackend(
    repository: repo,
    conversationId: c.id,
    title: c.isGroup ? title : t.realName,
    selfId: t.session.accountId,
    participants: c.participants,
    isGroup: c.isGroup,
    initialConversation: c,
    // Thẻ nghiệp vụ ERP (đơn hàng, hoá đơn...) nhân viên gửi: "Xem chi tiết · Theo dõi" mở chi tiết đơn của khách. Phía khách không có "#" gắn đơn.
    // Nguồn khác ví (cầu nối): thẻ đi cùng đường cầu nối; trang đơn hàng của khách không có qua cầu nối nên không mở chi tiết đơn.
    erp: source != null
        ? (source.cards == null ? null : ConnectErpChatBinding(side: 'customer', cards: source.cards!))
        : ConnectErpChatBinding(
            side: 'customer',
            cards: ConnectCrmServices.instance.customerCards(t.tenantCode),
            onOpenPath: (ctx, path) {
              final order = parseCustomerOrderPath(path);
              if (order != null) unawaited(openCustomerOrderDetail(ctx, tenantCode: t.tenantCode, orderId: order.orderId));
            },
          ),
    onLeftGroup: () => navigator.maybePop(),
    customerLayout: true,
    inlineCard: source?.inlineCard,
    infoExtras: source?.infoExtras,
    onDirectInfo: (ctx, b) async {
      final closed = await Navigator.of(ctx).push<bool>(
        cxRoute(
          (_) => ConnectDirectInfoScreen(
            repository: repo,
            conversation: b.state ?? c,
            personName: t.realName,
            subtitle: company,
            reload: () async {
              for (final x in await repo.listConversations()) {
                if (x.id == c.id) return x;
              }
              return null;
            },
            onConversationChanged: b.applyConversation,
            control: b.threadControl,
            extras: source?.infoExtras,
            // Màn "Tuỳ chọn" kiểu Zalo (Gọi / Video ở đầu khung chat, không lặp ở đây).
            customer: true,
          ),
        ),
      );
      if (closed == true) await navigator.maybePop();
    },
    // "Tin nhắn đã lưu" của hội thoại khác (cùng doanh nghiệp): mở hội thoại đó tại đúng tin.
    onOpenMessage: source?.onOpenMessage ?? (ctx, conversationId, messageId) => openCustomerConversationAt(ctx, t.tenantCode, conversationId, messageId: messageId),
  );
  await navigator.push<void>(
    cxRoute(
      tenantCode: source == null ? t.tenantCode : null,
      (ctx) {
        final screen = ChatThreadScreen(
          conversation: connectConversationToChat(c.copyWith(title: title)),
          title: title,
          subtitle: subtitle,
          backend: backend,
          toolsInMenu: true,
          look: kCxThreadLook,
          initialMessageId: initialMessageId,
          trailingActions: source != null ? (source.callActions?.call(ctx) ?? const []) : (CustomerShell.callActions?.call(ctx, t) ?? const []),
          menuActionsLoader: source != null ? source.menuActions : (CustomerShell.menuActions == null ? null : () => CustomerShell.menuActions!(t)),
        );
        return source?.wrap?.call(screen) ?? screen;
      },
    ),
  );
}

/// Mở hội thoại [conversationId] của doanh nghiệp [tenantCode] trong ví, cuộn tới tin [messageId] (tin đã lưu, kết quả tìm).
Future<void> openCustomerConversationAt(BuildContext context, String tenantCode, String conversationId, {String? messageId}) async {
  final auth = context.read<AuthProvider>();
  final messenger = ScaffoldMessenger.maybeOf(context);
  CustomerSession? session;
  for (final s in auth.customerWallet) {
    if (s.tenantCode.toLowerCase() == tenantCode.toLowerCase()) session = s;
  }
  if (session == null) return;
  ConnectConversation? conv;
  try {
    for (final c in await (ConnectServices.instance..ensureReady()).customerChatFor(session.tenantCode).listConversations()) {
      if (c.id == conversationId) conv = c;
    }
  } catch (_) {}
  if (conv == null) {
    messenger?.showSnackBar(SnackBar(content: Text('connect.chat.load_failed'.tr()), behavior: SnackBarBehavior.floating));
    return;
  }
  if (auth.customerSession?.tenantCode != session.tenantCode) await auth.setActiveWorkspace(session.tenantCode);
  if (!context.mounted) return;
  await openCustomerThread(context, CustomerThread(session: session, conversation: conv), initialMessageId: messageId);
}

/// Nguồn thao tác tin (lưu, tìm) của mọi doanh nghiệp trong ví khách.
List<({CustomerSession session, ConnectMessageActions actions})> customerMessageSources(List<CustomerSession> wallet) {
  final services = ConnectServices.instance..ensureReady();
  return [
    for (final s in wallet)
      if (services.customerChatFor(s.tenantCode) case final ConnectMessageActions a) (session: s, actions: a),
  ];
}

/// "Tin nhắn đã lưu" của KHÁCH (menu ⋮ của danh sách tin; điểm vào cho màn Cài đặt): tin đã lưu của mọi doanh nghiệp trong ví (+ vùng Cá nhân khi
/// có [personal]), "Xem trong cuộc trò chuyện" mở đúng hội thoại và cuộn tới tin.
Future<void> openCustomerSavedMessages(BuildContext context, {PersonalSpaceController? personal}) async {
  final wallet = context.read<AuthProvider>().customerWallet;
  final session = personal?.session;
  final sources = [
    for (final x in customerMessageSources(wallet)) ConnectSavedSource(key: x.session.tenantCode, actions: x.actions, meId: x.session.accountId, label: x.session.tenantName),
    if (personal != null && session != null)
      if (personal.personalChatRepository case final ConnectMessageActions a) ConnectSavedSource(key: kPersonalTenantCode, actions: a, meId: session.accountId, label: kPersonalTenantName),
  ];
  final pick = await Navigator.of(context).push<ConnectSavedPick>(MaterialPageRoute(builder: (_) => ConnectSavedMessagesScreen(sources: sources)));
  if (pick == null || !context.mounted) return;
  if (personal != null && PersonalSpaceController.isPersonalTenant(pick.sourceKey)) {
    await openPersonalConversation(context, personal, pick.conversationId, initialMessageId: pick.messageId);
    return;
  }
  await openCustomerConversationAt(context, pick.sourceKey, pick.conversationId, messageId: pick.messageId);
}
