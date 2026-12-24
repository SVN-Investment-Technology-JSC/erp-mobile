import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/notifications/data/services/notification_router.dart';
import '../../shared/widgets/incoming_share_screen.dart';
import 'incoming_share_models.dart';

/// Dịch vụ nhận tệp / văn bản chia sẻ từ ứng dụng khác (Android Share Sheet, iOS Share Extension qua kênh `ep_share/incoming`).
///
/// Chỉ mở màn chọn người nhận khi: đã đăng nhập bằng tài khoản NHÂN VIÊN (phiên khách ERP Connect không có chat nội bộ) và
/// Trang chủ đã dựng xong ([homeReady]). Chưa đủ điều kiện thì giữ lại gói chia sẻ, đủ thì tự mở. Cùng một lần chia sẻ (cùng
/// `id` do phần native gán) chỉ mở một lần.
class IncomingShareService {
  IncomingShareService._();
  static final IncomingShareService instance = IncomingShareService._();

  static const MethodChannel _channel = MethodChannel('ep_share/incoming');

  bool _initialized = false;
  bool _isLoggedIn = false;
  bool _homeReady = false;
  bool _screenOpen = false;
  final List<IncomingSharePayload> _pending = [];
  final Set<String> _seenIds = {};

  /// Mở màn chọn người nhận (thay được trong test).
  @visibleForTesting
  Future<void> Function(IncomingSharePayload payload)? presenter;

  @visibleForTesting
  List<IncomingSharePayload> get pendingForTest => List.unmodifiable(_pending);

  Future<void> init() async {
    if (_initialized || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingShare') {
        final payload = IncomingSharePayload.tryParse(call.arguments);
        if (payload != null) enqueue(payload);
      }
    });
    try {
      final raw = await _channel.invokeMethod<dynamic>('consumeInitialShare');
      final payload = IncomingSharePayload.tryParse(raw);
      if (payload != null) enqueue(payload);
    } catch (e) {
      debugPrint('[IncomingShareService] consumeInitialShare error: $e');
    }
  }

  /// Trạng thái đăng nhập đổi. `isLoggedIn` chỉ `true` với tài khoản nhân viên. Đăng xuất thì Trang chủ coi như chưa sẵn sàng.
  void flushPendingIfLoggedIn({required bool isLoggedIn}) {
    _isLoggedIn = isLoggedIn;
    if (!isLoggedIn) {
      _homeReady = false;
      return;
    }
    _tryPresentPending();
  }

  /// Trang chủ đã dựng xong: mở gói chia sẻ đang chờ (nếu có).
  void homeReady() {
    _homeReady = true;
    _tryPresentPending();
  }

  /// Nhận một gói chia sẻ (từ kênh native). Gói trùng `id` bị bỏ qua.
  void enqueue(IncomingSharePayload payload) {
    final id = payload.id;
    if (id != null && id.isNotEmpty && !_seenIds.add(id)) return;
    _pending.add(payload);
    _tryPresentPending();
  }

  @visibleForTesting
  void resetForTest() {
    _isLoggedIn = false;
    _homeReady = false;
    _screenOpen = false;
    _pending.clear();
    _seenIds.clear();
    presenter = null;
  }

  Future<void> _present(IncomingSharePayload payload) async {
    final custom = presenter;
    if (custom != null) return custom(payload);
    final nav = NotificationRouter.navigatorKey.currentState;
    if (nav == null) return;
    await nav.push(MaterialPageRoute<void>(builder: (_) => IncomingShareScreen(payload: payload)));
  }

  void _tryPresentPending() {
    if (_screenOpen || !_isLoggedIn || !_homeReady || _pending.isEmpty) return;
    if (presenter == null && NotificationRouter.navigatorKey.currentState == null) return;

    // Chia sẻ dồn dập (hai lần liền) thì gộp lại một màn.
    final payload = IncomingSharePayload.merge(_pending);
    _pending.clear();
    _screenOpen = true;
    unawaited(
      _present(payload).whenComplete(() {
        _screenOpen = false;
        _tryPresentPending();
      }),
    );
  }
}
