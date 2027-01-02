import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../core/config/app_environment.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../data/api/connect_http.dart';
import '../../data/api/staff_connect_api.dart';
import '../../data/connect_services.dart';
import '../data/personal_space_controller.dart';
import 'personal_social.dart';

/// NHẬT KÝ CÁ NHÂN CỦA NHÂN VIÊN ERP (docs/connect-mang-xa-hoi.md mục 13): tab "Nhật ký" riêng ở khu Chat của app ERP (cạnh Nội bộ / Khách hàng /
/// Công việc; KHÔNG nằm trong Mạng nội bộ). Cùng giao diện Nhật ký của khách, gửi qua cầu nối `partner/ca-nhan/personal/social/*` bằng phiên ERP.
/// Có tab khi máy chủ báo `capabilities.staffFeed == true` (cờ công ty `feature.connect.staff_feed`); vắng / lỗi = không có.
class StaffFeedAccess {
  StaffFeedAccess._();

  static const Duration ttl = Duration(minutes: 10);

  /// Đổi khi biết thêm (hỏi xong / công ty vừa tắt): khu Chat dựng lại hàng tab.
  static final ValueNotifier<int> changes = ValueNotifier<int>(0);

  static final Map<String, ({bool on, DateTime at})> _cache = {};

  /// Thay lời gọi `GET capabilities` (test, bản giả lập).
  @visibleForTesting
  static Future<dynamic> Function()? debugCapabilities;

  @visibleForTesting
  static void resetCache() {
    _cache.clear();
    debugCapabilities = null;
    changes.value++;
  }

  static String _key(AuthProvider auth) => '${auth.tenantId ?? auth.tenantSlug ?? ''}|${auth.userId ?? ''}';

  /// Nhân viên ERP đang đăng nhập (không phải phiên khách) và bản build bật kênh khách.
  static bool eligible(AuthProvider auth) => AppEnvironment.connectStaffEnabled && auth.isLoggedIn && !auth.isCustomerSession;

  /// Kết quả đã biết (đồng bộ, để vẽ tab ngay); null = chưa biết.
  static bool? cached(AuthProvider auth) => eligible(auth) ? _cache[_key(auth)]?.on : false;

  /// Hỏi máy chủ (nhớ [ttl]). Lỗi mạng: giữ kết quả cũ, chưa có thì không có tab.
  static Future<bool> resolve(AuthProvider auth, {bool force = false}) async {
    if (!eligible(auth)) return false;
    final key = _key(auth);
    final hit = _cache[key];
    if (!force && hit != null && DateTime.now().difference(hit.at) < ttl) return hit.on;
    try {
      final fetch = debugCapabilities ?? (AppEnvironment.connectUseMock ? null : () => StaffConnectApi().call('GET', 'capabilities'));
      final on = fetch != null && asMap(await fetch())['staffFeed'] == true;
      _set(key, on);
      return on;
    } catch (_) {
      return hit?.on ?? false;
    }
  }

  /// Máy chủ vừa trả 404 `feature_disabled` (công ty tắt giữa chừng): bỏ tab tới lần hỏi sau.
  static void markOff(AuthProvider? auth) {
    if (auth == null) return;
    _set(_key(auth), false);
  }

  static void _set(String key, bool on) {
    final old = _cache[key]?.on;
    _cache[key] = (on: on, at: DateTime.now());
    if (old != on) changes.value++;
  }
}

/// Vùng Cá nhân của nhân viên cho Nhật ký: MỘT [PersonalSpaceController.bridge] theo người đăng nhập (đổi người thì dựng lại).
class StaffFeedSpace {
  StaffFeedSpace._();

  static PersonalSpaceController? _controller;
  static String? _owner;

  /// Thay controller (test).
  @visibleForTesting
  static PersonalSpaceController? debugController;

  @visibleForTesting
  static void reset() {
    _controller?.dispose();
    _controller = null;
    _owner = null;
    debugController = null;
  }

  static PersonalSpaceController of(AuthProvider? auth) {
    final injected = debugController;
    if (injected != null) return _hook(injected, auth);
    final owner = auth == null ? '' : StaffFeedAccess._key(auth);
    if (_controller == null || _owner != owner) {
      _controller?.dispose();
      _owner = owner;
      _controller = PersonalSpaceController.bridge(partner: () => (ConnectServices.instance..ensureReady()).partner);
    }
    return _hook(_controller!, auth);
  }

  static PersonalSpaceController _hook(PersonalSpaceController c, AuthProvider? auth) {
    c.onSocialError = (e) {
      if (e.status == 404 && e.code == 'feature_disabled') StaffFeedAccess.markOff(auth);
    };
    return c;
  }
}

/// Tab "Nhật ký" của khu Chat (app ERP): bảng tin Nhật ký cá nhân của nhân viên, ô soạn "Nhật ký cá nhân · Bạn bè".
class StaffFeedTab extends StatelessWidget {
  const StaffFeedTab({super.key, this.auth});

  final AuthProvider? auth;

  @override
  Widget build(BuildContext context) {
    final a = auth ?? AuthProvider.instance;
    return PersonalSocialFeed(
      key: const Key('staffFeedTab'),
      controller: StaffFeedSpace.of(a),
      look: PersonalFeedLook.staffErp,
      embedded: true,
      selfName: a?.fullName,
    );
  }
}

/// Mở bài Nhật ký của nhân viên (bấm thông báo): trang bài, có bình luận thì mở luôn bảng bình luận.
Future<void> openStaffFeedPost(BuildContext context, String postId, {String? commentId, AuthProvider? auth}) {
  final a = auth ?? AuthProvider.instance;
  return openPersonalSocialPost(context, StaffFeedSpace.of(a), postId, commentId: commentId, look: PersonalFeedLook.staffErp);
}

/// Mở bảng tin Nhật ký của nhân viên (liên kết `#nhat-ky` không có bài).
Future<void> openStaffFeed(BuildContext context, {AuthProvider? auth}) {
  final a = auth ?? AuthProvider.instance;
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => PersonalSocialFeed(controller: StaffFeedSpace.of(a), look: PersonalFeedLook.staffErp, selfName: a?.fullName),
    ),
  );
}
