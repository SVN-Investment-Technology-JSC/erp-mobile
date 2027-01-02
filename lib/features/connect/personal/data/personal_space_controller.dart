import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../../core/config/app_environment.dart';
import '../../../../core/lifecycle/polling_controller.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../social/data/services/social_service.dart';
import '../../data/api/api_connect_repositories.dart';
import '../../data/api/connect_api_client.dart';
import '../../data/api/connect_http.dart';
import '../../data/api/connect_parsers.dart';
import '../../data/api/connect_realtime.dart';
import '../../data/connect_push_registrar.dart';
import '../../domain/connect_models.dart';
import '../../domain/connect_partner.dart';
import '../../domain/connect_repositories.dart';
import '../domain/personal_models.dart';
import 'personal_api.dart';

/// Nối [ConnectApiClient] với thẻ CÁ NHÂN trong [PersonalSpaceController]: trả thẻ hiện tại và làm mới bằng `auth/refresh`.
class _PersonalAccess implements ConnectSessionAccess {
  _PersonalAccess(this._controller);
  final PersonalSpaceController _controller;

  @override
  CustomerSession? get active => _controller.session;

  @override
  Future<CustomerSession?> refresh(CustomerSession expired) => _controller._refreshSession(expired);
}

/// Bộ điều khiển VÙNG CÁ NHÂN: đổi thẻ tài khoản → thẻ cá nhân, giữ thẻ, làm mới, mở socket + đăng ký đẩy, tải trang chính/bạn bè,
/// và POLL lời mời kết bạn (không có đẩy). Mọi lời gọi `chat/*` của vùng cá nhân đi qua [personalChatRepository].
class PersonalSpaceController extends ChangeNotifier {
  PersonalSpaceController({
    ConnectApiClient? client,
    Dio? dio,
    Dio? uploadDio,
    String? Function()? accountTokenProvider,
    this.pollInterval = const Duration(seconds: 20),
    ConnectChatRepository? chatRepository,
  }) : _accountTokenProvider = accountTokenProvider ?? _defaultAccountToken,
       _bridge = null,
       _chatRepo = chatRepository {
    _client = client ?? ConnectApiClient(access: _PersonalAccess(this), dio: dio, uploadDio: uploadDio);
    api = PersonalApi(_client);
  }

  /// NHÂN VIÊN ERP dùng vùng Cá nhân qua CẦU NỐI (`partner/ca-nhan/<đường>` bằng phiên ERP, docs/connect-chat-nhu-zalo.md mục 4): cùng màn Danh bạ /
  /// Nhắn tin mới với khách, chỉ khác đường gửi. Không có thẻ cá nhân trên máy (máy chủ tự tạo liên kết + tài khoản cá nhân lần đầu).
  PersonalSpaceController.bridge({required ConnectPartnerRepository Function() partner, this.pollInterval = const Duration(seconds: 20)})
      : _accountTokenProvider = _noAccountToken,
        _bridge = partner {
    _client = ConnectApiClient(access: _PersonalAccess(this));
    // Ảnh / video Nhật ký tải THẲNG lên URL ký sẵn của kho (không kèm thẻ), như khách.
    api = PersonalApi.via((method, path, {data, query}) => partner().call(kPersonalTenantCode, method, path, data: data, query: query), putSigned: _client.putSigned);
  }

  static String? _noAccountToken() => null;

  /// Cầu nối của nhân viên (null = thẻ cá nhân của khách).
  final ConnectPartnerRepository Function()? _bridge;

  /// Đi cầu nối của nhân viên ERP (không phải thẻ cá nhân của khách).
  bool get isBridge => _bridge != null;

  /// Dùng chung để deep link / đẩy định tuyến vào vùng cá nhân mà không truyền controller khắp nơi.
  static PersonalSpaceController? instance;

  late final ConnectApiClient _client;
  late final PersonalApi api;
  final String? Function() _accountTokenProvider;
  final Duration pollInterval;

  CustomerSession? _session;
  CustomerSession? get session => _session;

  PersonalSpaceState _state = PersonalSpaceState.idle;
  PersonalSpaceState get state => _state;

  String? _errorMessage;
  String? get errorMessage => _errorMessage;

  ConnectPersonalHome? _home;
  ConnectPersonalHome? get home => _home;

  ConnectPersonalFriends? _friends;
  ConnectPersonalFriends? get friends => _friends;

  ConnectPersonalSettings _settings = const ConnectPersonalSettings();

  /// Cài đặt vùng cá nhân từ máy chủ (gọi bật/tắt, trần nhóm). Lấy khi đổi thẻ (`POST personal/session`).
  ConnectPersonalSettings get settings => _settings;

  /// Vùng cá nhân có bật gọi cá nhân/nhóm không (quyết định hiện nút gọi trong khung chat cá nhân).
  bool get callsEnabled => _settings.callsEnabled;

  /// Ảnh/tệp tự xoá khỏi máy chủ (máy chủ cũ / Super admin bật): trang chính mới nhất, không có thì cài đặt của phiên. Tắt (mặc định mới):
  /// không nhắc "chỉ lưu trên điện thoại".
  bool get filesAutoDelete => _home?.filesAutoDelete ?? _settings.filesAutoDelete;

  /// Mục "Nhật ký" có mở không (máy chủ `diaryEnabled`, mặc định tắt): tắt thì ẩn mọi lối vào Nhật ký.
  bool get diaryEnabled => _home?.diaryEnabled ?? _settings.diaryEnabled;

  /// Tab "Nhật ký" (Mạng nội bộ của vùng Cá nhân, `personal/social/*`): máy chủ `socialEnabled` (trang chính mới nhất, không có thì cài đặt
  /// của phiên); vắng = máy chủ cũ, ẩn. Cầu nối của nhân viên: ẩn ở đây — Nhật ký của nhân viên là tab riêng ở khu Chat (StaffFeedAccess).
  bool get socialEnabled => !isBridge && !_socialOff && (_home?.socialEnabled ?? _settings.socialEnabled);

  /// Máy chủ vừa trả 403 `social_disabled` (Super admin tắt giữa chừng): ẩn tab tới lần đổi thẻ / tải trang chính sau.
  bool _socialOff = false;

  /// Lỗi của một lời gọi Nhật ký (nhân viên: 404 `feature_disabled` khi công ty tắt, 403 `staff_left`) cho nơi mở biết để ẩn lối vào.
  void Function(ConnectApiException e)? onSocialError;

  /// Gọi khi một lời gọi Nhật ký gặp 403 `social_disabled`: ẩn tab Nhật ký.
  void markSocialDisabled() {
    if (_socialOff) return;
    _socialOff = true;
    notifyListeners();
  }

  /// Mạng nội bộ của vùng Cá nhân (Nhật ký): cùng [SocialService] của nhân viên, đi `personal/social/*` bằng thẻ cá nhân.
  late final SocialService social = SocialService.via(
    (method, path, {data, query}) async {
      try {
        if (!await ensureSession()) throw const ConnectApiException(status: 401, code: 'no-session', message: 'Chưa có phiên cá nhân.');
        return await api.social(method, path, data: data, query: query);
      } on ConnectApiException catch (e) {
        if (e.status == 403 && e.code == 'social_disabled') markSocialDisabled();
        onSocialError?.call(e);
        throw socialDioError(e, path, method);
      }
    },
    origin: AppEnvironment.connectBaseUrl,
    putSigned: (url, bytes, type) => api.putSignedSocial(url, bytes, type),
  );

  PersonalBirthdays? _birthdays;

  /// Sinh nhật bạn bè (Danh bạ › Sinh nhật, dải nhắc trong ngày ở Chat); null = chưa tải / máy chủ cũ.
  PersonalBirthdays? get birthdays => _birthdays;

  /// Tải sinh nhật bạn bè (`personal/birthdays`). Lỗi bỏ qua (máy chủ cũ / mạng): giữ kết quả cũ. Cầu nối của nhân viên chưa có đường này.
  Future<void> loadBirthdays() async {
    if (isBridge || !await ensureSession()) return;
    try {
      _birthdays = await api.birthdays();
      notifyListeners();
    } catch (_) {}
  }

  /// Số lời mời kết bạn đang chờ (huy hiệu trên chip "Bạn bè").
  int get incomingCount => _home?.incomingRequests.length ?? _friends?.incoming.length ?? 0;

  /// Thẻ tài khoản mặc định: thẻ danh tính (cid1) nếu có, không thì thẻ doanh nghiệp đang mở.
  /// Tích hợp (M0) nên thay bằng thẻ TÀI KHOẢN nền tảng thật.
  static String? _defaultAccountToken() {
    final auth = AuthProvider.instance;
    final id = auth?.customerVerifiedIdentity?.accessToken;
    if (id != null && id.isNotEmpty) return id;
    return auth?.customerSession?.accessToken;
  }

  Future<CustomerSession?>? _refreshing;

  Future<CustomerSession?> _refreshSession(CustomerSession expired) {
    return _refreshing ??= () async {
      try {
        final rt = expired.refreshToken;
        if (rt == null || rt.isEmpty) return null;
        final j = await _client.publicCall('POST', '/api/connect/v1/auth/refresh', data: {'refreshToken': rt});
        final fresh = parseSessionResponse(j);
        if (fresh.accessToken.isEmpty) return null;
        _session = fresh;
        return fresh;
      } on ConnectApiException catch (e) {
        if (e.network) rethrow;
        _session = null;
        return null;
      } finally {
        _refreshing = null;
      }
    }();
  }

  /// Đổi thẻ tài khoản lấy thẻ cá nhân (nếu chưa có). Đặt trạng thái notReady/disabled/error theo lỗi máy chủ.
  /// Cầu nối: luôn sẵn sàng (máy chủ tự tạo tài khoản cá nhân); nhận mã của mình trong vùng Cá nhân từ `partner/tenants` khi đã có.
  Future<bool> ensureSession({bool force = false}) async {
    final bridge = _bridge;
    if (bridge != null) {
      if (_session == null || force) {
        try {
          for (final t in await bridge().tenants(force: force)) {
            if (t.tenantCode == kPersonalTenantCode) _session = t.asThreadSession(displayName: AuthProvider.instance?.fullName ?? '');
          }
        } catch (_) {}
      }
      if (_state != PersonalSpaceState.ready) _set(PersonalSpaceState.ready);
      return true;
    }
    if (!force && _session != null && !_session!.isExpired) {
      if (_state != PersonalSpaceState.ready) _set(PersonalSpaceState.ready);
      return true;
    }
    final token = _accountTokenProvider();
    if (token == null || token.isEmpty) {
      _errorMessage = 'Chưa đăng nhập tài khoản.';
      _set(PersonalSpaceState.error);
      return false;
    }
    _set(PersonalSpaceState.loading);
    try {
      final res = await PersonalApi.createSession(_client, token);
      _session = res.session;
      _settings = res.settings;
      _socialOff = false;
      _errorMessage = null;
      _set(PersonalSpaceState.ready);
      instance = this;
      unawaited(_registerPush());
      return true;
    } on ConnectApiException catch (e) {
      if (e.status == 503 || e.code == PersonalErrorCode.notReady) {
        _set(PersonalSpaceState.notReady);
      } else if (e.status == 404 || e.code == PersonalErrorCode.disabled) {
        _set(PersonalSpaceState.disabled);
      } else {
        _errorMessage = e.message ?? 'Không mở được vùng Cá nhân.';
        _set(PersonalSpaceState.error);
      }
      return false;
    }
  }

  /// Repository chat gắn thẻ CÁ NHÂN: dùng cho chat 1-1 bạn bè, nhóm cá nhân, sự kiện (toàn bộ `chat/*`).
  ConnectChatRepository? _chatRepo;

  /// Repository chat của vùng Cá nhân (thay được khi test qua tham số `chatRepository`).
  ConnectChatRepository get personalChatRepository => _bridge?.call().chatFor(kPersonalTenantCode) ?? (_chatRepo ??= ApiConnectChatRepository(
        CustomerChatTransport(
          _client,
          realtime: ConnectRealtime(
            tokenProvider: () => _session?.accessToken,
            tenantProvider: () => kPersonalTenantCode,
            refreshToken: refreshAfterReject,
          ),
        ),
      ));

  // ---- Cuộc gọi vùng cá nhân (dùng chung hạ tầng call với thẻ CÁ NHÂN) ----

  /// Thẻ cá nhân mới sau khi [expiredToken] bị máy chủ realtime ngắt (chung một lần làm mới với REST); null = hết phiên.
  Future<String?> refreshAfterReject(String expiredToken) => _client.refreshAfterReject(expiredToken);

  /// Gửi REST cuộc gọi (`/api/connect/v1/calls/...`) bằng thẻ cá nhân. Bỏ qua [tenant] (vùng cá nhân chỉ một thẻ) — giữ đúng
  /// chữ ký [ConnectCallSend] để [ConnectCustomerCallApi] dùng lại y hệt cuộc gọi khách của doanh nghiệp.
  Future<dynamic> callApiSend(String tenant, String method, String path, {Object? data}) => _client.call(method, path, data: data);

  /// Gửi REST cổng gọi/họp (`/api/connect/v1/...`, gồm `me/call-prefs`, `.../call-candidates`) bằng thẻ cá nhân. Chữ ký [ConnectGoiHopSend].
  Future<dynamic> goiHopSend(String method, String path, {Object? data, Map<String, dynamic>? query}) => _client.call(method, path, data: data, query: query);

  // ---- Trang chính / bạn bè ----

  Future<void> loadHome() async {
    if (!await ensureSession()) return;
    try {
      _home = await api.home();
      _notify();
    } on ConnectApiException catch (e) {
      _handleSpaceError(e);
    }
  }

  Future<void> loadFriends() async {
    if (!await ensureSession()) return;
    try {
      _friends = await api.friends();
      _notify();
    } on ConnectApiException catch (e) {
      _handleSpaceError(e);
    }
  }

  void _handleSpaceError(ConnectApiException e) {
    if (e.status == 503) {
      _set(PersonalSpaceState.notReady);
    } else if (e.status == 404 && e.code == PersonalErrorCode.disabled) {
      _set(PersonalSpaceState.disabled);
    }
  }

  // ---- POLL lời mời kết bạn (không có đẩy) ----

  /// Dùng [PollingController] (tự dừng khi app ở nền) thay cho Timer.periodic trần.
  PollingController? _poll;

  void startPolling() {
    _poll ??= PollingController(name: 'personal.home', interval: pollInterval, onTick: loadHome)..start();
  }

  void stopPolling() {
    _poll?.dispose();
    _poll = null;
  }

  // ---- Đẩy ----

  Future<void> _registerPush() async {
    final token = ConnectPushRegistrar.instance.lastToken;
    if (token == null || token.isEmpty) return;
    await registerPushToken(token);
  }

  /// Đăng ký [token] nhận push của vùng Cá nhân (đã có thẻ cá nhân; token FCM đổi / có muộn hơn thẻ cá nhân). Cầu nối nhân viên: thiết bị đăng
  /// ký qua `partner/ca-nhan/devices` ([ConnectPartnerPush]), không ở đây.
  Future<void> registerPushToken(String token) async {
    if (isBridge || token.trim().isEmpty || _session == null) return;
    try {
      await api.registerDevice(token: token.trim(), platform: Platform.isIOS ? 'ios' : 'android');
    } catch (e) {
      debugPrint('[Personal] register push failed: $e');
    }
  }

  /// Đăng xuất khách: gỡ thiết bị (nếu còn thẻ) rồi bỏ thẻ cá nhân + dữ liệu đã tải trên máy.
  Future<void> signOut({String? pushToken}) async {
    final token = pushToken?.trim() ?? '';
    if (!isBridge && _session != null && token.isNotEmpty) {
      try {
        await api.unregisterDevice(token);
      } catch (e) {
        debugPrint('[Personal] unregister push failed: $e');
      }
    }
    _session = null;
    _home = null;
    _friends = null;
    _errorMessage = null;
    _set(PersonalSpaceState.idle);
    _notify();
  }

  // ---- Lời mời (màn 21) ----

  /// Thẻ tài khoản hiện tại (để nhận lời mời / đăng ký). Null khi chưa đăng nhập tài khoản.
  String? get accountToken => _accountTokenProvider();

  /// Xem trước lời mời cá nhân (công khai). null = mã sai/hết hạn.
  Future<ConnectPersonalInvitePreview?> previewInvite(String code) => PersonalApi.invitePreview(_client, code);

  /// Nhận lời mời cá nhân bằng thẻ TÀI KHOẢN.
  Future<AcceptPersonalInviteResponse> acceptInvite(String code, {String? via}) async {
    final token = accountToken;
    if (token == null || token.isEmpty) {
      throw const ConnectApiException(status: 401, code: 'no-account', message: 'Chưa đăng nhập tài khoản.');
    }
    final res = await PersonalApi.acceptInvite(_client, token, code: code, via: via);
    // Đảm bảo có thẻ cá nhân sau khi nhận lời mời (mở vùng cá nhân).
    unawaited(ensureSession());
    return res;
  }

  // ---- Deep link / đẩy ----

  /// Hội thoại cá nhân cần mở (từ đẩy `/ca-nhan/chat/<id>`); vỏ đọc và xoá.
  final ValueNotifier<String?> pendingConversationId = ValueNotifier<String?>(null);

  /// Mã lời mời cá nhân cần mở (từ link `/ca-nhan/moi|nhom/<mã>`).
  final ValueNotifier<String?> pendingInviteCode = ValueNotifier<String?>(null);

  /// Nhận biết một liên kết/đẩy thuộc vùng cá nhân (`tenantCode == 'ca-nhan'`).
  static bool isPersonalTenant(String? tenantCode) => (tenantCode ?? '').toLowerCase() == kPersonalTenantCode;

  bool _disposed = false;

  void _set(PersonalSpaceState s) {
    if (_state == s) return;
    _state = s;
    _notify();
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    stopPolling();
    pendingConversationId.dispose();
    pendingInviteCode.dispose();
    if (identical(instance, this)) instance = null;
    super.dispose();
  }
}

/// Lỗi của Nhật ký (đường `personal/social/*`) thành [DioException] có `response` (mã + `{ code, message }`) như Dio ERP, để [SocialService]
/// xử lý một kiểu: `SocialService.errorText`, `socialErrorCode`.
DioException socialDioError(ConnectApiException e, String path, String method) {
  final req = RequestOptions(path: path, method: method);
  return DioException(
    requestOptions: req,
    type: e.network ? DioExceptionType.connectionError : DioExceptionType.badResponse,
    response: e.network ? null : Response<dynamic>(requestOptions: req, statusCode: e.status, data: {...?e.body, 'statusCode': e.status, 'code': e.code, 'message': e.message}),
    error: e,
    message: e.message,
  );
}
