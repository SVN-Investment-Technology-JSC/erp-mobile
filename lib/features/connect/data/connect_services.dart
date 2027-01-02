import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_repositories.dart';
import 'api/api_connect_repositories.dart';
import 'api/connect_api_client.dart';
import 'api/connect_partner_api.dart';
import 'api/connect_realtime.dart';
import 'api/staff_connect_api.dart';
import 'connect_account_service.dart';
import '../domain/connect_models.dart';
import 'mock/mock_connect_backend.dart';
import 'mock/mock_connect_partner.dart';
import '../domain/connect_partner.dart';

/// Điểm cấp repository cho kênh khách. Mặc định theo `AppEnvironment.connectUseMock`; test gọi [useMock] hoặc gán thẳng.
/// Mọi UI chỉ dùng interface qua lớp này, nên đổi sang API thật không đụng giao diện.
class ConnectServices {
  ConnectServices._();
  static final ConnectServices instance = ConnectServices._();

  late ConnectAuthRepository auth;
  late ConnectChatRepository customerChat;
  late ConnectChatRepository staffChat;
  late ConnectInboxRepository inbox;
  late ConnectPushRepository push;
  late ConnectInviteRepository invite;
  late ConnectCustomerDirectoryRepository directory;

  /// Tài khoản ERP là khách của doanh nghiệp khác (cầu nối `partner/*`, phiên nhân viên). Chỉ dùng khi là nhân viên.
  late ConnectPartnerRepository partner;
  MockConnectBackend? mockBackend;
  bool _ready = false;

  /// Chat phía khách GẮN CỐ ĐỊNH một doanh nghiệp trong ví (danh sách tin nhắn gộp mọi doanh nghiệp, mở chat của doanh nghiệp bất kỳ
  /// mà không phải đổi doanh nghiệp đang mở). Mỗi doanh nghiệp một thẻ, một socket riêng.
  final Map<String, ConnectChatRepository> _customerChats = {};
  ConnectChatRepository Function(String tenantCode)? _customerChatFactory;

  final Map<String, ConnectApiClient> _customerClients = {};

  /// Máy khách HTTP gắn cố định thẻ của doanh nghiệp [tenantCode] trong ví (cuộc gọi của khách). Chỉ có ở chế độ API thật.
  ConnectApiClient customerClientFor(String tenantCode) {
    final code = tenantCode.toLowerCase();
    return _customerClients[code] ??= ConnectApiClient(access: _AuthSessionAccess(tenantCode: code));
  }

  ConnectChatRepository customerChatFor(String tenantCode) {
    ensureReady();
    final code = tenantCode.toLowerCase();
    return _customerChats[code] ??= _customerChatFactory!(code);
  }

  /// Token cấp cho [ConnectApiClient]: thẻ doanh nghiệp đang mở (API chat). API ví/đăng nhập truyền thẻ tường minh.
  String? Function() customerTokenProvider = () =>
      AuthProvider.instance?.customerSession?.accessToken;

  void ensureReady() {
    if (_ready) return;
    if (AppEnvironment.connectUseMock) {
      useMock();
    } else {
      useApi();
    }
  }

  void useMock([MockConnectBackend? backend]) {
    final b = backend ?? MockConnectBackend();
    // Doanh nghiệp phía khách = doanh nghiệp của phiên đang mở trong AuthProvider (mặc định `demo` khi chưa có phiên).
    b.activeTenant = () => AuthProvider.instance?.customerSession?.tenantCode ?? 'demo';
    mockBackend = b;
    auth = MockConnectAuthRepository(b);
    customerChat = MockConnectChatRepository(b, side: MockConnectSide.customer);
    staffChat = MockConnectChatRepository(b, side: MockConnectSide.staff);
    inbox = MockConnectInboxRepository(b);
    push = MockConnectPushRepository(b);
    invite = MockConnectInviteRepository(b);
    directory = MockConnectDirectoryRepository(b);
    partner = MockConnectPartnerRepository(backend: b);
    _customerChats.clear();
    _customerChatFactory = (code) => MockConnectChatRepository(b, side: MockConnectSide.customer, tenantCode: code);
    _ready = true;
  }

  void useApi() {
    final access = _AuthSessionAccess();
    final client = ConnectApiClient(access: access);
    final realtime = ConnectRealtime(
      tokenProvider: () => access.active?.accessToken,
      tenantProvider: () => access.active?.tenantCode,
      refreshToken: client.refreshAfterReject,
    );
    final staff = StaffConnectApi();
    String selfId() => AuthProvider.instance?.userId ?? '';
    auth = ApiConnectAuthRepository(client);
    customerChat = ApiConnectChatRepository(CustomerChatTransport(client, realtime: realtime));
    staffChat = ApiConnectChatRepository(StaffChatTransport(staff, selfIdProvider: selfId));
    inbox = ApiConnectInboxRepository(staff, selfIdProvider: selfId);
    push = ApiConnectPushRepository(client, wallet: () => AuthProvider.instance?.customerWallet ?? const []);
    invite = ApiConnectInviteRepository(staff, selfIdProvider: selfId);
    directory = ApiConnectDirectoryRepository(staff);
    partner = ApiConnectPartnerRepository(staff);
    mockBackend = null;
    _customerChats.clear();
    _customerChatFactory = (code) {
      final c = customerClientFor(code);
      final pinned = c.access;
      final rt = ConnectRealtime(tokenProvider: () => pinned.active?.accessToken, tenantProvider: () => code, refreshToken: c.refreshAfterReject);
      return ApiConnectChatRepository(CustomerChatTransport(c, realtime: rt));
    };
    _ready = true;
  }
}

/// Nối [ConnectApiClient] với ví phiên trong `AuthProvider`: thẻ đang mở, và làm mới thẻ hết hạn (thành công thì lưu thẻ mới,
/// thất bại thì bỏ thẻ khỏi ví; hết thẻ thì coi như phiên khách kết thúc).
class _AuthSessionAccess implements ConnectSessionAccess {
  _AuthSessionAccess({this.tenantCode});

  /// Gắn cố định một doanh nghiệp trong ví; null = doanh nghiệp đang mở.
  final String? tenantCode;

  @override
  CustomerSession? get active {
    final auth = AuthProvider.instance;
    if (tenantCode == null) return auth?.customerSession;
    for (final s in auth?.customerWallet ?? const <CustomerSession>[]) {
      if (s.tenantCode == tenantCode) return s;
    }
    return null;
  }

  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async {
    final auth = AuthProvider.instance;
    if (auth == null) return null;
    final repo = ConnectServices.instance.auth;
    try {
      final fresh = await repo.refreshSession(expired);
      if (fresh == null) {
        // Thẻ con của tài khoản khách: đổi thẻ mới từ phiên tài khoản (tài khoản quyết định giữ/bỏ doanh nghiệp này).
        if (expired.viaAccount && auth.customerAccount != null) return ConnectAccountService(auth: auth).reissueCompany(expired.tenantCode);
        await auth.removeWalletSession(expired.tenantCode);
        return null;
      }
      final merged = fresh.copyWith(displayName: expired.displayName.isEmpty ? null : fresh.displayName, viaAccount: expired.viaAccount);
      await auth.addWalletSession(merged, activate: auth.customerSession?.tenantCode == expired.tenantCode);
      return merged;
    } catch (_) {
      return null;
    }
  }
}
