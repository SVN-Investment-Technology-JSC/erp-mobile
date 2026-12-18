import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../features/notifications/data/services/notification_router.dart';
import '../../shared/widgets/incoming_share_screen.dart';
import 'incoming_share_models.dart';

/// Dịch vụ nhận tệp / văn bản chia sẻ từ ứng dụng khác (Android Share Sheet qua kênh `ep_share/incoming`).
/// Nếu người dùng chưa đăng nhập khi chia sẻ vào app, gói chia sẻ được giữ lại và tự mở ngay sau khi đăng nhập.
class IncomingShareService {
  IncomingShareService._();
  static final IncomingShareService instance = IncomingShareService._();

  static const MethodChannel _channel = MethodChannel('ep_share/incoming');

  bool _initialized = false;
  bool _isLoggedIn = false;
  bool _screenOpen = false;
  IncomingSharePayload? _pending;

  Future<void> init() async {
    if (_initialized || kIsWeb || (!Platform.isAndroid && !Platform.isIOS)) return;
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingShare') {
        final payload = IncomingSharePayload.tryParse(call.arguments);
        if (payload != null) _enqueue(payload);
      }
    });
    try {
      final raw = await _channel.invokeMethod<dynamic>('consumeInitialShare');
      final payload = IncomingSharePayload.tryParse(raw);
      if (payload != null) _enqueue(payload);
    } catch (e) {
      debugPrint('[IncomingShareService] consumeInitialShare error: $e');
    }
  }

  void flushPendingIfLoggedIn({required bool isLoggedIn}) {
    _isLoggedIn = isLoggedIn;
    if (!isLoggedIn || _pending == null) return;
    _tryPresentPending();
  }

  void _enqueue(IncomingSharePayload payload) {
    _pending = payload;
    if (_isLoggedIn) {
      _tryPresentPending();
    }
  }

  void _tryPresentPending() {
    if (_screenOpen) return;
    final payload = _pending;
    if (payload == null) return;
    final nav = NotificationRouter.navigatorKey.currentState;
    if (nav == null) return;

    _pending = null;
    _screenOpen = true;
    unawaited(
      nav
          .push(MaterialPageRoute<void>(builder: (_) => IncomingShareScreen(payload: payload)))
          .whenComplete(() {
            _screenOpen = false;
            if (_isLoggedIn && _pending != null) {
              _tryPresentPending();
            }
          }),
    );
  }
}
