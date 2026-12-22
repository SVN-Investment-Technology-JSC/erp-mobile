import 'dart:async' as dart_async;

import 'package:flutter_test/flutter_test.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:power_quality_analysis/features/call/data/call_warmup.dart';
import 'package:power_quality_analysis/features/call/data/livekit_call_room.dart';
import 'package:power_quality_analysis/features/call/domain/call_room.dart';
import 'package:power_quality_analysis/features/call/presentation/call_voip_ios.dart';

void main() {
  group('lý do rời phòng của LiveKit', () {
    test('tài khoản vào phòng ở thiết bị khác → replaced (không vào lại, tránh đẩy qua đẩy lại)', () {
      expect(callRoomExitOf(DisconnectReason.duplicateIdentity), CallRoomExit.replaced);
    });

    test('bị mời ra / phòng bị xoá → removed; tự rời → closed; còn lại (mất mạng, hết lượt nối lại...) → lost', () {
      expect(callRoomExitOf(DisconnectReason.participantRemoved), CallRoomExit.removed);
      expect(callRoomExitOf(DisconnectReason.roomDeleted), CallRoomExit.removed);
      expect(callRoomExitOf(DisconnectReason.clientInitiated), CallRoomExit.closed);
      expect(callRoomExitOf(DisconnectReason.reconnectAttemptsExceeded), CallRoomExit.lost);
      expect(callRoomExitOf(DisconnectReason.signalClose), CallRoomExit.lost);
      expect(callRoomExitOf(null), CallRoomExit.lost);
    });
  });

  group('phân loại lỗi nối phòng (không mang thông điệp gốc có thể chứa thẻ)', () {
    test('thẻ bị từ chối', () {
      expect(callConnectErrorKind(ConnectException('x', reason: ConnectionErrorReason.NotAllowed, statusCode: 401)),
          CallRoomConnectException.unauthorized);
      expect(callConnectErrorKind(ConnectException('x', reason: ConnectionErrorReason.InternalError, statusCode: 403)),
          CallRoomConnectException.unauthorized);
    });

    test('máy không có mạng', () {
      expect(callConnectErrorKind(ConnectException('no internet connection', reason: ConnectionErrorReason.InternalError, statusCode: 503)),
          CallRoomConnectException.offline);
    });

    test('quá giờ (tín hiệu / ICE)', () {
      expect(callConnectErrorKind(ConnectException('t', reason: ConnectionErrorReason.Timeout)), CallRoomConnectException.timeout);
      expect(callConnectErrorKind(MediaConnectException()), CallRoomConnectException.timeout);
      expect(callConnectErrorKind(dart_async.TimeoutException('ws')), CallRoomConnectException.timeout);
    });

    test('lỗi khác', () {
      expect(callConnectErrorKind(StateError('x')), CallRoomConnectException.failed);
      expect(callConnectErrorKind(ConnectException('x', reason: ConnectionErrorReason.InternalError, statusCode: 500)),
          CallRoomConnectException.failed);
    });
  });

  group('hâm nóng đường tới máy chủ cuộc gọi lúc đổ chuông', () {
    test('địa chỉ websocket → HTTP(S), bỏ query (không bao giờ mang thẻ)', () {
      expect(callWarmupHttpUri('wss://erp.svndts.com/livekit')!.toString(), 'https://erp.svndts.com/livekit');
      expect(callWarmupHttpUri('ws://10.0.0.2:7880')!.toString(), 'http://10.0.0.2:7880');
      expect(callWarmupHttpUri('wss://lk.example.com/rtc?access_token=abc')!.query, isEmpty);
      expect(callWarmupHttpUri(''), isNull);
      expect(callWarmupHttpUri('ftp://x'), isNull);
      expect(callWarmupHttpUri(null), isNull);
    });

    test('chưa từng vào phòng (chưa biết địa chỉ) thì không làm gì; đã biết thì hâm một lần, không dồn dập', () async {
      SharedPreferences.setMockInitialValues({});
      CallWarmup.debugReset();
      final hits = <Uri>[];
      CallWarmup.debugHead = (uri) async => hits.add(uri);
      await CallWarmup.warmLiveKit();
      expect(hits, isEmpty, reason: 'chưa biết địa chỉ máy chủ cuộc gọi');
      CallWarmup.debugReset();
      CallWarmup.debugHead = (uri) async => hits.add(uri);
      CallWarmup.rememberLiveKitUrl('wss://erp.svndts.com/livekit');
      await CallWarmup.warmLiveKit();
      await CallWarmup.warmLiveKit();
      expect(hits.map((u) => u.toString()), ['https://erp.svndts.com/livekit']);
      CallWarmup.debugReset();
    });
  });

  group('thao tác CallKit mang giờ bấm thật (đo "bấm Nghe → có tiếng")', () {
    test('đọc atMs; giờ lạ (tương lai / quá cũ) bị bỏ', () {
      final now = DateTime(2026, 12, 22, 9, 18, 21);
      final at = now.subtract(const Duration(milliseconds: 800));
      final action = CallVoipAction.tryParse({'callId': 'c1', 'action': 'accept', 'atMs': at.millisecondsSinceEpoch})!;
      expect(action.tappedAt(now), at);
      expect(CallVoipAction.tryParse({'callId': 'c1', 'action': 'accept'})!.tappedAt(now), isNull);
      final old = CallVoipAction.tryParse({'callId': 'c1', 'action': 'accept', 'atMs': now.subtract(const Duration(hours: 1)).millisecondsSinceEpoch})!;
      expect(old.tappedAt(now), isNull);
      final future = CallVoipAction.tryParse({'callId': 'c1', 'action': 'accept', 'atMs': '${now.add(const Duration(minutes: 1)).millisecondsSinceEpoch}'})!;
      expect(future.tappedAt(now), isNull);
    });
  });
}
