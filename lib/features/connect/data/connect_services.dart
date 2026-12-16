import '../../../core/config/app_environment.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../domain/connect_repositories.dart';
import 'api/api_connect_repositories.dart';
import 'api/connect_api_client.dart';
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
  MockConnectBackend? mockBackend;
  bool _ready = false;

  /// Token phiên khách hiện tại, cấp cho [ConnectApiClient] (gán bởi AuthProvider khi có phiên khách).
  String? Function() customerTokenProvider = () => AuthProvider.instance?.customerSession?.accessToken;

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
    mockBackend = b;
    auth = MockConnectAuthRepository(b);
    customerChat = MockConnectChatRepository(b, side: MockConnectSide.customer);
    staffChat = MockConnectChatRepository(b, side: MockConnectSide.staff);
    inbox = MockConnectInboxRepository(b);
    push = MockConnectPushRepository(b);
    _ready = true;
  }

  void useApi() {
    final client = ConnectApiClient(tokenProvider: () => customerTokenProvider());
    auth = ApiConnectAuthRepository(client);
    customerChat = ApiConnectChatRepository(client);
    staffChat = ApiConnectChatRepository(client, staffSide: true);
    inbox = ApiConnectInboxRepository(client);
    push = ApiConnectPushRepository(client);
    mockBackend = null;
    _ready = true;
  }
}
