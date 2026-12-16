import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_repositories.dart';
import 'api/api_connect_repositories.dart';
import 'api/connect_api_client.dart';
import 'api/connect_realtime.dart';
import 'api/staff_connect_api.dart';
import '../domain/connect_models.dart';
import 'mock/mock_connect_backend.dart';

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
  MockConnectBackend? mockBackend;
  bool _ready = false;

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
    _ready = true;
  }

  void useApi() {
    final access = _AuthSessionAccess();
    final client = ConnectApiClient(access: access);
    final realtime = ConnectRealtime(tokenProvider: () => access.active?.accessToken, tenantProvider: () => access.active?.tenantCode);
    final staff = StaffConnectApi();
    String selfId() => AuthProvider.instance?.userId ?? '';
    auth = ApiConnectAuthRepository(client);
    customerChat = ApiConnectChatRepository(CustomerChatTransport(client, realtime: realtime));
    staffChat = ApiConnectChatRepository(StaffChatTransport(staff, selfIdProvider: selfId));
    inbox = ApiConnectInboxRepository(staff, selfIdProvider: selfId);
    push = ApiConnectPushRepository(client);
    invite = ApiConnectInviteRepository(staff);
    directory = ApiConnectDirectoryRepository(staff);
    mockBackend = null;
    _ready = true;
  }
}

/// Nối [ConnectApiClient] với ví phiên trong `AuthProvider`: thẻ đang mở, và làm mới thẻ hết hạn (thành công thì lưu thẻ mới,
/// thất bại thì bỏ thẻ khỏi ví; hết thẻ thì coi như phiên khách kết thúc).
class _AuthSessionAccess implements ConnectSessionAccess {
  @override
  CustomerSession? get active => AuthProvider.instance?.customerSession;

  @override
  Future<CustomerSession?> refresh(CustomerSession expired) async {
    final auth = AuthProvider.instance;
    if (auth == null) return null;
    final repo = ConnectServices.instance.auth;
    try {
      final fresh = await repo.refreshSession(expired);
      if (fresh == null) {
        await auth.removeWalletSession(expired.tenantCode);
        return null;
      }
      final merged = fresh.copyWith(displayName: expired.displayName.isEmpty ? null : fresh.displayName);
      await auth.addWalletSession(merged, activate: auth.customerSession?.tenantCode == expired.tenantCode);
      return merged;
    } catch (_) {
      return null;
    }
  }
}
